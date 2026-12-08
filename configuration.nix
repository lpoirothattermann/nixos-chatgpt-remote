{ config, lib, modulesPath, pkgs, ... }:

let
  desktopUser = "codex";
  desktopUid = 1000;
  update = pkgs.callPackage ./update { };
in
{
  imports = [ (modulesPath + "/virtualisation/proxmox-lxc.nix") ];

  system.stateVersion = "26.11";
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) [ "codex-desktop-remote-mobile-control" "google-chrome" ];

  users.users.${desktopUser} = {
    uid = desktopUid;
    isNormalUser = true;
    linger = true;
    extraGroups = [ "docker" ];
  };

  security.sudo.extraRules = [{
    users = [ desktopUser ];
    runAs = "root:root";
    commands = [{
      command = ''${update}/bin/update ""'';
      options = [ "NOPASSWD" "NOSETENV" ];
    }];
  }];

  environment.etc."codex-remote/bashrc-default".source = ./.bashrc.d/default;
  system.userActivationScripts.codexBashrc.text = ''
    if [[ "$UID" == ${toString desktopUid} ]]; then
      ${update}/libexec/sync-bashrc /etc/codex-remote/bashrc-default
    fi
  '';
  environment.etc."bashrc.local".text = ''
    if [[ "$EUID" == ${toString desktopUid} && -d "$HOME/.bashrc.d" ]]; then
      source ${./scripts/load-bashrc.sh}
    fi
  '';

  virtualisation.docker.enable = true;

  services.tailscale = {
    enable = true;
    interfaceName = "userspace-networking";
    extraSetFlags = [ "--operator=${desktopUser}" ];
  };

  services.openssh.enable = false;

  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    extraInputRules = ''
      include "/run/codex-vnc-network/*.nft"
    '';
  };

  # Le bureau ne doit jamais écouter sur le LAN sans le pare-feu.
  systemd.services."user@${toString desktopUid}" = {
    overrideStrategy = "asDropin";
    bindsTo = [ "nftables.service" ];
    after = [ "nftables.service" ];
  };

  systemd.services.codex-vnc-network = {
    description = "Autoriser le LAN et le VPN pour VNC";
    wantedBy = [ "multi-user.target" ];
    after = [ "nftables.service" "systemd-networkd.service" ];
    requires = [ "nftables.service" ];
    path = [ pkgs.iproute2 pkgs.systemd ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${./vnc-network.py}";
    };
  };
  systemd.paths.codex-vnc-network = {
    wantedBy = [ "multi-user.target" ];
    pathConfig.PathChanged = [
      "/run/systemd/netif/links" "/run/systemd/netif/leases" "/etc/codex-vnc-vpn"
    ];
  };

  systemd.services.codex-ssh-key = {
    description = "Préparer la clé SSH de ${desktopUser} pour Git";
    wantedBy = [ "multi-user.target" ];
    path = [ pkgs.openssh ];
    serviceConfig = {
      Type = "oneshot";
      User = desktopUser;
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

  services.xserver.desktopManager.xfce = {
    enable = true;
    enableScreensaver = false;
  };
  hardware.graphics.enable = true;
  fonts.enableDefaultPackages = true;
  environment.systemPackages = with pkgs; [
    update android-tools bitwarden-cli btop bubblewrap firefox git google-chrome htop iceauth ripgrep xauth xinit xrdb
  ];
  # Puppeteer cherche Chrome stable à cet emplacement sous Linux.
  systemd.tmpfiles.rules = [
    "L /opt/google/chrome/chrome - - - - /run/current-system/sw/bin/google-chrome-stable"
  ];
  environment.sessionVariables.BROWSER = "firefox";
  environment.localBinInPath = true;
  programs.npm = {
    enable = true;
    npmrc = ''prefix = ''${HOME}/.local'';
  };

  # Desktop fournit aussi le moteur Codex qui exécute les tâches distantes.
  programs.nix-ld.enable = true;
  programs.codexDesktopLinux = {
    enable = true;
    remoteMobileControl.enable = true;
    remoteControl.enable = false;
  };

  environment.etc."xdg/autostart/chatgpt.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=ChatGPT Desktop
    Exec=${pkgs.systemd}/bin/systemctl --user --no-block start chatgpt-desktop.service
    OnlyShowIn=XFCE;
  '';

  # La session démarre sans connexion PAM qui pourrait déverrouiller le trousseau.
  systemd.user.services.codex-keyring = {
    description = "Trousseau de la session ChatGPT Desktop";
    unitConfig.ConditionUser = desktopUser;
    serviceConfig = {
      Type = "dbus";
      BusName = "org.freedesktop.secrets";
      Restart = "on-failure";
      StateDirectory = "codex-remote";
      StateDirectoryMode = "0700";
    };
    script = ''
      secret="$STATE_DIRECTORY/keyring-password"
      if [[ ! -s "$secret" ]]; then
        tmp=$(mktemp "$STATE_DIRECTORY/.keyring.XXXXXXXX")
        trap 'rm -f -- "$tmp"' EXIT
        ${pkgs.openssl}/bin/openssl rand -hex 32 > "$tmp"
        mv -T -- "$tmp" "$secret"
      fi
      exec ${pkgs.gnome-keyring}/bin/gnome-keyring-daemon \
        --foreground --unlock --components=secrets,pkcs11 < "$secret"
    '';
  };

  systemd.user.services.chatgpt-desktop = {
    description = "ChatGPT Desktop dans la session Xfce";
    unitConfig.ConditionUser = desktopUser;
    bindsTo = [ "xfce-display.service" ];
    wants = [ "nixos-activation.service" ];
    after = [ "xfce-display.service" "nixos-activation.service" ];
    restartTriggers = lib.filter (p: (p.meta.mainProgram or "") == "codex-desktop") config.environment.systemPackages;
    serviceConfig = {
      Restart = "always";
      RestartSec = 5;
    };
    script = ''
      source /etc/profile
      exec /run/current-system/sw/bin/codex-desktop
    '';
  };

  systemd.user.services.xfce-display = {
    description = "Bureau Xfce persistant sur l’écran TigerVNC";
    wantedBy = [ "default.target" ];
    unitConfig.ConditionUser = desktopUser;
    requires = [ "codex-keyring.service" ];
    wants = [ "nixos-activation.service" ];
    after = [ "codex-keyring.service" "nixos-activation.service" ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 3;
    };
    script = ''
      source /etc/profile
      vnc_dir="$HOME/.config/tigervnc"
      (
        umask 077
        install -d -m 700 "$vnc_dir"
        if [[ ! -s "$vnc_dir/password" ]]; then
          tmp=$(mktemp "$vnc_dir/.password.XXXXXXXX")
          trap 'rm -f -- "$tmp"' EXIT
          # VncAuth utilise huit caractères. Six octets aléatoires donnent huit caractères Base64.
          ${pkgs.openssl}/bin/openssl rand -base64 6 > "$tmp"
          mv -T -- "$tmp" "$vnc_dir/password"
        fi
        ${pkgs.tigervnc}/bin/vncpasswd -f < "$vnc_dir/password" > "$XDG_RUNTIME_DIR/vnc.passwd"
      )
      export DISPLAY=:1 XAUTHORITY="$HOME/.Xauthority"
      dbus-update-activation-environment --systemd DISPLAY XAUTHORITY
      exec ${pkgs.xinit}/bin/startx ${pkgs.xfce4-session}/bin/startxfce4 -- \
        ${pkgs.tigervnc}/bin/Xvnc "$DISPLAY" -nolisten tcp -localhost no -UseIPv6=0 \
        -rfbport 5901 -SecurityTypes TLSVnc -PasswordFile "$XDG_RUNTIME_DIR/vnc.passwd" \
        -geometry 1440x900 -depth 24
    '';
  };
}
