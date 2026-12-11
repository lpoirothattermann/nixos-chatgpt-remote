#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    echo "Lance cet assistant en root dans le shell de ton nœud Proxmox." >&2
    exit 1
fi

version=1.0.2
digest=d48d58d1c2e1235bd1a4bf1d66df4feb84d86475c0d4982166cfb04594d4d0da
installer=/root/installer-proxmox
download=$(mktemp "${installer}.XXXXXXXX")
trap 'rm -f -- "$download"' EXIT

curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$download" \
    "https://github.com/lpoirothattermann/nixos-orca-devbox/releases/download/${version}/installer-proxmox"
if ! printf '%s  %s\n' "$digest" "$download" | sha256sum --check --status; then
    echo "L’empreinte SHA-256 de l’assistant téléchargé est incorrecte." >&2
    exit 1
fi
mv -fT -- "$download" "$installer"
exec python3 "$installer" "$@"
