{pkgs}: let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  pname = "greenbubbles";
  version = "0.12.0";
  meta = {
    description =
      if isDarwin
      then "Read and search local WeChat history on macOS 14 or later"
      else "Query WeChat databases and snapshots with the GreenBubbles Rust CLI";
    platforms =
      if isDarwin
      then ["aarch64-darwin"]
      else ["x86_64-linux"];
    homepage = "https://github.com/bojieli/greenbubbles";
    license = pkgs.lib.licenses.mit;
    mainProgram = pname;
  };
in
  if isDarwin
  then
    pkgs.stdenvNoCC.mkDerivation {
      inherit pname version meta;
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
    }
  else
    pkgs.rustPlatform.buildRustPackage {
      inherit pname version meta;
      src = pkgs.fetchFromGitHub {
        owner = "bojieli";
        repo = pname;
        tag = "v${version}";
        hash = "sha256-ZQMMpeceUHwypYrOgEkol97qC3jy+6U3hHv3DBtUX7s=";
      };

      sourceRoot = "source/Native/GreenBubbles";
      cargoHash = "sha256-1mDBTvsYNmaNeaehACtZrK9IiUJdECv4blULovV988o=";
      # The WeChat reader needs rusqlite's bundled SQLCipher build.
      dontCargoUseSystemLibs = true;
      nativeBuildInputs = [pkgs.rustPlatform.bindgenHook];
      buildInputs = [pkgs.openssl];
      env = {
        OPENSSL_INCLUDE_DIR = "${pkgs.openssl.dev}/include";
        OPENSSL_LIB_DIR = "${pkgs.openssl.out}/lib";
      };

      cargoTestFlags = [
        "--test"
        "live_query_cli"
        "--test"
        "encrypted_wal_restoration"
      ];
    }
