{
  pkgs,
  lib,
}: let
  nodejs = pkgs.nodejs_22;
in
  pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "excalidraw-room";
    version = "unstable-2024-01-01";

    src = pkgs.fetchFromGitHub {
      owner = "excalidraw";
      repo = "excalidraw-room";
      rev = "master";
      hash = "sha256-/5Shgs1bgiTTna4mUpCPrRXPWg1XXP8Ds/NVHEerX8Y=";
    };

    yarnOfflineCache = pkgs.fetchYarnDeps {
      inherit (finalAttrs) src;
      hash = "sha256-zbJQMsvDjh6543rKtnRm3S41Q9Zcgh1nDut4xJRnmSE=";
    };

    nativeBuildInputs = with pkgs; [
      nodejs
      yarn
      yarnConfigHook
      yarnBuildHook
      python3
    ];

    yarnBuildScript = "build";

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/excalidraw-room
      cp -r dist $out/lib/excalidraw-room/
      cp -r node_modules $out/lib/excalidraw-room/
      cp package.json $out/lib/excalidraw-room/
      mkdir -p $out/bin
      cat > $out/bin/excalidraw-room <<EOF
      #!/bin/sh
      exec ${nodejs}/bin/node $out/lib/excalidraw-room/dist/index.js "\$@"
      EOF
      chmod +x $out/bin/excalidraw-room
      runHook postInstall
    '';

    meta.license = lib.licenses.mit;
  })
