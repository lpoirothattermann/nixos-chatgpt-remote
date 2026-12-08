#!/usr/bin/env bash
# Reçoit un dossier de préparation vide, ou --list pour énumérer les noms réservés.
set -euo pipefail
destination=$1
result=identique
if [[ $destination != --list ]]; then
    # update lance ce script sans charger /etc/profile.
    export NPM_CONFIG_GLOBALCONFIG=/etc/npmrc
    npm_prefix=$(npm prefix -g)
    npm_root=$(npm root -g)
fi

install_npm_skills() {
    local package=$1 version_command=$2
    shift 2
    if [[ $destination == --list ]]; then
        printf '%s\n' "$@"
        return
    fi

    local name package_dir latest installed missing=false
    package_dir="$npm_root/$package"
    latest=$(npm view "$package@latest" version)
    if [[ -n $version_command ]]; then
        installed=$("$npm_prefix/bin/$version_command" --version 2>/dev/null || true)
    else
        installed=$(node -p 'require(process.argv[1]).version' "$package_dir/package.json" 2>/dev/null || true)
    fi
    for name in "$@"; do
        [[ -f $package_dir/skills/$name/SKILL.md ]] || missing=true
    done
    if [[ $installed != "$latest" || $missing == true ]]; then
        npm install -g "$package@latest" >&2
        result=installé
    fi
    for name in "$@"; do
        if [[ ! -f $package_dir/skills/$name/SKILL.md ]]; then
            echo "Skill introuvable dans $package_dir/skills/$name." >&2
            return 1
        fi
        ln -sT -- "$package_dir/skills/$name" "$destination/$name"
    done
}

# Déclarer une ligne par paquet npm, avec sa commande --version (ou '') et les noms des skills à lier.
install_npm_skills chrome-devtools-mcp chrome-devtools chrome-devtools-cli

if [[ $destination != --list ]]; then
    printf '%s\n' "$result"
fi
