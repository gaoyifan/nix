{
  config,
  lib,
  modulesPath,
  nixosConfigurationName,
  username,
  ...
}: let
  # Match the kernel driver loaded by Ubuntu independently of nixpkgs updates.
  driver = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    version = "590.48.01";
    sha256_64bit = "sha256-ueL4BpN4FDHMh/TNKRCeEz3Oy1ClDWto1LO/LWlr1ok=";
    openSha256 = "sha256-hECHfguzwduEfPo5pCDjWE/MjtRDhINVr4b1awFdP44=";
    useSettings = false;
    usePersistenced = false;
  };
in {
  imports = [
    "${modulesPath}/virtualisation/lxc-container.nix"
    ./desktop.nix
    ./sglang.nix
  ];

  networking = {
    hostName = nixosConfigurationName;
    useNetworkd = true;
    useHostResolvConf = false;
    firewall.enable = false;
  };

  # The LXC image defaults to an empty root password and a bundled channel.
  system.installer.channel.enable = false;
  users.users.root.initialHashedPassword = null;
  services.getty.helpLine = lib.mkForce "";

  # Match the Ubuntu account that owns the /data bind mount.
  users.users.${username}.uid = 1001;

  services.tailscale = {
    gnetMode = "client";
    # Resolve through el2 as well. The Incus bridge DNS cannot resolve Hugging Face.
    gnetAcceptDns = true;
    extraUpFlags = [
      "--exit-node=100.127.100.2"
      "--exit-node-allow-lan-access"
    ];
  };

  hardware.nvidia.package = driver;
  hardware.graphics.extraPackages = [driver.out];
  programs.nix-ld.libraries = [driver.out];
  environment.systemPackages = [driver.bin];

  system.stateVersion = "26.05";
}
