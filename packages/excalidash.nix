{ pkgs, lib }:

let
  version = "0.4.27";
  nodejs = pkgs.nodejs_22;

  src = pkgs.fetchFromGitHub {
    owner = "ZimengXiong";
    repo  = "ExcaliDash";
    rev   = "v${version}";
    hash  = "sha256-XiYRtmsDydf+8EOZ4FWOiOEVFmF1MOd+JNWqKJhz5o0=";
  };

  domain = "draw.larpdhq.org";
  prismaCommit = "605197351a3c8bdd595af2d2a9bc3025bca48ea2";
  
	prismaQueryEngine = pkgs.fetchurl {
	    url = "https://binaries.prisma.sh/all_commits/${prismaCommit}/debian-openssl-3.0.x/libquery_engine.so.node.gz";
	    hash = "sha256-ETwMIJMjMgZmjH6QGD7GVwYYlyx9mo2ydEeunFViCjQ=";
	  };

	  prismaSchemaEngine = pkgs.fetchurl {
	      url = "https://binaries.prisma.sh/all_commits/${prismaCommit}/debian-openssl-3.0.x/schema-engine.gz";
	      hash = "sha256-rzzzPHOpUM3GJvkhU08lQ7rNspdq3RKxMRRW9YZtvhU=";
	    };
    

  backend = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "excalidash-backend";
    inherit version;

    src = "${src}/backend";

    npmDeps = pkgs.fetchNpmDeps {
      src = "${src}/backend";
      hash = "sha256-d+SYu9CNrGGc0grkHOl8mtbCviuLF7YZGPTb04H4hSQ=";
    };

    nativeBuildInputs = with pkgs; [
      nodejs
      npmHooks.npmConfigHook
      python3
      pkg-config
    ];

    buildInputs = with pkgs; [ sqlite openssl ];

    npmInstallFlags = [ "--ignore-scripts" ];

    PRISMA_SKIP_POSTINSTALL_GENERATE = "true";

    postPatch = ''
          substituteInPlace prisma/schema.prisma \
            --replace 'binaryTargets = ["native", "linux-musl-arm64-openssl-3.0.x", "linux-musl-openssl-3.0.x"]' \
                      'binaryTargets = ["native", "debian-openssl-3.0.x"]'
        '';

    buildPhase = ''
          runHook preBuild
    
          export PKG_CONFIG_PATH="${pkgs.openssl.dev}/lib/pkgconfig"
          export PRISMA_SKIP_POSTINSTALL_GENERATE=true
          export PRISMA_QUERY_ENGINE_TYPE=library
          export PRISMA_CLI_QUERY_ENGINE_TYPE=library
    
          mkdir -p node_modules/@prisma/engines
          
          ${pkgs.gzip}/bin/gunzip -c ${prismaQueryEngine} \
            > node_modules/@prisma/engines/libquery_engine-debian-openssl-3.0.x.so.node
    
          ${pkgs.gzip}/bin/gunzip -c ${prismaSchemaEngine} \
            > node_modules/@prisma/engines/schema-engine-debian-openssl-3.0.x
          chmod +x node_modules/@prisma/engines/schema-engine-debian-openssl-3.0.x
    
          export PRISMA_QUERY_ENGINE_LIBRARY="$(pwd)/node_modules/@prisma/engines/libquery_engine-debian-openssl-3.0.x.so.node"
          export PRISMA_SCHEMA_ENGINE_BINARY="$(pwd)/node_modules/@prisma/engines/schema-engine-debian-openssl-3.0.x"
    
          node_modules/.bin/prisma generate --no-engine
          node_modules/.bin/tsc --project tsconfig.json
    
          runHook postBuild
        '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/excalidash-backend
      cp -r dist         $out/share/excalidash-backend/dist
      cp -r node_modules $out/share/excalidash-backend/node_modules
      cp -r prisma       $out/share/excalidash-backend/prisma
      cp -r src          $out/share/excalidash-backend/src
      cp    package.json $out/share/excalidash-backend/package.json
      cp    tsconfig.json $out/share/excalidash-backend/tsconfig.json
      cp -r scripts    $out/share/excalidash-backend/scripts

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
      src = "${src}/frontend";
      hash = "sha256-RTKHKGaha6DWr151sG20ypPJdmyYPW66Ycpk1q7Edd8=";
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
