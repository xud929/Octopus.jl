"""Exercise an offline queue backup and a second, restored copy. No campaign commands."""
from contextlib import closing
from hashlib import sha256
from pathlib import Path
import sqlite3
import sys


def inspect(db):
    if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)] or db.execute(
            "PRAGMA foreign_key_check").fetchall():
        raise ValueError("damaged queue")
    version, = db.execute("PRAGMA user_version").fetchone()
    return version, sha256("\n".join(db.iterdump()).encode()).hexdigest()


def read(path):
    return closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True))


def exercise(source, folder):
    folder.mkdir(mode=0o700)
    with read(source.resolve(strict=True)) as original:
        expected = inspect(original)
        previous = source.resolve(strict=True)
        for name in ("backup", "restored"):
            target = folder / (name + ".sqlite")
            target.touch(mode=0o600, exist_ok=False)
            with read(previous) as db, closing(sqlite3.connect(target)) as out:
                db.backup(out)
            with read(target) as copy:
                if inspect(copy) != expected:
                    raise ValueError("restore differs from source")
            previous = target
        if inspect(original) != expected:
            raise ValueError("source changed during backup")
        print("Two verified copies, schema", expected[0], "inbox rows",
              original.execute("SELECT count(*) FROM inbox").fetchone()[0])


if __name__ == "__main__":
    exercise(*map(Path, sys.argv[1:]))
