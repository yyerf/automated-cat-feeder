from __future__ import annotations

import json
import os
import time
from pathlib import Path
from threading import RLock


def _env_int(name: str, default: int) -> int:
    value = os.getenv(name)
    return default if value is None or value.strip() == "" else int(value)


def _env_float(name: str, default: float) -> float:
    value = os.getenv(name)
    return default if value is None or value.strip() == "" else float(value)


def _env_bool(name: str, default: bool = False) -> bool:
    value = os.getenv(name)
    if value is None or value.strip() == "":
        return default
    return value.strip().lower() in {"1", "true", "yes", "on"}


class ServoFeeder:
    """
    Raspberry Pi wiring:
    - Servo VCC -> 5V pin or a dedicated 5V servo supply.
    - Servo GND -> Raspberry Pi GND. If using an external supply, grounds must be shared.
    - Servo signal -> GPIO18, physical pin 12, using BCM numbering.
    """

    def __init__(
        self,
        *,
        pin: int = 18,
        frequency_hz: int = 50,
        closed_duty: float = 2.5,
        open_duty: float = 7.5,
        move_seconds: float = 0.55,
        hold_seconds: float = 0.65,
        min_duty: float = 2.5,
        max_duty: float = 12.5,
        max_angle: float = 360.0,
        reverse: bool = False,
        config_path: str | Path | None = None,
        dry_run: bool | None = None,
    ) -> None:
        self.pin = _env_int("FEEDER_SERVO_PIN", pin)
        self.frequency_hz = _env_int("FEEDER_SERVO_FREQUENCY_HZ", frequency_hz)
        self.min_duty = _env_float("FEEDER_SERVO_MIN_DUTY", min_duty)
        self.max_duty = _env_float("FEEDER_SERVO_MAX_DUTY", max_duty)
        self.max_angle = _env_float("FEEDER_SERVO_MAX_ANGLE", max_angle)
        self.reverse = _env_bool("FEEDER_SERVO_REVERSE", reverse)
        self.config_path = Path(config_path).expanduser() if config_path is not None else None
        self.closed_duty = self._configured_duty(
            duty_name="FEEDER_SERVO_CLOSED_DUTY",
            angle_name="FEEDER_SERVO_CLOSED_ANGLE",
            default_duty=closed_duty,
        )
        self.open_duty = self._configured_duty(
            duty_name="FEEDER_SERVO_OPEN_DUTY",
            angle_name="FEEDER_SERVO_OPEN_ANGLE",
            default_duty=open_duty,
        )
        self.calibration_saved = False
        self._apply_calibration_file()
        self.move_seconds = _env_float("FEEDER_SERVO_MOVE_SECONDS", move_seconds)
        self.hold_seconds = _env_float("FEEDER_SERVO_HOLD_SECONDS", hold_seconds)
        self._lock = RLock()
        self._gpio = None
        self._pwm = None
        self.dry_run_reason = ""

        if dry_run is None:
            dry_run = os.getenv("FEEDER_DRY_RUN", "").strip().lower() in {"1", "true", "yes"}

        if not dry_run:
            try:
                import RPi.GPIO as GPIO  # type: ignore

                self._gpio = GPIO
            except Exception as exc:
                if os.getenv("FEEDER_DRY_RUN", "").strip().lower() in {"0", "false", "no"}:
                    raise RuntimeError("RPi.GPIO is required when FEEDER_DRY_RUN=0") from exc
                dry_run = True
                self.dry_run_reason = f"RPi.GPIO unavailable: {exc}"

        self.dry_run = bool(dry_run)
        if not self.dry_run:
            self._setup_gpio()

    @property
    def mode(self) -> str:
        return "dry_run" if self.dry_run else "gpio"

    def _configured_duty(self, *, duty_name: str, angle_name: str, default_duty: float) -> float:
        angle_value = os.getenv(angle_name)
        if angle_value is not None and angle_value.strip() != "":
            return self.duty_for_angle(float(angle_value))
        return _env_float(duty_name, default_duty)

    def _apply_calibration_file(self) -> None:
        calibration = self._read_calibration_file()
        if not calibration:
            return

        if "reverse" in calibration:
            self.reverse = bool(calibration["reverse"])
        if "closed_angle" in calibration:
            self.closed_duty = self.duty_for_angle(float(calibration["closed_angle"]))
        if "open_angle" in calibration:
            self.open_duty = self.duty_for_angle(float(calibration["open_angle"]))
        self.calibration_saved = True

    def _read_calibration_file(self) -> dict:
        if self.config_path is None or not self.config_path.exists():
            return {}
        with self.config_path.open("r", encoding="utf-8") as file:
            data = json.load(file)
        return data if isinstance(data, dict) else {}

    def _write_calibration_file(self) -> None:
        if self.config_path is None:
            raise RuntimeError("servo calibration path is not configured")

        self.config_path.parent.mkdir(parents=True, exist_ok=True)
        data = {
            "closed_angle": self.angle_for_duty(self.closed_duty),
            "open_angle": self.angle_for_duty(self.open_duty),
            "max_angle": self.max_angle,
            "reverse": self.reverse,
            "min_duty": self.min_duty,
            "max_duty": self.max_duty,
            "updated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
        temporary_path = self.config_path.with_suffix(f"{self.config_path.suffix}.tmp")
        with temporary_path.open("w", encoding="utf-8") as file:
            json.dump(data, file, indent=2)
            file.write("\n")
        temporary_path.replace(self.config_path)
        self.calibration_saved = True

    def _setup_gpio(self) -> None:
        assert self._gpio is not None
        self._gpio.setwarnings(False)
        self._gpio.setmode(self._gpio.BCM)
        self._gpio.setup(self.pin, self._gpio.OUT)
        self._pwm = self._gpio.PWM(self.pin, self.frequency_hz)
        self._pwm.start(self.closed_duty)
        time.sleep(0.3)
        self._pwm.ChangeDutyCycle(0)

    def dispense(self) -> str:
        with self._lock:
            if self.dry_run:
                time.sleep(0.2)
                return "Dry-run dispense completed."

            if self._pwm is None:
                raise RuntimeError("servo PWM was not initialized")

            try:
                self._pwm.ChangeDutyCycle(self.open_duty)
                time.sleep(self.move_seconds + self.hold_seconds)
                self._pwm.ChangeDutyCycle(self.closed_duty)
                time.sleep(self.move_seconds)
                self._pwm.ChangeDutyCycle(0)
            except Exception:
                try:
                    self._pwm.ChangeDutyCycle(self.closed_duty)
                    time.sleep(self.move_seconds)
                    self._pwm.ChangeDutyCycle(0)
                finally:
                    raise

            return "Food dispensed and servo returned closed."

    def config(self) -> dict:
        return {
            "pin": self.pin,
            "frequency_hz": self.frequency_hz,
            "closed_duty": self.closed_duty,
            "open_duty": self.open_duty,
            "closed_angle": self.angle_for_duty(self.closed_duty),
            "open_angle": self.angle_for_duty(self.open_duty),
            "min_duty": self.min_duty,
            "max_duty": self.max_duty,
            "max_angle": self.max_angle,
            "reverse": self.reverse,
            "move_seconds": self.move_seconds,
            "hold_seconds": self.hold_seconds,
            "mode": self.mode,
            "calibration_saved": self.calibration_saved,
            "calibration_path": str(self.config_path) if self.config_path is not None else None,
        }

    def duty_for_angle(self, angle: float) -> float:
        if angle < 0 or angle > self.max_angle:
            raise ValueError(f"angle must be between 0 and {self.max_angle:g}")
        duty_range = self.max_duty - self.min_duty
        mapped_angle = self.max_angle - angle if self.reverse else angle
        return self.min_duty + (mapped_angle / self.max_angle) * duty_range

    def angle_for_duty(self, duty: float) -> float:
        duty_range = self.max_duty - self.min_duty
        if duty_range == 0:
            return 0.0
        angle = ((duty - self.min_duty) / duty_range) * self.max_angle
        if self.reverse:
            angle = self.max_angle - angle
        return round(min(max(angle, 0.0), self.max_angle), 4)

    def test_position(
        self,
        *,
        duty: float | None = None,
        angle: float | None = None,
        hold_seconds: float = 1.2,
    ) -> dict:
        if angle is not None:
            duty = self.duty_for_angle(angle)
        elif duty is not None:
            if duty < self.min_duty or duty > self.max_duty:
                raise ValueError(
                    f"duty must be between {self.min_duty:g} and {self.max_duty:g}"
                )
            angle = self.angle_for_duty(duty)
        else:
            raise ValueError("angle or duty is required")

        hold_seconds = min(max(hold_seconds, 0.2), 3.0)

        with self._lock:
            if self.dry_run:
                time.sleep(min(hold_seconds, 0.4))
                return {
                    "angle": angle,
                    "duty": duty,
                    "message": f"Dry-run moved to {angle:.0f} degrees.",
                }

            if self._pwm is None:
                raise RuntimeError("servo PWM was not initialized")

            self._pwm.ChangeDutyCycle(duty)
            time.sleep(hold_seconds)
            self._pwm.ChangeDutyCycle(0)
            return {
                "angle": angle,
                "duty": duty,
                "message": f"Servo moved to {angle:.0f} degrees.",
            }

    def update_calibration(
        self,
        *,
        closed_angle: float | None = None,
        open_angle: float | None = None,
        reverse: bool | None = None,
    ) -> dict:
        if closed_angle is None and open_angle is None and reverse is None:
            raise ValueError("closed_angle, open_angle, or reverse is required")

        with self._lock:
            if reverse is not None and reverse != self.reverse:
                current_closed_angle = self.angle_for_duty(self.closed_duty)
                current_open_angle = self.angle_for_duty(self.open_duty)
                self.reverse = reverse
                self.closed_duty = self.duty_for_angle(current_closed_angle)
                self.open_duty = self.duty_for_angle(current_open_angle)
            if closed_angle is not None:
                self.closed_duty = self.duty_for_angle(closed_angle)
            if open_angle is not None:
                self.open_duty = self.duty_for_angle(open_angle)
            self._write_calibration_file()
            return self.config()

    def cleanup(self) -> None:
        with self._lock:
            if self._pwm is not None:
                try:
                    self._pwm.ChangeDutyCycle(self.closed_duty)
                    time.sleep(0.2)
                    self._pwm.stop()
                finally:
                    self._pwm = None

            if self._gpio is not None:
                self._gpio.cleanup(self.pin)
