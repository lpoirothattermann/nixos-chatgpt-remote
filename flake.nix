{
  description = "Devbox Orca headless pour Proxmox VE";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { self, nixpkgs, ... }:
    let
      system = "x86_64-linux";
      mkHost = android: nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [ self.nixosModules.default { devbox.android = android; } ];
      };
    in {
      nixosModules.default = ./modules/devbox.nix;
      nixosConfigurations = {
        devbox = mkHost "off";
        sdk = mkHost "sdk";
        emulator = mkHost "emulator";
      };
      packages.${system} = {
        inherit (nixpkgs.legacyPackages.${system}.callPackage ./packages { })
          orca-server codex tailscale chrome-devtools;
        default = self.nixosConfigurations.devbox.config.system.build.toplevel;
      };
    };
}
