{pkgs}:
pkgs.writeShellScriptBin "codex-sessions" ''
  exec ${pkgs.python3.interpreter} ${./codex-sessions.py} "$@"
''
