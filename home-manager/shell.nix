{
  config,
  pkgs,
  lib,
  ...
}: let
  hasAtuinSecrets = config.services.secrets.atuin.available;
  isDarwin = pkgs.stdenv.isDarwin;
  isLinux = pkgs.stdenv.isLinux;
  atuinPackage =
    if hasAtuinSecrets
    then
      pkgs.writeShellApplication {
        name = "atuin";
        text = ''
          key_path=${lib.escapeShellArg config.services.secrets.atuin.keyFile}
          if [ ! -s "$key_path" ]; then
            echo "Atuin encryption key is unavailable; refusing to generate a replacement key." >&2
            exit 1
          fi

          exec ${lib.getExe pkgs.atuin} "$@"
        '';
      }
    else pkgs.atuin;
  cliApps = import ../cli-apps.nix {inherit lib;};
  dynamicCli = cliApps.mkHomeManager pkgs;
  # AgentReach copies Codex auth and config before it launches codex, so it
  # must see the same default CODEX_HOME as the codex wrapper.
  codexHomeWrappers = lib.listToAttrs (map (name: let
    path = "${dynamicCli.relBinDir}/${name}";
  in
    lib.nameValuePair path {
      source = pkgs.writeShellScript name ''
        if [[ ! -v CODEX_HOME ]]; then
          export CODEX_HOME=${lib.escapeShellArg "${config.home.homeDirectory}/.syncd-dotfiles/.codex"}
        fi
        exec ${dynamicCli.wrapperFiles.${path}.source} "$@"
      '';
    }) ["codex" "codex-reindex" "reach"]);
  zsh-codex-mode = pkgs.fetchFromGitHub {
    owner = "gaoyifan";
    repo = "zsh-codex-mode";
    rev = "22d620d6b0c366497ed25d0a2021dd9252736962";
    hash = "sha256-K/FqZSKOx5llsdzC5eI6nwLJZB99t6yDmSQGnQse/74=";
  };
  iterm2-shell-integration = pkgs.applyPatches {
    name = "iterm2-shell-integration";
    src = pkgs.fetchFromGitHub {
      owner = "gnachman";
      repo = "iTerm2-shell-integration";
      rev = "16a37c5f59243a68cd662a8cb70497cbcfaa10b2";
      hash = "sha256-vxGOr4jTAI0w4Y9Gz/1iEGT2YIq76DJiYIQ+vl4M7qA=";
    };
    postPatch = ''
      substituteInPlace utilities/it2dl \
        --replace-fail '#!/bin/bash' \
        '#!${lib.getExe pkgs.bashNonInteractive}'
    '';
  };
  atuinLoginScript = pkgs.writeShellScript "atuin-login" ''
    ${lib.optionalString isDarwin ''
      for _ in $(${pkgs.coreutils}/bin/seq 30); do
        if [ -f "${config.services.secrets.atuin.passwordFile}" ] \
          && [ -f "${config.services.secrets.atuin.keyFile}" ]; then
          break
        fi
        ${pkgs.coreutils}/bin/sleep 1
      done
    ''}

    if [ -f "${config.services.secrets.atuin.passwordFile}" ] \
      && [ -f "${config.services.secrets.atuin.keyFile}" ]; then
      if ! ${lib.getExe atuinPackage} status 2>/dev/null | grep -q "Username: ${config.home.username}"; then
        echo "Atuin not logged in. Attempting automated login..."
        ${pkgs.coreutils}/bin/timeout 10s ${lib.getExe atuinPackage} login -u ${config.home.username} \
          -p "$(${pkgs.coreutils}/bin/cat "${config.services.secrets.atuin.passwordFile}")" \
          -k "$(${pkgs.coreutils}/bin/cat "${config.services.secrets.atuin.keyFile}")" \
          || echo "Atuin login failed (non-blocking)"
      else
        echo "Atuin is already logged in."
      fi
    fi
  '';
