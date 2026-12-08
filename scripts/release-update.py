#!/usr/bin/env python3
"""Écrire update.json pour le commit exact de la publication."""
import hashlib
import io
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tarfile
import tempfile


ROOT = Path(__file__).resolve().parents[1]
TOPLEVEL = "nixosConfigurations.devbox.config.system.build.toplevel.outPath"


def git(*args):
    return subprocess.check_output(["git", "-C", ROOT, *args])


def revision(tag):
    return git("rev-parse", "--verify", f"refs/tags/{tag}^{{commit}}").decode().strip()


def system_path(flake):
    return subprocess.check_output([
        "nix", "--extra-experimental-features", "nix-command flakes",
        "eval", "--no-update-lock-file", "--raw", f"{flake}#{TOPLEVEL}",
    ], text=True).strip()


def manifest(tag):
    commit = revision(tag)
    with tempfile.TemporaryDirectory() as work:
        candidate = Path(work)
        with tarfile.open(fileobj=io.BytesIO(git("archive", commit))) as archive:
            archive.extractall(candidate, filter="data")
        installer = runpy.run_path(str(candidate / "installer-proxmox"))
        if installer["RELEASE_VERSION"] != tag:
            raise ValueError(f"RELEASE_VERSION doit correspondre au tag {tag}.")
        system = system_path(f"git+{ROOT.as_uri()}?rev={commit}")
        content = (candidate / "codex/AGENTS.md").read_bytes()
        skills = candidate / "codex/skills/default"
        if not skills.is_dir():  # Les anciens tags publiaient directement codex/skills.
            skills = skills.parent
        pack = ["bash", candidate / "update/sync-skills.sh", "pack", skills]
        with subprocess.Popen(pack, stdout=subprocess.PIPE) as archive:
            skills_sha256 = hashlib.file_digest(archive.stdout, "sha256").hexdigest()
            if archive.wait():
                raise ValueError("Impossible de préparer les skills de la publication.")
    return {"version": tag, "revision": commit, "system": system, "skills_sha256": skills_sha256,
            "agents_sha256": hashlib.sha256(content).hexdigest(),
            "agents_md": content.decode("utf-8")}


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Utilisation : python3 scripts/release-update.py TAG > update.json")
    try:
        print(json.dumps(manifest(sys.argv[1]), ensure_ascii=False, indent=2))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
