from __future__ import annotations

import os
import time
from threading import RLock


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
        self.pin = pin
        self.frequency_hz = frequency_hz
        self.closed_duty = closed_duty
        self.open_duty = open_duty
        self.move_seconds = move_seconds
        self.hold_seconds = hold_seconds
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
