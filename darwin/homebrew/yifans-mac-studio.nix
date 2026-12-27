let
  defaultHomebrew = import ./default.nix;
in
  defaultHomebrew
  // {
    casks =
      defaultHomebrew.casks
      ++ [
        "blender"
        "flutter"
        "handbrake-app" # Video transcoder
        "kicad" # Electronics design automation
        "lm-studio" # Local LLM runner
        "orbstack" # Docker/Linux VM alternative
        "wechat" # Required by wechat-sync
      ];
  }
