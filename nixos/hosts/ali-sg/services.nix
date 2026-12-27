{...}: {
  services = {
    journald.settings.Journal.SystemMaxUse = "256M";
    nginx = {
      enable = true;
      virtualHosts = {
        default = {
          default = true;
          locations."/".return = "404";
        };
        "ts-official.yfgao.net" = {
          enableACME = true;
          forceSSL = true;
          locations."~ ^/(key|ts2021)$" = {
            proxyPass = "https://controlplane.tailscale.com";
            # /ts2021 upgrades HTTP/1.1 to the Tailscale Noise protocol.
            proxyWebsockets = true;
            extraConfig = ''
              proxy_set_header Host controlplane.tailscale.com;
              proxy_ssl_server_name on;
              proxy_ssl_verify on;
              proxy_ssl_verify_depth 3;
              proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;
              proxy_read_timeout 1h;
            '';
          };
          locations."/".return = "404";
        };
        "xuhao1.com" = {
          serverAliases = [
            "*.xuhao1.com"
            "xuhao1.space"
            "*.xuhao1.space"
            "xuhao1.me"
            "*.xuhao1.me"
            "louyu.me"
            "*.louyu.me"
            "fiona-louyu.me"
            "*.fiona-louyu.me"
          ];
          extraConfig = "client_max_body_size 256m;";
          locations."/" = {
            proxyPass = "http://100.64.2.30:80/";
            proxyWebsockets = true;
          };
        };
      };
    };
  };
}
