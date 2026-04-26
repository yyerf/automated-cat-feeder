from __future__ import annotations

import re
import sqlite3
from pathlib import Path
from threading import RLock
from datetime import datetime
from typing import Iterable

TIME_RE = re.compile(r"^([01]\d|2[0-3]):([0-5]\d)$")
_WRITE_LOCK = RLock()


class DuplicateScheduleError(ValueError):
    pass


def now_local() -> datetime:
    return datetime.now().astimezone()


def iso_now() -> str:
    return now_local().isoformat(timespec="seconds")


def today_string(value: datetime | None = None) -> str:
    return (value or now_local()).date().isoformat()


def normalize_time(value: str) -> str:
    if not isinstance(value, str):
        raise ValueError("time must be a string in HH:MM format")

    candidate = value.strip()
    if not TIME_RE.match(candidate):
        raise ValueError("time must use 24-hour HH:MM format")
    return candidate


def connect(db_path: str | Path) -> sqlite3.Connection:
    conn = sqlite3.connect(str(db_path), timeout=10)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 10000")
    return conn


def init_db(db_path: str | Path) -> None:
    path = Path(db_path)
    path.parent.mkdir(parents=True, exist_ok=True)

    with _WRITE_LOCK, connect(path) as conn:
        conn.execute("PRAGMA journal_mode = WAL")
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS schedules (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                time TEXT NOT NULL UNIQUE,
                enabled INTEGER NOT NULL DEFAULT 1,
                last_run_date TEXT,
                created_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS feed_events (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                schedule_id INTEGER,
                source TEXT NOT NULL,
                performed INTEGER NOT NULL,
                success INTEGER NOT NULL,
                message TEXT NOT NULL,
                fed_at TEXT NOT NULL,
                FOREIGN KEY(schedule_id) REFERENCES schedules(id) ON DELETE SET NULL
            )
            """
        )
        conn.execute("CREATE INDEX IF NOT EXISTS idx_schedules_time ON schedules(time)")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_feed_events_fed_at ON feed_events(fed_at)")


def _schedule_from_row(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "time": row["time"],
        "enabled": bool(row["enabled"]),
        "last_run_date": row["last_run_date"],
        "created_at": row["created_at"],
    }


def _event_from_row(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "schedule_id": row["schedule_id"],
        "source": row["source"],
        "performed": bool(row["performed"]),
        "success": bool(row["success"]),
        "message": row["message"],
        "fed_at": row["fed_at"],
    }


def list_schedules(db_path: str | Path) -> list[dict]:
    with connect(db_path) as conn:
        rows = conn.execute(
            "SELECT id, time, enabled, last_run_date, created_at FROM schedules ORDER BY time"
        ).fetchall()
    return [_schedule_from_row(row) for row in rows]


def get_schedule(db_path: str | Path, schedule_id: int) -> dict | None:
    with connect(db_path) as conn:
        row = conn.execute(
            """
            SELECT id, time, enabled, last_run_date, created_at
            FROM schedules
            WHERE id = ?
            """,
            (schedule_id,),
        ).fetchone()
    return _schedule_from_row(row) if row else None


def create_schedule(db_path: str | Path, time_value: str) -> dict:
    time_value = normalize_time(time_value)

    try:
        with _WRITE_LOCK, connect(db_path) as conn:
            cursor = conn.execute(
                """
                INSERT INTO schedules (time, enabled, last_run_date, created_at)
                VALUES (?, 1, NULL, ?)
                """,
                (time_value, iso_now()),
            )
            schedule_id = cursor.lastrowid
    except sqlite3.IntegrityError as exc:
        if "UNIQUE" in str(exc).upper():
            raise DuplicateScheduleError(f"schedule already exists for {time_value}") from exc
        raise

    schedule = get_schedule(db_path, schedule_id)
    if schedule is None:
        raise RuntimeError("schedule was created but could not be loaded")
    return schedule


def delete_schedule(db_path: str | Path, schedule_id: int) -> bool:
    with _WRITE_LOCK, connect(db_path) as conn:
        cursor = conn.execute("DELETE FROM schedules WHERE id = ?", (schedule_id,))
        return cursor.rowcount > 0


def mark_schedule_ran(db_path: str | Path, schedule_id: int, run_date: str) -> None:
    with _WRITE_LOCK, connect(db_path) as conn:
        conn.execute(
            "UPDATE schedules SET last_run_date = ? WHERE id = ?",
            (run_date, schedule_id),
        )


def mark_schedules_ran(db_path: str | Path, schedule_ids: Iterable[int], run_date: str) -> int:
    ids = list(schedule_ids)
    if not ids:
        return 0

    placeholders = ",".join("?" for _ in ids)
    with _WRITE_LOCK, connect(db_path) as conn:
        cursor = conn.execute(
            f"UPDATE schedules SET last_run_date = ? WHERE id IN ({placeholders})",
            (run_date, *ids),
        )
        return cursor.rowcount


def find_missed_schedules(db_path: str | Path, current_time: datetime | None = None) -> list[dict]:
    current_time = current_time or now_local()
    today = today_string(current_time)
    hhmm = current_time.strftime("%H:%M")

    with connect(db_path) as conn:
        rows = conn.execute(
            """
            SELECT id, time, enabled, last_run_date, created_at
            FROM schedules
            WHERE enabled = 1
              AND time <= ?
              AND (last_run_date IS NULL OR last_run_date != ?)
            ORDER BY time
            """,
            (hhmm, today),
        ).fetchall()
    return [_schedule_from_row(row) for row in rows]


def record_feed_event(
    db_path: str | Path,
    *,
    source: str,
    performed: bool,
    success: bool,
    message: str,
    schedule_id: int | None = None,
    fed_at: str | None = None,
) -> dict:
    timestamp = fed_at or iso_now()
    with _WRITE_LOCK, connect(db_path) as conn:
        cursor = conn.execute(
            """
            INSERT INTO feed_events (schedule_id, source, performed, success, message, fed_at)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (schedule_id, source, int(performed), int(success), message, timestamp),
        )
        event_id = cursor.lastrowid
        row = conn.execute(
            """
            SELECT id, schedule_id, source, performed, success, message, fed_at
            FROM feed_events
            WHERE id = ?
            """,
            (event_id,),
        ).fetchone()
    return _event_from_row(row)


def get_last_successful_feed(db_path: str | Path) -> dict | None:
    with connect(db_path) as conn:
        row = conn.execute(
            """
            SELECT id, schedule_id, source, performed, success, message, fed_at
            FROM feed_events
            WHERE performed = 1 AND success = 1
            ORDER BY id DESC
            LIMIT 1
            """
        ).fetchone()
    return _event_from_row(row) if row else None


def list_recent_feed_events(db_path: str | Path, limit: int = 20) -> list[dict]:
    limit = max(1, min(int(limit), 100))
    with connect(db_path) as conn:
        rows = conn.execute(
            """
            SELECT id, schedule_id, source, performed, success, message, fed_at
            FROM feed_events
            ORDER BY id DESC
            LIMIT ?
            """,
            (limit,),
        ).fetchall()
    return [_event_from_row(row) for row in rows]


def count_schedules(db_path: str | Path) -> int:
    with connect(db_path) as conn:
        row = conn.execute("SELECT COUNT(*) AS count FROM schedules WHERE enabled = 1").fetchone()
    return int(row["count"])
