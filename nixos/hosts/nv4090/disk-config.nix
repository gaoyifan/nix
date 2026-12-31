{pkgs, ...}: let
  ssd = "/dev/disk/by-id/nvme-eui.002538b63101af34";
  hdd = "/dev/disk/by-id/ata-ST4000NM000B-2TF100_WX112RMS";
in {
  disko.devices = {
    disk = {
      system = {
        device = ssd;
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              priority = 1;
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = ["umask=0077"];
              };
            };
            root = {
              priority = 2;
              size = "160G";
              content = {
                type = "filesystem";
                format = "btrfs";
                mountpoint = "/";
                mountOptions = ["compress=zstd" "noatime"];
              };
            };
            cache.size = "100%";
          };
        };
      };
      data = {
        device = hdd;
        content = {
          type = "gpt";
          partitions.backing.size = "100%";
        };
      };
    };

    # Format both members together so bcache records the association on disk.
    nodev."/data" = {
      fsType = "btrfs";
      device = "/dev/disk/by-label/nv4090-data";
      mountOptions = ["compress=zstd" "noatime" "nodiscard"];
      postCreateHook = ''
        modprobe bcache
        if ! blkid -t TYPE=bcache ${hdd}-part1 >/dev/null; then
          ${pkgs.bcache-tools}/bin/make-bcache --writeback -B ${hdd}-part1 -C ${ssd}-part3
        fi
        udevadm trigger --subsystem-match=block
        udevadm settle
        test -e /sys/block/bcache0/slaves/$(basename "$(readlink -f ${hdd}-part1)")
        if ! blkid /dev/bcache0 >/dev/null; then
          mkfs.btrfs -L nv4090-data /dev/bcache0
          udevadm settle
        fi
      '';
    };
  };
}
