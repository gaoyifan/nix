"""Flatten GreenBubbles acquisition snapshots into a stable Mutagen send tree."""

import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import tomllib


def database_root():
    config = Path.home() / ".greenbubbles/config.toml"
    if config.exists():
        root = tomllib.loads(config.read_text()).get("source", {}).get("root")
        if root:
            return Path(root)
    accounts = json.loads(subprocess.check_output(["greenbubbles-discover", "accounts", "--include-paths"]))
    if len(accounts) != 1:
        sys.exit("Expected one WeChat account. Set source.root in ~/.greenbubbles/config.toml.")
    return Path(accounts[0]["databaseRoot"]["path"])


def stage(snapshot, manifest, outbox, account, previous):
    # Each incremental manifest inventories the entire account. Only selected
    # sets have payloads. SQLite rebuilds the machine-local SHM on el2.
    files = {}
    for group in manifest["acquisition"]["sourceSets"]:
        for item in group["files"]:
            if item["role"] != "sharedMemory":
                name = group["logicalPath"] + ("-wal" if item["role"] == "writeAheadLog" else "")
                files[name] = item["contentSHA256"]
    if not any(name.startswith("message/message_") and name.endswith(".db") for name in files):
        sys.exit("No WeChat message database in snapshot. Keeping previous copy.")

    for entry in manifest["entries"]:
        name = entry["logicalPath"]
        if name in files and files[name] != previous.get(name):
            target = outbox / name
            target.parent.mkdir(parents=True, exist_ok=True)
            (snapshot / entry["relativePath"]).replace(target)
    for path in outbox.rglob("*"):
        if path.is_file() and path != outbox / "manifest.json" and str(path.relative_to(outbox)) not in files:
            path.unlink()

    if files != previous:
        # Never send the discovery manifest (which includes private account metadata).
        marker = snapshot / "transfer.json"
        marker.write_text(json.dumps({"account": account, "files": files}, sort_keys=True))
        marker.replace(outbox / "manifest.json")
        print(f"Staged {len(files)} files", flush=True)
    return files


def capture(root, state):
    outbox = state / "outbox"
    baseline = state / "previous.json"
    command = ["greenbubbles-discover", "snapshot", "--root", str(root), "--reconciliation-window-seconds", "1"]
    previous = {}
    # macOS directory notifications can miss writes to an already open WAL.
    # Compare metadata only. Record the state *before* snapshotting so a write
    # during a capture always causes another pass.
    last = None
    while True:
        inventory = {}
        for path in root.rglob("*"):
            if path.name.removesuffix("-wal").lower().endswith((".db", ".sqlite", ".sqlite3")):
                try:
                    info = path.lstat()
                except FileNotFoundError:
                    continue
                inventory[path] = (info.st_ino, info.st_size, info.st_mtime_ns)
        if inventory != last:
            with tempfile.TemporaryDirectory(dir=state) as work:
                args = [*command, "--snapshot-base", work]
                if previous:
                    args += ["--previous-manifest", str(baseline)]
                result = subprocess.run(args, stdout=subprocess.PIPE)
                if not result.returncode:
                    report = json.loads(result.stdout)
                    snapshot = Path(report["snapshotDirectory"])
                    previous = stage(snapshot, report["manifest"], outbox, root.parent.name, previous)
                    (snapshot / "manifest.json").replace(baseline)
                    last = inventory
        time.sleep(0.5)


if __name__ == "__main__":
    os.umask(0o077)
    source = database_root()
    if source.name != "db_storage" or not source.is_dir() or source.is_symlink():
        sys.exit("Expected a readable WeChat db_storage directory")
    state = Path.home() / ".local/state/wechat-sync"
    outbox = state / "outbox"
    outbox.mkdir(parents=True, exist_ok=True)
    with (state / "capture.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        sessions = subprocess.check_output(
            ["mutagen", "sync", "list", "--label-selector", "service=wechat-studio", "--template", "{{len .}}"]
        )
        if sessions.strip() == b"0":
            subprocess.run(
                [
                    "mutagen",
                    "sync",
                    "create",
                    "--name=wechat-studio",
                    "--label=service=wechat-studio",
                    "--no-global-configuration",
                    "--mode=one-way-replica",
                    "--compression=none",
                    "--scan-mode=accelerated",
                    "--watch-mode=portable",
                    "--symlink-mode=ignore",
                    "--default-directory-mode=0700",
                    "--default-file-mode=0600",
                    outbox,
                    sys.argv[1],
                ],
                check=True,
            )
        capture(source, state)
