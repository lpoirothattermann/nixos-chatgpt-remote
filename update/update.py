#!/usr/bin/env python3
import fcntl
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import subprocess
import sys
import tempfile


REPOSITORY = "lpoirothattermann/nixos-chatgpt-remote"
RELEASES = f"https://github.com/{REPOSITORY}/releases"
TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")
CURRENT = Path("/run/current-system")
PROFILE = Path("/nix/var/nix/profiles/system")
PENDING = Path("/run/codex-remote-update.pending")
BASHRC_DEFAULTS = Path("/etc/codex-remote/bashrc-default")


def published_update(version):
    endpoint = f"download/{version}" if version else "latest/download"
    raw = subprocess.check_output([
        "curl", "--disable", "--fail", "--silent", "--show-error", "--location",
        "--proto", "=https", "--proto-redir", "=https", "--retry", "3",
        "--connect-timeout", "15", "--max-time", "90", f"{RELEASES}/{endpoint}/update.json",
    ])
    release = json.loads(raw)
    fields = ("version", "revision", "system", "agents_md", "agents_sha256", "skills_sha256")
    if not isinstance(release, dict) or not all(isinstance(release.get(key), str) for key in fields):
        raise ValueError("Description de publication incomplète.")
    if not TAG.fullmatch(release["version"]) or (version and release["version"] != version):
        raise ValueError("Version de publication incorrecte.")
    if not re.fullmatch(r"[a-f0-9]{40}", release["revision"]):
        raise ValueError("Révision Git invalide.")
    if not re.fullmatch(r"/nix/store/[a-z0-9]{32}-nixos-system-[a-zA-Z0-9.+_-]+", release["system"]):
        raise ValueError("Chemin système invalide.")
    content = release["agents_md"].encode("utf-8")
    if hashlib.sha256(content).hexdigest() != release["agents_sha256"]:
        raise ValueError("Empreinte de AGENTS.md incorrecte.")
    if not re.fullmatch(r"[a-f0-9]{64}", release["skills_sha256"]):
        raise ValueError("Empreinte de publication des skills invalide.")
    return release


def activate(target, revision):
    with tempfile.TemporaryDirectory(prefix="codex-update-") as work:
        # Lien protégé du ramasse-miettes jusqu’à la prise en charge par le profil système.
        built = Path(work) / "system"
        source = f"github:{REPOSITORY}/{revision}#nixosConfigurations.devbox.config.system.build.toplevel"
        subprocess.run(["nix", "build", "--no-update-lock-file", "--out-link", built, source], check=True)
        if built.resolve(strict=True) != target:
            raise ValueError("Le système construit diffère de celui de la publication.")

        # Un switch en erreur peut avoir déjà déplacé le profil ou /run/current-system.
        PENDING.write_text("update\n")
        subprocess.run(["nixos-rebuild", "switch", "--store-path", target], check=True)
        if CURRENT.resolve() != target or PROFILE.resolve() != target:
            raise ValueError("L’activation de la configuration NixOS est incomplète.")
        PENDING.unlink()


def sync_user_environment(account, release):
    libexec = (CURRENT / "sw/bin/update").resolve(strict=True).parents[1] / "libexec"
    credentials = dict(user=account.pw_uid, group=account.pw_gid, extra_groups=[],
                       env={**os.environ, "HOME": account.pw_dir, "USER": "codex", "LOGNAME": "codex"})
    result = subprocess.run(["/bin/sh", libexec / "sync-agents.sh", release["agents_sha256"]],
                            input=release["agents_md"].encode("utf-8"), stdout=subprocess.PIPE,
                            check=True, **credentials)
    agents_changed = result.stdout.strip() == "installé".encode()
    output = subprocess.check_output(
        ["bash", libexec / "sync-skills.sh", "release", release["skills_sha256"], release["version"]],
        text=True, **credentials,
    )
    changes = subprocess.check_output([libexec / "sync-bashrc", BASHRC_DEFAULTS], **credentials)
    home = Path(account.pw_dir)
    profile = home / ".local/state/nix/profiles/codex-android"
    legacy_avd = home / ".nix-profile/bin/prepare-android-avd"
    install_android = CURRENT / "sw/bin/install-codex-android"
    android_changed = False
    if install_android.is_file() and (profile.exists() or legacy_avd.is_file()):
        previous = profile.resolve()
        subprocess.run([install_android, f"github:{REPOSITORY}/{release['revision']}"],
                       check=True, **credentials)
        android_changed = profile.resolve() != previous
    return agents_changed, output.strip() == "installé", bool(changes), android_changed


def main():
    args = sys.argv[1:]
    if args and (len(args) != 2 or args[0] != "--release" or not TAG.fullmatch(args[1])):
        raise ValueError("Utilisation : update [--release vX.Y.Z]")
    if os.geteuid() != 0:
        os.execv("/run/wrappers/bin/sudo", ["sudo", "-n", "--", str(Path(__file__).resolve()), *args])

    os.chdir("/")
    os.umask(0o022)
    os.environ.clear()
    os.environ.update(PATH="/run/current-system/sw/bin", HOME="/root", USER="root", LOGNAME="root",
                      LANG="C.UTF-8", SSL_CERT_FILE="/etc/ssl/certs/ca-certificates.crt")
    account = pwd.getpwnam("codex")
    container = subprocess.run(["systemd-detect-virt", "--container"], capture_output=True, text=True)
    if container.stdout.strip() != "lxc" or account.pw_uid != 1000 or account.pw_dir != "/home/codex":
        raise ValueError("Lance update dans le LXC NixOS du compte codex.")
    with open("/run/codex-remote-update.lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        release = published_update(args[1] if args else None)
        target = Path(release["system"])
        switch = CURRENT.resolve() != target or PROFILE.resolve() != target or PENDING.exists()
        if switch:
            print("Mise à jour de la configuration NixOS…", flush=True)
            activate(target, release["revision"])
        agents_changed, skills_changed, bashrc_changed, android_changed = sync_user_environment(account, release)
        if switch:
            print("Configuration NixOS à jour.")
        if agents_changed:
            print("Consignes AGENTS.md mises à jour. Ouvre un nouveau chat pour les charger.")
        if skills_changed:
            print("Skills par défaut mis à jour.")
        if android_changed:
            print("SDK Android mis à jour.")
        if bashrc_changed:
            print("Scripts Bash par défaut mis à jour.")
        if bashrc_changed or android_changed:
            print("Pour charger l’environnement dans Codex Remote, lance systemctl --user restart "
                  "codex-remote.service depuis le terminal de codex.")
        if not any((switch, agents_changed, skills_changed, bashrc_changed, android_changed)):
            print("Déjà à jour.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"Échec de {error.cmd[0]} (code {error.returncode}).")
    except (OSError, ValueError, KeyError) as error:
        sys.exit(f"Échec de la mise à jour. {error}")
    except KeyboardInterrupt:
        sys.exit(130)
