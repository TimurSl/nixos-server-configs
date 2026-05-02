{ pkgs, lib }:

let
  version = "0.18.0-alswl";
  nodejs = pkgs.nodejs_22;
  domain = "board.larpdhq.org";
in

pkgs.stdenv.mkDerivation (finalAttrs: {
  pname = "excalidraw";
  inherit version;

  src = pkgs.fetchFromGitHub {
    owner = "alswl";
    repo = "excalidraw";
    rev = "91e15687216a257d442c094a55d0964b67da300e";
    hash = "sha256-X95gVpq0A+Fhx3YAovls3qd109KJrwtnPBpcMvxUn98=";
  };

  yarnOfflineCache = pkgs.fetchYarnDeps {
    inherit (finalAttrs) src;
    hash = "sha256-R3O/nHSp7gUC4tNAq7HoIY+k/5kgx5gew2uFOPAPWW8=";
  };

  nativeBuildInputs = with pkgs; [
    nodejs_22
    yarn
    yarnConfigHook
    yarnBuildHook
    python3
  ];

  VITE_APP_BACKEND_V2_GET_URL       = "https://${domain}/api/v2/scenes/";
  VITE_APP_BACKEND_V2_POST_URL      = "https://${domain}/api/v2/scenes/";
  VITE_APP_HTTP_STORAGE_BACKEND_URL = "https://${domain}/api/v2";
  VITE_APP_WS_SERVER_URL            = "https://${domain}";
  VITE_APP_STORAGE_BACKEND          = "http";
  VITE_APP_FIREBASE_CONFIG          = "{}";
  VITE_APP_GOOGLE_ANALYTICS_ID      = "";
  VITE_APP_DISABLE_TRACKING         = "true";
  VITE_APP_DISABLE_SENTRY           = "true";
  VITE_APP_PORTAL_URL               = "https://${domain}";
  VITE_APP_PLUS_LP                  = "https://plus.excalidraw.com";
  VITE_APP_PLUS_APP                 = "https://app.excalidraw.com";
  VITE_APP_LIBRARY_URL              = "https://libraries.excalidraw.com";
  VITE_APP_LIBRARY_BACKEND          = "https://us-central1-excalidraw-room-persistence.cloudfunctions.net/libraries";

  preBuild = ''
    yarn config set ignore-engines true
  '';

  yarnBuildScript = "build:app";

  installPhase = ''
    runHook preInstall
    cp -r excalidraw-app/build $out
    runHook postInstall
  '';

  meta = {
    description = "Virtual whiteboard for sketching hand-drawn like diagrams";
    homepage = "https://excalidraw.com";
    license = lib.licenses.mit;
  };
})
