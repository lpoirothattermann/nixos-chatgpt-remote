umask 077
avd_home="${ANDROID_AVD_HOME:-${ANDROID_USER_HOME:-$HOME/.android}/avd}"
mkdir -p "$avd_home"
export ANDROID_AVD_HOME="$avd_home"
exec 9>"$avd_home/.$avd.lock"
flock 9
if [[ ! -s "$avd_home/$avd.ini" ]]; then
    # Le wrapper Nix d’avdmanager fournit lui-même ANDROID_HOME.
    (unset ANDROID_HOME ANDROID_SDK_ROOT; avdmanager create avd --name "$avd" \
        --device medium_phone --package "$image" </dev/null)
fi
flock -u 9
exec 9>&-
exec emulator "@$avd" -no-window -no-boot-anim -no-audio -gpu software -accel on "$@"
