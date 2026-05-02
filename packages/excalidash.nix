{ pkgs, lib }:

let
  version = "0.4.27";
  nodejs = pkgs.nodejs_22;

  src = pkgs.fetchFromGitHub {
    owner = "ZimengXiong";
    repo  = "ExcaliDash";
    rev   = "v${version}";
    hash  = "sha256-13g6ffc2ianm4izffc3mc4b1bqc8iray16a3y3zdgj83dfv129jy";
  };

  domain = "draw.larpdhq.org";


  backend = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "excalidash-backend";
    inherit version src;

    src = "${src}/backend";

    npmDeps = pkgs.fetchNpmDeps {
      inherit (finalAttrs) src;
      hash = lib.fakeHash;
    };

    nativeBuildInputs = with pkgs; [
      nodejs
      npmHooks.npmConfigHook
      python3
      pkg-config
    ];

    buildInputs = with pkgs; [ sqlite ];

    PRISMA_SKIP_POSTINSTALL_GENERATE = "true";

    buildPhase = ''
      runHook preBuild

      export PRISMA_QUERY_ENGINE_TYPE=library
      export PRISMA_CLI_QUERY_ENGINE_TYPE=library
      export PRISMA_ENGINES_CHECKSUM_IGNORE_MISSING=1

      npx prisma generate
      npm run build

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/excalidash-backend
      cp -r dist         $out/share/excalidash-backend/dist
      cp -r node_modules $out/share/excalidash-backend/node_modules
      cp -r prisma       $out/share/excalidash-backend/prisma
      cp    package.json $out/share/excalidash-backend/package.json

      mkdir -p $out/bin
      cat > $out/bin/excalidash-backend << EOF
#!/bin/sh
exec ${nodejs}/bin/node $out/share/excalidash-backend/dist/index.js "\$@"
EOF
      chmod +x $out/bin/excalidash-backend

      runHook postInstall
    '';

    meta.license = lib.licenses.mit;
  });


  frontend = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "excalidash-frontend";
    inherit version;

    src = "${src}/frontend";

    npmDeps = pkgs.fetchNpmDeps {
      inherit (finalAttrs) src;
      hash = lib.fakeHash;
    };

    nativeBuildInputs = with pkgs; [
      nodejs
      npmHooks.npmConfigHook
    ];
    
    VITE_BACKEND_URL = "https://${domain}";

    buildPhase = ''
      runHook preBuild
      npm run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      cp -r dist $out
      runHook postInstall
    '';

    meta.license = lib.licenses.mit;
  });

in { inherit backend frontend; }
