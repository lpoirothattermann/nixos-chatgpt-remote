{ pkgs }:

let
  emulatorApi = "36";
  avd = "codex-api${emulatorApi}";
  buildTools = "37.0.0";
  compose = pkgs.androidenv.composeAndroidPackages;
  # Prendre uniquement l’image d’Android 16 pour l’AVD. Gradle compile avec l’API 37.
  image = builtins.head (compose {
    platformVersions = [ emulatorApi ];
    systemImageTypes = [ "default" ];
    abiVersions = [ "x86_64" ];
  }).system-images;
  sdk = (compose {
    cmdLineToolsVersion = "19.0";
    platformVersions = [ "37" ];
    includeEmulator = true;
    cmakeVersions = [ "3.22.1" ];
    buildToolsVersions = [ "36.0.0" buildTools ];
    includeNDK = true;
    ndkVersion = "27.1.12297006";
    toolsVersion = null;
  }).androidsdk.override (args: {
    postInstall = args.postInstall + ''
      ln -s ${image}/libexec/android-sdk/system-images "$ANDROID_HOME/system-images"
    '';
  });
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
      --path "$data" --package 'system-images;android-${emulatorApi};default;x86_64' --device pixel_2; then
      rm -rf -- "$ini" "$data"
      exit 1
    fi
  '';
in
pkgs.runCommand "codex-android-emulator" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
  mkdir -p "$out/bin"
  makeWrapper ${sdkRoot}/emulator/emulator "$out/bin/emulator" \
    --set ANDROID_HOME ${sdkRoot} --set ANDROID_SDK_ROOT ${sdkRoot} \
    --add-flags "-no-window -no-boot-anim"
  makeWrapper ${pkgs.python3}/bin/python3 "$out/bin/wait-android-ready" \
    --add-flags "${./scripts/wait-android-ready.py}" --prefix PATH : ${sdk}/bin
  ln -s ${sdk}/bin/adb "$out/bin/adb"
  ln -s ${prepareAvd} "$out/bin/prepare-android-avd"
  ln -s ${sdkRoot} "$out/sdk"
  ln -s ${pkgs.jdk17.home} "$out/jdk"
  ln -s ${sdkRoot}/build-tools/${buildTools}/aapt2 "$out/bin/aapt2"
''
