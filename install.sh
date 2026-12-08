#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    echo "Lance ce script en root dans le Shell de ton nœud Proxmox." >&2
    exit 1
fi

installer=/root/installer-proxmox
download=$(mktemp "${installer}.XXXXXXXX")
trap 'rm -f -- "$download"' EXIT

curl -fsSL --proto '=https' --retry 3 -o "$download" \
    https://github.com/lpoirothattermann/nixos-chatgpt-remote/releases/latest/download/installer-proxmox
mv -fT -- "$download" "$installer"
exec python3 "$installer" "$@"
