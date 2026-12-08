{ pkgs }:

let
  api = "36";
  avd = "codex-api${api}";
  sdk = (pkgs.androidenv.composeAndroidPackages {
    cmdLineToolsVersion = "19.0";
    platformVersions = [ api ];
    systemImageTypes = [ "default" ];
    abiVersions = [ "x86_64" ];
    includeEmulator = true;
    includeSystemImages = true;
    includeCmake = false;
    buildToolsVersions = [ ];
    toolsVersion = null;
  }).androidsdk;
  sdkRoot = "${sdk}/libexec/android-sdk";
  prepareAvd = pkgs.writeShellScript "prepare-android-avd" ''
    set -eu
    umask 077
    export ANDROID_AVD_HOME="''${ANDROID_AVD_HOME:-''${ANDROID_USER_HOME:-$HOME/.android}/avd}"
    ini="$ANDROID_AVD_HOME/${avd}.ini"
    data="$ANDROID_AVD_HOME/${avd}.avd"
    mkdir -p "$ANDROID_AVD_HOME"
    exec 9>"$ANDROID_AVD_HOME/.${avd}.lock"
    ${pkgs.util-linux}/bin/flock 9
    if [[ -s "$ini" && -s "$data/config.ini" ]]; then
      exit 0
    fi
    if [[ -e "$ini" || -L "$ini" || -e "$data" || -L "$data" ]]; then
      echo "L’AVD ${avd} est incomplet. Vérifie ses fichiers dans $ANDROID_AVD_HOME." >&2
      exit 1
    fi
    unset ANDROID_HOME ANDROID_SDK_ROOT JAVA_HOME
    if ! printf 'no\n' | ${sdk}/bin/avdmanager create avd --name ${avd} \
      --path "$data" --package 'system-images;android-${api};default;x86_64' --device pixel_2; then
      rm -rf -- "$ini" "$data"
      exit 1
    fi
  '';
in
pkgs.runCommand "codex-android-emulator" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
  mkdir -p "$out/bin"
  makeWrapper ${sdkRoot}/emulator/emulator "$out/bin/emulator" \
    --set ANDROID_HOME ${sdkRoot} --set ANDROID_SDK_ROOT ${sdkRoot} \
    --add-flags "-no-window"
  ln -s ${sdk}/bin/adb "$out/bin/adb"
  ln -s ${prepareAvd} "$out/bin/prepare-android-avd"
''
