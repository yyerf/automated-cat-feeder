from __future__ import annotations

import os
from dataclasses import asdict, dataclass
from datetime import datetime
from pathlib import Path
from threading import RLock
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from apscheduler.schedulers.background import BackgroundScheduler
from apscheduler.triggers.cron import CronTrigger

import db
from servo import ServoFeeder


@dataclass(frozen=True)
class FeedResult:
    performed: bool
    success: bool
    debounced: bool
    message: str
    fed_at: str | None = None

    def to_dict(self) -> dict:
        return asdict(self)


class FeederScheduler:
    def __init__(
        self,
        *,
        db_path: str | Path,
        servo: ServoFeeder,
        debounce_seconds: int = 60,
    ) -> None:
        self.db_path = db_path
        self.servo = servo
        self.debounce_seconds = debounce_seconds
        self.timezone = _configured_timezone()
        self.scheduler = BackgroundScheduler(timezone=self.timezone)
        self._feed_lock = RLock()
        self.last_startup_reconcile: dict | None = None

    @property
    def running(self) -> bool:
        return self.scheduler.running

    def start(self) -> None:
        db.init_db(self.db_path)
        self.reload_jobs()
        if not self.scheduler.running:
            self.scheduler.start()
        self.reconcile_missed_on_startup()

    def shutdown(self) -> None:
        if self.scheduler.running:
            self.scheduler.shutdown(wait=False)
        self.servo.cleanup()

    def reload_jobs(self) -> None:
        for job in list(self.scheduler.get_jobs()):
            if job.id.startswith("schedule-"):
                self.scheduler.remove_job(job.id)

        for schedule in db.list_schedules(self.db_path):
            if schedule["enabled"]:
                self._schedule_job(schedule)

    def add_schedule(self, time_value: str) -> dict:
        schedule = db.create_schedule(self.db_path, time_value)
        self._schedule_job(schedule)
        return schedule

    def delete_schedule(self, schedule_id: int) -> bool:
        removed = db.delete_schedule(self.db_path, schedule_id)
        job_id = self._job_id(schedule_id)
        if self.scheduler.get_job(job_id):
            self.scheduler.remove_job(job_id)
        return removed

    def next_run_time(self) -> str | None:
        next_times = [
            job.next_run_time
            for job in self.scheduler.get_jobs()
            if job.id.startswith("schedule-") and job.next_run_time is not None
        ]
        if not next_times:
            return None
        return min(next_times).astimezone().isoformat(timespec="seconds")

    def trigger_feed(self, *, source: str, schedule_id: int | None = None) -> FeedResult:
        with self._feed_lock:
            now = db.now_local()
            last_feed = db.get_last_successful_feed(self.db_path)
            if last_feed is not None:
                last_at = _parse_timestamp(last_feed["fed_at"], now)
                elapsed_seconds = (now - last_at).total_seconds()
                if elapsed_seconds < self.debounce_seconds:
                    message = (
                        f"Skipped because the last successful feed was "
                        f"{max(0, int(elapsed_seconds))} seconds ago."
                    )
                    db.record_feed_event(
                        self.db_path,
                        source=source,
                        schedule_id=schedule_id,
                        performed=False,
                        success=False,
                        message=message,
                    )
                    return FeedResult(
                        performed=False,
                        success=False,
                        debounced=True,
                        message=message,
                    )

            try:
                servo_message = self.servo.dispense()
                fed_at = db.iso_now()
                db.record_feed_event(
                    self.db_path,
                    source=source,
                    schedule_id=schedule_id,
                    performed=True,
                    success=True,
                    message=servo_message,
                    fed_at=fed_at,
                )
                return FeedResult(
                    performed=True,
                    success=True,
                    debounced=False,
                    message=servo_message,
                    fed_at=fed_at,
                )
            except Exception as exc:
                message = f"Feed failed: {exc}"
                db.record_feed_event(
                    self.db_path,
                    source=source,
                    schedule_id=schedule_id,
                    performed=False,
                    success=False,
                    message=message,
                )
                return FeedResult(
                    performed=False,
                    success=False,
                    debounced=False,
                    message=message,
                )

    def reconcile_missed_on_startup(self) -> dict | None:
        missed = db.find_missed_schedules(self.db_path)
        today = db.today_string()
        if not missed:
            self.last_startup_reconcile = {
                "missed_count": 0,
                "marked_count": 0,
                "message": "No missed schedules.",
                "ran_at": db.iso_now(),
            }
            return self.last_startup_reconcile

        result = self.trigger_feed(source="startup-missed")
        marked_count = 0
        if result.success or result.debounced:
            marked_count = db.mark_schedules_ran(
                self.db_path,
                (schedule["id"] for schedule in missed),
                today,
            )

        self.last_startup_reconcile = {
            "missed_count": len(missed),
            "marked_count": marked_count,
            "message": result.message,
            "ran_at": db.iso_now(),
        }
        return self.last_startup_reconcile

    def _schedule_job(self, schedule: dict) -> None:
        hour, minute = [int(part) for part in schedule["time"].split(":", maxsplit=1)]
        self.scheduler.add_job(
            self._run_schedule,
            CronTrigger(hour=hour, minute=minute, timezone=self.timezone),
            args=[schedule["id"]],
            id=self._job_id(schedule["id"]),
            name=f"Feeding at {schedule['time']}",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
            misfire_grace_time=300,
        )

    def _run_schedule(self, schedule_id: int) -> None:
        schedule = db.get_schedule(self.db_path, schedule_id)
        if schedule is None or not schedule["enabled"]:
            return

        today = db.today_string()
        if schedule["last_run_date"] == today:
            return

        result = self.trigger_feed(source=f"schedule:{schedule_id}", schedule_id=schedule_id)
        if result.success or result.debounced:
            db.mark_schedule_ran(self.db_path, schedule_id, today)

    @staticmethod
    def _job_id(schedule_id: int) -> str:
        return f"schedule-{schedule_id}"


def _parse_timestamp(value: str, fallback_now: datetime) -> datetime:
    parsed = datetime.fromisoformat(value)
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=fallback_now.tzinfo)
    return parsed.astimezone(fallback_now.tzinfo)


def _configured_timezone():
    timezone_name = os.getenv("FEEDER_TIMEZONE", "").strip()
    if timezone_name:
        try:
            return ZoneInfo(timezone_name)
        except ZoneInfoNotFoundError as exc:
            raise RuntimeError(f"Invalid FEEDER_TIMEZONE: {timezone_name}") from exc
    return datetime.now().astimezone().tzinfo
