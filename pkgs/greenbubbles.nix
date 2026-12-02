{pkgs}:
pkgs.stdenvNoCC.mkDerivation rec {
  pname = "greenbubbles";
  version = "0.12.0";

  src = pkgs.fetchurl {
    url = "https://github.com/bojieli/greenbubbles/releases/download/v${version}/${pname}-${version}-macos-arm64.zip";
    hash = "sha256-GVD9WpAEP9Mw/xc8Q5MhRrlDluVnuvppUNr3MX7x9bs=";
  };

  nativeBuildInputs = [pkgs.unzip];
  # Preserve the upstream Developer ID signatures.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec/greenbubbles" "$out/bin"
    cp -R . "$out/libexec/greenbubbles/"
    ln -s "$out/libexec/greenbubbles/bin/"* "$out/bin/"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    /usr/bin/codesign --verify --strict "$out/libexec/greenbubbles/bin/"*
    "$out/bin/greenbubbles" --help 2>&1 | grep -F 'Usage: greenbubbles'
    runHook postInstallCheck
  '';

  meta = {
    description = "Read and search local WeChat history on macOS 14 or later";
    homepage = "https://github.com/bojieli/greenbubbles";
    license = pkgs.lib.licenses.mit;
    mainProgram = "greenbubbles";
    platforms = ["aarch64-darwin"];
  };
}
