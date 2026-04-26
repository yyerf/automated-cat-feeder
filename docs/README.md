# Documentation

This folder is the prototype handbook for the automated cat feeder.

## Start Here

- [Quickstart](QUICKSTART.md): run the backend in dry-run mode and launch the Flutter app.
- [Raspberry Pi Fresh Setup](RASPBERRY_PI_FRESH_SETUP.md): install on a new Pi and make it start automatically on boot.
- [Project Map](PROJECT_MAP.md): where files live and what each one does.
- [Test Plan](TEST_PLAN.md): repeatable test cases for backend, app, reboot behavior, and hardware.

## Build And Configure

- [Backend Guide](BACKEND_GUIDE.md): local Python setup, Raspberry Pi install, and systemd commands.
- [Mobile App Guide](MOBILE_APP_GUIDE.md): Flutter setup, analyzer/test commands, and phone/emulator notes.
- [MacBook Emulator Setup](MACBOOK_EMULATOR_SETUP.md): fresh Mac setup for Flutter, Android Studio, and Android emulator.
- [Configuration](CONFIGURATION.md): environment variables, app URL config, database path, and servo tuning.
- [Hardware Guide](HARDWARE_GUIDE.md): Raspberry Pi 3 wiring, servo safety, and calibration flow.

## Reference

- [API Reference](API_REFERENCE.md): endpoints, request bodies, response examples, and curl commands.
- [Operations Guide](OPERATIONS.md): service management, logs, backups, updates, and health checks.
- [Troubleshooting](TROUBLESHOOTING.md): common errors and how to diagnose them.

## Prototype Definition Of Ready

The project is ready for physical prototype testing when:

- `flutter analyze` reports no issues.
- `flutter test` passes.
- Backend dry-run status, feed-now, schedule create, schedule list, and schedule delete all pass.
- Mobile app shows `Online` when pointed at the backend LAN URL.
- Schedules survive a backend restart or Raspberry Pi reboot.
- Servo movement is calibrated with the dispenser empty before testing with food.
