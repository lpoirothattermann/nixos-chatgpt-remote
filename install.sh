#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    echo "Lance cet assistant en root dans le shell de ton nœud Proxmox." >&2
    exit 1
fi

version=0.1.5
digest=5a04b4a47688443e44c4c31358a29fd5e2f89d3f377ef048a3d819ef40be6611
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
