#!/usr/bin/env python3
"""Appliquer la dernière release de la devbox depuis la console root du LXC."""
import fcntl
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.request import Request, urlopen

REPOSITORY = "lpoirothattermann/nixos-orca-devbox"
FLAKE = Path("flake.nix")
LOCK = Path("flake.lock")


def latest_release():
    request = Request(f"https://api.github.com/repos/{REPOSITORY}/releases/latest",
                      headers={"User-Agent": "nixos-orca-devbox"})
    with urlopen(request, timeout=30) as reply:
        tag = json.load(reply)["tag_name"]
    if not isinstance(tag, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", tag):
        raise ValueError("Le tag de la release GitHub est invalide.")
    return tag


def replace_file(path, content):
    path = path.resolve()
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        name = Path(temp.name)
        try:
            temp.write(content)
            temp.flush()
            name.chmod(path.stat().st_mode)
            name.replace(path)
        finally:
            name.unlink(missing_ok=True)


def build_release(output):
    flake, host = FLAKE.read_bytes(), Path("host.nix").read_bytes()
    old_lock = LOCK.read_bytes()
    # Nix vérifie aussi que le verrou correspond encore au flake écrit par l’administrateur.
    metadata = json.loads(subprocess.check_output(["nix", "flake", "metadata", "--json", "--no-update-lock-file"]))
    locks = metadata["locks"]
    nodes = locks["nodes"]
    entry = nodes[locks["root"]]["inputs"]["devbox"]
    owner, repo = REPOSITORY.split("/")
    if not isinstance(entry, str) or nodes[entry]["original"] != {"type": "github", "owner": owner, "repo": repo}:
        raise ValueError("La source devbox est personnalisée. Mets-la à jour manuellement.")

    tag = latest_release()
    candidate = output.parent / "flake.lock"
    subprocess.run(["nix", "flake", "lock", "--override-input", "devbox", f"github:{REPOSITORY}/{tag}",
                    "--output-lock-file", candidate], check=True)
    subprocess.run(["nix", "build", "--no-update-lock-file", "--reference-lock-file", candidate,
                    "--out-link", output, ".#nixosConfigurations.devbox.config.system.build.toplevel"], check=True)
    if FLAKE.read_bytes() != flake or LOCK.read_bytes() != old_lock or Path("host.nix").read_bytes() != host:
        raise ValueError("La configuration locale a changé pendant la construction. Relance update.")
    new_lock = candidate.read_bytes()
    if old_lock != new_lock:
        replace_file(LOCK, new_lock)
    return tag


def sync_agents():
    # Créer et remplacer le fichier avec les droits du propriétaire de ce home.
    subprocess.run(["runuser", "-u", "orca", "--", "/bin/sh", "-ec", """
        source=/etc/orca-devbox/AGENTS.md
        dir=/home/orca/.codex
        dest=$dir/AGENTS.md
        if [ ! -L "$dest" ] && [ -f "$dest" ] && cmp -s "$source" "$dest"; then exit 0; fi
        umask 077
        mkdir -p "$dir"
        tmp=$(mktemp "$dir/.AGENTS.md.XXXXXXXX")
        trap 'rm -f -- "$tmp"' EXIT
        cat "$source" > "$tmp"
        mv -fT -- "$tmp" "$dest"
        echo 'Consignes AGENTS.md mises à jour.'
    """], check=True)


def main():
    os.chdir("/etc/nixos")
    with open("/run/orca-devbox-update.lock", "a") as lock, tempfile.TemporaryDirectory() as work:
        fcntl.flock(lock, fcntl.LOCK_EX)
        output = Path(work) / "system"
        tag = build_release(output)
        subprocess.run(["nixos-rebuild", "switch", "--store-path", output.resolve(strict=True)], check=True)
        sync_agents()
        print(f"Devbox {tag} à jour.")


if __name__ == "__main__":
    if len(sys.argv) != 1:
        sys.exit("Utilisation : update")
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"Échec de {error.cmd[0]} (code {error.returncode}). Tu peux relancer update.")
    except (OSError, ValueError, KeyError) as error:
        sys.exit(f"Mise à jour interrompue : {error}")
