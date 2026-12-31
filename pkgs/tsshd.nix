{pkgs}:
# Match the protocol v4 server used by tssh 0.1.30.
pkgs.tsshd.overrideAttrs (final: _: {
  version = "0.1.12";
  src = pkgs.fetchFromGitHub {
    owner = "trzsz";
    repo = "tsshd";
    tag = "v${final.version}";
    hash = "sha256-xDtjxtwnDbeMOiNgbB93UfAdhRsf4GGMaIMOTdpbs0w=";
  };
  vendorHash = "sha256-SLc0tBo1OJ7NPbUO/8ZT07i+eEPg+yW8CjNidxGnOJs=";
  # Upstream included the session test fix from the 0.1.11 package.
  patches = [];
})
