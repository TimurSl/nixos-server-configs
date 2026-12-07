{
  pkgs,
  src,
}: let
  python = pkgs.python3.withPackages (ps:
    with ps; [
      fastapi
      uvicorn
      python-multipart
      google-genai
      pydantic
      python-dotenv
    ]);
in
  pkgs.stdenvNoCC.mkDerivation {
    pname = "kbzhu-tracker";
    version = "unstable";
    inherit src;

    nativeBuildInputs = [pkgs.makeWrapper];

    postPatch = ''
      substituteInPlace main.py \
        --replace-fail 'DB_PATH = BASE_DIR / "nutrition.db"' \
                       'DB_PATH = Path(os.environ.get("KBZHU_DB_PATH", BASE_DIR / "nutrition.db"))'
    '';

    dontBuild = true;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/kbzhu-tracker
      cp -r main.py static $out/share/kbzhu-tracker/

      makeWrapper ${python}/bin/python $out/bin/kbzhu-tracker \
        --add-flags "-m uvicorn --app-dir $out/share/kbzhu-tracker main:app"

      runHook postInstall
    '';

    meta.mainProgram = "kbzhu-tracker";
  }
