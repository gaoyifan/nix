{
  config,
  lib,
  ...
}: let
  passwordFile = ../../../secrets/files/nixos + "/${config.networking.hostName}/selkies-password.age";
in
  lib.mkIf (builtins.pathExists passwordFile) {
    age.secrets.selkies-password = {
      file = passwordFile;
      owner = "yifan";
    };

    networking.firewall.interfaces.wlan0.allowedTCPPorts = [8080];
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = [8080];

    services.udev.extraRules = ''
      SUBSYSTEM=="video4linux", ATTR{name}=="qcom-venus-encoder", OWNER="yifan"
    '';

    home-manager.users.yifan = {pkgs, ...}: {
      systemd.user.services.selkies = {
        Unit.Description = "Selkies remote desktop";
        Unit.X-Restart-Triggers = ["${passwordFile}"];
        Service = {
          # Request more CPU capacity than the little cores provide (407).
          ExecStart = "${pkgs.util-linux.bin}/bin/uclampset -m 512 -- ${pkgs.selkies}/bin/selkies";
          Environment = [
            "SELKIES_ADDR=0.0.0.0"
            "SELKIES_ENABLE_HTTPS=true"
            "SELKIES_HTTPS_CERT=%h/.config/selkies/lan.pem"
            "SELKIES_HTTPS_KEY=%h/.config/selkies/lan.key"
            "SELKIES_BASIC_AUTH_PASSWORD_FILE=${config.age.secrets.selkies-password.path}"
            "SELKIES_ENCODER=h265enc,h264enc"
            # Keep live rate changes within HEVC Main Level 5 at 4K.
            "SELKIES_FRAMERATE=30,8-30"
            "SELKIES_VIDEO_BITRATE=8000,4000-25000"
            "SELKIES_USE_CPU=false|locked"
            "__EGL_VENDOR_LIBRARY_DIRS=/run/opengl-driver/share/glvnd/egl_vendor.d"
          ];
          Restart = "on-failure";
        };
        Install.WantedBy = ["default.target"];
      };
    };
  }
