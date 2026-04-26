# Hardware Guide

This project targets a Raspberry Pi 3 with a servo signal on GPIO18.

The servo should use an external 5V supply. Do not power the servo from the Raspberry Pi 5V pin if it causes undervoltage warnings.

## Parts

- Raspberry Pi 3
- MicroSD card with Raspberry Pi OS
- Servo motor
- External 5V servo power supply
- Feeder gate or rotating dispenser mechanism
- Jumper wires

## Recommended Wiring

Use this wiring for your current setup: external 5V powers the servo, and the Raspberry Pi only sends the control signal.

```text
Raspberry Pi                         Servo
------------                         -----
GPIO18, physical pin 12 ----------> Signal / orange or yellow wire
GND, physical pin 6      ----------> GND / brown or black wire

External 5V supply                   Servo
------------------                   -----
+5V -------------------------------> VCC / red wire
GND -------------------------------> GND / brown or black wire
```

The important part:

```text
External supply GND
        |
        +---- Servo GND
        |
        +---- Raspberry Pi GND
```

The Raspberry Pi and servo power supply must share ground. Without shared ground, the GPIO18 signal has no stable reference and the servo may jitter, fail to move, or move unpredictably.

## If You Are Using An Arduino As The 5V/GND Source

If the servo ground is connected to an Arduino, the Raspberry Pi ground still needs to connect to that same ground.

```text
Raspberry Pi GPIO18 ----------------> Servo signal
Raspberry Pi GND -------------------> Arduino GND / servo GND
Arduino or external 5V -------------> Servo VCC
Arduino GND ------------------------> Servo GND
```

Do not connect the external 5V positive line to the Raspberry Pi 5V pin unless you intentionally know you are powering the Pi from that regulated supply. For this feeder, the safer layout is external +5V to servo VCC only.

If the servo still does not move, check this first:

```text
Pi GND, Arduino GND, external supply GND, and servo GND must all be connected together.
```

The Raspberry Pi can send a GPIO18 signal, but the servo cannot read that signal correctly unless both devices share ground.

## GPIO Mode

The code uses BCM numbering:

```python
pin = 18
```

That means:

```text
GPIO18 = physical pin 12
```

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

## Undervoltage Check

On the Pi:

```bash
vcgencmd get_throttled
```

Good:

```text
throttled=0x0
```

If you see something like this:

```text
throttled=0x50005
```

the Pi has detected undervoltage and may currently be throttled. Fix the Pi power supply before trusting servo behavior.

Common causes:

- Pi power supply is too weak.
- Servo is still drawing power from the Pi.
- Servo/external supply wiring is backfeeding the Pi.
- External servo supply ground is not shared with Pi ground.
- Arduino 5V output is not strong enough for the servo current.

Recommended fix:

- Use a proper Raspberry Pi power adapter for the Pi.
- Use a separate 5V supply for the servo with enough current.
- Connect all grounds together.
- Keep external +5V connected to servo VCC only, not to the Pi 5V pin.

## Calibration

The phone app has a `Servo position` calibration card. Move the 0-360 degree slider, tap `Move`, and save the degree that gives the position you want.

Use:

- `Reverse direction` if increasing the angle moves the white servo horn away from the direction you want.
- `Set closed` when the door is fully closed.
- `Set open` when the door is open enough to drop food.
- `Try open` to test the saved open position.

Use the calibration tool with an empty feeder.

You can also test from the Pi:

```bash
curl -X POST http://localhost:6767/servo/test-position \
  -H 'Content-Type: application/json' \
  -d '{"angle":180,"hold_seconds":1.2}'
```

To save an open position from the Pi:

```bash
curl -X POST http://localhost:6767/servo/calibration \
  -H 'Content-Type: application/json' \
  -d '{"open_angle":215}'
```

To reverse the slider direction from the Pi:

```bash
curl -X POST http://localhost:6767/servo/calibration \
  -H 'Content-Type: application/json' \
  -d '{"reverse":true}'
```

The backend saves calibration in `/var/lib/automated-cat-feeder/servo_calibration.json` and uses it right away. You do not need to restart the service after saving from the app.

Suggested calibration process:

1. Keep the dispenser empty.
2. Move the slider to test one angle.
3. If increasing the angle moves the white horn the wrong way, turn on `Reverse direction`.
4. When the gate is fully closed, tap `Set closed`.
5. When the gate is open enough, tap `Set open`.
6. Tap `Try open` and confirm the saved open position.
7. If the servo does not finish moving, increase `move_seconds`.
8. If too much food releases, reduce `hold_seconds` or change the mechanism opening.

## Safety Rules

- Test empty first.
- Keep fingers away from the mechanism.
- Avoid repeated rapid feed commands.
- Keep `FEEDER_DEBOUNCE_SECONDS=60` for real use.
- Confirm the closed position before adding food.
- Watch the first several real feed cycles.
- Never route servo motor current through the Pi 5V pin.
- Always share ground between the Pi and servo power supply.
- Do not connect mains voltage anywhere in this feeder prototype.

## Mechanical Prototype Notes

Software can only trigger the servo reliably. Portion control depends on the physical feeder design.

Good prototype signs:

- Gate closes fully every time.
- Food does not leak when closed.
- One feed command releases a repeatable portion.
- Servo does not stall at either end.
- Servo does not buzz after movement completes.
