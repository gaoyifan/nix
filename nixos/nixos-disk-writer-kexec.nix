{
  config,
  lib,
  nixosImages,
  pkgs,
  ...
}: {
  disabledModules = ["${nixosImages}/nix/zfs-minimal.nix"];

  system.kexec-installer.name = "nixos-disk-writer-kexec";

  # The disk writer only needs rsync. Keep Nix and its database out of the
  # initrd, which kexec_file_load must fit in memory twice on 1 GiB hosts.
  nix.enable = false;
  systemd.services.register-nix-paths.enable = false;
  netboot.squashfsCompression = "xz -Xdict-size 100%";
  system.disableInstallerTools = true;

  environment.etc.nixos-disk-writer-kexec.text = "";

  environment.systemPackages = lib.mkForce [
    pkgs.bashInteractive
    pkgs.coreutils
    pkgs.gnugrep
    pkgs.rsync
    pkgs.systemd
    pkgs.util-linux
  ];

  boot.supportedFilesystems = lib.mkForce [
    "btrfs"
    "vfat"
  ];
  boot.bcache.enable = false;
  boot.kernelModules = lib.mkForce [];
  boot.swraid.enable = lib.mkForce false;
  services.lvm.enable = false;

  hardware.enableAllHardware = lib.mkForce false;
  boot.initrd.availableKernelModules = lib.mkForce [
    "ahci"
    "ata_piix"
    "autofs"
    "erofs"
    "loop"
    "nvme"
    "overlay"
    "sd_mod"
    "squashfs"
    "sr_mod"
    "uas"
    "usb_storage"
    "virtio_blk"
    "virtio_console"
    "virtio_mmio"
    "virtio_net"
    "virtio_pci"
    "virtio_scsi"
    "xhci_pci"
  ];

  system.stateVersion = config.system.nixos.release;
}
