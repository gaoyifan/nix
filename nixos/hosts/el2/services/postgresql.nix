{lib, ...}: let
  dataDir = "/pool1/postgres";
in {
  # Bitmagnet and Honcho share this cluster. The WAL dataset inherits the
  # parent's encryption key but must be mounted separately.
  services.postgresql.dataDir = dataDir;
  systemd.targets.postgresql.wantedBy = lib.mkForce ["el2-services.target"];
  systemd.services.postgresql = {
    requires = ["zfs-unlock-mount.service"];
    after = ["zfs-unlock-mount.service"];
    unitConfig.AssertPathIsMountPoint = [dataDir "${dataDir}/pg_wal"];
  };
}
