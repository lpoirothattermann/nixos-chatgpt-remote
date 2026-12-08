# Ce fichier est sourcé par Bash sous le compte codex.
_codex_bashrc_dir=$HOME/.bashrc.d
mapfile -d '' -t _codex_bashrc_files < <(
    cd -- "$_codex_bashrc_dir" || exit 1
    for tree in default . user; do
        [[ -d $tree ]] || continue
        # Les chemins ./default et ./user ne se présentent que dans le parcours de « . ».
        find "$tree" \( -path ./default -o -path ./user \) -prune -o \
            -type f -readable -print0 | LC_ALL=C sort -z
    done
)

for _codex_bashrc_file in "${_codex_bashrc_files[@]}"; do
    source "$_codex_bashrc_dir/$_codex_bashrc_file"
done
unset _codex_bashrc_dir _codex_bashrc_files _codex_bashrc_file
