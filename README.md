# Automated Cat Feeder

A local-only smart cat feeder prototype with:

- Raspberry Pi 3 backend using Flask, SQLite, APScheduler, and GPIO18 PWM servo control
- Flutter mobile app for feed-now, status, and schedule management
- No cloud services, no push notifications, and no cron dependency

## Project Layout

```text
backend/
  feeder.py              Flask API entrypoint
  scheduler_logic.py     APScheduler jobs, missed-feed reconciliation, debounce
  db.py                  SQLite schema and helpers
  servo.py               GPIO18 servo driver with dry-run fallback
  requirements.txt
mobile_app/
  lib/                   Flutter app source
  pubspec.yaml
automated-cat-feeder.service
```

## Documentation

Detailed prototype guides live in [docs/README.md](docs/README.md).

- [Quickstart](docs/QUICKSTART.md)
- [Project Map](docs/PROJECT_MAP.md)
- [Configuration](docs/CONFIGURATION.md)
- [API Reference](docs/API_REFERENCE.md)
- [Test Plan](docs/TEST_PLAN.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)

## Hardware Wiring

Servo wiring for Raspberry Pi 3:

- VCC -> 5V pin or a dedicated external 5V servo supply
- GND -> Raspberry Pi GND
- External power supply GND -> Raspberry Pi GND, if using external servo power
- Signal -> GPIO18, physical pin 12

Small servos can brown out a Pi when powered directly from the board. For a reliable feeder, use a separate 5V supply for the servo and share ground with the Pi.

## Backend: Local Dry Run

Use this on your laptop or before connecting hardware. It runs the API and simulates the servo.

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
FEEDER_DRY_RUN=1 python feeder.py
```

Check the API:

```bash
curl http://localhost:6767/status
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"07:30"}'
curl http://localhost:6767/schedules
curl -X POST http://localhost:6767/feed-now
```

## Backend: Raspberry Pi Service

Recommended install path on the Pi:

```bash
sudo mkdir -p /opt/automated-cat-feeder
sudo rsync -a --exclude '.git' ./ /opt/automated-cat-feeder/
sudo chown -R pi:pi /opt/automated-cat-feeder

cd /opt/automated-cat-feeder/backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Install and start systemd:

```bash
sudo cp /opt/automated-cat-feeder/automated-cat-feeder.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now automated-cat-feeder
sudo systemctl status automated-cat-feeder
```

Logs:

```bash
journalctl -u automated-cat-feeder -f
```

The service listens on port `6767` by default. Find the Pi IP with:

```bash
hostname -I
```

Then use `http://PI_IP:6767` in the mobile app.

If your Raspberry Pi username is not `pi`, update `User=` and `Group=` in `automated-cat-feeder.service` before installing it.

## Backend Behavior

- `POST /feed-now` dispenses immediately unless the debounce window is active.
- `GET /schedules` returns stored schedules.
- `POST /schedules` creates a schedule with 24-hour `HH:MM` time.
- `DELETE /schedules/{id}` removes a schedule.
- `GET /status` returns last feed time, online status, scheduler state, next feed time, servo mode, and recent events.

Schedules persist in SQLite. On startup, the backend reloads all schedules and checks for schedules already passed today. If one or more were missed while the Pi was off, it performs one safe catch-up feed and marks the missed schedules reconciled for the day.

## Mobile App

```bash
cd mobile_app
flutter pub get
flutter create --platforms=android,ios --no-overwrite .
flutter run --dart-define=FEEDER_BASE_URL=http://192.168.1.50:6767
```

Replace the IP with your Pi address. The app also has a settings button where the feeder URL can be changed and saved.

## Notes For Prototyping

- Start in `FEEDER_DRY_RUN=1` until the app and schedule flow work.
- Keep the default debounce at 60 seconds while calibrating the servo.
- Tune `open_duty`, `closed_duty`, and timing values in `backend/servo.py` for your dispenser geometry.
- Use the API status endpoint after every boot to confirm `scheduler_running` is true and `servo_mode` is `gpio` on the Pi.
