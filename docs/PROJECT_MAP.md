# Project Map

Use this guide when you need to know where to change something.

## Top Level

```text
README.md
docs/
automated-cat-feeder.service
backend/
mobile_app/
prompt.md
```

- `README.md`: short overview and main setup commands.
- `docs/`: detailed guides, commands, test cases, and troubleshooting.
- `automated-cat-feeder.service`: Raspberry Pi systemd service.
- `backend/`: Python API, scheduler, database, and servo control.
- `mobile_app/`: Flutter app source.
- `prompt.md`: original project request. This is not used at runtime.

## Backend Files

```text
backend/feeder.py
backend/scheduler_logic.py
backend/db.py
backend/servo.py
backend/requirements.txt
```

- `backend/feeder.py`: Flask app entrypoint. Defines `/status`, `/feed-now`, `/schedules`, and delete schedule route.
- `backend/scheduler_logic.py`: APScheduler setup, feed debounce, missed-feed startup reconciliation, and schedule job management.
- `backend/db.py`: SQLite schema and helper functions for schedules and feed events.
- `backend/servo.py`: GPIO18 servo driver. Also supports dry-run mode when GPIO is unavailable.
- `backend/requirements.txt`: Python dependencies.

## Mobile App Files

```text
mobile_app/lib/main.dart
mobile_app/lib/config/app_config.dart
mobile_app/lib/services/feeder_api_client.dart
mobile_app/lib/state/feeder_controller.dart
mobile_app/lib/models/
mobile_app/lib/screens/
mobile_app/lib/widgets/
mobile_app/test/widget_test.dart
```

- `mobile_app/lib/main.dart`: app theme, navigation shell, settings sheet, and app bootstrap.
- `mobile_app/lib/config/app_config.dart`: default feeder base URL and saved URL logic.
- `mobile_app/lib/services/feeder_api_client.dart`: HTTP calls, timeout handling, retries, and API error parsing.
- `mobile_app/lib/state/feeder_controller.dart`: app state, polling, feed-now action, schedule CRUD, and connection state.
- `mobile_app/lib/models/`: JSON models for status, feed result, schedules, and feed events.
- `mobile_app/lib/screens/home_screen.dart`: feed-now, status, and recent activity UI.
- `mobile_app/lib/screens/schedule_screen.dart`: schedule list, add schedule, and delete schedule UI.
- `mobile_app/lib/widgets/`: reusable UI pieces.
- `mobile_app/test/widget_test.dart`: basic Flutter construction test.

## Runtime Data Locations

Local dry-run default database:

```text
backend/feeder.sqlite3
```

Systemd service database on Raspberry Pi:

```text
/var/lib/automated-cat-feeder/feeder.sqlite3
```

Systemd service install path:

```text
/etc/systemd/system/automated-cat-feeder.service
```

Recommended project install path on Raspberry Pi:

```text
/opt/automated-cat-feeder
```
