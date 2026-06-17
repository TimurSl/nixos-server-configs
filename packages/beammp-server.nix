{
  autoPatchelfHook,
  fetchurl,
  glibc,
  lib,
  lua5_3,
  stdenv,
  makeWrapper,
}:
stdenv.mkDerivation rec {
  pname = "beammp-server";
  version = "3.9.3";

  src = fetchurl {
    url = "https://github.com/BeamMP/BeamMP-Server/releases/download/v${version}/BeamMP-Server.debian.12.x86_64";
    hash = "sha256-jSTUY1Qr4uHQ44xetYocFoqowaEwkXCou9zb3Cfi1vE=";
  };

  dontUnpack = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    glibc
    lua5_3
    stdenv.cc.cc.lib
  ];

  installPhase = ''
    runHook preInstall

    install -Dm755 "$src" "$out/bin/BeamMP-Server"

    runHook postInstall
  '';

  meta = {
    description = "BeamMP dedicated server";
    homepage = "https://beammp.com/";
    license = lib.licenses.unfreeRedistributable;
    mainProgram = "BeamMP-Server";
    platforms = ["x86_64-linux"];
  };
}
