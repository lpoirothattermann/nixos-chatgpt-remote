#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    echo "Lance cet assistant en root dans le shell de ton nœud Proxmox." >&2
    exit 1
fi

version=0.1.10
digest=296e0c5b5eb61f61752bb2d509346b3d8c20227c35a3bc03561df6e8f6566002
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
