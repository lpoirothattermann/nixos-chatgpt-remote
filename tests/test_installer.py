import hashlib
import io
import json
import os
import pty
import runpy
import subprocess
import sys
import tempfile
import textwrap
import unittest
from contextlib import redirect_stderr, redirect_stdout
from ipaddress import IPv4Interface
from pathlib import Path
from unittest.mock import Mock, patch


ROOT = Path(__file__).resolve().parents[1]
INSTALLER = ROOT / "installer-proxmox"
wizard = runpy.run_path(str(INSTALLER))


class InstallerTests(unittest.TestCase):
    def test_lxc_mountpoint_under_private_umask(self):
        prepare = wizard["prepare_lxc_mountpoint"]
        with tempfile.TemporaryDirectory() as tmp:
            previous = os.umask(0o077)
            try:
                for existing in (False, True):
                    with self.subTest(existing=existing):
                        guest = Path(tmp) / ("102" if existing else "103")
                        rootfs = guest / "rootfs"
                        if existing:
                            rootfs.mkdir(parents=True)
                        prepare(guest)
                        self.assertEqual([p.stat().st_mode & 0o777 for p in (guest, rootfs)], [0o755, 0o755])
                state = Path(tmp) / "state.json"
                state.touch()
                self.assertEqual(state.stat().st_mode & 0o777, 0o600)
            finally:
                os.umask(previous)

    def test_lxc_mountpoint_preserves_existing_data(self):
        prepare = wizard["prepare_lxc_mountpoint"]
        with tempfile.TemporaryDirectory() as tmp:
            guest = Path(tmp) / "102"
            guest.mkdir(mode=0o700)
            rootfs = guest / "rootfs"
            rootfs.mkdir(mode=0o700)
            (rootfs / "données").touch()
            prepare(guest)
            self.assertEqual([p.stat().st_mode & 0o777 for p in (guest, rootfs)], [0o700, 0o700])
            link = Path(tmp) / "103"
            link.symlink_to(guest, target_is_directory=True)
            with self.assertRaises(SystemExit):
                prepare(link)

    def test_guest_streams_from_an_interactive_terminal(self):
        probe = textwrap.dedent(r"""
            import runpy
            import sys
            run = runpy.run_path(sys.argv[1])["run_guest"]
            command = ["sh", "-ec", "test ! -t 0; test ! -t 1; test ! -t 2; cat; echo diagnostic >&2"]
            for content in (None, "", "configuration\n"):
                result = run(command, input=content, check=True)
                assert result.stdout == (content or "")
                assert result.stderr == "diagnostic\n"
            run(["sh", "-ec", "test -t 0; test -t 1; test -t 2"], interactive=True, check=True)
        """)
        master, slave = pty.openpty()
        try:
            subprocess.run([sys.executable, "-c", probe, str(INSTALLER)], stdin=slave, stdout=slave,
                           stderr=slave, check=True, timeout=10)
        finally:
            os.close(slave)
            os.close(master)

    def test_edit_review_without_losing_choices(self):
        def inventory(path, *args):
            if path.endswith("/network"):
                return [{"iface": "vmbr0", "type": "bridge"}]
            if path.endswith("/storage"):
                return [{"storage": "local", "active": True, "content": "rootdir", "type": "dir"}]
            self.assertEqual(path, "/cluster/nextid")
            return 101

        # Parcours sans KVM, puis modification du CTID et d’une IP personnalisée dans le tableau.
        answers = ["", "", "", "", "", "", "", "CTID", "102", "IPv4/CIDR", "192.168.1.77/24",
                   "CTID", "103", "Installer", "n", "Options Orca", "OpenCode", "Valider", "Installer", "o"]
        configure = wizard["configure"]
        output = io.StringIO()
        with (patch.dict(configure.__globals__, pve=inventory), patch.object(Path, "is_char_device", return_value=False),
              patch("subprocess.run") as check, patch("sys.stdin", io.StringIO("\n".join(answers) + "\n")),
              redirect_stdout(output)):
            check.return_value.returncode = 0
            config = configure("source-test", wizard["Prompts"](text=True))
        self.assertIn("192.168.1.102/24", output.getvalue())
        self.assertEqual(config["ctid"], 103)
        self.assertIn("ip=192.168.1.77/24", config["network"])
        self.assertNotIn("tailscale", config)
        self.assertIn("Codex, Tailscale, LAN, OpenCode", output.getvalue())
        self.assertEqual(config["agents"], ["opencode"])
        self.assertFalse(config["docker"])

    def test_pairing_routes_and_magicdns(self):
        pair = wizard["pairing"]
        ip = "100.72.0.19"
        name = "orca-102-1.exemple.ts.net"
        lan = IPv4Interface("192.168.1.102/24")
        for state, dns, use_lan, default in [
            ("Running", True, True, "Orca Desktop · Tailscale"), ("Running", False, False, "Orca Desktop · Tailscale"),
            ("NeedsLogin", True, True, "Orca Desktop · LAN"), ("Stopped", False, False, "Terminer"),
        ]:
            with self.subTest(state=state, dns=dns, use_lan=use_lan):
                # Tailscale peut conserver un nom et une IP même après déconnexion.
                status = {"BackendState": state, "TailscaleIPs": [ip], "Self": {"DNSName": name + "."},
                          "CurrentTailnet": {"MagicDNSEnabled": dns}}
                replies = {"systemctl is-active --quiet tailscaled": Mock(returncode=0),
                           "cat /etc/orca-devbox-lan": Mock(returncode=0 if use_lan else 1, stdout=str(lan.network)),
                           "tailscale status --json --peers=false": Mock(returncode=0, stdout=json.dumps(status))}
                orca = Mock(return_value=Mock(returncode=0))
                ui = Mock(windows=False)
                ui.yes.return_value = False
                ui.menu.side_effect = lambda label, items, selected, **kw: selected
                output = io.StringIO()
                with (patch.dict(pair.__globals__, address=lambda _: lan, shell=lambda _, cmd: replies[cmd],
                                 as_orca=orca), patch("builtins.input", return_value="n"), redirect_stdout(output)):
                    pair(102, ui)
                direct = (["Tailscale"] if state == "Running" else []) + (["LAN"] if use_lan else [])
                offered = [f"Orca {client} · {route}" for route in direct for client in ("Desktop", "Mobile")]
                self.assertEqual(list(ui.menu.call_args.args[1]), offered + ["Orca Mobile · Orca Relay", "Terminer"])
                self.assertEqual(ui.menu.call_args.args[2], default)
                self.assertEqual(f"http://{name}:3000" in output.getvalue(), state == "Running" and dns)
                self.assertEqual("admin/dns" in output.getvalue(), state == "Running" and not dns)
                paired = [c.args[2:] for c in orca.call_args_list if c.args[1] == "orca-ide"]
                addr = ip if state == "Running" else str(lan.ip)
                self.assertEqual(paired, [("pair", "--address", addr)] if direct else [])

    def test_pairing_another_client_uses_its_own_scope(self):
        pair = wizard["pairing"]
        lan = IPv4Interface("192.168.1.102/24")
        replies = {"systemctl is-active --quiet tailscaled": Mock(returncode=1),
                   "cat /etc/orca-devbox-lan": Mock(returncode=0, stdout=str(lan.network))}
        orca = Mock(side_effect=lambda _, *args, **kw: Mock(returncode=int(args == ("orca-ide", "auth", "status"))))
        ui = Mock()
        ui.menu.side_effect = ["Orca Mobile · LAN", "Orca Desktop · LAN", "Orca Mobile · Orca Relay"]
        with (patch.dict(pair.__globals__, address=lambda _: lan, shell=lambda _, cmd: replies[cmd], as_orca=orca),
              patch("builtins.input", side_effect=["o", "o", "n"]), redirect_stdout(io.StringIO())):
            pair(102, ui)
        self.assertEqual([c.args[2:] for c in orca.call_args_list if c.args[1] == "orca-ide"], [
            ("pair", "--mobile", "--address", str(lan.ip)), ("pair", "--address", str(lan.ip)),
            ("auth", "status"), ("auth", "login"), ("pair", "--mobile", "--relay"),
        ])

    def test_bootstrap_pins_this_release_and_installer(self):
        launcher = (ROOT / "install.sh").read_text().splitlines()
        self.assertIn("version=" + wizard["RELEASE"], launcher)
        self.assertIn("digest=" + hashlib.sha256(INSTALLER.read_bytes()).hexdigest(), launcher)

    def test_reinstall_after_deletion_then_resume(self):
        main = wizard["main"]
        previous = '{"ctid":102,"storage":"local-lvm"}\n'
        selected = {"ctid": 102, "storage": "ssd"}
        install = Mock(side_effect=RuntimeError("interruption de test"))
        with tempfile.TemporaryDirectory() as directory:
            state = Path(directory)
            pending = state / "102.json"
            pending.write_text(previous)
            with (patch.dict(main.__globals__, STATE=state, configure=Mock(return_value=selected),
                             install=install, show_access=Mock()),
                  patch("sys.argv", ["installer-proxmox", "--text"]), patch("os.geteuid", return_value=0),
                  patch("os.uname", return_value=Mock(machine="x86_64")), patch("shutil.which", return_value="/usr/bin"),
                  patch("subprocess.run") as pvesh, patch("builtins.input", return_value="n"),
                  redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO())):
                # Un autre invité a pris le CTID entre l’affichage du tableau et sa confirmation.
                pvesh.return_value.returncode = 1
                pvesh.return_value.stderr = "guest ID 102 is already in use"
                with self.assertRaisesRegex(SystemExit, "CTID 102"):
                    main()
                self.assertEqual(pending.read_text(), previous)
                install.assert_not_called()

                pvesh.return_value.returncode = 0
                with self.assertRaisesRegex(RuntimeError, "interruption de test"):
                    main()
                install.assert_called_once_with(selected)
                self.assertEqual(json.loads(pending.read_text()), selected)

                install.reset_mock(side_effect=True)
                with patch("sys.argv", ["installer-proxmox", "--text", "--resume", "102"]):
                    main()
                install.assert_called_once_with(selected)
                self.assertFalse(pending.exists())
