{
  pkgs,
  lib,
}: let
  nodejs = pkgs.nodejs_22;
in
  pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "excalidraw-storage-backend";
    version = "unstable-2024-01-01";

    src = pkgs.fetchFromGitHub {
      owner = "alswl";
      repo = "excalidraw-storage-backend";
      rev = "cf5bb8689b7f0666a3cd174b49a16b198268dced";
      hash = "sha256-CFxakdEd1rDZpQvVBxUedzSHz7XsNhPQ1MeSOeVOm4I=";
    };

    npmDeps = pkgs.fetchNpmDeps {
      inherit (finalAttrs) src;
      hash = "sha256-C5nIzl8XvYKkbDLbm7Pm/6r2J/ppQkYXoN8acutbq5w=";
    };

    nativeBuildInputs = with pkgs; [
      nodejs
      npmHooks.npmConfigHook
      python3
      pkg-config
      sqlite
    ];

    npmInstallFlags = ["--ignore-scripts"];

    buildPhase = ''
      runHook preBuild
      # Пересобираем sqlite3 нативно
      npm rebuild sqlite3 --build-from-source \
        --sqlite=${pkgs.sqlite.dev} \
        --sqlite_libname=sqlite3
      # Собираем TypeScript
      npm run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/excalidraw-storage-backend
      cp -r dist $out/lib/excalidraw-storage-backend/
      cp -r node_modules $out/lib/excalidraw-storage-backend/
      cp package.json $out/lib/excalidraw-storage-backend/
      mkdir -p $out/bin
      cat > $out/bin/excalidraw-storage-backend << EOF
      #!/bin/sh
      exec ${nodejs}/bin/node $out/lib/excalidraw-storage-backend/dist/main.js "\$@"
      EOF
      chmod +x $out/bin/excalidraw-storage-backend
      runHook postInstall
    '';

    meta.license = lib.licenses.mit;
  })
