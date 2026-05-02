{ pkgs, lib }:

let
  nodejs = pkgs.nodejs_22;
in

pkgs.stdenv.mkDerivation (finalAttrs: {
  pname = "excalidraw-storage-backend";
  version = "unstable-2024-01-01";

  src = pkgs.fetchFromGitHub {
    owner = "alswl";
    repo = "excalidraw-storage-backend";
    rev = "fork"; 
    hash = "sha256-CFxakdEd1rDZpQvVBxUedzSHz7XsNhPQ1MeSOeVOm4I=";
  };

  yarnOfflineCache = pkgs.fetchYarnDeps {
    yarnLock = finalAttrs.src + "/yarn.lock";
    hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="; # заменить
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
    mkdir -p $out/lib/excalidraw-storage-backend
    cp -r dist $out/lib/excalidraw-storage-backend/
    cp -r node_modules $out/lib/excalidraw-storage-backend/
    cp package.json $out/lib/excalidraw-storage-backend/
    mkdir -p $out/bin
    cat > $out/bin/excalidraw-storage-backend <<EOF
    #!/bin/sh
    exec ${nodejs}/bin/node $out/lib/excalidraw-storage-backend/dist/index.js "\$@"
    EOF
    chmod +x $out/bin/excalidraw-storage-backend
    runHook postInstall
  '';

  meta.license = lib.licenses.mit;
})
