# Operations Guide

Use this guide after the feeder is installed on the Raspberry Pi.

## Service Commands

Start:

```bash
sudo systemctl start automated-cat-feeder
```

Stop:

```bash
sudo systemctl stop automated-cat-feeder
```

Restart:

```bash
sudo systemctl restart automated-cat-feeder
```

Enable on boot:

```bash
sudo systemctl enable automated-cat-feeder
```

Disable on boot:

```bash
sudo systemctl disable automated-cat-feeder
```

Status:

```bash
sudo systemctl status automated-cat-feeder
```

Logs:

```bash
journalctl -u automated-cat-feeder -f
```

Recent logs:

```bash
journalctl -u automated-cat-feeder -n 100 --no-pager
```

## Health Checks

From the Pi:

```bash
curl http://localhost:6767/status
```

From another device on WiFi:

```bash
curl http://PI_IP:6767/status
```

Fields to inspect:

- `ok`: should be `true`.
- `system_status`: should be `online`.
- `scheduler_running`: should be `true`.
- `servo_mode`: should be `gpio` on the real Pi.
- `schedule_count`: should match your expected schedule count.
- `recent_events`: useful when debugging feed attempts.

## Backup Database

Database path when running as systemd:

```text
/var/lib/automated-cat-feeder/feeder.sqlite3
```

Stop service before copying:

```bash
sudo systemctl stop automated-cat-feeder
sudo cp /var/lib/automated-cat-feeder/feeder.sqlite3 ~/feeder.sqlite3.backup
sudo systemctl start automated-cat-feeder
```

## Restore Database

```bash
sudo systemctl stop automated-cat-feeder
sudo cp ~/feeder.sqlite3.backup /var/lib/automated-cat-feeder/feeder.sqlite3
sudo chown pi:pi /var/lib/automated-cat-feeder/feeder.sqlite3
sudo systemctl start automated-cat-feeder
```

If your service user is not `pi`, use that username in `chown`.

## Update Code On Pi

From your development machine:

```bash
sudo rsync -a --exclude '.git' ./ /opt/automated-cat-feeder/
```

On the Pi:

```bash
cd /opt/automated-cat-feeder/backend
source .venv/bin/activate
pip install -r requirements.txt
sudo systemctl restart automated-cat-feeder
```

Check:

```bash
sudo systemctl status automated-cat-feeder
curl http://localhost:6767/status
```

## View Schedules And Events

API:

```bash
curl http://localhost:6767/schedules
curl http://localhost:6767/status
```

SQLite:

```bash
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 'select * from schedules order by time;'
sqlite3 /var/lib/automated-cat-feeder/feeder.sqlite3 'select * from feed_events order by id desc limit 20;'
```

## Change Port

Edit installed service:

```bash
sudo nano /etc/systemd/system/automated-cat-feeder.service
```

Change:

```ini
Environment=FEEDER_PORT=6767
```

Reload:

```bash
sudo systemctl daemon-reload
sudo systemctl restart automated-cat-feeder
```

Then update the mobile app URL to match.
