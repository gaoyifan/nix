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
  rootfs = config.mobile.generatedFilesystems.rootfs;
  compression = "zstd:3";
in {
  imports = [./selkies.nix];
  # The upstream 720p ceiling works around undersized capture buffers.
  disabledModules = [(mobileNixos + "/devices/oneplus-enchilada/video-codec.nix")];

  mobile.boot.stage-1.kernel = {
    package = lib.mkForce (kernel.overrideAttrs (old: {
      patches = old.patches ++ [./venus-capture-buffers.patch ./venus-runtime-pm.patch];
    }));
    modular = true;
    modules = ["btrfs"];
  };

  mobile.generatedFilesystems.rootfs = lib.mkDefault {
    filesystem = lib.mkForce "btrfs";
    nativeBuildInputs = [pkgs.buildPackages.util-linux];
    buildPhases.copyPhase = lib.mkForce ''
      # mkfs.btrfs copies ownership from the staging tree.
      unshare --map-root-user mkfs.btrfs --rootdir . --compress ${compression} --shrink \
        --label ${lib.escapeShellArg rootfs.label} "$img"
    '';
  };

  boot.growPartition = false;
  fileSystems."/" = {
    device = "/dev/disk/by-label/${rootfs.label}";
    fsType = rootfs.filesystem;
    # The Android userdata partition already fills the disk. Grow Btrfs after mounting it.
    options = ["compress=${compression}" "x-systemd.growfs"];
  };

  zramSwap.enable = true;

  programs = {
    nh.flake = lib.mkForce "/home/nix/nix";
    nixvim.plugins.lazygit.enable = lib.mkForce false;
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
    users.nix = {
      home.packages = lib.mkForce [];
      programs.brave.enable = lib.mkForce false;
      programs.ghostty.enable = lib.mkForce false;
    };
    users.yifan = {
      imports = [../../../home-manager];
      _module.args.pkgs = lib.mkForce (pkgs.extend overlay);
      stylix.enable = false;
    };
  };
}
