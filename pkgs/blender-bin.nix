{pkgs}: let
  inherit (pkgs) lib;
in
  pkgs.stdenv.mkDerivation rec {
    pname = "blender-bin";
    version = "5.3.1";
    src = pkgs.fetchurl {
      url = "https://download.blender.org/release/Blender${lib.versions.majorMinor version}/blender-${version}-linux-x64.tar.xz";
      hash = "sha256-MpSZJTJbuF7kJz6kwFhBqnq62BxVScFUNAn2gkvBgv4=";
    };

    nativeBuildInputs = [pkgs.autoPatchelfHook];
    buildInputs = with pkgs; [
      stdenv.cc.cc.lib
      alsa-lib
      libdrm
      libglvnd
      libice
      libjack2
      libpulseaudio
      libsm
      libuuid
      libx11
      libxcursor
      libxext
      libxfixes
      libxi
      libxkbcommon
      libxrandr
      libxrender
      libxt
      ncurses
      udev
      vulkan-loader
    ];
    runtimeDependencies = with pkgs; [alsa-lib dbus libdecor libglvnd libpulseaudio wayland];
    # NVIDIA drivers come from the host. Other GPU backends and Steam are optional.
    appendRunpaths = ["/run/opengl-driver/lib"];
    autoPatchelfIgnoreMissingDeps = ["libcuda.so.1" "libamdhip64.so.7" "libze_loader.so.1" "libGLES_CM.so.1" "libsteam_api.so"];
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/bin" "$out/libexec/blender" "$out/share/icons/hicolor/scalable/apps"
      install -Dm644 blender.desktop "$out/share/applications/blender.desktop"
      install -m644 blender*.svg "$out/share/icons/hicolor/scalable/apps/"
      # Use the NixOS Vulkan loader so it finds the ICDs in /run/opengl-driver.
      rm lib/libvulkan.so*
      mv * "$out/libexec/blender/"
      ln -s "$out/libexec/blender/blender" "$out/bin/blender"
      runHook postInstall
    '';

    meta = {
      mainProgram = "blender";
      platforms = ["x86_64-linux"];
      homepage = "https://www.blender.org/";
      license = lib.licenses.gpl3Plus;
    };
  }
