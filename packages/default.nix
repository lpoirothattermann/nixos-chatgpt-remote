{ fetchurl, runCommand, makeWrapper, nodejs_24, zstd }:
let
  orcaVersion = "1.4.301";
  codexVersion = "0.175.0";
  devtoolsVersion = "1.16.0";
in {
  # Les chemins relatifs du lanceur et des auxiliaires font partie de la distribution.
  orca-server = runCommand "orca-server-${orcaVersion}" {
    src = fetchurl {
      url = "https://github.com/stablyai/orca/releases/download/v${orcaVersion}/orca-server-linux-x64.tar.gz";
      hash = "sha256-enTfreG/ptSm/SvXs9eiV//S4YqrO/CCgkyMKV6cMDE=";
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
      hash = "sha256-G+NMRDKckasL0p4hioA1JEvJdxLRrG5t1oWazzWsNJ0=";
    };
  } ''
    mkdir -p "$out"
    tar --zstd -xf "$src" -C "$out"
    test -x "$out/codex-resources/bwrap"
    "$out/bin/codex" --version | grep -Fx "codex-cli ${codexVersion}"
  '';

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
