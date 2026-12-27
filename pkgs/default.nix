{
  inputs,
  pkgs,
}:
rec {
  agenix = inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default;
  lazyssh = import ./lazyssh.nix {inherit pkgs;};
  nix-output-monitor = import ./nix-output-monitor.nix {inherit pkgs;};
  restic = import ./restic.nix {inherit pkgs;};
  mcat = import ./mcat.nix {inherit pkgs;};
  agy = import ./antigravity-cli.nix {inherit pkgs;};
  copilot-cli = import ./copilot-cli.nix {inherit pkgs;};
  claude-code = import ./claude-code.nix {inherit pkgs;};
  codex = import ./codex.nix {inherit pkgs;};
  codex-reindex = import ./codex-reindex.nix {
    inherit pkgs codex;
  };
  codex-usage = import ./codex-usage.nix {inherit pkgs;};
  cursor-cli = import ./cursor-cli.nix {inherit pkgs;};
  pi-coding-agent = import ./pi-coding-agent.nix {inherit pkgs;};
  nft-geo-sets = import ./nft-geo-sets.nix {inherit pkgs inputs;};
  playwright-cli = import ./playwright-cli.nix {inherit pkgs;};
  loft = inputs.loft.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
    buildInputs = old.buildInputs ++ [pkgs.sqlite pkgs.zstd];
  });
  pve-edk2-firmware-ovmf = import ./pve-edk2-firmware-ovmf.nix {inherit pkgs;};
  tssh = import ./tssh.nix {inherit pkgs;};
  tmate = import ./tmate.nix {inherit pkgs;};
  htop = import ./htop.nix {inherit pkgs;};
  inetutils-minimal = import ./inetutils-minimal.nix {inherit pkgs;};
  tailscale = import ./tailscale.nix {inherit pkgs;};
  telegram-bot-api = import ./telegram-bot-api.nix {inherit pkgs;};
  qwen3-8-27b-awq-int4 = import ./qwen3-8-27b-awq-int4.nix {inherit pkgs;};
  whisper-large-v3-turbo = import ./whisper-large-v3-turbo.nix {inherit pkgs;};
  lark-cli = import ./lark-cli.nix {inherit inputs pkgs;};
  node-docx = import ./node-docx.nix {inherit pkgs;};
  agent-browser = import ./agent-browser.nix {inherit pkgs;};
  agentreach = import ./agentreach.nix {inherit pkgs;};
  honcho-ai = pkgs.callPackage ./honcho-ai.nix {};
  honcho-plugin = import ./honcho-plugin.nix {inherit pkgs;};
}
// pkgs.lib.optionalAttrs pkgs.stdenv.isLinux {
  headscale-release = pkgs.callPackage ./headscale-release.nix {};
  orcad = pkgs.callPackage ./orcad.nix {};
  x11vnc-utf8 = import ./x11vnc-utf8.nix {inherit pkgs;};
  selkies = import ./selkies.nix {inherit pkgs;};
  bitmagnet = import ./bitmagnet.nix {inherit pkgs;};
  dnsmonster = import ./dnsmonster.nix {inherit pkgs;};
  jip = import ./jip.nix {inherit pkgs;};
  lightningstream = import ./lightningstream.nix {inherit pkgs;};
  ns-wg-healthcheck = import ./ns-wg-healthcheck.nix {inherit pkgs;};
  nylon = import ./nylon.nix {inherit pkgs;};
  nylon-health-runner = import ./nylon-health-runner.nix {inherit pkgs;};
  nylon-powerdns-reconcile = import ./nylon-powerdns-reconcile.nix {inherit pkgs;};
  powerdns-ui = import ./powerdns-ui.nix {inherit pkgs;};
  prosafe-vlan-manager = import ./prosafe-vlan-manager.nix {inherit pkgs;};
  tcp-transparent-repeater = import ./tcp-transparent-repeater.nix {inherit pkgs;};
  znapzend = import ./znapzend.nix {inherit pkgs;};
}
// pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
  blender-bin = import ./blender-bin.nix {inherit pkgs;};
}
// pkgs.lib.optionalAttrs (builtins.elem pkgs.stdenv.hostPlatform.system ["x86_64-linux" "aarch64-darwin"]) {
  greenbubbles = import ./greenbubbles.nix {inherit pkgs;};
}
// pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "aarch64-linux") {
  nanopi-r4s-uboot = import ./nanopi-r4s-uboot.nix {inherit pkgs;};
  nanopi-r5c-uboot = import ./nanopi-r5c-uboot.nix {inherit pkgs;};
}
// pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-darwin") {
  icloud-photos-export-app = import ./icloud-photos-export-app.nix {inherit pkgs;};
  osxphotos = import ./osxphotos.nix {inherit inputs pkgs;};
}
