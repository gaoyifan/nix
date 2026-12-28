{username, ...}: {
  imports = [../../optional/incus-vms];

  virtualisation.incusVms = {
    enable = true;
    metricsPort = 8444;
    cacheReclaim = true;
  };

  users.users.${username}.extraGroups = [
    "docker"
    "incus-admin"
  ];

  virtualisation.docker.enable = true;
}
