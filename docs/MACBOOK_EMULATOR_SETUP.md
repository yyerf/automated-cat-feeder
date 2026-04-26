# MacBook Android Emulator Setup

This guide sets up a new MacBook to run the Flutter mobile app in an Android emulator.

It is written for a fresh macOS install and assumes your MacBook is probably Apple Silicon, such as M1, M2, M3, or M4.

Official references:

- Flutter Android setup for macOS: <https://docs.flutter.dev/get-started/install/macos/mobile-android>
- Android Studio install guide: <https://developer.android.com/studio/install>

## Goal

By the end, you should be able to run:

```bash
flutter run -d emulator-5554 --dart-define=FEEDER_BASE_URL=http://10.0.2.2:6767
```

That runs the Flutter app in the Android emulator and points it at the backend running on the same Mac.

## Important URL Rule

When the backend runs on the same Mac as the Android emulator:

```text
Use http://10.0.2.2:6767
```

Do not use:

```text
http://localhost:6767
```

Inside an Android emulator, `localhost` means the emulator itself. `10.0.2.2` is the special Android emulator address for your Mac host.

If the backend runs on a Raspberry Pi instead:

```text
Use http://PI_IP:6767
```

Example:

```text
http://192.168.1.43:6767
```

## Step 1: Install Rosetta On Apple Silicon

On Apple Silicon Macs, install Rosetta because parts of the Android/Flutter toolchain can still need it.

```bash
softwareupdate --install-rosetta --agree-to-license
```

If it says Rosetta is already installed, that is fine.

## Step 2: Install Git

Check Git:

```bash
git --version
```

If macOS prompts you to install Command Line Tools, accept it.

You can also install Command Line Tools manually:

```bash
xcode-select --install
```

## Step 3: Install Flutter

Create a development folder:

```bash
mkdir -p ~/development
cd ~/development
```

Clone Flutter stable:

```bash
git clone https://github.com/flutter/flutter.git -b stable
```

Add Flutter to your shell path.

For the default macOS Zsh shell:

```bash
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

Check Flutter:

```bash
flutter --version
```

Run doctor:

```bash
flutter doctor -v
```

At this point Android will probably not be complete yet. That is expected.

## Step 4: Install Android Studio

Download Android Studio from:

```text
https://developer.android.com/studio
```

For Apple Silicon, choose the Apple Silicon / ARM Mac download.

Install:

1. Open the `.dmg`.
2. Drag Android Studio into `Applications`.
3. Open Android Studio.
4. Complete the first-run setup wizard.
5. Choose the standard setup unless you have a reason to customize it.

## Step 5: Install Android SDK Tools

Open Android Studio.

Go to:

```text
Android Studio -> Settings -> Languages & Frameworks -> Android SDK
```

On some versions:

```text
Android Studio -> Preferences -> Appearance & Behavior -> System Settings -> Android SDK
```

In `SDK Platforms`, install one recent Android platform.

Good choices:

```text
Android 15 / API 35
Android 16 / API 36
```

In `SDK Tools`, install or confirm these are checked:

```text
Android SDK Build-Tools
Android SDK Command-line Tools
Android Emulator
Android SDK Platform-Tools
```

Click `Apply` and wait for downloads to finish.

## Step 6: Accept Android Licenses

In Terminal:

```bash
flutter doctor --android-licenses
```

Press `y` for each license prompt.

Then run:

```bash
flutter doctor -v
```

The Android toolchain section should now be green or much closer to green.

## Step 7: Create An Android Emulator

Open Android Studio.

Go to:

```text
Tools -> Device Manager
```

Create a new virtual device:

1. Click `+`.
2. Choose a normal phone profile, such as `Pixel 7`, `Pixel 8`, or `Medium Phone`.
3. Click `Next`.
4. Pick a system image.

For Apple Silicon:

```text
Prefer ARM64 / arm64-v8a images.
```

Good image choices:

```text
Google APIs ARM64
API 35 or API 36
```

Avoid Intel-only `x86_64` images on Apple Silicon unless Android Studio specifically marks them as supported for your setup.

Recommended emulator settings:

```text
RAM: 2048 MB or 3072 MB
Cores: 2 to 4
Graphics: Automatic
```

Click `Finish`.

## Step 8: Start The Emulator

From Android Studio:

```text
Tools -> Device Manager -> click Play on the emulator
```

Or from Terminal:

```bash
flutter emulators
```

Example output:

```text
Pixel_8_API_35 • Pixel 8 API 35 • Google • android
```

Launch it:

```bash
flutter emulators --launch Pixel_8_API_35
```

Wait until the Android home screen is visible.

Check devices:

```bash
flutter devices
```

Expected:

```text
emulator-5554 • android
```

## Step 9: Move Or Clone This Project Onto The Mac

Option A, if the project is in GitHub:

```bash
mkdir -p ~/projects
cd ~/projects
git clone YOUR_REPO_URL automated-cat-feeder
cd automated-cat-feeder
```

Option B, if copying from your Linux laptop:

```bash
mkdir -p ~/projects
```

Then copy the folder using your preferred method, such as a zip file, external drive, or `rsync`.

Example from the Linux laptop:

```bash
rsync -av --exclude backend/.venv --exclude mobile_app/build \
  ~/projects/automated-cat-feeder/ \
  YOUR_MAC_USERNAME@YOUR_MAC_IP:~/projects/automated-cat-feeder/
