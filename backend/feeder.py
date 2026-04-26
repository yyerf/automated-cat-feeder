from __future__ import annotations

import atexit
import os
import signal
from pathlib import Path

from flask import Flask, jsonify, request

import db
from db import DuplicateScheduleError
from scheduler_logic import FeederScheduler
from servo import ServoFeeder

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_DB_PATH = BASE_DIR / "feeder.sqlite3"


def create_app() -> Flask:
    app = Flask(__name__)

    db_path = Path(os.getenv("FEEDER_DB_PATH", str(DEFAULT_DB_PATH))).expanduser()
    debounce_seconds = int(os.getenv("FEEDER_DEBOUNCE_SECONDS", "60"))
    db.init_db(db_path)

    servo_config_path = Path(
        os.getenv("FEEDER_SERVO_CONFIG_PATH", str(db_path.with_name("servo_calibration.json")))
    ).expanduser()
    servo = ServoFeeder(config_path=servo_config_path)
    feeder_scheduler = FeederScheduler(
        db_path=db_path,
        servo=servo,
        debounce_seconds=debounce_seconds,
    )
    feeder_scheduler.start()
    app.config["FEEDER_DB_PATH"] = db_path
    app.config["FEEDER_SCHEDULER"] = feeder_scheduler
    app.config["FEEDER_SERVO"] = servo

    @app.before_request
    def handle_preflight_options():
        if request.method == "OPTIONS":
            return ("", 204)
        return None

    @app.after_request
    def add_local_cors_headers(response):
        response.headers["Access-Control-Allow-Origin"] = "*"
        response.headers["Access-Control-Allow-Headers"] = "Content-Type"
        response.headers["Access-Control-Allow-Methods"] = "GET,POST,DELETE,OPTIONS"
        return response

    @app.get("/status")
    def status():
        scheduler = _scheduler(app)
        servo_instance = app.config["FEEDER_SERVO"]
        last_feed = db.get_last_successful_feed(db_path)
        recent_events = db.list_recent_feed_events(db_path, limit=5)
        return jsonify(
            {
                "ok": True,
                "system_status": "online",
                "server_time": db.iso_now(),
                "last_feed_time": last_feed["fed_at"] if last_feed else None,
                "last_feed_source": last_feed["source"] if last_feed else None,
                "scheduler_running": scheduler.running,
                "schedule_count": db.count_schedules(db_path),
                "next_feed_time": scheduler.next_run_time(),
                "debounce_seconds": scheduler.debounce_seconds,
                "servo_mode": servo_instance.mode,
                "servo_config": servo_instance.config(),
                "startup_reconcile": scheduler.last_startup_reconcile,
                "recent_events": recent_events,
            }
        )

    @app.post("/feed-now")
    def feed_now():
        result = _scheduler(app).trigger_feed(source="manual")
        if result.success:
            return jsonify(result.to_dict()), 200
        if result.debounced:
            return jsonify(result.to_dict()), 429
        return jsonify(result.to_dict()), 500

    @app.get("/servo/config")
    def servo_config():
        return jsonify(app.config["FEEDER_SERVO"].config())

    @app.post("/servo/test-position")
    def servo_test_position():
        payload = request.get_json(silent=True) or {}
        try:
            duty = payload.get("duty")
            angle = payload.get("angle")
            hold_seconds = float(payload.get("hold_seconds", 1.2))
            result = app.config["FEEDER_SERVO"].test_position(
                duty=float(duty) if duty is not None else None,
                angle=float(angle) if angle is not None else None,
                hold_seconds=hold_seconds,
            )
        except (TypeError, ValueError) as exc:
            return jsonify({"error": str(exc)}), 400
        return jsonify({"ok": True, **result}), 200

    @app.post("/servo/calibration")
    def servo_calibration():
        payload = request.get_json(silent=True) or {}
        try:
            closed_angle = payload.get("closed_angle")
            open_angle = payload.get("open_angle")
            reverse = _optional_bool(payload.get("reverse"))
            config = app.config["FEEDER_SERVO"].update_calibration(
                closed_angle=float(closed_angle) if closed_angle is not None else None,
                open_angle=float(open_angle) if open_angle is not None else None,
                reverse=reverse,
            )
        except (TypeError, ValueError, RuntimeError) as exc:
            return jsonify({"error": str(exc)}), 400
        return jsonify({"ok": True, "servo_config": config}), 200

    @app.get("/schedules")
    def schedules():
        return jsonify({"schedules": db.list_schedules(db_path)})

    @app.post("/schedules")
    def create_schedule():
        payload = request.get_json(silent=True) or {}
        try:
            schedule = _scheduler(app).add_schedule(payload.get("time"))
        except DuplicateScheduleError as exc:
            return jsonify({"error": str(exc)}), 409
        except ValueError as exc:
            return jsonify({"error": str(exc)}), 400
        return jsonify(schedule), 201

    @app.delete("/schedules/<int:schedule_id>")
    def delete_schedule(schedule_id: int):
        removed = _scheduler(app).delete_schedule(schedule_id)
        if not removed:
            return jsonify({"error": "schedule not found"}), 404
        return ("", 204)

    @app.errorhandler(404)
    def not_found(_error):
        return jsonify({"error": "not found"}), 404

    @app.errorhandler(500)
    def internal_error(error):
        return jsonify({"error": str(error)}), 500

    def cleanup():
        feeder_scheduler.shutdown()

    def shutdown_from_signal(*_args):
        cleanup()
        raise SystemExit(0)

    atexit.register(cleanup)
    signal.signal(signal.SIGTERM, shutdown_from_signal)
    signal.signal(signal.SIGINT, shutdown_from_signal)

    return app


def _scheduler(app: Flask) -> FeederScheduler:
    return app.config["FEEDER_SCHEDULER"]


def _optional_bool(value):
    if value is None:
        return None
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        normalized = value.strip().lower()
        if normalized in {"1", "true", "yes", "on"}:
            return True
        if normalized in {"0", "false", "no", "off"}:
            return False
    raise ValueError("reverse must be true or false")


app = create_app()


if __name__ == "__main__":
    host = os.getenv("FEEDER_HOST", "0.0.0.0")
    port = int(os.getenv("FEEDER_PORT", "6767"))
    app.run(host=host, port=port, debug=False, use_reloader=False)
