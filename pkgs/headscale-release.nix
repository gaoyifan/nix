{
  lib,
  stdenvNoCC,
  fetchurl,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "headscale";
  version = "0.29.8";

  src = fetchurl {
    url = "https://github.com/juanfont/headscale/releases/download/v${finalAttrs.version}/headscale_${finalAttrs.version}_linux_amd64";
    hash = "sha256-T1XcBmkkvcI0pLMAxzMN9PvYnUK6GAF2tjNdSjwZdZs=";
  };

  dontUnpack = true;
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/headscale"
    runHook postInstall
  '';

  meta = {
    description = "Open source Tailscale control server";
    homepage = "https://headscale.net";
    license = lib.licenses.bsd3;
    mainProgram = "headscale";
    platforms = ["x86_64-linux"];
  };
})
