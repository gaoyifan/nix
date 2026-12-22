{
  config,
  pkgs,
  ...
}: let
  inherit (import ../../optional/phone-headscale.nix) domain ipv4Route ipv6Route;
  inherit (config.services.headscale) address port;
  stunPort = "3478";
in {
  networking.edgeFirewall = {
    extraPublicTcpPorts = ["443"];
    extraPublicUdpPorts = [stunPort];
  };

  services.resticBackup.extraPaths = ["/var/lib/headscale"];

  services.headscale = {
    enable = true;
    package = pkgs.headscale-release;
    settings = {
      server_url = "https://${domain}";
      trusted_proxies = ["127.0.0.1/32"];
      prefixes = {
        v4 = ipv4Route;
        v6 = ipv6Route;
      };
      derp = {
        urls = [];
        auto_update_enabled = false;
        server = {
          enabled = true;
          region_id = 923;
          region_code = "ali-sg";
          region_name = "Aliyun Singapore";
          stun_listen_addr = "0.0.0.0:${stunPort}";
          inherit ((import ../../nylon/nodes/ali-sg.nix).underlays.public.endpoint) ipv4 ipv6;
        };
      };
      dns = {
        magic_dns = false;
        override_local_dns = false;
      };
      policy.path = (pkgs.formats.json {}).generate "headscale-policy.json" {
        acls = [
          {
            action = "accept";
            src = ["phone-router@"];
            dst = ["phones@:*"];
          }
        ];
      };
    };
  };

  security.acme = {
    acceptTerms = true;
    defaults.email = "ns@gaof.net";
  };

  services.nginx.virtualHosts.${domain} = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://${address}:${toString port}";
      proxyWebsockets = true;
      recommendedProxySettings = true;
      extraConfig = ''
        proxy_set_header True-Client-IP $remote_addr;
        proxy_buffering off;
        proxy_read_timeout 3600s;
      '';
    };
  };
}
