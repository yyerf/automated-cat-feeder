# Quickstart

This is the fastest path to prove the software works before connecting a servo.

## 1. Start Backend In Dry-Run Mode

From the repo root:

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
FEEDER_DRY_RUN=1 python feeder.py
```

Expected output includes a Flask server listening on:

```text
http://127.0.0.1:6767
```

Leave this terminal running.

## 2. Test Backend With Curl

Open a second terminal.

```bash
curl http://localhost:6767/status
```

Expected:

```json
{
  "ok": true,
  "system_status": "online"
}
```

Add a schedule:

```bash
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"07:30"}'
```

List schedules:

```bash
curl http://localhost:6767/schedules
```

Trigger a dry-run feed:

```bash
curl -X POST http://localhost:6767/feed-now
```

Run it again immediately:

```bash
curl -i -X POST http://localhost:6767/feed-now
```

Expected: HTTP `429` because debounce prevents rapid duplicate feeding.

## 3. Run Flutter Checks

```bash
cd mobile_app
flutter pub get
flutter analyze
flutter test
```

Expected:

```text
No issues found!
All tests passed!
```

## 4. Run The Mobile App

If the app runs on the same desktop:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://127.0.0.1:6767
```

If the app runs on a phone, use your computer or Pi LAN IP instead of `localhost`.

Find your computer IP:

```bash
hostname -I
```

Example:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://192.168.1.50:6767
```

## 5. In-App Checks

- Home screen should show `Online`.
- Tap `Feed Now`; it should show a success message.
- Tap `Feed Now` again quickly; it should ask you to wait before feeding again.
- Open `Schedules`.
- Add a feeding time.
- Delete the feeding time.

When these pass, the software is ready for Raspberry Pi and servo testing.
