{pkgs}:
pkgs.buildGoModule {
  pname = "incus-login";
  version = "0-unstable-2026-12-31";
  src = pkgs.fetchFromGitHub {
    owner = "gaoyifan";
    repo = "incus-login";
    rev = "203cd26927300e31b11c5241380423253832b71b";
    hash = "sha256-6Pb7xzdT05ito6t3pHACyJw93JQadE3ae9N+Fgq/Xcs=";
  };
  vendorHash = "sha256-cth6J/nit1gXM9s2E4cjUReZ4CP13HTEJy9vnL0CVMU=";
  env.CGO_ENABLED = 0;
  ldflags = ["-s" "-w"];
}
