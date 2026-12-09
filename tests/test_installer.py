import hashlib
import io
import runpy
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
INSTALLER = ROOT / "installer-proxmox"
wizard = runpy.run_path(str(INSTALLER))


class InstallerTests(unittest.TestCase):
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
