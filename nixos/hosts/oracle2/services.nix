{
  config,
  inputs,
  pkgs,
  ...
}: {
  imports = [
    inputs.codex-capacity-proxy.nixosModules.default
    ../../optional/acme-certificates.nix
    ../../optional/bitmagnet.nix
    ./archivebox.nix
  ];

  services = {
    codex-capacity-proxy.enable = true;
    postgresql.dataDir = "/srv/docker/bitmagnet-postgres";
    acmeCertificates = {
      enable = true;
      restartServices = ["tailscale-serve"];
    };
    tailscale.serve = {
      enable = true;
      services = {
        bitmagnet.endpoints."tcp:80" = "http://${config.services.bitmagnet.settings.http_server.local_address}";
        codex-capacity-proxy = {
          inherit (config.services.acmeCertificates) certificate;
          tlsEndpoints."tcp:443" = "http://127.0.0.1:${toString config.services.codex-capacity-proxy.port}";
        };
      };
    };
  };

  systemd.services.btrfs-defrag-srv = {
    description = "Defragment and compress /srv";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.btrfs-progs}/bin/btrfs filesystem defragment -r -czstd /srv";
      Nice = 19;
      IOSchedulingClass = "idle";
    };
  };

  systemd.timers.btrfs-defrag-srv = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnActiveSec = "14d";
      OnUnitActiveSec = "14d";
    };
  };
}
