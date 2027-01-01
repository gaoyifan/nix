{
  lib,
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

  users.users.root = {
    # Allow passwordless console login while SSH still requires a key.
    hashedPasswordFile = lib.mkForce null;
    hashedPassword = "";
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINDGQsRQxD2BYjWMJIDIgVQaGDkmsY+zr/fh7ujyFBLi kxing@NeighborK"
    ];
  };
  users.users.${username}.extraGroups = ["incus-admin"];
  environment.etc."incus/admin.md".source = ../../../docs/nv4090-incus.md;
  environment.etc."incus/default.yaml".source = ../../../docs/nv4090-user.yaml;
  environment.etc."incus/motd".text = ''
    nv4090 | Incus administration

    Each user has a VM named after their SSH username. No host account is needed.

    Manage VMs (replace alice with the username)
      incus list                  List all VMs
      incus info alice            Check status and resource usage
      incus exec alice -- bash    Open a root shell in the VM
      incus start alice           Start the VM
      incus stop alice            Stop the VM and interrupt all jobs in it
      nvidia-smi                  Check GPU usage across all VMs
      incus-last                  List successful SSH connections, newest first
      incus-lastlog               Show the latest connection per user

    Create an Ubuntu VM (verify the key fingerprint with the user first)
      ssh-keygen -lf alice.pub
      incus launch ubuntu-lts-cloud alice -c user.ssh_key="$(cat alice.pub)"
      incus exec alice -- cloud-init status --wait --long

    User login    ssh -p 2222 alice@nv4090.ts.gaof.net
    Admin guide   less /etc/incus/admin.md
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
  systemd.tmpfiles.rules = [
    "d /data/incus 0711 root root -"
    # Cache sequential I/O too, including repeated reads of model weights.
    "w /sys/block/bcache0/bcache/sequential_cutoff - - - - 0"
  ];
  systemd.services.incus.unitConfig.RequiresMountsFor = ["/data"];

  system.stateVersion = "26.11";
}
