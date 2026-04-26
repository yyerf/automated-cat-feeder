# Raspberry Pi Fresh Setup

Use this when the Raspberry Pi is new and you want the feeder to run by itself after boot.

The Raspberry Pi runs the backend, schedule storage, and servo control. The phone app is only a remote control on the same WiFi.

## What You Need

- Raspberry Pi with Raspberry Pi OS installed.
- WiFi configured on the Pi.
- SSH or keyboard/monitor access.
- Servo signal wired to GPIO18, physical pin 12.
- A separate 5V servo power supply is strongly recommended.

## 1. Prepare Raspberry Pi OS

In Raspberry Pi Imager:

1. Choose Raspberry Pi OS Lite or Desktop.
2. Set hostname, username, password, WiFi, and locale.
3. Enable SSH.
4. Write the microSD card and boot the Pi.

On the Pi, update packages:

```bash
sudo apt update
sudo apt full-upgrade -y
sudo reboot
```

After reboot, confirm the Pi IP:

```bash
hostname -I
```

Write down the first IP address. Example:

```text
192.168.1.43
```

## 2. Copy This Project To The Pi

From your MacBook, copy the project folder to the Pi.

Replace `PI_USER` and `PI_IP`:

```bash
rsync -a --exclude '.git' \
  /Users/jill/Documents/kyla-project-automation/automated-cat-feeder/ \
  PI_USER@PI_IP:~/automated-cat-feeder/
```

Then SSH into the Pi:

```bash
ssh PI_USER@PI_IP
cd ~/automated-cat-feeder
```

## 3. Install The Automated Service

For real servo mode:

```bash
./scripts/install_rpi.sh
```

For safe software-only testing first:

```bash
FEEDER_DRY_RUN=1 ./scripts/install_rpi.sh
```

After the first install, use the faster update script for normal code changes:

```bash
./scripts/update_rpi.sh
```

It skips OS package installation and only updates project files, Python requirements, and restarts the service.

The installer does these things:

- Installs Python, SQLite, GPIO support, and system tools.
- Copies the project to `/opt/automated-cat-feeder`.
- Creates a Python virtual environment.
- Installs backend dependencies.
- Creates persistent database storage at `/var/lib/automated-cat-feeder`.
- Creates and starts a `systemd` service.
- Enables auto-start after reboot.

## 4. Check That It Is Running

On the Pi:

```bash
sudo systemctl status automated-cat-feeder
curl http://localhost:6767/status
```

Expected fields:

```json
{
  "ok": true,
  "system_status": "online",
  "scheduler_running": true
}
```

Check the servo mode:

- `"servo_mode": "dry_run"` means test mode. No motor movement.
- `"servo_mode": "gpio"` means real servo mode.

Watch logs:

```bash
journalctl -u automated-cat-feeder -f
```

## 5. Confirm Auto-Start After Reboot

Reboot:

```bash
sudo reboot
```

SSH back in and check:

```bash
sudo systemctl status automated-cat-feeder
curl http://localhost:6767/status
```

If this works, the Pi is now automated. It will keep schedules in SQLite and start the feeder service after every boot.

## 6. Connect The Phone App

The phone must be on the same WiFi as the Pi.

Use this URL in the app:

```text
http://PI_IP:6767
```

Example:

```text
http://192.168.1.43:6767
```

If running from your MacBook onto the Android emulator, use:

```bash
cd mobile_app
flutter run -d emulator-5554 --dart-define=FEEDER_BASE_URL=http://PI_IP:6767
```

If you are running the app directly on a physical phone later, build/install it with the Pi URL or add a settings screen for changing the URL.

## 7. Wire The Servo

Use BCM GPIO18, physical pin 12.

```text
Servo signal -> Raspberry Pi GPIO18, physical pin 12
Servo VCC    -> External 5V servo supply
Servo GND    -> External supply GND
Servo GND    -> Raspberry Pi GND
```

If an Arduino is acting as the 5V/GND source, still connect the Raspberry Pi GND to the same Arduino/servo GND:

```text
Raspberry Pi GPIO18 -> Servo signal
Raspberry Pi GND    -> Arduino GND / servo GND
Arduino 5V          -> Servo VCC
```

The shared ground is required.

## 8. First Real Servo Test

Keep the feeder empty.

If you installed in dry-run mode, switch to real GPIO mode:

```bash
sudo sed -i 's/^FEEDER_DRY_RUN=.*/FEEDER_DRY_RUN=0/' /etc/default/automated-cat-feeder
sudo systemctl restart automated-cat-feeder
```

Confirm:

```bash
curl http://localhost:6767/status
```

Look for:

```json
"servo_mode": "gpio"
```

Trigger one feed:

```bash
curl -X POST http://localhost:6767/feed-now
```

Expected:

1. Servo opens.
2. Servo pauses briefly.
3. Servo closes.
4. Servo stops buzzing.

## 9. Tune The Servo

Edit:

```bash
sudo nano /opt/automated-cat-feeder/backend/servo.py
```

Tune these values in small steps:

```python
closed_duty=2.5
open_duty=7.5
move_seconds=0.55
hold_seconds=0.65
```

Restart after changes:

```bash
sudo systemctl restart automated-cat-feeder
```

## 10. Daily Commands

Status:

```bash
sudo systemctl status automated-cat-feeder
```

Logs:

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

Start:

```bash
sudo systemctl start automated-cat-feeder
```

View saved schedules:

```bash
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 'select * from schedules;'
```

View recent feed events:

```bash
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 \
  'select id, fed_at, source, success, message from feed_events order by id desc limit 10;'
```

## Safety Checklist

- Test with an empty feeder first.
- Use a separate 5V power supply for the servo.
- Share ground between the Pi and servo power supply.
- Keep the default safety pause at 60 seconds.
- Confirm the gate fully closes before adding food.
- Watch the first several real feed cycles.
