{config, ...}: {
  # The Incus host and its NixOS guest must use the same NVIDIA driver.
  hardware.nvidia.package = config.boot.kernelPackages.nvidiaPackages.production;
}
