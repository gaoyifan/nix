{
  host = {
    config,
    inputs,
    pkgs,
    lib,
    ...
  }: let
    publicEnv = pkgs.writeText "rakazo-env-public" ''
      BETTER_AUTH_URL=https://rakazo.ts.gaof.net
      WEB_ORIGIN=https://rakazo.ts.gaof.net
      API_URL=https://rakazo.ts.gaof.net
      RAKAZO_HOST=rakazo.ts.gaof.net
      RAKAZO_WEB_BIND=100.64.2.81
      RAKAZO_IMAGE=ghcr.io/elie222/rakazo/app
      RAKAZO_IMAGE_TAG=sha-${inputs.rakazo-src.rev}
      MCP_ALLOW_PRIVATE_ENDPOINT=true
      PHONE_CALLS_ENABLED=true
      WEB_PROVIDER=keenable
      SIGNUPS_ENABLED=false
      RAKAZO_COMPUTER_MEMORY=8g
    '';
  in {
    config = lib.mkIf config.microvm.host.enable {
      systemd.services = {
        rakazo-prepare = {
          description = "Prepare Rakazo disk directory and runtime credentials";
          requires = ["zfs-unlock-mount.service"];
          after = ["zfs-unlock-mount.service"];
          restartTriggers = lib.optional config.services.secrets.hasRealFiles config.age.secrets.rakazo-env.file;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            UMask = "0077";
          };
          script = ''
            install -d -m 0700 -o microvm -g kvm /pool1/services/rakazo
            install -d -m 0700 -o root -g root /run/rakazo
            cat ${publicEnv} /run/agenix/rakazo-env > /run/rakazo/env.tmp
            chmod 0400 /run/rakazo/env.tmp
            mv /run/rakazo/env.tmp /run/rakazo/env
          '';
        };
        install-microvm-rakazo = {
          requires = ["rakazo-prepare.service"];
          after = ["rakazo-prepare.service"];
        };
        "microvm@rakazo" = {
          wantedBy = ["el2-services.target"];
          requires = ["install-microvm-rakazo.service"];
          # CPU/RAM changes affect the runner without changing the guest OS closure.
          restartTriggers = [publicEnv config.microvm.vms.rakazo.config.config.microvm.declaredRunner] ++ lib.optional config.services.secrets.hasRealFiles config.age.secrets.rakazo-env.file;
        };
        "microvm-virtiofsd@rakazo" = {
          requires = ["rakazo-prepare.service"];
          after = ["rakazo-prepare.service"];
        };
      };
    };
  };

  guest = {
    rakazoSource,
    anthropicSkills,
  }: {
    lib,
    pkgs,
    ...
  }: let
    computer = import ./computer.nix {inherit pkgs rakazoSource anthropicSkills;};
    composeFile =
      pkgs.writeText "rakazo-compose.yml"
      (builtins.readFile "${rakazoSource}/infra/compose/docker-compose.images.yml");
    compose = "${pkgs.docker-compose}/bin/docker-compose --project-directory /run/rakazo -f ${composeFile} -f ${composeOverrides}";
    composeOverrides = (pkgs.formats.json {}).generate "rakazo-compose-overrides.json" {
      # The supervisor attaches these containers to computer networks at runtime.
      # Preserve their default gateway so the first desktop request keeps its
      # connection to the host's web proxy while that network is attached.
      services = {
        api.volumes = [
          "${./publish-skills.mjs}:/app/apps/api/publish-computer-skills.mjs:ro"
          "${computer.buildContext}/skills:/opt/rakazo/skills:ro"
        ];
        web.networks.app.gw_priority = 1;
        supervisor = {
          networks.app.gw_priority = 1;
          environment.RAKAZO_COMPUTER_IMAGE = computer.imageRef;
        };
        computer = {
          image = computer.imageRef;
          pull_policy = "never";
        };
      };
      volumes = lib.genAttrs ["appdata" "pgdata"] (name: {
        driver = "local";
        driver_opts = {
          type = "none";
          o = "bind";
          device = "/var/lib/rakazo/${name}";
        };
      });
    };
  in {
    networking.firewall.allowedTCPPorts = [5173];

    virtualisation.docker.enable = true;
    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
      hostKeys = [
        {
          path = "/var/lib/ssh/ssh_host_ed25519_key";
          type = "ed25519";
        }
      ];
    };
    systemd.tmpfiles.rules = [
      "d /var/lib/rakazo 0700 root root -"
      "d /var/lib/rakazo/appdata 0750 1000 1000 -"
      "d /var/lib/rakazo/pgdata 0700 root root -"
      "d /var/lib/rakazo/backups 0700 root root -"
      "d /run/rakazo 0700 root root -"
      "L+ /run/rakazo/.env - - - - /etc/rakazo-secrets/env"
    ];
    systemd.services.rakazo = {
      description = "Rakazo application and local Docker computers";
      wantedBy = ["multi-user.target"];
      requires = ["docker.service"];
      after = ["docker.service"];
      path = [pkgs.docker pkgs.gawk];
      serviceConfig = {
        # First image pulls and migrations must not hold up VM boot readiness.
        RemainAfterExit = true;
        Restart = "on-failure";
        RestartSec = "30s";
        UMask = "0077";
        ExecStop = "${compose} stop";
      };
      script = ''
        docker build --tag ${computer.imageRef} ${computer.buildContext}
        ${compose} up -d --wait
        ${compose} exec -T --workdir /app/apps/api api node --import tsx publish-computer-skills.mjs /opt/rakazo/skills

        # Docker lists newest first. Keep one unused build for rollback.
        docker image ls localhost/rakazo-computer --format '{{.Containers}} {{.Repository}}:{{.Tag}}' \
          | awk '$1 == 0 && ++unused > 1 { print $2 }' \
          | xargs -r docker image rm --no-prune || echo "Failed to remove old Rakazo computer images" >&2
      '';
    };

    # The encrypted var.img is covered by el2's existing ZFS replication of
    # pool1/services. Keep a logical database dump in addition to disk snapshots.
    systemd.services.rakazo-database-backup = {
      description = "Dump the Rakazo PostgreSQL database";
      requires = ["rakazo.service"];
      after = ["rakazo.service"];
      startAt = "*-*-* 02:00:00";
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
      };
      script = ''
        ${compose} exec -T postgres pg_dump -U rakazo -Fc rakazo > /var/lib/rakazo/backups/database.dump.tmp
        mv /var/lib/rakazo/backups/database.dump.tmp /var/lib/rakazo/backups/database.dump
      '';
    };
    systemd.timers.rakazo-database-backup.timerConfig.Persistent = true;
    system.stateVersion = "26.05";
  };
}
