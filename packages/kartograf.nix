{
  pkgs,
  src,
}:
pkgs.buildNpmPackage {
  pname = "kartograf";
  version = "unstable";
  inherit src;

  npmDepsHash = "sha256-WFcahWIFMWWfjug60sv2vQajMV4HXlp7RtKHZOCy674=";
  dontNpmBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/kartograf $out/bin
    cp -r index.html server src assets vendor node_modules package.json $out/share/kartograf/

    makeWrapper ${pkgs.nodejs}/bin/node $out/bin/kartograf \
      --add-flags $out/share/kartograf/server/index.js

    runHook postInstall
  '';
}
