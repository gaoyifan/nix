{pkgs}: let
  inherit (pkgs) lib;
  version = "unstable-2026-12-08";
  src = pkgs.fetchFromGitHub {
    owner = "gaoyifan";
    repo = "selkies";
    rev = "ca2fe3bb70f732e8aa9cac78f22c4b12df1590b6";
    hash = "sha256-IYBQSYHaAhnzDB54lpxXECHfhRPJKvDJGdLtvKbR2OQ=";
  };

  webClient = pkgs.stdenvNoCC.mkDerivation {
    pname = "selkies-web-client";
    inherit src version;

    nativeBuildInputs = [pkgs.nodejs_24];
    coreDeps = pkgs.fetchNpmDeps {
      src = "${src}/web/selkies-web-core";
      hash = "sha256-+HNPFZ9aiYxXZVQKnY3YCsdRrAyu9GJBUdwJklY3BIM=";
    };
    dashboardDeps = pkgs.fetchNpmDeps {
      src = "${src}/web/selkies-dashboard";
      hash = "sha256-BK18k8vKV9sJfveFF535g5c2yMtp7iIH/YNpfe0xnTo=";
    };
    SELKIES_GAMEPAD_DB = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/mdqinc/SDL_GameControllerDB/7593c5fe37f730b9a0dba7f60e1cb2d22ee6e4de/gamecontrollerdb.txt";
      hash = "sha256-UVbhs4E5eufQZkTSiWdmj6nvoX+jdkoNeNl2GmAGxh0=";
    };

    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      export HOME="$TMPDIR"
      export npm_config_offline=true
      export npm_config_cache="$TMPDIR/npm-cache"
      mkdir -p "$npm_config_cache/_cacache"
      for deps in "$coreDeps" "$dashboardDeps"; do
        cp -R --no-preserve=mode "$deps/_cacache/." "$npm_config_cache/_cacache/"
      done

      npm() {
        command npm "$@" || return
        if [ "$1" = ci ]; then
          patchShebangs node_modules
        fi
      }
      source scripts/ci/build-web.sh
      set +x
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      cp -r dist/web "$out"
      runHook postInstall
    '';
  };
in
  pkgs.rustPlatform.buildRustPackage {
    pname = "selkies";
    inherit src version;

    cargoHash = "sha256-VOMNDgjPhjfQlTR0Z2qQiMsf32w++3rDhpwO+DRSRc0=";

    nativeBuildInputs = with pkgs;
      [
        cmake
        makeWrapper
        patchelf
        pkg-config
        rustPlatform.bindgenHook
      ]
      ++ lib.optionals stdenv.hostPlatform.isx86_64 [nasm autoAddDriverRunpath];
    buildInputs = with pkgs; [
      aws-lc
      dav1d
      libde265
      libdisplay-info
      libdrm
      libgbm
      libglvnd
      libinput
      libpulseaudio
      libva
      libvpx
      libxcb
      libxkbcommon
      opus
      pipewire
      pixman
      svt-av1
      udev
      wayland
      x264
      x265
    ];
    cargoBuildFlags = ["--package" "selkies" "--package" "selkies-desktop"];
    env = {
      CARGO_PROFILE_RELEASE_LTO = "false";
      SELKIES_WEB_DIST = "${webClient}";
    };
    doCheck = false;

    postInstall = ''
      mkdir -p "$out/libexec/selkies" "$out/lib/selkies/preload" "$out/share/selkies"
      ln -s ${pkgs.xwayland}/bin/Xwayland "$out/libexec/selkies/Xwayland"
      ln -s ${pkgs.cups} "$out/libexec/selkies/cups"
      ln -s ${pkgs.xkeyboard_config}/share/X11/xkb "$out/share/selkies/xkb"
      ln -s ${pkgs.alsa-plugins}/lib/alsa-lib "$out/lib/selkies/alsa-lib"
      install -m644 docs/assets/logo/mark-512x512.png "$out/share/selkies/icon.png"
      install -m644 docs/assets/logo/selkies.svg "$out/share/selkies/icon.svg"

      make -C addons/input-interposer
      make -C addons/v4l2-interposer
      make -C addons/fake-udev
      install -m755 addons/input-interposer/selkies_input_interposer.so \
        addons/v4l2-interposer/selkies_v4l2_interposer.so \
        addons/fake-udev/libudev.so.1.0.0-fake "$out/lib/selkies/preload/"
    '';

    postFixup = ''
      patchelf --add-rpath "${lib.makeLibraryPath (with pkgs; [libglvnd pipewire wayland])}" "$out/bin/selkies"
      patchelf --add-rpath "${lib.makeLibraryPath [pkgs.pipewire]}" "$out/lib/selkies/preload/selkies_v4l2_interposer.so"
      wrapProgram "$out/bin/selkies" \
        --set-default XCURSOR_THEME Adwaita \
        --suffix XCURSOR_PATH : "${pkgs.adwaita-icon-theme}/share/icons" \
        --prefix PATH : "${lib.makeBinPath (with pkgs; [dbus pipewire pulseaudio wireplumber xauth xkbcomp xvfb])}"
    '';
  }
