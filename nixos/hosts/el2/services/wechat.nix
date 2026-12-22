{
  config,
  lib,
  pkgs,
  username,
  ...
}: let
  inbox = "/pool1/services/mutagen-sync/data/wechat-studio";
  store = "/pool1/services/wechat";
  settingsDir = "${config.users.users.${username}.home}/.greenbubbles";
in {
  # GreenBubbles requires private, user-owned files and rejects symlinks.
  systemd.tmpfiles.rules = [
    "d ${settingsDir} 0700 ${username} users -"
    ''f ${settingsDir}/config.toml 0600 ${username} users - [source]\nroot = "${store}/current/db_storage"\n''
  ];

  systemd.services.wechat-publish = {
    description = "Verify and publish Mac Studio WeChat snapshots";
    wantedBy = ["el2-services.target"];
    requires = ["zfs-unlock-mount.service"];
    after = ["zfs-unlock-mount.service"];
    serviceConfig = {
      User = username;
      UMask = "0077";
      ExecStartPre = "+${pkgs.coreutils}/bin/install -d -m 0700 -o ${username} -g users ${store}";
      ExecStart = "${lib.getExe pkgs.python3} ${../../../../pkgs/wechat-sync/publish.py} ${inbox} ${store}";
      Restart = "on-failure";
      RestartSec = 10;
      ProtectHome = true;
      NoNewPrivileges = true;
    };
  };
}
