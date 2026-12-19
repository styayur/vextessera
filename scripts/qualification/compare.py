# SPDX-License-Identifier: AGPL-3.0-only
"""Read the exact business fields left by the real application, without changing SQLite."""
import json
import sqlite3
import sys
from pathlib import Path

db, fixture = map(Path, sys.argv[1:])
expected = json.loads(fixture.read_text(encoding="utf8"))["records"]
with sqlite3.connect(db.resolve().as_uri() + "?mode=ro", uri=True) as connection:
    connection.row_factory = sqlite3.Row
    actual = {
        "favorites": [
            {"result": json.loads(row["result_json"]), "created_at": row["created_at"]}
            for row in connection.execute("SELECT * FROM favorites ORDER BY created_at DESC")
        ],
        "history": [dict(row) for row in connection.execute("SELECT * FROM history ORDER BY created_at DESC, id DESC")],
    }
    if expected != actual:
        raise ValueError("SQLite differs from IPC snapshot")
    if connection.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
        raise ValueError("SQLite integrity check failed")
    print("Verified every stored field and SQLite integrity", db.name, sqlite3.sqlite_version)
