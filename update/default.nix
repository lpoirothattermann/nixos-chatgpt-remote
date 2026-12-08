{ runCommand, python3, writeShellApplication, coreutils, rsync, util-linux }:

let
  syncBashrc = writeShellApplication {
    name = "sync-bashrc";
    runtimeInputs = [ coreutils rsync util-linux ];
    text = builtins.readFile ./sync-bashrc.sh;
  };
in
runCommand "codex-remote-update" { meta.mainProgram = "update"; } ''
  install -Dm755 ${./update.py} "$out/bin/update"
  install -Dm755 ${./install-android.sh} "$out/bin/install-codex-android"
  substituteInPlace "$out/bin/update" \
    --replace-fail '#!/usr/bin/env python3' '#!${python3}/bin/python3 -I'
  install -Dm444 ${./sync-agents.sh} "$out/libexec/sync-agents.sh"
  install -Dm444 ${./install-skills.sh} "$out/libexec/install-skills.sh"
  install -Dm444 ${./sync-skills.sh} "$out/libexec/sync-skills.sh"
  ln -s ${syncBashrc}/bin/sync-bashrc "$out/libexec/sync-bashrc"
''
