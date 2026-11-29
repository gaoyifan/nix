{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
}: let
  assets = {
    x86_64-linux = {
      arch = "x64";
      hash = "sha256-CuCedX5dPIbE57lgNkUhpmiNuE1zvevOwZXcZYr4EjA=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-X8NOp748mugaKJFOt67fZZm39nVHz9D+JUlUXblM3b0=";
    };
  };
  asset = assets.${stdenv.hostPlatform.system};
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "orcad";
    version = "1.4.282";
    src = fetchurl {
      url = "https://github.com/stablyai/orca/releases/download/v${finalAttrs.version}/orca-server-linux-${asset.arch}.tar.gz";
      inherit (asset) hash;
    };

    nativeBuildInputs = [makeWrapper];
    dontBuild = true;
    # The launcher and daemon use upstream's byte-level bundle and Node identities.
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      bundle="$out/lib/orca-server"
      mkdir -p "$bundle"
      cp -r . "$bundle/"
      makeWrapper "$bundle"/runtimes/node-*/bin/node "$out/bin/orcad" \
        --add-flags "$bundle/orcad/orcad.js" \
        --set ORCA_VERSION ${finalAttrs.version}
      runHook postInstall
    '';

    meta = {
      description = "Orca headless coding-agent runtime";
      homepage = "https://github.com/stablyai/orca";
      license = lib.licenses.mit;
      mainProgram = "orcad";
      platforms = builtins.attrNames assets;
    };
  })
