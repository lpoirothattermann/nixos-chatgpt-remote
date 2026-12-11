{ lib, fetchurl, runCommand, makeWrapper, nodejs_24, tailscale, zstd }:
let
  orcaVersion = "1.4.305";
  codexVersion = "0.177.1";
  tailscaleVersion = "1.106.4";
  devtoolsVersion = "1.16.0";
in {
  # Les chemins relatifs du lanceur et des auxiliaires font partie de la distribution.
  orca-server = runCommand "orca-server-${orcaVersion}" {
    src = fetchurl {
      url = "https://github.com/stablyai/orca/releases/download/v${orcaVersion}/orca-server-linux-x64.tar.gz";
      hash = "sha256-KjgcnAYBxTHxZ6e3mwnmbxt7JTC7OwDBeuyhwM2nfjs=";
    };
  } ''
    mkdir -p "$out"
    tar -xzf "$src" --strip-components=1 -C "$out"
    test -x "$out/bin/orca-ide"
  '';

  codex = runCommand "codex-${codexVersion}" {
    nativeBuildInputs = [ zstd ];
    src = fetchurl {
      url = "https://github.com/openai/codex/releases/download/rust-v${codexVersion}/codex-package-x86_64-unknown-linux-musl.tar.zst";
      hash = "sha256-HFeM2bcpZn0u/qQHisZHhgY+2SG7iS1GKtuKmasVdYc=";
    };
  } ''
    mkdir -p "$out"
    tar --zstd -xf "$src" -C "$out"
    test -x "$out/codex-resources/bwrap"
    "$out/bin/codex" --version | grep -Fx "codex-cli ${codexVersion}"
  '';

  # Rétroportage de nixpkgs 753fca24 en attendant cette version sur le canal 26.11.
  tailscale = if lib.versionAtLeast tailscale.version tailscaleVersion then tailscale else
    tailscale.overrideAttrs (prev: {
      version = tailscaleVersion;
      src = prev.src.override {
        tag = "v${tailscaleVersion}";
        hash = "sha256-Mgi9NeM+U/Abkz1HCHg0vTrEOS4FJpASmJBGIvIVnPE=";
      };
      vendorHash = "sha256-NCb6McDN52eo4QAeLyMTg7U7pNPeX91yy85LGv9sNJA=";
    });

  chrome-devtools = runCommand "chrome-devtools-${devtoolsVersion}" {
    nativeBuildInputs = [ makeWrapper ];
    src = fetchurl {
      url = "https://registry.npmjs.org/chrome-devtools-mcp/-/chrome-devtools-mcp-${devtoolsVersion}.tgz";
      hash = "sha512-0t1cGc7vJ/msIvAqCklLOA7APphfSSkwdzQiO7wYbLXoJD1aswPfiBpR3K271i/5/6Den7seXCnkeXGVO0G1aw==";
    };
  } ''
    mkdir -p "$out/lib/chrome-devtools" "$out/bin"
    tar -xzf "$src" --strip-components=1 -C "$out/lib/chrome-devtools"
    for cli in chrome-devtools chrome-devtools-mcp; do
      entry="$out/lib/chrome-devtools/out/Default/gen/src/bin/$cli.js"
      test -f "$entry"
      makeWrapper ${nodejs_24}/bin/node "$out/bin/$cli" --add-flags "$entry"
    done
    test -f "$out/lib/chrome-devtools/skills/chrome-devtools-cli/SKILL.md"
  '';
}
