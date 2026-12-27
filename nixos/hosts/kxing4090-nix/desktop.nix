{
  config,
  inputs,
  lib,
  pkgs,
  username,
  ...
}: let
  desktopGPU = "/dev/dri/renderD128";
  pkgs2611 = import inputs.nixpkgs-2611 {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfree = true;
  };
in {
  environment.systemPackages = [
    pkgs.blender-bin
    pkgs2611.chatgpt
  ];

  fonts = {
    packages = [pkgs.noto-fonts-cjk-sans pkgs.noto-fonts-cjk-serif];
    fontconfig.defaultFonts = {
      sansSerif = ["DejaVu Sans" "Noto Sans CJK SC"];
      serif = ["Noto Serif CJK SC"];
      monospace = ["Adwaita Mono" "Noto Sans Mono CJK SC"];
    };
  };

  # The LXC uses the host kernel modules, so we provide the NVIDIA EGL platforms here.
  hardware.graphics.extraPackages = [pkgs.egl-gbm pkgs.egl-wayland pkgs.egl-x11];
  environment.etc."egl/egl_external_platform.d".source = "/run/opengl-driver/share/egl/egl_external_platform.d";

  # Keep the container's networkd configuration and avoid hardware services.
  networking.networkmanager.enable = false;
  hardware.bluetooth.enable = false;
  services.power-profiles-daemon.enable = false;
  services.hardware.bolt.enable = false;
  services.avahi.enable = false;
  services.pipewire = {
    enable = true;
    pulse.enable = true;
  };

  services.desktopManager.gnome = {
    enable = true;
    extraGSettingsOverrides = ''
      [org.gnome.desktop.session]
      idle-delay=uint32 0
    '';
  };
  services.gnome = {
    gnome-remote-desktop.enable = false;
    gnome-initial-setup.enable = false;
    gnome-user-share.enable = false;
    rygel.enable = false;
  };

  systemd.services.gnome-headless = {
    wantedBy = ["multi-user.target"];
    after = ["systemd-user-sessions.service"];
    environment = {
      XDG_SESSION_TYPE = "wayland";
      XDG_CURRENT_DESKTOP = "GNOME";
      XDG_SESSION_DESKTOP = "gnome";
    };
    serviceConfig = {
      User = username;
      PAMName = "login";
      WorkingDirectory = "~";
      ExecStart = "${pkgs.gnome-session}/bin/gnome-session --session=gnome";
      Restart = "always";
      RestartSec = 5;
    };
  };

  systemd.user.services."org.gnome.Shell@user" = {
    overrideStrategy = "asDropin";
    enableDefaultPath = false;
    serviceConfig.ExecStart = [
      ""
      "${pkgs.gnome-shell}/bin/gnome-shell --headless --virtual-monitor 1920x1080 --mode=user"
    ];
  };

  age.secrets.selkies-password = lib.mkIf config.services.secrets.hasRealFiles {
    file = config.services.secrets.filesDir + "/nixos/kxing4090-nix/selkies-password.age";
    owner = username;
  };

  systemd.user.services.selkies = {
    description = "Selkies remote desktop";
    unitConfig.ConditionUser = username;
    restartTriggers = lib.optional config.services.secrets.hasRealFiles config.age.secrets.selkies-password.file;
    wantedBy = ["gnome-session.target"];
    partOf = ["gnome-session.target"];
    after = ["org.gnome.Shell@user.service"];
    environment = {
      SELKIES_BASIC_AUTH_PASSWORD_FILE = "/run/agenix/selkies-password";
      SELKIES_ENCODE_DRI = desktopGPU;
      SELKIES_RENDER_DRI = desktopGPU;
    };
    serviceConfig = {
      UMask = "0077";
      ExecStart = "${pkgs.selkies}/bin/selkies --wayland=true --wayland-host-display=\${WAYLAND_DISPLAY} --public --https-port=8443";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };
}
