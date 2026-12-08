# Exécuté sous le compte codex avec l’arborescence publiée comme argument.
cd -- "$1"
umask 077
root=$HOME/.bashrc.d
defaults=$root/default
if [[ -L $root || -L $root/user ]]; then
    echo "La synchronisation nécessite des dossiers privés dans $root et $root/user." >&2
    exit 1
fi

install -d -m 0700 -- "$root" "$root/user"
exec 9<"$root"
flock -x 9
# Remplacer un lien local sans suivre sa cible, qui peut être le dossier user/.
if [[ -L $defaults || ( -e $defaults && ! -d $defaults ) ]]; then
    rm -- "$defaults"
fi
exec rsync --recursive --links --perms --chmod=u+rwX,go-rwx --checksum --delete-after \
    --temp-dir="$HOME" --itemize-changes --out-format='%i' -- ./ "$defaults/"
