{
  config,
  lib,
  pkgs,
  ...
}: let
  immichDatabaseEnvironmentFile = "/run/agenix/immich-database-env";
in {
  age.secrets.immich-database-env = lib.mkIf config.services.secrets.hasRealFiles {
    file = config.services.secrets.filesDir + "/nixos/el2/immich-database-env.age";
  };

  virtualisation.oci-containers.containers = {
    immich-postgres = {
      autoStart = false;
      image = "ghcr.io/immich-app/postgres:19-vectorchord1.5.0";
      environment = {
        POSTGRES_DB = "immich";
        POSTGRES_INITDB_ARGS = "--data-checksums";
        POSTGRES_USER = "postgres";
        DB_STORAGE_TYPE = "SSD";
      };
      environmentFiles = [immichDatabaseEnvironmentFile];
      volumes = ["/pool1/services/immich-postgres:/var/lib/postgresql/data"];
      extraOptions = [
        "--network=immich"
        "--network-alias=database"
        "--shm-size=128m"
      ];
    };

    immich-redis = {
      autoStart = false;
      image = "docker.io/valkey/valkey:9@sha256:3add1a336a920ea54770a001ab6feb3da5fceea96a40373a3a2cd469b815f0b7";
      extraOptions = [
        "--network=immich"
        "--network-alias=redis"
      ];
    };

    immich-server = {
      autoStart = false;
      image = "ghcr.io/immich-app/immich-server:v4.0.0";
      dependsOn = [
        "immich-postgres"
        "immich-redis"
      ];
      environment = {
        TZ = "Asia/Shanghai";
        DB_HOSTNAME = "database";
        DB_USERNAME = "postgres";
        DB_DATABASE_NAME = "immich";
        REDIS_HOSTNAME = "redis";
        IMMICH_MACHINE_LEARNING_URL = "http://100.127.110.112:3003";
      };
      environmentFiles = [immichDatabaseEnvironmentFile];
      ports = ["127.0.0.1:2283:2283"];
      volumes = [
        "/pool1/services/immich/library:/data"
        "/pool0/footage:/mnt/media/footage:ro"
        "/etc/localtime:/etc/localtime:ro"
      ];
      extraOptions = ["--network=immich"];
    };
  };

  systemd.services.podman-network-immich = {
    description = "Create the Immich Podman network";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.podman}/bin/podman network create --ignore immich";
    };
  };

  systemd.services.podman-immich-postgres = {
    wantedBy = ["el2-services.target"];
    requires = [
      "zfs-unlock-mount.service"
      "podman-network-immich.service"
    ];
    after = [
      "zfs-unlock-mount.service"
      "podman-network-immich.service"
    ];
  };

  systemd.services.podman-immich-redis = {
    wantedBy = ["el2-services.target"];
    requires = ["podman-network-immich.service"];
    after = ["podman-network-immich.service"];
  };

  systemd.services.podman-immich-server = {
    wantedBy = ["el2-services.target"];
    requires = [
      "zfs-unlock-mount.service"
      "podman-network-immich.service"
    ];
    after = [
      "zfs-unlock-mount.service"
      "podman-network-immich.service"
    ];
  };
}
