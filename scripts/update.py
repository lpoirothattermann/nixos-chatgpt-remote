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
CURRENT = Path("/run/current-system")
PROFILE = Path("/nix/var/nix/profiles/system")
SERVER = Path("sw/bin/orca-ide")
UNIT = "orca-serve.service"
USERCTL = ["runuser", "-u", "orca", "--", "env", "XDG_RUNTIME_DIR=/run/user/1000",
           "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus", "systemctl", "--user"]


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
            name.chmod(path.stat().st_mode if path.exists() else 0o644)
            name.replace(path)
        finally:
            name.unlink(missing_ok=True)


def build_release(tag, output):
    original = FLAKE.read_bytes()
    url = f"github:{REPOSITORY}"
    assignment = rf'(?m)^([ \t]*inputs\.devbox\.url\s*=\s*"){re.escape(url)}(?:/[A-Za-z0-9._/-]+)?("[ \t]*;)'
    updated, count = re.subn(assignment, rf'\g<1>{url}/{tag}\g<2>', original.decode())
    if count != 1:
        raise ValueError("La source devbox de flake.nix est personnalisée. Mets-la à jour manuellement.")
    updated = updated.encode()
    old_lock = LOCK.read_bytes() if LOCK.exists() else None
    new_lock = old_lock
    try:
        if updated != original:
            replace_file(FLAKE, updated)
        subprocess.run(["nix", "flake", "update", "devbox"], check=True)
        new_lock = LOCK.read_bytes()
        subprocess.run(["nix", "build", "--no-update-lock-file", "--out-link", output,
                        ".#nixosConfigurations.devbox.config.system.build.toplevel"], check=True)
    except (OSError, subprocess.CalledProcessError, KeyboardInterrupt):
        if updated != original and FLAKE.read_bytes() == updated:
            replace_file(FLAKE, original)
        if new_lock != old_lock and LOCK.exists() and LOCK.read_bytes() == new_lock:
            if old_lock is None:
                LOCK.unlink()
            else:
                replace_file(LOCK, old_lock)
        raise
    if FLAKE.read_bytes() != updated or LOCK.read_bytes() != new_lock:
        raise ValueError("Le flake a changé pendant la construction. Relance update.")
    return updated != original or new_lock != old_lock


def activate(system, pending):
    pending.seek(0)
    previous_server = pending.read()
    if not previous_server and CURRENT.resolve() == system and PROFILE.resolve() == system:
        return False

    if previous_server in ("", "-"):
        # Garder le binaire du service actif pour pouvoir reprendre un switch ou un redémarrage interrompu.
        previous_server = "-"
        before = (CURRENT / SERVER).resolve(strict=True)
        if before != (system / SERVER).resolve(strict=True):
            status = subprocess.run([*USERCTL, "is-active", "--quiet", UNIT])
            if status.returncode == 0:
                previous_server = str(before)
            elif status.returncode != 3:  # systemd renvoie 3 pour un service inactif.
                status.check_returncode()
        pending.seek(0)
        pending.truncate()
        pending.write(previous_server)
        pending.flush()

    subprocess.run(["nixos-rebuild", "switch", "--store-path", system], check=True)
    if previous_server != "-" and previous_server != str((CURRENT / SERVER).resolve(strict=True)):
        print("Redémarrage d’Orca Server…", flush=True)
        subprocess.run([*USERCTL, "restart", UNIT], check=True)
    pending.truncate(0)
    return True


def sync_agents():
    # Créer et remplacer le fichier avec les droits du propriétaire de ce home.
    result = subprocess.check_output(["runuser", "-u", "orca", "--", "/bin/sh", "-ec", """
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
    """], text=True)
    if result:
        print(result, end="")
    return bool(result)


def main():
    os.chdir("/etc/nixos")
    with open("/run/orca-devbox-update.lock", "a+") as pending, tempfile.TemporaryDirectory() as work:
        fcntl.flock(pending, fcntl.LOCK_EX)
        tag = latest_release()
        output = Path(work) / "system"
        changed_pin = build_release(tag, output)
        switched = activate(output.resolve(strict=True), pending)
        changed_agents = sync_agents()
        print(f"Devbox {tag} à jour." if changed_pin or switched or changed_agents else "Déjà à jour.")


if __name__ == "__main__":
    if len(sys.argv) != 1:
        sys.exit("Utilisation : update")
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"Échec de {error.cmd[0]} (code {error.returncode}). Tu peux relancer update.")
    except (OSError, ValueError, KeyError) as error:
        sys.exit(f"Mise à jour interrompue : {error}")
