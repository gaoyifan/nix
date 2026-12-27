{config, ...}: let
  listenAddress = "127.0.0.1:5797";
  dataDir = "/srv/archivebox";
in {
  services.tailscale.serve.services.archivebox = {
    inherit (config.services.acmeCertificates) certificate;
    tlsEndpoints."tcp:443" = "http://${listenAddress}";
  };

  # The image runs ArchiveBox as the owner of /data.
  users.groups.archivebox = {};
  users.users.archivebox = {
    isSystemUser = true;
    group = "archivebox";
  };
  systemd.tmpfiles.rules = ["d ${dataDir} 0700 archivebox archivebox -"];

  virtualisation.oci-containers.containers.archivebox = {
    # ArchiveBox 1.0.0rc16 (sha-fc018b4048e9)
    image = "ghcr.io/archivebox/archivebox@sha256:d44d25482b0c6b0a4915c91b51471fd219a80969d2ce264f550dff9af1b3bfc3";
    networks = ["host"];
    volumes = ["${dataDir}:/data"];
    environment = {
      BIND_ADDR = listenAddress;
      BASE_URL = "https://archivebox.ts.gaof.net";
      PUBLIC_INDEX = "False";
      PUBLIC_ADD_VIEW = "False";
      PERMISSIONS = "private";
      ARCHIVEDOTORG_ENABLED = "False";
    };
    podman.sdnotify = "healthy";
    extraOptions = [
      "--shm-size=2g"
      # Podman needs the image's healthcheck explicitly for sdnotify=healthy.
      "--health-cmd=uv run --no-project --no-cache python /app/bin/docker_healthcheck.py"
    ];
  };
}