```

## Step 10: Start The Backend On The Mac

Use dry-run mode first.

```bash
cd ~/projects/automated-cat-feeder/backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
FEEDER_DRY_RUN=1 FEEDER_HOST=0.0.0.0 python feeder.py
```

Leave this terminal running.

Check backend from another Mac terminal:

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

## Step 11: Run Flutter Checks

Open a new terminal:

```bash
cd ~/projects/automated-cat-feeder/mobile_app
flutter pub get
flutter analyze
flutter test
```

Expected:

```text
No issues found!
All tests passed!
```

## Step 12: Run The App In The Android Emulator

Use `10.0.2.2` when backend is running on the same Mac:

```bash
cd ~/projects/automated-cat-feeder/mobile_app
flutter run -d emulator-5554 --dart-define=FEEDER_BASE_URL=http://10.0.2.2:6767
```

If your emulator has a different device ID, list devices:

```bash
flutter devices
```

Then replace `emulator-5554` with the shown ID.

## Step 13: In-App Prototype Test

In the emulator:

1. App opens to the Home screen.
2. Connection status should show `Online`.
3. Tap `Feed Now`.
4. You should see a success message.
5. Tap `Feed Now` again immediately.
6. You should see a friendly message asking you to wait before feeding again.
7. Open `Schedules`.
8. Add a feeding time.
9. Confirm it appears in the list.
10. Delete the feeding time.

## Step 14: If Backend Runs On Raspberry Pi

If the backend is on the Pi instead of the Mac, find the Pi IP:

```bash
hostname -I
```

On the Mac, run:

```bash
curl http://PI_IP:6767/status
```

Then launch:

```bash
flutter run -d emulator-5554 --dart-define=FEEDER_BASE_URL=http://PI_IP:6767
```

Example:

```bash
flutter run -d emulator-5554 --dart-define=FEEDER_BASE_URL=http://192.168.1.43:6767
```

## Troubleshooting

### `flutter: command not found`

Reload your shell:

```bash
source ~/.zshrc
```

Check:

```bash
echo $PATH
ls ~/development/flutter/bin/flutter
```

### Android Toolchain Is Not Green

Run:

```bash
flutter doctor -v
```

Common fixes:

```bash
flutter doctor --android-licenses
```

Then open Android Studio SDK Manager and confirm these are installed:

```text
Android SDK Command-line Tools
Android SDK Platform-Tools
Android Emulator
Android SDK Build-Tools
```

### No Emulators Listed

Check:

```bash
flutter emulators
```

If none are listed:

1. Open Android Studio.
2. Go to `Tools -> Device Manager`.
3. Create a phone emulator.
4. Start it once from Android Studio.
5. Run `flutter devices`.

### Emulator Is Very Slow

Use a smaller virtual device:

```text
Medium Phone
Pixel 7
Pixel 8
```

Recommended:

```text
Cores: 2
RAM: 2048 MB
Graphics: Automatic
```

Avoid tablet, foldable, Wear OS, and very high-resolution profiles while prototyping.

### App Shows Offline In Emulator

If backend is on the same Mac, use:

```text
http://10.0.2.2:6767
```

If backend is on a Pi, use:

```text
http://PI_IP:6767
```

Check backend:

```bash
curl http://localhost:6767/status
```

If using the Pi:

```bash
curl http://PI_IP:6767/status
```

### macOS Firewall Blocks The Backend

If the emulator or another device cannot reach the backend, check:

```text
System Settings -> Network -> Firewall
```

For same-Mac Android emulator with `10.0.2.2`, firewall is usually not the issue. For phones or another computer, firewall can matter.

### Gradle Or Android Build Fails

Try:

```bash
cd ~/projects/automated-cat-feeder/mobile_app
flutter clean
flutter pub get
flutter run -d emulator-5554 --dart-define=FEEDER_BASE_URL=http://10.0.2.2:6767
```

Also run:

```bash
flutter doctor -v
```

Fix the first red Android item before chasing app code.

## MacBook Ready Checklist

- `flutter --version` works.
- `flutter doctor -v` has Android toolchain working.
- Android Studio Device Manager has one phone emulator.
- `flutter devices` shows `emulator-5554` or another Android emulator ID.
- Backend dry-run returns `ok: true`.
- `flutter analyze` passes.
- `flutter test` passes.
- App launches in emulator.
- App shows `Online`.
- Feed Now and schedule add/delete work.
