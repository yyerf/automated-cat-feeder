# Troubleshooting

## App Shows Offline

Check backend is running:

```bash
curl http://PI_IP:6767/status
```

If this fails from your phone or computer:

- Confirm phone and Pi are on the same WiFi.
- Confirm the app URL includes `http://`.
- Confirm the port is `6767`.
- Confirm the Pi IP did not change.
- Try from the Pi itself: `curl http://localhost:6767/status`.

## `curl localhost` Works On Pi But Phone Cannot Connect

Find Pi IP:

```bash
hostname -I
```

Use:

```text
http://PI_IP:6767
```

Check the backend binds to all interfaces:

```bash
sudo systemctl cat automated-cat-feeder
```

Expected:

```ini
Environment=FEEDER_HOST=0.0.0.0
```

Restart after changes:

```bash
sudo systemctl daemon-reload
sudo systemctl restart automated-cat-feeder
```

## Service Will Not Start

Check logs:

```bash
journalctl -u automated-cat-feeder -n 100 --no-pager
```

Common causes:

- Wrong `User=` or `Group=` in the service.
- Wrong `WorkingDirectory=`.
- Virtualenv not created.
- Dependencies not installed.
- `RPi.GPIO` missing on Pi.
- `FEEDER_DRY_RUN=0` used on non-Pi hardware.

Verify files:

```bash
ls -la /opt/automated-cat-feeder/backend
ls -la /opt/automated-cat-feeder/backend/.venv/bin/python
```

## Servo Does Not Move

Check status:

```bash
curl http://localhost:6767/status
```

Inspect:

- `servo_mode` should be `gpio`.
- `recent_events` should show whether feed failed.

Check wiring:

- Signal wire on GPIO18, physical pin 12.
- Servo ground connected to Pi ground.
- External power ground connected to Pi ground.
- Servo has enough 5V current.

Check service has GPIO group:

```bash
sudo systemctl cat automated-cat-feeder
```

Expected:

```ini
SupplementaryGroups=gpio
```

## Servo Moves Wrong Direction Or Amount

Tune:

```text
backend/servo.py
```

Values:

```python
closed_duty=2.5
open_duty=7.5
```

Change in small increments:

```text
0.25
```

Then restart:

```bash
sudo systemctl restart automated-cat-feeder
```

## Feed Now Returns 429

This is debounce working.

Default:

```text
60 seconds
```

For calibration only:

```bash
FEEDER_DEBOUNCE_SECONDS=1 FEEDER_DRY_RUN=0 python feeder.py
```

Do not leave a very low debounce in real use.

## Schedule Does Not Fire

Check scheduler:

```bash
curl http://localhost:6767/status
```

Inspect:

- `scheduler_running`
- `next_feed_time`
- `schedule_count`
- `server_time`

Check schedules:

```bash
curl http://localhost:6767/schedules
```

Check timezone:

```bash
date
timedatectl
```

Set timezone if needed in service:

```ini
Environment=FEEDER_TIMEZONE=Asia/Manila
```

Reload:

```bash
sudo systemctl daemon-reload
sudo systemctl restart automated-cat-feeder
```

## Schedules Disappear After Reboot

Check database path in service:

```bash
sudo systemctl cat automated-cat-feeder
```

Expected:

```ini
Environment=FEEDER_DB_PATH=/var/lib/automated-cat-feeder/feeder.sqlite3
```

Check database file:

```bash
ls -la /var/lib/automated-cat-feeder/
```

## Flutter Command Not Found

Check:

```bash
which flutter
flutter --version
```

If Flutter is installed but not in PATH, run with the full path:

```bash
/home/yyerf/development/flutter/bin/flutter analyze
```

Or add Flutter to your shell PATH.

## Android Emulator Cannot Reach Backend

Use:

```text
http://10.0.2.2:6767
```

Run:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://10.0.2.2:6767
```

For a physical phone, use the LAN IP instead.
