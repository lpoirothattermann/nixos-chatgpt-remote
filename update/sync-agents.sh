# Exécuté avec les droits de codex. Le contenu arrive sur l’entrée standard.
set -eu
umask 077
dir="$HOME/.codex"
file="$dir/AGENTS.md"
digest=$1

if [ ! -L "$file" ] && [ -f "$file" ] && printf '%s  %s\n' "$digest" "$file" | sha256sum --check --status; then
    printf 'identique\n'
    exit 0
fi

mkdir -p "$dir"
tmp=$(mktemp "$dir/.AGENTS.md.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
cat > "$tmp"
printf '%s  %s\n' "$digest" "$tmp" | sha256sum --check --status
mv -fT -- "$tmp" "$file"
printf 'installé\n'
