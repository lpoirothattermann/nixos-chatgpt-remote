{ config, lib, modulesPath, pkgs, ... }:
let
  cfg = config.devbox;
  packages = pkgs.callPackage ../packages { };
  nodeShims = pkgs.linkFarm "project-node" (map
    (name: { name = "bin/${name}"; path = lib.getExe pkgs.mise; })
    [ "node" "npm" "npx" ]);
  profile = "/home/orca/.local/share/orca";
  devtoolsSkill = "${packages.chrome-devtools}/lib/chrome-devtools/skills/chrome-devtools-cli";
in {
  imports = [ (modulesPath + "/virtualisation/proxmox-lxc.nix") ./android.nix ];

  options.devbox = {
    android = lib.mkOption {
      type = lib.types.enum [ "off" "sdk" "emulator" ];
      default = "off";
      description = "SDK/NDK Android et, en mode emulator, AVD x86_64 avec KVM.";
    };
    dockerAccess = lib.mkEnableOption "l’accès de l’utilisateur orca au socket Docker";
    extraAgents = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [ "claude-code" "opencode" ]);
      default = [ ];
      description = "Agents supplémentaires pour Orca. Les anciennes configurations peuvent encore mentionner claude-code, inclus par défaut.";
    };
    lanSubnet = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[0-9.]+/[0-9]{1,2}");
      default = null;
      description = "Sous-réseau IPv4 privé autorisé sur eth0. null limite Orca au loopback.";
    };
  };

  config = {
    system.stateVersion = lib.mkDefault "26.11";
    nix.settings.experimental-features = [ "nix-command" "flakes" ];
    nixpkgs.config.allowUnfreePredicate = p:
      builtins.elem (lib.getName p) [ "google-chrome" "claude-code" ]
      || (cfg.android != "off" && (p.meta.homepage or "") == "https://developer.android.com/tools");

    users.users.orca = {
      uid = 1000;
      isNormalUser = true;
      home = "/home/orca";
      homeMode = "0700";
      linger = true;
      extraGroups = lib.optional cfg.dockerAccess "docker";
    };
    programs.nix-ld.enable = true;
    services.openssh.enable = false;
    services.tailscale = {
      enable = true;
      interfaceName = "userspace-networking";
      package = lib.mkDefault packages.tailscale;
    };
    networking.nftables.enable = true;
    networking.firewall = {
      enable = true;
      extraInputRules = lib.optionalString (cfg.lanSubnet != null) ''
        iifname "eth0" ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } ip saddr ${cfg.lanSubnet} tcp dport 6768 accept
      '';
    };
    virtualisation.docker = {
      enable = true;
      enableOnBoot = false;
      daemon.settings = {
        ip = "127.0.0.1";
        default-network-opts.bridge."com.docker.network.bridge.host_binding_ipv4" = "127.0.0.1";
      };
    };
    fonts.enableDefaultPackages = true;
    environment.systemPackages = with pkgs; [
      packages.orca-server packages.codex claude-code packages.chrome-devtools
      git openssh bitwarden-cli btop htop cmake python3 ripgrep lazygit lazydocker
      mise pnpm (lib.hiPrio nodeShims) google-chrome bubblewrap docker-compose
    ] ++ map (agent: pkgs.${agent}) (lib.remove "claude-code" cfg.extraAgents);
    environment.localBinInPath = true;
    system.activationScripts.orcaUpdate.text = ''
      (
        set -eu
        dir=/root/.local/bin
        mkdir -p "$dir"
        tmp=$(mktemp "$dir/.update.XXXXXXXX")
        trap 'rm -f -- "$tmp"' EXIT
        install -o root -g root -m 0700 ${../scripts/update.py} "$tmp"
        mv -fT -- "$tmp" "$dir/update"
      )
    '';
    environment.sessionVariables.ORCA_USER_DATA_PATH = profile;
    programs.npm = {
      enable = true;
      package = pkgs.nodejs_26;
      npmrc = ''prefix = ''${HOME}/.local'';
    };
    environment.etc."mise/config.toml".text = ''
      [tools]
      node = "26"
      [tool_alias.node.versions]
      ${lib.concatMapStringsSep "\n" (node:
        lib.concatMapStringsSep "\n" (v: ''"${v}" = "path:${node}"'')
          [ (lib.versions.major node.version) (lib.versions.majorMinor node.version) node.version ]
      ) [ pkgs.nodejs_24 pkgs.nodejs_26 ]}
      [settings]
      idiomatic_version_file_enable_tools = ["node"]
      node.compile = false
    '';
    environment.etc."codex/skills/chrome-devtools-cli".source = devtoolsSkill;
    environment.etc."orca-devbox/AGENTS.md".source = ../assets/AGENTS.md;
    environment.etc."issue.d/50-orca.issue".text = ''
      Devbox Orca — console root
        update                         Mettre à jour la devbox
        tailscale up --qr              Connecter Tailscale
        su - orca                      Ouvrir la session de travail

      Sous orca
        codex login --device-auth      Connecter Codex
        claude auth login              Connecter Claude Code (facultatif)
        orca-ide pair                  Lien Desktop sur le LAN
        orca-ide pair --mobile         Lien et QR Mobile sur le LAN
        orca-ide auth login            Connecter le compte Orca pour Relay
        orca-ide pair --mobile --relay  Lien et QR Mobile via Relay

      Pour Tailscale, ajouter --address "$(tailscale ip -4)" à la commande pair.
    '';
    systemd.tmpfiles.rules = [
      "d /home/orca/Code 0700 orca users -"
      "d /home/orca/.ssh 0700 orca users -"
      "d /home/orca/.codex 0700 orca users -"
      "C /home/orca/.codex/AGENTS.md 0600 orca users - ${../assets/AGENTS.md}"
      "L /opt/google/chrome/chrome - - - - /run/current-system/sw/bin/google-chrome-stable"
      "d /home/orca/.claude 0700 orca users -"
      "d /home/orca/.claude/skills 0700 orca users -"
      "L /home/orca/.claude/skills/chrome-devtools-cli - - - - /etc/codex/skills/chrome-devtools-cli"
    ] ++ lib.optionals (builtins.elem "opencode" cfg.extraAgents) [
      "d /home/orca/.config 0700 orca users -"
      "d /home/orca/.config/opencode 0700 orca users -"
      "d /home/orca/.config/opencode/skills 0700 orca users -"
      "L /home/orca/.config/opencode/skills/chrome-devtools-cli - - - - /etc/codex/skills/chrome-devtools-cli"
    ];

    systemd.user.services.orca-git-key = {
      description = "Clé SSH personnelle pour Git";
      wantedBy = [ "default.target" ];
      unitConfig = {
        ConditionUser = "orca";
        ConditionPathExists = [ "!%h/.ssh/id_ed25519" "!%h/.ssh/id_ed25519.pub" ];
      };
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
        ExecStart = ''${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" -f %h/.ssh/id_ed25519'';
      };
    };

    systemd.user.services.orca-serve = {
      description = "Orca Server headless";
      wantedBy = [ "default.target" ];
      unitConfig = { ConditionUser = "orca"; StartLimitIntervalSec = 900; StartLimitBurst = 5; };
      environment = {
        HOME = "/home/orca";
        SHELL = "${pkgs.bashInteractive}/bin/bash";
        ORCA_USER_DATA_PATH = profile;
        PATH = lib.mkForce "/run/wrappers/bin:/run/current-system/sw/bin:/home/orca/.local/bin";
        NIX_LD = "/run/current-system/sw/share/nix-ld/lib/ld.so";
        NIX_LD_LIBRARY_PATH = "/run/current-system/sw/share/nix-ld/lib";
      };
      serviceConfig = {
        WorkingDirectory = "/home/orca/Code";
        UMask = "0077";
        ExecStart = "${packages.orca-server}/bin/orca-ide serve --supervise --no-pairing --refuse-public --bind ${if cfg.lanSubnet == null then "127.0.0.1" else "0.0.0.0"} --port 6768";
        ExecStartPost = "${pkgs.python3}/bin/python3 ${../scripts/initialize-orca.py}";
        Restart = "on-failure";
        RestartSec = 10;
        TimeoutStartSec = 150;
        TimeoutStopSec = 90;
        KillMode = "process";
      };
    };
  };
}
