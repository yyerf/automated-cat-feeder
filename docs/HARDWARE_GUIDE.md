# Hardware Guide

This project targets a Raspberry Pi 3 with a servo on GPIO18.

## Parts

- Raspberry Pi 3
- MicroSD card with Raspberry Pi OS
- Servo motor
- Feeder gate or rotating dispenser mechanism
- 5V servo power supply, recommended
- Jumper wires

## Wiring

Servo:

```text
Servo VCC    -> 5V supply
Servo GND    -> Raspberry Pi GND
Servo Signal -> GPIO18, physical pin 12
```

If using an external servo supply:

```text
External supply GND -> Raspberry Pi GND
```

The ground must be shared or the signal will be unreliable.

## Why External Servo Power Is Recommended

Servos can draw sudden current spikes. If powered directly from the Pi, the Pi can reboot or the servo can behave unpredictably. A separate 5V supply is safer for a feeder prototype.

## GPIO Mode

The code uses BCM numbering:

```python
pin=18
```

That means GPIO18, physical pin 12.

## First Servo Test

Use an empty feeder.

Start backend manually:

```bash
cd /opt/automated-cat-feeder/backend
source .venv/bin/activate
FEEDER_DRY_RUN=0 FEEDER_DEBOUNCE_SECONDS=1 python feeder.py
```

Trigger feed:

```bash
curl -X POST http://localhost:6767/feed-now
```

Expected movement:

1. Servo moves to open position.
2. Servo holds briefly.
3. Servo returns to closed position.
4. PWM duty cycle drops to avoid buzzing.

## Calibration

Edit:

```text
backend/servo.py
```

Tune:

```python
closed_duty=2.5
open_duty=7.5
move_seconds=0.55
hold_seconds=0.65
```

Suggested calibration process:

1. Keep the dispenser empty.
2. Start with the current defaults.
3. Trigger one feed.
4. If closed is not closed, adjust `closed_duty` by `0.25`.
5. If open does not release enough, adjust `open_duty` by `0.25`.
6. If the servo does not finish moving, increase `move_seconds`.
7. If too much food releases, reduce `hold_seconds` or change the mechanism opening.

## Safety Rules

- Test empty first.
- Keep fingers away from the mechanism.
- Avoid repeated rapid feed commands.
- Keep `FEEDER_DEBOUNCE_SECONDS=60` for real use.
- Confirm the closed position before adding food.
- Watch the first several real feed cycles.

## Mechanical Prototype Notes

Software can only trigger the servo reliably. Portion control depends on the physical feeder design.

Good prototype signs:

- Gate closes fully every time.
- Food does not leak when closed.
- One feed command releases a repeatable portion.
- Servo does not stall at either end.
- Servo does not buzz after movement completes.
