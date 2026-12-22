"""Exercise out-of-order delivery without a WeChat installation or private data."""

from contextlib import closing
import hashlib
from pathlib import Path
import shutil
import sqlite3
import tempfile
import unittest

from capture import stage
from publish import publish


class SyncTest(unittest.TestCase):
    def test_wal_and_checkpoint(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            source, outbox, inbox, store = (root / name for name in ("source", "outbox", "inbox", "store"))
            for directory in (source, outbox, inbox, store):
                directory.mkdir()
            name = "message/message_0.db"
            live = source / "message_0.db"
            db = sqlite3.connect(live)
            self.addCleanup(db.close)
            db.executescript(
                "PRAGMA journal_mode=WAL; CREATE TABLE messages(id INTEGER); PRAGMA wal_checkpoint(TRUNCATE);"
            )
            previous = {}

            def capture():
                nonlocal previous
                snapshot = root / "snapshot"
                snapshot.mkdir(exist_ok=True)
                entries, files = [], []
                for role, suffix in [("database", ""), ("writeAheadLog", "-wal"), ("sharedMemory", "-shm")]:
                    data = Path(str(live) + suffix).read_bytes()
                    (snapshot / role).write_bytes(data)
                    entries.append({"logicalPath": name + suffix, "relativePath": role, "role": role})
                    files.append({"role": role, "contentSHA256": hashlib.sha256(data).hexdigest()})
                manifest = {"entries": entries, "acquisition": {"sourceSets": [{"logicalPath": name, "files": files}]}}
                previous = stage(snapshot, manifest, outbox, "wxid_fixture", previous)

            def count():
                path = (store / "current/db_storage" / name).resolve()
                with closing(sqlite3.connect(f"file:{path}?mode=ro", uri=True)) as query:
                    return query.execute("SELECT count(*) FROM messages").fetchone()[0]

            capture()
            self.assertFalse((outbox / (name + "-shm")).exists())
            shutil.copytree(outbox, inbox, dirs_exist_ok=True)
            self.assertTrue(publish(inbox, store))
            self.assertEqual(count(), 0)

            db.executescript("INSERT INTO messages VALUES(1); INSERT INTO messages VALUES(2);")
            capture()
            shutil.copyfile(outbox / "manifest.json", inbox / "manifest.json")
            self.assertFalse(publish(inbox, store))
            self.assertEqual(count(), 0)
            shutil.copyfile(outbox / (name + "-wal"), inbox / (name + "-wal"))
            self.assertTrue(publish(inbox, store))
            self.assertEqual(count(), 2)

            db.executescript("INSERT INTO messages VALUES(3); PRAGMA wal_checkpoint(TRUNCATE);")
            capture()
            shutil.copyfile(outbox / name, inbox / name)
            self.assertFalse(publish(inbox, store))
            self.assertEqual(count(), 2)
            shutil.copytree(outbox, inbox, dirs_exist_ok=True)
            self.assertTrue(publish(inbox, store))
            self.assertEqual(count(), 3)
            self.assertFalse(publish(inbox, store))


if __name__ == "__main__":
    unittest.main()
