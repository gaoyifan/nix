{
  nixosConfigurationName,
  pkgs,
  username,
  ...
}: {
  imports = [
    ../../optional/bare-metal.nix
    ../../optional/edge-firewall.nix
    ../../optional/nvidia-4090.nix
    ./disk-config.nix
    ./incus-login.nix
  ];

  boot = {
    loader.systemd-boot.enable = true;
    loader.efi.canTouchEfiVariables = true;
    initrd.availableKernelModules = ["nvme" "ahci" "sd_mod" "xhci_pci" "usbhid"];
    kernelModules = ["bcache" "kvm-intel" "nvidia_drm"];
    kernelParams = ["mitigations=off"];
    zswap = {
      enable = true;
      maxPoolPercent = 20;
    };
  };
  swapDevices = [
    {
      device = "/swap/swapfile";
      size = 64 * 1024;
    }
  ];
  # Keep the active swapfile out of snapshots of the root subvolume.
  systemd.services.mkswap-swap-swapfile.preStart = ''
    if [ ! -d /swap ]; then
      btrfs subvolume create /swap
      chmod 0700 /swap
    fi
  '';
  hardware = {
    cpu.intel.updateMicrocode = true;
    enableRedistributableFirmware = true;
    graphics.enable = true;
    nvidia = {
      open = true;
      nvidiaSettings = false;
      modesetting.enable = true;
    };
  };
  services.xserver.videoDrivers = ["nvidia"];

  networking = {
    hostName = nixosConfigurationName;
    useNetworkd = true;
    useDHCP = false;
    edgeFirewall = {
      enable = true;
      blockTailscaleForwarding = true;
      extraTrustedInterfaces = ["incusbr0"];
      # Keep isolated bridge ports from reaching each other through the host.
      extraForwardRules = [''iifname "incusbr0" oifname "incusbr0" drop''];
    };
  };
  systemd.network.networks."10-uplink" = {
    matchConfig.MACAddress = "3c:ec:ef:ab:59:ce";
    address = ["2001:da8:d800:75::4090/64"];
    gateway = ["fe80::8261:6cff:fef5:7a01"];
    networkConfig = {
      DHCP = "ipv4";
      IPv6AcceptRA = false;
    };
    dhcpV4Config.ClientIdentifier = "mac";
  };
  services.tailscale.gnetMode = "client";

  users.users.${username}.extraGroups = ["incus-admin"];
  environment.etc."incus/admin.md".source = ../../../docs/nv4090-incus.md;
  environment.etc."incus/default.yaml".source = ../../../docs/nv4090-user.yaml;
  environment.etc."incus/motd".text = ''
    nv4090 · Incus 容器管理（示例中的 alice 为容器名）
      incus list                      查看所有容器
      incus info alice                查看状态与资源用量
      incus exec alice -- bash        进入容器的 root Shell
      incus exec alice -- nvidia-smi  查看共享 GPU
      incus start alice               启动容器
      incus stop alice                停止容器，会中断用户任务

    新建 Ubuntu 用户（将 alice 换成登录名，先核对公钥）
      ssh-keygen -lf alice.pub
      incus launch ubuntu-lts-cloud alice -c user.ssh_key="$(cat alice.pub)"
      incus exec alice -- cloud-init status --wait --long

    用户登录  ssh -p 2222 alice@nv4090.ts.gaof.net
    换钥、停用与故障排查  less /etc/incus/admin.md
  '';
  programs.bash.loginShellInit = ''
    case "$EUID:$-" in
      0:*i*) if [ -t 1 ] && [ ! -e "$HOME/.hushlogin" ]; then
        cat /etc/incus/motd
      fi ;;
    esac
  '';

  virtualisation.incus = {
    enable = true;
    package = pkgs.incus;
    preseed = {
      storage_pools = [
        {
          name = "default";
          driver = "dir";
          config.source = "/data/incus";
        }
      ];
      networks = [
        {
          name = "incusbr0";
          type = "bridge";
          config = {
            "ipv4.address" = "10.168.235.1/24";
            "ipv4.nat" = "true";
            "ipv6.address" = "fd42:8215:9796:1896::1/64";
            "ipv6.nat" = "true";
            "ipv6.nat.address" = "2001:da8:d800:75::4090";
          };
        }
      ];
      # Admins manage the default Ubuntu profile directly through Incus.
      profiles = [
        {
          name = "nixos";
          description = "NixOS containers";
          config = {
            "limits.memory" = "52GiB";
            "limits.memory.swap" = "16GiB";
          };
          devices = {
            eth0 = {
              type = "nic";
              name = "eth0";
              network = "incusbr0";
            };
            root = {
              type = "disk";
              path = "/";
              pool = "default";
            };
          };
        }
      ];
    };
  };
  systemd.tmpfiles.rules = ["d /data/incus 0711 root root -"];
  systemd.services.incus.unitConfig.RequiresMountsFor = ["/data"];

  system.stateVersion = "26.11";
}
