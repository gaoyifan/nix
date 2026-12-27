{
  config,
  inputs,
  lib,
  ...
}: {
  imports = [inputs.findmy-history.nixosModules.default];

  services.findmy = {
    enable = true;
    sourceUrl = "http://100.64.2.80:8766/events";
    tokenFile = "/pool1/services/findmy/source.token";
    dataDir = "/pool1/services/findmy";
  };

  systemd.services.findmy = {
    wantedBy = lib.mkForce ["el2-services.target"];
    requires = ["zfs-unlock-mount.service"];
    after = ["zfs-unlock-mount.service"];
  };

  services.tailscale.serve.services.findmy = {
    inherit (config.services.acmeCertificates) certificate;
    tlsEndpoints."tcp:443" = "http://127.0.0.1:8787";
  };
}
