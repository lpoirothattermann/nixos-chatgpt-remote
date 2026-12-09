#!/usr/bin/env bash
set -euo pipefail

profile="$HOME/.local/state/nix/profiles/codex-android"
mkdir -p "${profile%/*}"
nix build --no-update-lock-file --no-link --profile "$profile" "${1:?flake Android manquante}#android-emulator"
"$profile/bin/prepare-android-avd"
