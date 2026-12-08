#!/usr/bin/env bash
# « pack » prépare la publication. « release » l’installe sous le compte codex.
set -euo pipefail
export LC_ALL=C
umask 077
installer=$(dirname -- "$0")/install-skills.sh

pack() {
    tar --format=gnu --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
        --mode='u=rwX,go=rX' --hard-dereference --exclude='./.gitkeep' "$@" -cf - .
}

if [[ $1 == pack ]]; then
    bash "$installer" --list | while IFS= read -r name; do
        if [[ -e $2/$name || -L $2/$name ]]; then
            echo "Le nom $name est déjà utilisé par l’installeur de skills." >&2
            exit 1
        fi
    done
    cd -- "$2"
    if [[ -n $(find . ! -type f ! -type d -print -quit) ]]; then
        echo 'Un skill doit contenir des fichiers ordinaires et des dossiers.' >&2
        exit 1
    fi
    shopt -s dotglob nullglob
    for skill in *; do
        [[ $skill == .gitkeep ]] && continue
        if [[ ! -d $skill || ! -f $skill/SKILL.md || $skill == .* ]]; then
            echo "Skill invalide, attendu : <nom>/SKILL.md ($skill)." >&2
            exit 1
        fi
    done
    pack -C .
    exit
fi

if [[ $# != 3 || $1 != release || ! $2 =~ ^[0-9a-f]{64}$ || ! $3 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo 'Référence de publication des skills invalide.' >&2
    exit 1
fi
digest=$2
url="https://github.com/lpoirothattermann/nixos-chatgpt-remote/releases/download/$3/skills.tar.gz"

parent="$HOME/.codex/skills"
active="$parent/default"
state="$parent/.nixos-chatgpt-remote"
legacy="$parent/nixos-chatgpt-remote"
release_link='^\.nixos-chatgpt-remote/release\.[a-zA-Z0-9]{8}$'
if [[ -L $parent || -L $parent/user || -L $state ]]; then
    echo "La synchronisation nécessite des dossiers privés dans $parent, $parent/user et $state." >&2
    exit 1
fi
mkdir -p -- "$state"
# Verrou sur le dossier pendant la vérification et le remplacement.
exec 9<"$state"
flock -x 9
previous=$(readlink -- "$active" || true)
if [[ ( -e $active || -L $active ) && ! $previous =~ $release_link ]]; then
    echo "Le chemin $active est déjà occupé. Déplace ce dossier personnel, puis relance update." >&2
    exit 1
fi

result=identique
if [[ ! -d $parent/user ]]; then
    mkdir -- "$parent/user"
    result=installé
fi

work=$(mktemp -d "$state/.sync.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/links"
installed=$(bash "$installer" "$work/links")
if [[ $installed == installé ]]; then
    result=installé
fi

shopt -s nullglob
links=("$work"/links/*)
excludes=()
links_match=true
for link in "${links[@]}"; do
    name=${link##*/}
    excludes+=("--exclude=./$name")
    [[ $(readlink -- "$active/$name" || true) == "$(readlink -- "$link")" ]] || links_match=false
done

if [[ -d $active && $links_match == true ]] &&
    current=$(pack -C "$active" "${excludes[@]}" | sha256sum) && [[ ${current%% *} == "$digest" ]]; then
    snapshot="$parent/$previous"
else
    curl --disable --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --retry 3 --connect-timeout 15 --speed-limit 1024 --speed-time 60 "$url" | gzip -dc > "$work/skills.tar"
    printf '%s  %s\n' "$digest" "$work/skills.tar" | sha256sum --check --status
    mkdir "$work/skills"
    tar --extract --file="$work/skills.tar" --directory="$work/skills" --no-same-owner --no-same-permissions
    for link in "${links[@]}"; do
        mv -T -- "$link" "$work/skills/${link##*/}"
    done

    # Publier ensemble les skills de la release et les liens de l’installeur.
    snapshot=$(mktemp -d "$state/release.XXXXXXXX")
    mv -T -- "$work/skills" "$snapshot"
    ln -s -- ".nixos-chatgpt-remote/${snapshot##*/}" "$work/current"
    mv -fT -- "$work/current" "$active"
    result=installé
fi
if [[ $(readlink -- "$legacy" || true) =~ $release_link ]]; then
    unlink -- "$legacy"
    result=installé
fi
for old in "$state"/release.????????; do
    [[ $old == "$snapshot" ]] || rm -rf -- "$old"
done
printf '%s\n' "$result"
