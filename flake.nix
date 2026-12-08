{
  description = "Serveur Codex Remote dans un LXC NixOS sur Proxmox";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    chatgpt.url = "github:ilysenko/codex-desktop-linux";
    chatgpt.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, chatgpt, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      skills = pkgs.runCommand "codex-remote-skills.tar.gz" { } ''
        set -o pipefail
        ${pkgs.bash}/bin/bash ${./update}/sync-skills.sh pack ${./codex/skills/default} | gzip -n > "$out"
      '';
      devbox = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          chatgpt.nixosModules.default
          ./configuration.nix
        ];
      };
    in {
      nixosConfigurations.devbox = devbox;
      packages.${system} = {
        inherit skills;
        default = devbox.config.system.build.toplevel;
        android-emulator = import ./android-emulator.nix {
          pkgs = import nixpkgs {
            inherit system;
            config.android_sdk.accept_license = true;
            config.allowUnfreePredicate = pkg:
              (pkg.meta.homepage or "") == "https://developer.android.com/tools";
          };
        };
      };
    };
}
