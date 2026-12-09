umask 077
export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-${ANDROID_USER_HOME:-$HOME/.android}/avd}"
mkdir -p "$ANDROID_AVD_HOME"
# Partager le verrou des anciennes versions pendant le remplacement de leur AVD.
exec 9>"$ANDROID_AVD_HOME/.codex-api36.lock"
flock 9

ini="$ANDROID_AVD_HOME/$avd.ini"
data="$ANDROID_AVD_HOME/$avd.avd"
config="$data/config.ini"
if [[ ! -s "$ini" || ! -s "$config" ]]; then
    if [[ -e "$ini" || -L "$ini" || -e "$data" || -L "$data" ]]; then
        echo "L’AVD $avd est incomplet. Vérifie ses fichiers dans $ANDROID_AVD_HOME." >&2
        exit 1
    fi
    unset ANDROID_HOME ANDROID_SDK_ROOT JAVA_HOME
    if ! printf 'no\n' | avdmanager create avd --name "$avd" --device medium_phone --package "$package" --path "$data"; then
        rm -rf -- "$ini" "$data"
        exit 1
    fi
fi

# L’émulateur peut réécrire config.ini avec des espaces autour du signe égal.
image_dir=${package//;/\/}
registered_path=$(sed -n 's/^path[[:blank:]]*=[[:blank:]]*//p' "$ini")
if [[ ! "$registered_path" -ef "$data" ]] ||
   ! grep -Eq '^hw\.device\.name[[:blank:]]*=[[:blank:]]*medium_phone$' "$config" ||
   ! grep -Eq "^image\.sysdir\.1[[:blank:]]*=[[:blank:]]*$image_dir/?$" "$config"; then
    echo "La configuration de $avd ne correspond pas au Medium Phone Google Play attendu." >&2
    exit 1
fi
# avdmanager 19 désactive ce réglage même avec une image Google Play.
if ! grep -Eq '^PlayStore\.enabled[[:blank:]]*=[[:blank:]]*(true|yes)$' "$config"; then
    sed -i -e '1i PlayStore.enabled=true' -e '/^PlayStore\.enabled[[:blank:]]*=/d' "$config"
fi

old="$ANDROID_AVD_HOME/codex-api36"
if [[ -d "$old.avd" && ! -L "$old.avd" ]]; then
    # L’émulateur détient ce verrou jusqu’à la fermeture de ses disques.
    exec 8>>"$old.avd/multiinstance.lock"
    deadline=$((SECONDS + 60))
    until flock -w 1 8; do
        if (( SECONDS >= deadline )); then
            echo "L’ancien AVD codex-api36 est encore en cours d’utilisation. Arrête-le puis relance la mise à jour." >&2
            exit 1
        fi
        while read -r serial _; do
            [[ "$serial" == emulator-* ]] || continue
            if IFS= read -r running_path < <(adb -s "$serial" emu avd path) &&
               [[ "${running_path%$'\r'}" -ef "$old.avd" ]]; then
                adb -s "$serial" emu kill || true
            fi
        done < <(adb devices)
    done
fi
if [[ -e "$old.ini" || -L "$old.ini" || -e "$old.avd" || -L "$old.avd" ]]; then
    rm -rf -- "$old.ini" "$old.avd"
    echo "Ancien AVD codex-api36 et données de cet appareil supprimés."
fi
