# API Reference

Base URL:

```text
http://PI_IP:6767
```

For local dry-run:

```text
http://localhost:6767
```

## GET /status

Returns system status, scheduler status, last feed, next feed, servo mode, and recent events.

Command:

```bash
curl http://localhost:6767/status
```

Important response fields:

```json
{
  "ok": true,
  "system_status": "online",
  "server_time": "2026-04-26T12:30:00+08:00",
  "last_feed_time": null,
  "last_feed_source": null,
  "scheduler_running": true,
  "schedule_count": 0,
  "next_feed_time": null,
  "debounce_seconds": 60,
  "servo_mode": "dry_run",
  "recent_events": []
}
```

## POST /feed-now

Triggers an immediate feed unless debounce blocks it.

Command:

```bash
curl -X POST http://localhost:6767/feed-now
```

Success response:

```json
{
  "performed": true,
  "success": true,
  "debounced": false,
  "message": "Dry-run dispense completed.",
  "fed_at": "2026-04-26T12:30:00+08:00"
}
```

Debounce response:

```text
HTTP 429
```

```json
{
  "performed": false,
  "success": false,
  "debounced": true,
  "message": "Skipped because the last successful feed was 3 seconds ago.",
  "fed_at": null
}
```

## GET /servo/config

Returns the current servo tuning values.

Command:

```bash
curl http://localhost:6767/servo/config
```

Response:

```json
{
  "pin": 18,
  "frequency_hz": 50,
  "closed_duty": 2.5,
  "open_duty": 7.5,
  "closed_angle": 0,
  "open_angle": 180,
  "min_duty": 2.5,
  "max_duty": 12.5,
  "max_angle": 360,
  "reverse": false,
  "move_seconds": 0.55,
  "hold_seconds": 0.65,
  "calibration_saved": true,
  "calibration_path": "/var/lib/automated-cat-feeder/servo_calibration.json",
  "mode": "gpio"
}
```

## POST /servo/test-position

Moves the servo to one 0-360 degree position for a short calibration test. This does not create a feed event and does not use the normal feeding safety pause.

Use with an empty feeder.

Command:

```bash
curl -X POST http://localhost:6767/servo/test-position \
  -H 'Content-Type: application/json' \
  -d '{"angle":180,"hold_seconds":1.2}'
```

Response:

```json
{
  "ok": true,
  "angle": 180,
  "duty": 7.5,
  "message": "Servo moved to 180 degrees."
}
```

## POST /servo/calibration

Saves the tested angle as the real open or closed position. Feed Now and scheduled feeds use these saved positions immediately.

Command:

```bash
curl -X POST http://localhost:6767/servo/calibration \
  -H 'Content-Type: application/json' \
  -d '{"open_angle":215}'
```

You can save either value, or both:

```json
{
  "closed_angle": 15,
  "open_angle": 215,
  "reverse": true
}
```

Response:

```json
{
  "ok": true,
  "servo_config": {
    "closed_angle": 15,
    "open_angle": 215,
    "reverse": true,
    "calibration_saved": true
  }
}
```

## GET /schedules

Lists all schedules.

Command:

```bash
curl http://localhost:6767/schedules
```

Response:

```json
{
  "schedules": [
    {
      "id": 1,
      "time": "07:30",
      "enabled": true,
      "last_run_date": null,
      "created_at": "2026-04-26T12:30:00+08:00"
    }
  ]
}
```

## POST /schedules

Creates a schedule. Time must be 24-hour `HH:MM`.

Command:

```bash
curl -X POST http://localhost:6767/schedules \
  -H 'Content-Type: application/json' \
  -d '{"time":"07:30"}'
```

Success:

```text
HTTP 201
```

```json
{
  "id": 1,
  "time": "07:30",
  "enabled": true,
  "last_run_date": null,
  "created_at": "2026-04-26T12:30:00+08:00"
}
```

Invalid time:

```text
HTTP 400
```

```json
{
  "error": "time must use 24-hour HH:MM format"
}
```

Duplicate time:

```text
HTTP 409
```

```json
{
  "error": "schedule already exists for 07:30"
}
```

## DELETE /schedules/{id}

Deletes a schedule.

Command:

```bash
curl -i -X DELETE http://localhost:6767/schedules/1
```

Success:

```text
HTTP 204
```

Not found:

```text
HTTP 404
```

```json
{
  "error": "schedule not found"
}
```
