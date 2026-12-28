{
  config,
  pkgs,
  ...
}: let
  metricsDirectory = "/var/lib/prometheus-node-exporter-text-files";
  ipmiExporterConfig = (pkgs.formats.yaml {}).generate "ipmi-exporter.yaml" {
    modules.default.collectors = ["ipmi"];
  };
in {
  imports = [../../../optional/zfs-monitoring];

  services.zfsMonitoring.enable = true;

  # smartctl_exporter 0.15.0 returns HTTP 500 on SAS verify counters (upstream #397).
  nixpkgs.overlays = [
    (_: prev: {
      prometheus-smartctl-exporter = prev.prometheus-smartctl-exporter.overrideAttrs (old: {
        patches =
          (old.patches or [])
          ++ [
            (prev.fetchpatch {
              url = "https://github.com/prometheus-community/smartctl_exporter/commit/93a8b0a3a915d4eeee0435549366600846c4c3ae.patch";
              hash = "sha256-bJbgu+/QFkzuKs7qwOIcAgqbSxDtsssgEDDxiL5z86I=";
            })
          ];
      });
    })
  ];

  systemd.tmpfiles.rules = ["d ${metricsDirectory} 0755 root root -"];
  systemd.services.sas-errors = {
    description = "Collect SAS disk and link error counters";
    path = [pkgs.smartmontools pkgs.gawk];
    serviceConfig.Type = "oneshot";
    script = ''
      set -o pipefail
      cd ${metricsDirectory}
      for disk in /dev/disk/by-id/scsi-3*; do
        [[ -b "$disk" && "$disk" != *-part* ]] || continue
        echo "device ''${disk##*/}"
        # smartctl 7.5 omits non-medium errors from JSON. Health flags can
        # set a nonzero exit status even when the counters are available.
        smartctl -l error -l sasphy "$disk" || echo "smartctl: $disk exited $?" >&2
      done | awk -f ${./sas-errors.awk} > sas-errors.prom.tmp
      mv sas-errors.prom.tmp sas-errors.prom
    '';
  };
  systemd.timers.sas-errors = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
      AccuracySec = "5s";
    };
  };

  services.prometheus = {
    exporters.node.extraFlags = ["--collector.textfile.directory=${metricsDirectory}"];
    exporters = {
      ipmi = {
        enable = true;
        listenAddress = "127.0.0.1";
        configFile = ipmiExporterConfig;
      };
    };
    scrapeConfigs = [
      {
        job_name = "ipmi";
        metric_relabel_configs = [
          {
            source_labels = ["__name__"];
            regex = "ipmi_sensor_value";
            action = "drop";
          }
          {
            source_labels = ["__name__"];
            regex = "ipmi_.*";
            action = "keep";
          }
        ];
        scrape_interval = "60s";
        scrape_timeout = "30s";
        static_configs = [
          {targets = ["127.0.0.1:${toString config.services.prometheus.exporters.ipmi.port}"];}
        ];
      }
    ];
  };
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="ipmi", KERNEL=="ipmi0", GROUP="ipmi-exporter-access", MODE="0660"
  '';
  systemd.services.prometheus-ipmi-exporter.serviceConfig = {
    DeviceAllow = ["/dev/ipmi0 rw"];
    PrivateDevices = false;
    SupplementaryGroups = ["ipmi-exporter-access"];
  };

  users.groups.ipmi-exporter-access = {};
}
