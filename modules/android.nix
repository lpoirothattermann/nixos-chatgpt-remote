{ config, lib, pkgs, ... }:
let
  mode = config.devbox.android;
  withEmulator = mode == "emulator";
  api = "37.0";
  buildTools = "37.0.0";
  sdk = (pkgs.androidenv.composeAndroidPackages {
    platformVersions = [ api ];
    # AGP 9.5 cherche encore 36.0.0 par défaut, même pour les projets API 37.
    buildToolsVersions = [ "36.0.0" buildTools ];
    # avdmanager 22 reconnaît la cible android-37.0 lors de la création de l’AVD.
    cmdLineToolsVersion = "22.0";
    cmakeVersions = [ "3.22.1" ];
    ndkVersion = "30.0.16248370";
    includeNDK = true;
    toolsVersion = null;
    includeEmulator = withEmulator;
    includeSystemImages = withEmulator;
    systemImageTypes = [ "google_apis" ];
    abiVersions = [ "x86_64" ];
  }).androidsdk;
  root = "${sdk}/libexec/android-sdk";
  vars = {
    ANDROID_HOME = root;
    JAVA_HOME = pkgs.jdk17_headless.home;
    GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${root}/build-tools/${buildTools}/aapt2";
  };
  emulator = pkgs.writeShellApplication {
    name = "android-emulator";
    runtimeInputs = [ sdk pkgs.coreutils pkgs.util-linux ];
    text = ''
      avd=orca-medium-phone
      image='system-images;android-${api};google_apis;x86_64'
      ${builtins.readFile ../scripts/android-emulator.sh}
    '';
  };
  wait = pkgs.writeShellApplication {
    name = "wait-android-ready";
    runtimeInputs = [ sdk ];
    text = ''exec ${pkgs.python3}/bin/python3 ${../scripts/wait-android-ready.py} "$@"'';
  };
  gradleDefaults = pkgs.writeShellScript "gradle-small-container" ''
    set -eu
    settings="$HOME/.gradle/gradle.properties"
    [[ -e "$settings" ]] && exit 0
    memory=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
    if read -r limit < /sys/fs/cgroup/memory.max && [[ $limit =~ ^[0-9]+$ ]]; then
      if (( limit / 1024 < memory )); then memory=$((limit / 1024)); fi
    fi
    if (( memory <= 8 * 1024 * 1024 )); then
      mkdir -p "$HOME/.gradle"
      tmp=$(mktemp "$HOME/.gradle/.defaults-XXXXXXXX")
      trap 'rm -f -- "$tmp"' EXIT
      cat > "$tmp" <<'PROPERTIES'
    org.gradle.workers.max=1
    org.gradle.jvmargs=-Xmx2g -XX:MaxMetaspaceSize=1g -Dfile.encoding=UTF-8
    kotlin.compiler.execution.strategy=in-process
    PROPERTIES
      ln -T "$tmp" "$settings" || test -e "$settings"
    fi
  '';
in {
  config = lib.mkIf (mode != "off") {
    nixpkgs.config.android_sdk.accept_license = true;
    environment.systemPackages = [ sdk pkgs.jdk17_headless ] ++ lib.optionals withEmulator [ emulator wait ];
    environment.sessionVariables = vars;
    # La règle static-nodes-permissions de systemd rouvre KVM au démarrage du LXC.
    systemd.tmpfiles.settings."zz-orca-kvm" = lib.mkIf withEmulator {
      "/dev/kvm".z = { mode = "0600"; user = "orca"; group = "root"; };
    };
    systemd.user.services.orca-serve.environment = vars;
    systemd.user.services.orca-serve.serviceConfig.ExecStartPre = gradleDefaults;
  };
}
