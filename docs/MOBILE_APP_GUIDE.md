# Mobile App Guide

The mobile app is a Flutter app using `http`, `provider`, and `shared_preferences`.

## Files

- App bootstrap and theme: `mobile_app/lib/main.dart`
- Base URL configuration: `mobile_app/lib/config/app_config.dart`
- API client: `mobile_app/lib/services/feeder_api_client.dart`
- App state: `mobile_app/lib/state/feeder_controller.dart`
- Home screen: `mobile_app/lib/screens/home_screen.dart`
- Schedule screen: `mobile_app/lib/screens/schedule_screen.dart`

## First-Time Setup

From the repo root:

```bash
cd mobile_app
flutter pub get
flutter create --platforms=android,ios --no-overwrite .
```

The `flutter create` command generates Android and iOS platform folders while keeping the custom `lib/` code.

For a fresh MacBook setup, use [MacBook Emulator Setup](MACBOOK_EMULATOR_SETUP.md).

## Validate The App

```bash
flutter analyze
flutter test
```

Expected:

```text
No issues found!
All tests passed!
```

## Run On Desktop Or Emulator

Start the backend first, then:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://127.0.0.1:6767
```

For Android emulator, `localhost` points at the emulator itself. Use this Android emulator host address:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://10.0.2.2:6767
```

For a physical phone, use the computer or Pi LAN IP:

```bash
flutter run --dart-define=FEEDER_BASE_URL=http://192.168.1.50:6767
```

Find the IP on Linux:

```bash
hostname -I
```

## Configure URL In The App

The app has a settings icon in the top-right app bar.

Use it to change the feeder URL after launch:

```text
http://PI_IP:6767
```

The saved URL is stored using `shared_preferences`, so it persists after app restart.

## App Screens

Home:

- Connection status
- `Feed Now`
- Last feed time
- Next feed time
- Schedule count
- Servo mode
- Recent activity

Schedules:

- Add schedule with time picker
- List schedule times
- Delete schedule

## Expected Error Behavior

If the Pi is offline:

- App shows `Offline`.
- Requests show user-friendly error messages.
- Polling retries every 10 seconds.

If feed-now is tapped twice quickly:

- Backend returns HTTP `429`.
- App shows the debounce message instead of pretending the feed succeeded.
