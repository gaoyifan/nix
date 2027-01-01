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
  loginHistory = name:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [config.systemd.package pkgs.gawk];
      text = ''
        journalctl --no-pager -r -o cat -u 'incus-login@*' _COMM=incus-login |
          awk -v latest=${
          if name == "incus-lastlog"
          then "1"
          else "0"
        } '
            $3 == "login" && $4 ~ /^user=/ && $5 ~ /^remote=/ {
              sub(/^user=/, "", $4)
              if (latest && seen[$4]++) next
              sub(/^remote=\[?/, "", $5)
              sub(/\]?:[0-9]+$/, "", $5)
              printf "%-16s %s %s  %s\n", $4, $1, $2, $5
            }
          '
      '';
    };
in {
  environment.systemPackages = map loginHistory ["incus-last" "incus-lastlog"];

  environment.etc."incus-login/motd".text = ''
    Welcome to your VM on nv4090!

    Both RTX 4090 GPUs are shared. Check availability before starting a job.

      nvidia-smi                               Check GPU and VRAM usage
      CUDA_VISIBLE_DEVICES=0 python train.py   Run on GPU 0
      CUDA_VISIBLE_DEVICES=1 python train.py   Run on GPU 1

    You can use sudo to install software in your VM.
    The NVIDIA driver is provided by the host. You can install the CUDA Toolkit,
    PyTorch, or other GPU libraries as needed.
  '';

  # Ubuntu containers mount these read-only without needing the host Nix store.
  environment.etc."incus-nvidia-lib".source = "${driver.out}/lib";
  environment.etc."incus-nvidia-smi".source = pkgs.runCommand "ubuntu-nvidia-smi" {} ''
    cp ${driver.bin}/bin/nvidia-smi "$out"
    chmod u+w "$out"
    ${pkgs.patchelf}/bin/patchelf --remove-rpath --set-interpreter /lib64/ld-linux-x86-64.so.2 "$out"
  '';

  networking.edgeFirewall.extraInputRules = [
    ''iifname "eno1" ip saddr { ${lib.concatStringsSep ", " campus} } tcp dport 2222 accept''
    ''iifname "eno1" ip6 saddr 2001:da8:d800::/48 tcp dport 2222 accept''
  ];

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
