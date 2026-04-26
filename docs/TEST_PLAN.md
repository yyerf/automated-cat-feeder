# Test Plan

Use this as the prototype acceptance checklist.

## Required Tools

```bash
python3 --version
curl --version
flutter --version
```

Optional for database inspection:

```bash
sqlite3 --version
```

## Test 1: Python Backend Syntax

From repo root:

```bash
python3 -m py_compile backend/db.py backend/feeder.py backend/scheduler_logic.py backend/servo.py
```

Pass condition:

- Command exits with no output and status `0`.

## Test 2: Flutter Static Checks

```bash
cd mobile_app
flutter analyze
```

Pass condition:

- `No issues found!`

## Test 3: Flutter Unit Test

```bash
cd mobile_app
flutter test
```

Pass condition:

- `All tests passed!`

## Test 4: Backend Dry-Run Smoke Test

Start backend:

```bash
cd backend
source .venv/bin/activate
FEEDER_DRY_RUN=1 FEEDER_DB_PATH=/tmp/cat-feeder-smoke.sqlite3 python feeder.py
```

In another terminal:

```bash
curl http://localhost:6767/status
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"07:30"}'
curl http://localhost:6767/schedules
curl -X POST http://localhost:6767/feed-now
curl -i -X POST http://localhost:6767/feed-now
curl -i -X DELETE http://localhost:6767/schedules/1
```

Pass conditions:

- `/status` returns HTTP `200`.
- Schedule create returns HTTP `201`.
- Schedule list contains `07:30`.
- First feed-now returns HTTP `200`.
- Second immediate feed-now returns HTTP `429`.
- Delete schedule returns HTTP `204`.

## Test 5: Invalid Schedule Input

```bash
curl -i -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"7:30"}'
```

Pass condition:

- HTTP `400`.

```bash
curl -i -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"25:99"}'
```

Pass condition:

- HTTP `400`.

## Test 6: Duplicate Schedule

```bash
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"08:00"}'

curl -i -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"08:00"}'
```

Pass condition:

- First request returns HTTP `201`.
- Second request returns HTTP `409`.

## Test 7: Persistence Across Restart

Create a schedule:

```bash
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"09:15"}'
```

Stop backend with `Ctrl+C`.

Restart with the same database path:

```bash
FEEDER_DRY_RUN=1 FEEDER_DB_PATH=/tmp/cat-feeder-smoke.sqlite3 python feeder.py
```

Check:

```bash
curl http://localhost:6767/schedules
```

Pass condition:

- Schedule `09:15` is still present.

## Test 8: Mobile App Connection

Start backend in dry-run mode.

Run app:

```bash
cd mobile_app
flutter run --dart-define=FEEDER_BASE_URL=http://COMPUTER_OR_PI_IP:6767
```

Pass conditions:

- Home screen shows `Online`.
- Last feed and next feed sections render.
- Feed Now shows success message.
- Immediate second Feed Now asks the user to wait before feeding again.
- Schedule add/delete works.

## Test 9: Raspberry Pi Service

On the Pi:

```bash
sudo systemctl status automated-cat-feeder
curl http://localhost:6767/status
```

Pass conditions:

- systemd shows service as active.
- `/status` returns HTTP `200`.
- `scheduler_running` is `true`.
- `servo_mode` is `gpio` when real hardware mode is enabled.

## Test 10: Reboot Persistence

On the Pi, create a schedule:

```bash
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"10:30"}'
```

Reboot:

```bash
sudo reboot
```

After reconnecting:

```bash
curl http://localhost:6767/schedules
curl http://localhost:6767/status
```

Pass conditions:

- Schedule `10:30` is still present.
- `scheduler_running` is `true`.

## Test 11: Servo Calibration

Only run after wiring is checked.

```bash
sudo systemctl stop automated-cat-feeder
cd /opt/automated-cat-feeder/backend
source .venv/bin/activate
FEEDER_DRY_RUN=0 FEEDER_DEBOUNCE_SECONDS=1 python feeder.py
```

In another terminal:

```bash
curl -X POST http://localhost:6767/feed-now
```

Pass conditions:

- Servo opens.
- Servo closes.
- It does not chatter continuously.
- Closed position blocks food.
- Open position releases one controlled portion.

## Ready For Prototype

The prototype is ready when tests 1 through 10 pass and test 11 passes with the empty dispenser. Add food only after servo motion is reliable.
