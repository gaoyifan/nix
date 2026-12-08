{
  inputs,
  lib,
  overlay,
  pkgs,
  ...
}: let
  inherit (import ../../common/ssh-keys.nix) sshKeys;
in {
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
