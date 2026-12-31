{
  config,
  lib,
  modulesPath,
  pkgs,
  nixosConfigurationName,
  username,
  ...
}: let
  driver = config.hardware.nvidia.package;
in {
  imports = [
    "${modulesPath}/virtualisation/lxc-container.nix"
    ../../optional/nvidia-4090.nix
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

  # Keep the UID used by the migrated home and /data.
  users.users.${username}.uid = 1001;

  # incus-login verifies setpriv and all of its parents with lstat.
  system.activationScripts.incusLogin = {
    deps = ["etc" "users"];
    text = ''
      install -Dm755 ${pkgs.util-linux}/bin/setpriv /usr/bin/setpriv
      install -Dm755 ${pkgs.openssh}/libexec/sftp-server /usr/lib/openssh/sftp-server
      ${pkgs.util-linux}/bin/runuser -u ${username} -- ${pkgs.coreutils}/bin/install -Dm600 \
        /etc/ssh/authorized_keys.d/${username} /home/${username}/.ssh/authorized_keys
    '';
  };

  services.tailscale = {
    gnetMode = "client";
    # Resolve through el2 as well. The Incus bridge DNS cannot resolve Hugging Face.
    gnetAcceptDns = true;
    extraUpFlags = [
      "--exit-node=100.127.100.2"
      "--exit-node-allow-lan-access"
    ];
  };

  hardware.graphics.extraPackages = [driver.out];
  programs.nix-ld.libraries = [driver.out];
  environment.systemPackages = [driver.bin];

  system.stateVersion = "26.05";
}
