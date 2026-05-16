{
  pkgs,
  lib,
}: let
  pname = "docmost";
  version = "0.80.1";
  nodejs = pkgs.nodejs_22;

  src = pkgs.fetchFromGitHub {
    owner = "docmost";
    repo = "docmost";
    rev = "v${version}";
    hash = "sha256-FoNM/YnyAjHr/pdLiq3RAfwAe+McMnsKYbdejApUE9g=";
  };

  pnpmDeps = pkgs.fetchPnpmDeps {
    inherit pname version src;
    fetcherVersion = 1;
    hash = "sha256-VRCuz/EGBHyGFFRitJtlyCH5wmzzpBYOJaxxwCUnYAA=";
  };

  pnpmProdDeps = pkgs.fetchPnpmDeps {
    pname = "${pname}-prod";
    inherit version src;
    fetcherVersion = 1;
    pnpmInstallFlags = ["--prod"];
    hash = "sha256-PZd2QZbgyQiJwvzOgeyovBQrZHkC9vfOsmMHTHG2Taw=";
  };
in
  pkgs.stdenv.mkDerivation {
    inherit pname version src;

    nativeBuildInputs = with pkgs; [
      nodejs
      pnpm
      pnpmConfigHook
      python3
      jq
    ];

    inherit pnpmDeps;

    buildPhase = ''
      runHook preBuild

      export HOME=$TMPDIR
      export NX_DAEMON=false
      export NX_SKIP_NX_CACHE=true
      export CI=true
      export COREPACK_ENABLE_DOWNLOAD_FALLBACK=0

      jq 'del(.packageManager)' package.json > package.json.tmp
      mv package.json.tmp package.json

      pnpm build

      runHook postBuild
    '';

    installPhase = ''
        runHook preInstall

        mkdir -p $out/share/docmost/apps/server
        mkdir -p $out/share/docmost/apps/client
        mkdir -p $out/share/docmost/packages/editor-ext

        cp -r apps/server/dist                 $out/share/docmost/apps/server/dist
        cp    apps/server/package.json         $out/share/docmost/apps/server/package.json
        cp -r apps/client/dist                 $out/share/docmost/apps/client/dist
        cp -r packages/editor-ext/dist         $out/share/docmost/packages/editor-ext/dist
        cp    packages/editor-ext/package.json $out/share/docmost/packages/editor-ext/package.json
        cp    package.json                     $out/share/docmost/package.json
        cp -r node_modules                     $out/share/docmost/node_modules

        mkdir -p $out/bin
        cat > $out/bin/docmost << 'SCRIPT'
      #!/bin/sh
      cd "@out@/share/docmost"
      exec "@nodejs@/bin/node" apps/server/dist/main.js "$@"
      SCRIPT
        substituteInPlace $out/bin/docmost \
          --replace "@out@" "$out" \
          --replace "@nodejs@" "${nodejs}"
        chmod +x $out/bin/docmost

        runHook postInstall
    '';

    meta = {
      description = "Open-source collaborative wiki and documentation platform";
      homepage = "https://docmost.com";
      license = lib.licenses.agpl3Only;
      mainProgram = "docmost";
    };
  }
