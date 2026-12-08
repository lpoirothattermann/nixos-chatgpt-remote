_android_profile="$HOME/.local/state/nix/profiles/codex-android"
if [[ -d "$_android_profile/sdk" ]]; then
    export ANDROID_HOME="$_android_profile/sdk"
    export JAVA_HOME="$_android_profile/jdk"
    if [[ ":$PATH:" != *":$_android_profile/bin:"* ]]; then
        export PATH="$_android_profile/bin:$JAVA_HOME/bin:$PATH"
    fi
    _android_options=("-Dorg.gradle.project.android.aapt2FromMavenOverride=$_android_profile/bin/aapt2")
    read -r _ _android_ram_kib _ < /proc/meminfo
    if (( _android_ram_kib <= 8 * 1024 * 1024 )); then
        _android_options+=(-Dorg.gradle.workers.max=1 -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process)
        _android_options+=("-Dorg.gradle.jvmargs='-Xmx2g -XX:MaxMetaspaceSize=2g -Dfile.encoding=UTF-8'")
    fi
    for _android_option in "${_android_options[@]}"; do
        if [[ "${GRADLE_OPTS:-}" != *"${_android_option%%=*}="* ]]; then
            export GRADLE_OPTS="${GRADLE_OPTS:+$GRADLE_OPTS }$_android_option"
        fi
    done
    unset _android_options _android_option _android_ram_kib
fi
unset _android_profile
