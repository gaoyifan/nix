import argparse
import os
import signal
import sqlite3
import sys
from pathlib import Path

signal.signal(signal.SIGPIPE, signal.SIG_DFL)
parser = argparse.ArgumentParser(
    prog="codex-sessions",
    description="List active Codex sessions across accounts in the current directory, newest first.",
    epilog="Resume a session with codex resume <ID>.",
)
parser.add_argument("--version", action="version", version="%(prog)s 1")
parser.add_argument("-n", "--limit", type=int, default=-1, help="show only the N most recently updated sessions")
parser.add_argument("--include-side-chats", action="store_true", help="also list attached side chats")
args = parser.parse_args()

home = os.environ.get("CODEX_HOME", Path.home() / ".codex")
db = Path(os.environ.get("CODEX_SQLITE_HOME", home)).resolve() / "state_5.sqlite"
try:
    conn = sqlite3.connect(f"{db.as_uri()}?mode=ro", uri=True)
    rows = conn.execute(
        """
        SELECT id, datetime(updated_at, 'unixepoch', 'localtime'),
               coalesce(nullif(name, ''), title), attached_thread_parent_id
        FROM threads
        WHERE cwd = ? AND archived = 0 AND source IN ('cli', 'vscode')
          AND (attached_thread_parent_id IS NULL OR ?)
        ORDER BY updated_at_ms DESC, id DESC
        LIMIT ?
        """,
        (os.getcwd(), args.include_side_chats, args.limit),
    )
    for session_id, updated, title, parent in rows:
        label = "[side] " if parent else ""
        print(f"{session_id}  {updated}  {label}{' '.join(title.split())[:100]}")
except sqlite3.Error as error:
    sys.exit(f"codex-sessions: {db}: {error}")
