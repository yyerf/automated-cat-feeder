from __future__ import annotations

import os
import time
from threading import RLock


def _env_int(name: str, default: int) -> int:
    value = os.getenv(name)
    return default if value is None or value.strip() == "" else int(value)


def _env_float(name: str, default: float) -> float:
    value = os.getenv(name)
    return default if value is None or value.strip() == "" else float(value)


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
        dry_run: bool | None = None,
    ) -> None:
        self.pin = _env_int("FEEDER_SERVO_PIN", pin)
        self.frequency_hz = _env_int("FEEDER_SERVO_FREQUENCY_HZ", frequency_hz)
        self.closed_duty = _env_float("FEEDER_SERVO_CLOSED_DUTY", closed_duty)
        self.open_duty = _env_float("FEEDER_SERVO_OPEN_DUTY", open_duty)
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
            "move_seconds": self.move_seconds,
            "hold_seconds": self.hold_seconds,
            "mode": self.mode,
        }

    def test_position(self, duty: float, hold_seconds: float = 1.2) -> str:
        if duty < 1.0 or duty > 12.5:
            raise ValueError("duty must be between 1.0 and 12.5")
        hold_seconds = min(max(hold_seconds, 0.2), 3.0)

        with self._lock:
            if self.dry_run:
                time.sleep(min(hold_seconds, 0.4))
                return f"Dry-run moved to duty {duty:.2f}."

            if self._pwm is None:
                raise RuntimeError("servo PWM was not initialized")

            self._pwm.ChangeDutyCycle(duty)
            time.sleep(hold_seconds)
            self._pwm.ChangeDutyCycle(0)
            return f"Servo moved to duty {duty:.2f}."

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
