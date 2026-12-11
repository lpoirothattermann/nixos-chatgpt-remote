import hashlib
import io
import os
import pty
import runpy
import subprocess
import sys
import tempfile
import textwrap
import unittest
from contextlib import redirect_stdout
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
                state = Path(tmp) / "privé"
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
            shell = runpy.run_path(sys.argv[1])["shell"]
            script = "test ! -t 0; test ! -t 1; test ! -t 2; cat; echo diagnostic >&2"
            shell.__globals__["shell_command"] = lambda ctid, script: ["sh", "-ec", script]
            for content in (None, "", "configuration\n"):
                result = shell(101, script, input=content, check=True)
                assert result.stdout == (content or "")
                assert result.stderr == "diagnostic\n"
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
                return [{"storage": "local", "active": True, "content": "vztmpl", "type": "dir"},
                        {"storage": "local-lvm", "active": True, "content": "rootdir", "type": "lvmthin"}]
            self.assertEqual(path, "/cluster/nextid")
            return 101

        # Parcours sans KVM, puis modification du CTID et d’une IP personnalisée dans le tableau.
        answers = ["Avancé", "Mode IPv4", "Statique", "CTID", "102", "IPv4/CIDR", "192.168.1.77/24",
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
        self.assertEqual(config["storage"], "local-lvm")
        self.assertEqual(config["template_store"], "local")
        self.assertIn("Codex, Claude Code, Tailscale, LAN, OpenCode", output.getvalue())
        self.assertEqual(config["agents"], ["opencode"])
        self.assertFalse(config["docker"])

    def test_bootstrap_pins_this_release_and_installer(self):
        launcher = (ROOT / "install.sh").read_text().splitlines()
        self.assertIn("version=" + wizard["RELEASE"], launcher)
        self.assertIn("digest=" + hashlib.sha256(INSTALLER.read_bytes()).hexdigest(), launcher)

    def test_failed_or_reassigned_ctid_is_excluded_from_cleanup(self):
        install, same = wizard["install"], wizard["same_container"]
        with tempfile.TemporaryDirectory() as work:
            receipt = Path(work) / "created"
            with (patch.dict(install.__globals__, create_container=Mock(side_effect=ValueError("CTID occupé"))),
                  redirect_stdout(io.StringIO()), self.assertRaises(ValueError)):
                install({"ctid": 101}, receipt)
            self.assertFalse(same(101, receipt))
            receipt.write_text("digest initial")
            with patch.dict(same.__globals__, config_digest=Mock(return_value="digest différent")):
                self.assertFalse(same(101, receipt))

    def test_recovery_distinguishes_timeout_from_lost_terminal(self):
        choose = wizard["recovery_choice"]
        for answer, ready, choice in ((b"", False, "1"), (b"", True, "2"), (b"\n", True, "1"), (b"3\n", True, "3")):
            with (self.subTest(answer=answer, ready=ready), patch("builtins.open", return_value=io.BytesIO(answer)),
                  patch("select.select", return_value=([1] if ready else [], [], [])) as select,
                  redirect_stdout(io.StringIO())):
                self.assertEqual(choose(), choice)
                self.assertEqual(select.call_args.args[-1], 60)
