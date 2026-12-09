{ pkgs }:

let
  emulatorApi = "36";
  imageType = "google_apis_playstore";
  buildTools = "37.0.0";
  compose = pkgs.androidenv.composeAndroidPackages;
  # Prendre uniquement l’image d’Android 16 pour l’AVD. Gradle compile avec l’API 37.
  image = builtins.head (compose {
    platformVersions = [ emulatorApi ];
    systemImageTypes = [ imageType ];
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
  prepareAvd = pkgs.writeShellApplication {
    name = "prepare-android-avd";
    runtimeInputs = [ sdk pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.gnused pkgs.util-linux ];
    text = ''
      avd=codex-medium-phone-api${emulatorApi}
      package='system-images;android-${emulatorApi};${imageType};x86_64'
      ${builtins.readFile ./scripts/prepare-android-avd.sh}
    '';
  };
in
pkgs.runCommand "codex-android-emulator" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
  mkdir -p "$out/bin"
  makeWrapper ${sdkRoot}/emulator/emulator "$out/bin/emulator" \
    --set ANDROID_HOME ${sdkRoot} --set ANDROID_SDK_ROOT ${sdkRoot} \
    --add-flags "-no-window -no-boot-anim"
  makeWrapper ${pkgs.python3}/bin/python3 "$out/bin/wait-android-ready" \
    --add-flags "${./scripts/wait-android-ready.py}" --prefix PATH : ${sdk}/bin
  ln -s ${sdk}/bin/adb "$out/bin/adb"
  ln -s ${prepareAvd}/bin/prepare-android-avd "$out/bin/prepare-android-avd"
  ln -s ${sdkRoot} "$out/sdk"
  ln -s ${pkgs.jdk17.home} "$out/jdk"
  ln -s ${sdkRoot}/build-tools/${buildTools}/aapt2 "$out/bin/aapt2"
''
