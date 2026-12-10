import json
import subprocess
import tempfile
import unittest
from contextlib import chdir
from pathlib import Path
from unittest.mock import patch

from scripts import update


class UpdateTests(unittest.TestCase):
    def test_build_uses_candidate_lock_and_preserves_local_configuration(self):
        with tempfile.TemporaryDirectory() as work, chdir(work):
            output = Path(work) / "build" / "system"
            output.parent.mkdir()
            files = {"flake.nix": "flake local", "flake.lock": "verrou installé", "host.nix": "options locales"}
            for name, value in files.items():
                Path(name).write_text(value)
            owner, repo = update.REPOSITORY.split("/")
            original = {"type": "github", "owner": owner, "repo": repo}
            nodes = {"root": {"inputs": {"devbox": "box"}}, "box": {"original": original}}
            metadata = {"locks": {"root": "root", "nodes": nodes}}
            candidate = output.parent / "flake.lock"
            def nix(command, *, check):
                self.assertTrue(check)
                for name, value in files.items():
                    self.assertEqual(Path(name).read_text(), value)
                if command[:3] == ["nix", "flake", "lock"]:
                    self.assertIn(f"github:{update.REPOSITORY}/1.0.1", command)
                    self.assertEqual(command[command.index("--output-lock-file") + 1], candidate)
                    candidate.write_text("nouveau verrou")
                elif command[:2] == ["nix", "build"]:
                    self.assertEqual(command[command.index("--reference-lock-file") + 1], candidate)
                    if fail_build:
                        raise subprocess.CalledProcessError(1, command)
                else:
                    self.fail(command)

            with (patch.object(update, "latest_release", return_value="1.0.1") as latest,
                  patch("subprocess.check_output", side_effect=lambda *a: json.dumps(metadata)),
                  patch("subprocess.run", side_effect=nix)):
                original["owner"] = "fork"
                with self.assertRaisesRegex(ValueError, "personnalisée"):
                    update.build_release(output)
                latest.assert_not_called()
                original["owner"] = owner
                fail_build = True
                with self.assertRaises(subprocess.CalledProcessError):
                    update.build_release(output)
                self.assertEqual(Path("flake.lock").read_text(), "verrou installé")
                fail_build = False
                self.assertEqual(update.build_release(output), "1.0.1")
                self.assertEqual(Path("flake.lock").read_text(), "nouveau verrou")
                self.assertEqual(Path("flake.nix").read_text(), "flake local")
                self.assertEqual(Path("host.nix").read_text(), "options locales")

    def test_retries_native_activation_after_an_interrupted_switch(self):
        with tempfile.TemporaryDirectory() as work:
            system = Path(work) / "generation"
            system.mkdir()
            lock = Path(work) / "update.lock"

            def build(output):
                output.symlink_to(system)
                return "1.0.1"

            switch = ["nixos-rebuild", "switch", "--store-path", system]
            with (patch("os.chdir"), patch("builtins.open", side_effect=lambda *_: lock.open("a")),
                  patch.object(update, "build_release", build),
                  patch.object(update, "sync_agents") as sync, patch("builtins.print"),
                  patch("subprocess.run", side_effect=[subprocess.CalledProcessError(1, switch), None]) as run):
                with self.assertRaises(subprocess.CalledProcessError):
                    update.main()
                sync.assert_not_called()
                update.main()
                self.assertEqual([call.args[0] for call in run.call_args_list], [switch, switch])
                sync.assert_called_once_with()
