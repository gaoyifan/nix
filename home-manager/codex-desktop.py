"""Install ChatGPT's Computer Use plugin in the separate Codex CLI home."""

import json
import os
import shutil
import sys
import tomllib
from pathlib import Path

linux = sys.platform == "linux"
resources = (
    Path(os.environ.get("CHATGPT_RESOURCES") or "/usr/lib/chatgpt/resources")
    if linux
    else Path("/Applications/ChatGPT.app/Contents/Resources")
)
plugin = resources / "plugins/openai-bundled/plugins/unified-computer-use"
if not plugin.is_dir():
    sys.exit()

cache = Path("plugins/cache/openai-bundled/unified-computer-use")
desktop = Path.home() / ".codex"

# Only the macOS MCP worker runs without arguments.
if len(sys.argv) == 1:
    with (desktop / "config.toml").open("rb") as stream:
        config = tomllib.load(stream)
    node = config.get("mcp_servers", {}).get("node_repl")
    plugin_config = config.get("plugins", {}).get("unified-computer-use@openai-bundled", {})
    if not node or not node.get("enabled", True) or not plugin_config.get("enabled"):
        raise SystemExit("Enable Computer Use in ChatGPT Desktop settings first.")

    # macOS uses the per-user manifest, but the CLI needs the standalone Node command.
    version = node["env"]["BROWSER_USE_CODEX_APP_VERSION"]
    cua = json.loads((desktop / cache / version / ".mcp.json").read_text())["mcpServers"]["cua_repl"]
    if not cua["enabled"]:
        raise SystemExit("Computer Use is disabled in ChatGPT Desktop.")
    os.execve(node["command"], [node["command"], *node["args"]], os.environ | cua["env"])

home = Path(sys.argv[1])
target = home / cache / "local"
if (home / cache).is_symlink() or home.resolve() == desktop.resolve():
    raise SystemExit("The CLI plugin cache must be separate from ChatGPT Desktop.")

# Keep the shipped tool policy and cleanup hooks. Only the transport is local.
manifest = json.loads((plugin / ".mcp.json").read_text())
server = manifest["mcpServers"]["cua_repl"]
if linux:
    runtime = resources / "cua_node"
    modules = runtime / "lib/node_modules"
    metadata = json.loads((resources / "linux-package-metadata.json").read_text())
    server.update(
        command=str(runtime / "bin/node"),
        args=[str(modules / "@oai/cua-repl/bin/cua-repl.mjs")],
        env_vars=["DISPLAY", "XAUTHORITY", "DBUS_SESSION_BUS_ADDRESS", "XDG_RUNTIME_DIR"],
        env={
            "CODEX_CLI_PATH": str(resources / "codex"),
            "CUA_REPL_ENABLED_SURFACES": "browser,computer",
            "CUA_REPL_NODE_REPL_PATH": str(runtime / "bin/node_repl"),
            "NODE_REPL_NODE_PATH": str(runtime / "bin/node"),
            "NODE_REPL_NODE_MODULE_DIRS": str(modules),
            "NODE_REPL_TRUSTED_CODE_PATHS": str(modules),
            "BROWSER_USE_AVAILABLE_BACKENDS": "chrome",
            "BROWSER_USE_CODEX_APP_BUILD_FLAVOR": metadata["codexBuildFlavor"],
            "BROWSER_USE_CODEX_APP_VERSION": metadata["version"],
        },
    )
else:
    server.update(command=sys.executable, args=[__file__])

server["enabled"] = True
shutil.copytree(plugin / ".codex-plugin", target / ".codex-plugin", dirs_exist_ok=True)
(target / ".mcp.json").write_text(json.dumps(manifest))
