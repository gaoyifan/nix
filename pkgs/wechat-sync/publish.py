"""Publish only complete, verified generations of the encrypted WeChat files."""

import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import sys
import tempfile
import time


def publish(inbox, store):
    marker = inbox / "manifest.json"
    if not marker.is_file():
        return False
    raw = marker.read_bytes()
    current = store / "current"
    old_marker = current / "manifest.json"
    previous = {}
    if old_marker.exists():
        old = old_marker.read_bytes()
        if old == raw:
            return False
        previous = json.loads(old)

    transfer = json.loads(raw)
    account = transfer["account"]
    files = transfer["files"]
    if not account or account in (".", "..") or "/" in account or account != previous.get("account", account):
        raise ValueError("Invalid or changed WeChat account")
    if not any(name.startswith("message/message_") and name.endswith(".db") for name in files):
        raise ValueError("Missing WeChat message database")

    # Mutagen can deliver the marker before, between or after the files.
    # Keep verified files across retries when a large initial sync is incomplete.
    pending = store / "pending"
    pending.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=store) as tmp:
        root = Path(tmp) / account
        for name, digest in files.items():
            path = Path(name)
            if (
                path.is_absolute()
                or ".." in path.parts
                or not path.name.removesuffix("-wal").lower().endswith((".db", ".sqlite", ".sqlite3"))
                or not re.fullmatch("[a-f0-9]{64}", digest)
            ):
                raise ValueError("Invalid database path")
            target = root / "db_storage" / path
            target.parent.mkdir(parents=True, exist_ok=True)
            if previous.get("files", {}).get(name) == digest:
                os.link(current / "db_storage" / path, target)
                continue
            source = inbox / path
            if source.resolve() != source or not source.is_file():
                return False
            cached = pending / digest
            if not cached.exists():
                with source.open("rb") as stream, target.open("xb") as output:
                    checksum = hashlib.sha256()
                    while block := stream.read(1024 * 1024):
                        checksum.update(block)
                        output.write(block)
                if checksum.hexdigest() != digest:
                    return False
                target.chmod(0o400)
                target.replace(cached)
            os.link(cached, target)

        if marker.read_bytes() != raw:
            return False
        (root / "manifest.json").write_bytes(raw)
        generation = store / ("gen-" + Path(tmp).name)
        generation.mkdir()
        root.rename(generation / account)
        # Keep the account name immediately above db_storage for sender attribution.
        link = Path(tmp) / "next"
        link.symlink_to(Path(generation.name) / account)
        if previous:
            # Readers resolve current to a real path on open. Give the retiring
            # directory a grace period measured from the switch, not its creation.
            os.utime(current.resolve().parent)
        link.replace(current)
    shutil.rmtree(pending)
    for path in store.glob("gen-*"):
        if path != generation and time.time() - path.stat().st_mtime > 60:
            shutil.rmtree(path)
    print(f"Published {len(files)} files", flush=True)
    return True


if __name__ == "__main__":
    os.umask(0o077)
    while True:
        try:
            publish(Path(sys.argv[1]), Path(sys.argv[2]))
        except FileNotFoundError:
            # A Mutagen replacement raced the read.
            pass
        time.sleep(0.5)
