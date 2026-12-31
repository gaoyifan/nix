{
  config,
  lib,
  pkgs,
  ...
}: let
  campus = lib.filter (line: line != "" && !lib.hasPrefix "#" line) (
    lib.splitString "\n" (builtins.readFile ../../../pkgs/nft-geo-sets/ustc.txt)
  );
  driver = config.hardware.nvidia.package;
  key = "/var/lib/incus-login/host_ed25519";
in {
  environment.etc."incus-login/motd".text = ''
    欢迎登录 nv4090 虚拟机
    两张 RTX 4090 由所有用户共享。请用 nvidia-smi 查看显存占用和 GPU 使用率。
  '';

  # Ubuntu containers mount these read-only without needing the host Nix store.
  environment.etc."incus-nvidia-lib".source = "${driver.out}/lib";
  environment.etc."incus-nvidia-smi".source = pkgs.runCommand "ubuntu-nvidia-smi" {} ''
    cp ${driver.bin}/bin/nvidia-smi "$out"
    chmod u+w "$out"
    ${pkgs.patchelf}/bin/patchelf --remove-rpath --set-interpreter /lib64/ld-linux-x86-64.so.2 "$out"
  '';

  networking.firewall = {
    interfaces = {
      incusbr0 = {
        allowedTCPPorts = [53];
        allowedUDPPorts = [53 67 547];
      };
      tailscale0.allowedTCPPorts = [2222];
    };
    extraInputRules = ''
      iifname "eno1" ip saddr { ${lib.concatStringsSep ", " campus} } tcp dport 2222 accept
      iifname "eno1" ip6 saddr 2001:da8:d800::/48 tcp dport 2222 accept
    '';
  };
  networking.nftables.tables.incus-users = {
    family = "inet";
    content = ''
      chain input {
        type filter hook input priority filter - 1; policy accept;
        iifname "incusbr0" tcp dport { 822, 2222 } drop
      }
      chain forward {
        type filter hook forward priority filter - 1; policy accept;
        iifname "incusbr0" oifname "incusbr0" drop
      }
    '';
  };

  systemd.services.incus-login-key = {
    description = "Create the persistent SSH host key for incus-login";
    unitConfig.DefaultDependencies = false;
    after = ["local-fs.target"];
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "incus-login";
      StateDirectoryMode = "0700";
      RemainAfterExit = true;
    };
    script = ''
      if ! test -e ${key}; then
        ${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" -f ${key}
      fi
    '';
  };
  systemd.sockets.incus-login = {
    wantedBy = ["sockets.target"];
    requires = ["incus-login-key.service"];
    after = ["incus-login-key.service"];
    listenStreams = ["2222"];
    socketConfig = {
      Accept = true;
      MaxConnections = 64;
      MaxConnectionsPerSource = 8;
    };
  };
  systemd.services."incus-login@" = {
    after = ["incus.socket" "incus.service"];
    unitConfig.CollectMode = "inactive-or-failed";
    serviceConfig = {
      DynamicUser = true;
      User = "incus-gate";
      SupplementaryGroups = ["incus-admin"];
      LoadCredential = "hostkey:${key}";
      ExecStart = "${pkgs.incus-login}/bin/incus-login %d/hostkey";
      StandardInput = "socket";
      StandardOutput = "journal";
      StandardError = "journal";
      NoNewPrivileges = true;
      RestrictAddressFamilies = ["AF_UNIX"];
    };
  };
}
