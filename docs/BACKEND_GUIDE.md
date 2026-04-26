# Backend Guide

The backend is a Python Flask API that stores schedules in SQLite and uses APScheduler for persistent schedule reloading.

## Files

- API entrypoint: `backend/feeder.py`
- Scheduling: `backend/scheduler_logic.py`
- Database helpers: `backend/db.py`
- Servo driver: `backend/servo.py`
- Dependencies: `backend/requirements.txt`

## Local Dry-Run Setup

Use dry-run mode before connecting hardware.

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
FEEDER_DRY_RUN=1 python feeder.py
```

Dry-run mode does not move a real servo. It lets you test the API, schedule storage, app connection, and debounce behavior safely.

## Local Backend Commands

Start:

```bash
cd backend
source .venv/bin/activate
FEEDER_DRY_RUN=1 python feeder.py
```

Use a custom database:

```bash
FEEDER_DRY_RUN=1 \
FEEDER_DB_PATH=/tmp/cat-feeder-test.sqlite3 \
python feeder.py
```

Use a custom port:

```bash
FEEDER_DRY_RUN=1 FEEDER_PORT=8080 python feeder.py
```

Use a specific timezone:

```bash
FEEDER_DRY_RUN=1 FEEDER_TIMEZONE=Asia/Manila python feeder.py
```

## Raspberry Pi Install

For a fresh Raspberry Pi, prefer the automated installer:

```bash
./scripts/install_rpi.sh
```

For software-only testing on the Pi:

```bash
FEEDER_DRY_RUN=1 ./scripts/install_rpi.sh
```

Full fresh-Pi steps are in [Raspberry Pi Fresh Setup](RASPBERRY_PI_FRESH_SETUP.md).

The manual install steps are below for reference.

Recommended install path:

```text
/opt/automated-cat-feeder
```

Copy the project to the Pi:

```bash
sudo mkdir -p /opt/automated-cat-feeder
sudo rsync -a --exclude '.git' ./ /opt/automated-cat-feeder/
sudo chown -R pi:pi /opt/automated-cat-feeder
```

Install Python dependencies:

```bash
cd /opt/automated-cat-feeder/backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## Systemd Service

Service source file in the repo:

```text
automated-cat-feeder.service
```

Install it:

```bash
sudo cp /opt/automated-cat-feeder/automated-cat-feeder.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now automated-cat-feeder
```

Check status:

```bash
sudo systemctl status automated-cat-feeder
```

Watch logs:

```bash
journalctl -u automated-cat-feeder -f
```

Restart:

```bash
sudo systemctl restart automated-cat-feeder
```

Stop:

```bash
sudo systemctl stop automated-cat-feeder
```

## Service Assumptions

The automated installer generates the service for the current Pi user. The checked-in service file is a manual fallback and assumes:

- Linux user: `pi`
- Project path: `/opt/automated-cat-feeder`
- Database path: `/var/lib/automated-cat-feeder/feeder.sqlite3`
- Port: `6767`
- Real GPIO mode: `FEEDER_DRY_RUN=0`

If your Pi username is different, edit:

```ini
User=pi
Group=pi
```

If your project path is different, edit:

```ini
WorkingDirectory=/opt/automated-cat-feeder/backend
ExecStart=/opt/automated-cat-feeder/backend/.venv/bin/python /opt/automated-cat-feeder/backend/feeder.py
```

## Backend Health Check

Find the Pi IP:

```bash
hostname -I
```

Check status from another machine on the same WiFi:

```bash
curl http://PI_IP:6767/status
```

Expected important fields:

```json
{
  "ok": true,
  "system_status": "online",
  "scheduler_running": true,
  "servo_mode": "gpio"
}
```

If testing without GPIO, `servo_mode` should be `dry_run`.
