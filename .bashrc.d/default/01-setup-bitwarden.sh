# Ce script est sourcé par les terminaux et les services du compte codex.
(
    set +x
    if [[ -z ${BITWARDEN_ENDPOINT:-} || -z ${BITWARDEN_EMAIL:-} || -z ${BITWARDEN_PASSWORD:-} ]]; then
        exit 0
    fi

    # Un seul démarrage à la fois peut choisir le serveur et se connecter.
    exec 9<"${BASH_SOURCE[0]}" || exit 1
    flock -n 9 || exit 0
    if bw login --check >/dev/null 2>&1; then
        exit 0
    fi
    bw config server "$BITWARDEN_ENDPOINT" >/dev/null || exit 1

    export BITWARDEN_PASSWORD
    login=(bw login "$BITWARDEN_EMAIL" --passwordenv BITWARDEN_PASSWORD)
    if [[ -t 0 && -t 1 ]]; then
        "${login[@]}"
    else
        "${login[@]}" --nointeraction >/dev/null
    fi
) || true  # Le profil Bash doit pouvoir terminer son démarrage.
