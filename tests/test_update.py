import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import update


class UpdateTests(unittest.TestCase):
    def test_build_failure_restores_both_flake_files(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            flake, lock = root / "flake.nix", root / "flake.lock"
            original = f'  inputs.devbox.url = "github:{update.REPOSITORY}/0.1.9";\n'
            flake.write_text(original)
            lock.write_text("ancien verrou")

            def nix(command, **kwargs):
                self.assertEqual(flake.read_text(), original.replace("0.1.9", "0.1.10"))
                if command[:3] == ["nix", "flake", "update"]:
                    lock.write_text("nouveau verrou")
                else:
                    raise subprocess.CalledProcessError(1, command)

            with (patch.object(update, "FLAKE", flake), patch.object(update, "LOCK", lock),
                  patch("subprocess.run", side_effect=nix), self.assertRaises(subprocess.CalledProcessError)):
                update.build_release("0.1.10", root / "result")
            self.assertEqual(flake.read_text(), original)
            self.assertEqual(lock.read_text(), "ancien verrou")

    def test_restart_after_failed_switch_with_generation_already_active(self):
        with tempfile.TemporaryDirectory() as work, tempfile.TemporaryFile(mode="w+") as pending:
            root = Path(work)
            old, new = root / "old", root / "new"
            for system in (old, new):
                binary = system / update.SERVER
                binary.parent.mkdir(parents=True)
                binary.touch()
            current, profile = root / "current", root / "profile"
            current.symlink_to(old)
            profile.symlink_to(old)
            switches, restarts = [], []

            def run(command, **kwargs):
                if command[0] == "nixos-rebuild":
                    switches.append(command)
                    for link in (current, profile):
                        link.unlink()
                        link.symlink_to(new)
                    if len(switches) == 1:
                        raise subprocess.CalledProcessError(1, command)
                if "restart" in command:
                    restarts.append(command)
                return subprocess.CompletedProcess(command, 0)

            with (patch.object(update, "CURRENT", current), patch.object(update, "PROFILE", profile),
                  patch("subprocess.run", side_effect=run), patch("builtins.print")):
                with self.assertRaises(subprocess.CalledProcessError):
                    update.activate(new, pending)
                self.assertEqual(restarts, [])
                self.assertTrue(update.activate(new, pending))
                self.assertFalse(update.activate(new, pending))
            self.assertEqual(len(switches), 2)
            self.assertEqual(restarts, [[*update.USERCTL, "restart", update.UNIT]])
