# Configuration

This page lists the important knobs and where to edit them.

## Backend Environment Variables

The backend reads these environment variables.

| Variable | Default | Use |
| --- | --- | --- |
| `FEEDER_HOST` | `0.0.0.0` | Flask bind address. |
| `FEEDER_PORT` | `6767` | Flask API port. |
| `FEEDER_DB_PATH` | `backend/feeder.sqlite3` | SQLite database path. |
| `FEEDER_DRY_RUN` | automatic | `1` simulates servo, `0` requires real GPIO. |
| `FEEDER_DEBOUNCE_SECONDS` | `60` | Minimum seconds between successful feed actions. |
| `FEEDER_TIMEZONE` | system local timezone | Timezone for APScheduler cron triggers. |
| `FEEDER_SERVO_PIN` | `18` | BCM GPIO pin for the servo signal. |
| `FEEDER_SERVO_FREQUENCY_HZ` | `50` | Servo PWM frequency. |
| `FEEDER_SERVO_CLOSED_DUTY` | `2.5` | Closed gate position. |
| `FEEDER_SERVO_OPEN_DUTY` | `7.5` | Open gate position. |
| `FEEDER_SERVO_MOVE_SECONDS` | `0.55` | Time for the servo to reach each position. |
| `FEEDER_SERVO_HOLD_SECONDS` | `0.65` | Time held open during a feed. |

Example:

```bash
FEEDER_DRY_RUN=1 \
FEEDER_PORT=6767 \
FEEDER_DB_PATH=/tmp/feeder.sqlite3 \
FEEDER_TIMEZONE=Asia/Manila \
python backend/feeder.py
```

## Systemd Configuration

For a fresh Pi, run the installer and it will generate the service for your actual Pi username:

```bash
./scripts/install_rpi.sh
```

Runtime settings are written to:

```text
/etc/default/automated-cat-feeder
```

The generated service is written to:

```text
/etc/systemd/system/automated-cat-feeder.service
```

If installing manually, edit this file before installing if your Pi username or path is different:

```text
automated-cat-feeder.service
```

Important lines:

```ini
User=pi
Group=pi
WorkingDirectory=/opt/automated-cat-feeder/backend
Environment=FEEDER_HOST=0.0.0.0
Environment=FEEDER_PORT=6767
Environment=FEEDER_DB_PATH=/var/lib/automated-cat-feeder/feeder.sqlite3
Environment=FEEDER_DRY_RUN=0
Environment=FEEDER_DEBOUNCE_SECONDS=60
Environment=FEEDER_SERVO_CLOSED_DUTY=2.5
Environment=FEEDER_SERVO_OPEN_DUTY=7.5
ExecStart=/opt/automated-cat-feeder/backend/.venv/bin/python /opt/automated-cat-feeder/backend/feeder.py
```

After editing the installed service:

```bash
sudo systemctl daemon-reload
sudo systemctl restart automated-cat-feeder
```

## Servo Tuning

Servo defaults live in:

```text
backend/servo.py
```

Constructor defaults:

```python
pin=18
frequency_hz=50
closed_duty=2.5
open_duty=7.5
move_seconds=0.55
hold_seconds=0.65
```

What to tune:

- `closed_duty`: position that blocks food.
- `open_duty`: position that releases food.
- `move_seconds`: time for the servo to reach each position.
- `hold_seconds`: time held open during a dispense.

After finding good values, save them on the Pi:

```bash
sudo nano /etc/default/automated-cat-feeder
```

Example:

```text
FEEDER_SERVO_CLOSED_DUTY=2.75
FEEDER_SERVO_OPEN_DUTY=7.25
```

Restart:

```bash
sudo systemctl restart automated-cat-feeder
```

Calibration rule:

- Start with the feeder empty.
- Use dry-run for API/app tests.
- Switch to GPIO mode only when wiring is checked.
- Move in small duty-cycle changes, such as `0.25`.

## Mobile App Base URL

Default base URL lives in:

```text
mobile_app/lib/main.dart
```

Default:

```dart
defaultValue: 'http://10.0.2.2:6767'
```

Override at run time:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://PI_IP:6767
```

## Database

Local default database:

```text
backend/feeder.sqlite3
```

Pi service database:

```text
/var/lib/automated-cat-feeder/feeder.sqlite3
```

Tables:

- `schedules`: schedule time, enabled state, last run date, created time.
- `feed_events`: feed attempts, source, success, message, timestamp.

Inspect database:

```bash
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 '.tables'
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 'select * from schedules;'
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 'select * from feed_events order by id desc limit 10;'
```
