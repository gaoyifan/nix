{pkgs}:
pkgs.buildGoModule {
  pname = "tssh";
  version = "0.1.30-unstable-2026-12-31";

  # lazyssh passes --tmux-integration. The fork also falls back to TCP
  # when tsshd cannot start on a destination or jump host.
  src = pkgs.fetchFromGitHub {
    owner = "gaoyifan";
    repo = "trzsz-ssh";
    rev = "5c2f9513b6493566489e3d2c97ff9ece6a67aeaa";
    hash = "sha256-kocfwY+42+VKEpRTIPXgwjy5G2zblcdWaLeIcroL38Y=";
  };

  vendorHash = "sha256-mWtrVy6noTnN3dQax5Ix+TXHGrBcRoLAE1Vnbh75O9c=";

  subPackages = ["cmd/tssh"];

  ldflags = [
    "-s"
    "-w"
  ];

  meta = {
    description = "SSH client with trzsz and UDP roaming support";
    homepage = "https://github.com/trzsz/trzsz-ssh";
    license = pkgs.lib.licenses.mit;
    mainProgram = "tssh";
    platforms = pkgs.lib.platforms.unix;
  };
}