in {
  # The home.packages option allows you to install Nix packages into your
  # environment.
  home.packages = with pkgs; [
    # Zsh completions
    dynamicCli.completions
    zsh-completions
    jq
  ];

  home.file =
    dynamicCli.wrapperFiles
    // lib.optionalAttrs config.services.mutagen.dotfileSync.enable codexHomeWrappers;

  home.activation.codexComputerUse = lib.mkIf config.services.mutagen.dotfileSync.enable (
    lib.hm.dag.entryAfter ["linkGeneration" "mutagenDotfileSync"] ''
      run ${pkgs.python3.interpreter} ${./codex-desktop.py} "$HOME/.syncd-dotfiles/.codex"
    ''
  );

  programs.powerline-go.enable = true;

  programs.atuin = {
    enable = true;
    package = atuinPackage;
    forceOverwriteSettings = true;
    settings =
      {
        workspaces = true;
        inline_height = 9;
        enter_accept = true;
      }
      // lib.optionalAttrs hasAtuinSecrets {
        sync_address = "http://atuin-server.ts.gaof.net";
        auto_sync = true;
        sync_frequency = "5m";
        sync = {
          records = true;
        };
      };
    # zsh-vi-mode initializes vi keymaps lazily and runs `bindkey -v`, which can
    # clobber bindings set by atuin's default zsh integration. We initialize atuin
    # via zsh-vi-mode's `after_init` hook instead (see `programs.zsh.initContent`).
    enableZshIntegration = false;
  };

  # Atuin Login Automation (failures are non-blocking to avoid breaking deployment)
  systemd.user.services.atuin-login = lib.mkIf (hasAtuinSecrets && isLinux) {
    Unit = {
      Description = "Log in to Atuin after agenix mounts credentials";
      Wants = ["agenix.service"];
      After = ["agenix.service"];
      X-Restart-Triggers = [
        "${config.age.secrets."atuin-key".file}"
        "${config.age.secrets."atuin-password".file}"
      ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = atuinLoginScript;
    };
    Install.WantedBy = ["default.target"];
  };

  launchd.agents.atuin-login = lib.mkIf (hasAtuinSecrets && isDarwin) {
    enable = true;
    config = {
      ProgramArguments = ["${atuinLoginScript}"];
      RunAtLoad = true;
      KeepAlive = {SuccessfulExit = false;};
      ProcessType = "Background";
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    stdlib = ''
      layout_uv() {
          if [[ -d ".venv" ]]; then
              VIRTUAL_ENV="$(pwd)/.venv"
          fi

          if [[ -z $VIRTUAL_ENV || ! -d $VIRTUAL_ENV ]]; then
              log_status "No virtual environment exists. Executing \`uv venv\` to create one."
              uv venv
              VIRTUAL_ENV="$(pwd)/.venv"
          fi

          if [ -d ".venv/bin" ]; then
              PATH_add .venv/bin
          elif [ -d ".venv/Scripts" ]; then
              PATH_add .venv/Scripts
          fi
          export UV_ACTIVE=1  # or VENV_ACTIVE=1
          export VIRTUAL_ENV
      }
    '';
  };

  programs.zoxide.enable = true;

  programs.tmux = {
    enable = true;
    mouse = true;
    historyLimit = 10000;
    terminal = "xterm-256color";
    extraConfig = ''
      set -g extended-keys on
      set -g extended-keys-format csi-u
      set -as terminal-features ",xterm-256color:RGB"
      set -g window-status-current-style ""
      set -g status-right "#{?window_bigger,[#{window_offset_x},#{window_offset_y}],}"
      set -g set-titles on
      set -g set-titles-string "(T) #{pane_title}"
      set -g window-status-format "#[fg=white,bold]#I.#[default]#{=16:pane_title}#F"
      set -g window-status-current-format "#[fg=white,bold]#I.#[default,bg=white]#{=16:pane_title}#[default]#F"

      # iTerm2 requests capture-pane -P for each pane it restores. Report the
      # server host only for local shells and Codex, leaving nested SSH alone.
      %if "#{==:#{b:socket_path},lazyssh}"
        set-hook -g after-capture-pane {
          if-shell -F '#{&&:#{client_control_mode},#{hook_flag_P}}' {
            if-shell -F '#{m/r:^(zsh|codex)$,#{pane_current_command}}' {
              run-shell -b 'printf "\033]1337;RemoteHost=%s@%s\007" #{q:user} #{q:host} > #{q:pane_tty}'
            }
          }
        }
      %endif
    '';
  };

  # Zsh Configuration
  programs.zsh = {
    enable = true;
    autosuggestion = {
      enable = true;
      strategy = [
        "match_prev_cmd"
        "completion"
      ];
    };

    # History configuration
    history = {
      size = 120000;
      save = 100000;
      expireDuplicatesFirst = true;
      ignoreDups = true;
      share = true; # This implies INC_APPEND_HISTORY usually
    };

    syntaxHighlighting.enable = true;
    localVariables.ZSH_CODEX_MODE_MCP = "disabled";

    plugins = [
      {
        name = "zsh-codex-mode";
        src = zsh-codex-mode;
        file = "zsh-codex-mode.plugin.zsh";
      }
      {
        name = "vi-mode";
        src = pkgs.zsh-vi-mode;
        file = "share/zsh-vi-mode/zsh-vi-mode.plugin.zsh";
      }
    ];

    oh-my-zsh = {
      enable = true;
      custom = "${./zsh-custom}";

      plugins = [
        # Official plugins
        "git"
        "sudo"
        "tmux"
        "copyfile"
        "copypath"
        "dotenv"
        # Custom plugins
        "alias"
        "atuin-context-history"
        "docker-extras"
        "ip"
        "keybind"
        "package-manager"
      ];
    };

    envExtra = ''
      # Enable Homebrew (only if not already in PATH to preserve direnv precedence in subshells)
      if [ -e /opt/homebrew/bin/brew ] && [[ ":$PATH:" != *":/opt/homebrew/bin:"* ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
      elif [ -e /home/linuxbrew/.linuxbrew/bin/brew ] && [[ ":$PATH:" != *":/home/linuxbrew/.linuxbrew/bin:"* ]]; then
        eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
      fi

      # Keep lazy wrappers behind regular user and platform paths so existing
      # same-name tools win by normal PATH lookup.
      if [[ ":$PATH:" != *":${config.home.homeDirectory}/${dynamicCli.relBinDir}:"* ]]; then
        export PATH="''${PATH:+$PATH:}${config.home.homeDirectory}/${dynamicCli.relBinDir}"
      fi

      ${lib.optionalString isDarwin ''
        # iTerm2 looks up the upload agent with zsh -c, which skips .zprofile.
        case "''${SSH_AUTH_SOCK:-}" in
          /private/tmp/com.apple.launchd.*/Listeners|/var/run/com.apple.launchd.*/Listeners)
            export SSH_AUTH_SOCK="$HOME/.ssh/agent.sock"
            ;;
        esac
      ''}
    '';

    profileExtra = ''
      export SSH_AUTH_SOCK="''${SSH_AUTH_SOCK:-$HOME/.ssh/agent.sock}"
    '';

    initContent = pkgs.lib.mkMerge [
      (pkgs.lib.mkBefore ''
        ${lib.optionalString pkgs.stdenv.isDarwin ''
          # Keep the prompt hostname independent of DHCP and reverse DNS.
          HOST="$(/usr/sbin/scutil --get LocalHostName 2>/dev/null || hostname -s)"
        ''}

        # Nix single-user mode on Linux
        if [ -e ~/.nix-profile/etc/profile.d/nix.sh ]; then
          source ~/.nix-profile/etc/profile.d/nix.sh
        fi
      '')
      (pkgs.lib.mkAfter ''
        # Initialize atuin after zsh-vi-mode creates its keymaps. Keep atuin's
        # Ctrl-R integration, but reserve Up/Down for contextual inline history.
        typeset -ga zvm_after_init_commands
        zvm_after_init_commands+=('eval "$(atuin init zsh --disable-up-arrow)"')
        zvm_after_init_commands+=('_atuin_context_history_install')
      '')
      (pkgs.lib.mkAfter ''
        # iTerm2 Shell Integration
        if [[ "$TERM_PROGRAM" == "iTerm.app" || "$TMUX" == *lazyssh* || ( -z "$TERM_PROGRAM" && ${iterm2-shell-integration}/utilities/it2check ) ]]; then
            source ${iterm2-shell-integration}/shell_integration/zsh
            path+=(${iterm2-shell-integration}/utilities)
        fi
      '')
    ];
  };

  # Extend session variables
  home.sessionVariables = {
    # oh-my-zsh settings
    COMPLETION_WAITING_DOTS = "true";

    # Autosuggestion tweaks
    ZSH_AUTOSUGGEST_USE_ASYNC = "true";
    ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE = "20";
    ZSH_AUTOSUGGEST_MANUAL_REBIND = "true";
    KEYTIMEOUT = "1";
  };
}
