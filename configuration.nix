{ lib, modulesPath, pkgs, ... }:

let
  codexUser = "codex";
  codexUid = 1000;
  update = pkgs.callPackage ./update { };
  nodeShims = pkgs.linkFarm "project-node-shims" (map
    (name: { name = "bin/${name}"; path = lib.getExe pkgs.mise; })
    [ "node" "npm" "npx" ]);
in
{
  imports = [ (modulesPath + "/virtualisation/proxmox-lxc.nix") ];

  system.stateVersion = "26.11";
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "google-chrome";

  users.users.${codexUser} = {
    uid = codexUid;
    isNormalUser = true;
    linger = true;
    extraGroups = [ "docker" ];
  };

  security.sudo.extraRules = [{
    users = [ codexUser ];
    runAs = "root:root";
    commands = [{
      command = ''${update}/bin/update ""'';
      options = [ "NOPASSWD" "NOSETENV" ];
    }];
  }];

  environment.etc."codex-remote/bashrc-default".source = ./.bashrc.d/default;
  system.userActivationScripts.codexBashrc.text = ''
    if [[ "$UID" == ${toString codexUid} ]]; then
      ${update}/libexec/sync-bashrc /etc/codex-remote/bashrc-default
    fi
  '';
  environment.etc."bashrc.local".text = ''
    if [[ "$EUID" == ${toString codexUid} && -d "$HOME/.bashrc.d" ]]; then
      source ${./scripts/load-bashrc.sh}
    fi
  '';

  virtualisation.docker.enable = true;

  services.tailscale = {
    enable = true;
    interfaceName = "userspace-networking";
    extraSetFlags = [ "--operator=${codexUser}" ];
  };

  services.openssh.enable = false;

  networking.nftables.enable = true;
  networking.firewall.enable = true;

  systemd.services.codex-ssh-key = {
    description = "Préparer la clé SSH de ${codexUser} pour Git";
    wantedBy = [ "multi-user.target" ];
    path = [ pkgs.openssh ];
    serviceConfig = {
      Type = "oneshot";
      User = codexUser;
      UMask = "0077";
      RemainAfterExit = true;
    };
    script = ''
      key="$HOME/.ssh/id_ed25519"
      if [ -f "$key" ] && [ -s "$key.pub" ]; then exit 0; fi

      install -d -m 700 "$HOME/.ssh"
      tmp=$(mktemp -d "$HOME/.ssh/.key-XXXXXXXX")
      trap 'rm -rf -- "$tmp"' EXIT
      if [ -f "$key" ]; then
        ssh-keygen -y -P "" -f "$key" > "$tmp/key.pub"
      elif [ -e "$key.pub" ]; then
        echo "La clé publique existe déjà sans sa clé privée dans $HOME/.ssh." >&2
        exit 1
      else
        ssh-keygen -q -t ed25519 -N "" -f "$tmp/key"
        ln "$tmp/key" "$key"
      fi
      mv -T "$tmp/key.pub" "$key.pub"
    '';
  };

  fonts.enableDefaultPackages = true;
  environment.systemPackages = with pkgs; [
    update android-tools bitwarden-cli btop bubblewrap cmake codex git google-chrome
    htop lazydocker lazygit mise pnpm python3 ripgrep (lib.hiPrio nodeShims)
  ];
  # Puppeteer cherche Chrome stable à cet emplacement sous Linux.
  systemd.tmpfiles.rules = [
    "L /opt/google/chrome/chrome - - - - /run/current-system/sw/bin/google-chrome-stable"
  ];
  environment.localBinInPath = true;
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
      lib.concatMapStringsSep "\n" (version: ''"${version}" = "path:${node}"'')
        [ (lib.versions.major node.version) (lib.versions.majorMinor node.version) node.version ]
    ) [ pkgs.nodejs_24 pkgs.nodejs_26 ]}

    [settings]
    idiomatic_version_file_enable_tools = ["node"]
    node.compile = false
  '';

  programs.nix-ld.enable = true;

  systemd.user.services.codex-remote = {
    description = "Serveur Codex CLI pour les connexions Remote";
    wantedBy = [ "default.target" ];
    unitConfig.ConditionUser = codexUser;
    wants = [ "nixos-activation.service" ];
    after = [ "nixos-activation.service" ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 5;
    };
    script = ''
      source /etc/profile
      # Le CLI utilise ce socket local pour « codex remote-control pair ».
      exec ${lib.getExe pkgs.codex} app-server --listen unix:// --remote-control
    '';
  };
}
