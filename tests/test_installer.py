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
from pathlib import Path
from unittest.mock import Mock, patch


ROOT = Path(__file__).resolve().parents[1]
INSTALLER = ROOT / "installer-proxmox"
wizard = runpy.run_path(str(INSTALLER))


class InstallerTests(unittest.TestCase):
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
                   "CTID", "103", "Installer", "n", "Options Orca", "Tailscale", "Valider", "Installer", "o"]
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
        self.assertTrue(config["tailscale"])
        self.assertFalse(config["docker"])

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
