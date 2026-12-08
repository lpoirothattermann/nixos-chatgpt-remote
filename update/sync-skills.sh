#!/usr/bin/env bash
# « pack » prépare la publication. « release » l’installe sous le compte codex.
set -euo pipefail
export LC_ALL=C
umask 077

pack() {
    tar --format=gnu --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
        --mode='u=rwX,go=rX' --hard-dereference --exclude='./.gitkeep' -C "$1" -cf - .
}

if [[ $1 == pack ]]; then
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
    pack .
    exit
fi

if [[ $# != 3 || $1 != release || ! $2 =~ ^[0-9a-f]{64}$ || ! $3 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo 'Référence de publication des skills invalide.' >&2
    exit 1
fi
digest=$2
url="https://github.com/lpoirothattermann/nixos-chatgpt-remote/releases/download/$3/skills.tar.gz"

parent="$HOME/.codex/skills"
active="$parent/nixos-chatgpt-remote"
state="$parent/.nixos-chatgpt-remote"
mkdir -p -- "$parent"
[[ ! -L $state ]] || { echo "Le dossier de synchronisation $state est un lien." >&2; exit 1; }
mkdir -p -- "$state"
# Verrou sur le dossier pendant la vérification et le remplacement.
exec 9<"$state"
flock -x 9
if [[ -e $active || -L $active ]]; then
    previous=$(readlink -- "$active" || true)
    if [[ ! $previous =~ ^\.nixos-chatgpt-remote/release\.[a-zA-Z0-9]{8}$ ]]; then
        echo "Le chemin $active est déjà occupé. Déplace ce dossier personnel, puis relance update." >&2
        exit 1
    fi
    if [[ -d $active ]] && current=$(pack "$active" | sha256sum) && [[ ${current%% *} == "$digest" ]]; then
        printf 'identique\n'
        exit 0
    fi
fi

work=$(mktemp -d "$state/.sync.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
curl --disable --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --retry 3 --connect-timeout 15 --speed-limit 1024 --speed-time 60 "$url" | gzip -dc > "$work/skills.tar"
printf '%s  %s\n' "$digest" "$work/skills.tar" | sha256sum --check --status
mkdir "$work/skills"
tar --extract --file="$work/skills.tar" --directory="$work/skills" --no-same-owner --no-same-permissions

# Tous les fichiers sont prêts avant le remplacement atomique du lien visible par Codex.
snapshot=$(mktemp -d "$state/release.XXXXXXXX")
mv -T -- "$work/skills" "$snapshot"
ln -s -- ".nixos-chatgpt-remote/${snapshot##*/}" "$work/current"
mv -fT -- "$work/current" "$active"
for old in "$state"/release.????????; do
    [[ $old == "$snapshot" ]] || rm -rf -- "$old"
done
printf 'installé\n'
