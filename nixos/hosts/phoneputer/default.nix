{
  config,
  inputs,
  lib,
  overlay,
  pkgs,
  ...
}: let
  inherit (import ../../common/ssh-keys.nix) sshKeys;
  mobileNixos = inputs.phoneputer.inputs.mobile-nixos;
  kernel = config.mobile.boot.stage-1.kernel.pkgs.callPackage (mobileNixos + "/devices/families/sdm845-mainline/kernel") {};
in {
  imports = [./selkies.nix];
  # The upstream 720p ceiling works around undersized capture buffers.
  disabledModules = [(mobileNixos + "/devices/oneplus-enchilada/video-codec.nix")];

  mobile.boot.stage-1.kernel.package = lib.mkForce (kernel.overrideAttrs (old: {
    patches = old.patches ++ [./venus-capture-buffers.patch ./venus-runtime-pm.patch];
  }));

  zramSwap.enable = true;

  programs = {
    nh.flake = lib.mkForce "/home/nix/nix";
    zsh.enable = true;
  };

  users.users = {
    nix.openssh.authorizedKeys.keys = sshKeys;
    yifan = {
      isNormalUser = true;
      shell = pkgs.zsh;
      linger = true;
      openssh.authorizedKeys.keys = sshKeys;
    };
  };

  services.displayManager.autoLogin = {
    enable = true;
    user = "nix";
  };

  security.sudo.extraRules = [
    {
      users = ["nix" "yifan"];
      commands = [
        {
          command = "ALL";
          options = ["SETENV" "NOPASSWD"];
        }
      ];
    }
  ];

  home-manager = {
    extraSpecialArgs = {inherit inputs;};
    users.yifan = {
      imports = [../../../home-manager];
      _module.args.pkgs = lib.mkForce (pkgs.extend overlay);
      stylix.enable = false;
    };
  };
}
