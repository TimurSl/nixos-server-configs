{ pkgs, lib }:

let
  version = "0.17.6";
  nodejs = pkgs.nodejs_22;

  domain = "board.larpdhq.org";
in

pkgs.stdenv.mkDerivation (finalAttrs: {
  pname = "excalidraw";
  inherit version;

  src = pkgs.fetchFromGitHub {
    owner = "excalidraw";
    repo = "excalidraw";
    rev = "0dbd2a39319d41fda37b2945dea0dcbd58d6a564";
    hash = "sha256-DZn7qqDj64y5I2a0dBtJKDscuMC+s2rtzfq0vWjra4Y=";
  };

  yarnOfflineCache = pkgs.fetchYarnDeps {
    yarnLock = finalAttrs.src + "/yarn.lock";
    hash = "sha256-ZUHhvVWj6wC91ebdX5k568Wg7rGlb9ixqJb2MUY1hkM=";
  };

  nativeBuildInputs = with pkgs; [
    nodejs
    yarn
    yarnConfigHook
    yarnBuildHook
    python3
  ];

  VITE_APP_BACKEND_V2_GET_URL    = "https://${domain}/api/v2/";
  VITE_APP_BACKEND_V2_POST_URL   = "https://${domain}/api/v2/post/";
  VITE_APP_HTTP_STORAGE_BACKEND_URL = "https://${domain}/api/v2";
  VITE_APP_WS_SERVER_URL         = "https://${domain}";
  VITE_APP_STORAGE_BACKEND       = "http";
  VITE_APP_FIREBASE_CONFIG       = "{}";
  VITE_APP_GOOGLE_ANALYTICS_ID   = "";

  yarnBuildScript = "build:app:docker";

  installPhase = ''
    runHook preInstall
    cp -r build $out
    runHook postInstall
  '';

  meta = {
    description = "Virtual whiteboard for sketching hand-drawn like diagrams";
    homepage = "https://excalidraw.com";
    license = lib.licenses.mit;
  };
})
