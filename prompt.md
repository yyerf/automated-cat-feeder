Build a complete local-only smart cat feeder system with two parts:

1. Raspberry Pi 3 backend (Python)
2. Cross-platform mobile app (Flutter)

The system must be robust, minimal, and production-minded (not a toy demo).

---

## GENERAL REQUIREMENTS

* No cloud services
* Works entirely on local WiFi
* Mobile app communicates with Raspberry Pi via HTTP REST API
* Clean, modern, minimal UI (dark mode by default)
* No push notifications; only in-app status updates
* Must handle Raspberry Pi reboot without losing schedules

---

## BACKEND (Raspberry Pi 3, Python)

Use:

* Python 3
* Flask (or FastAPI)
* SQLite (persistent storage)
* APScheduler (NOT cron)

Features:

1. Servo control (GPIO18, PWM)

2. REST API:

   * POST /feed-now → triggers servo immediately
   * GET /schedules → returns all schedules
   * POST /schedules → create schedule (time in HH:MM)
   * DELETE /schedules/{id}
   * GET /status → last feed time + system status

3. Scheduling:

   * Use APScheduler
   * Persist schedules in SQLite
   * On startup:

     * reload all schedules
     * detect missed feedings (if Pi was off)
     * execute missed feeding ONCE safely

4. Safety:

   * Prevent double-trigger within short interval (debounce)
   * Log all feed events
   * Servo returns to closed position after feeding

5. Structure:

   * feeder.py (main app)
   * scheduler logic separated
   * database helper functions

6. Startup:

   * Include systemd service file
   * Auto-start on boot
   * Restart on crash

---

## HARDWARE

* Raspberry Pi 3
* Servo motor on GPIO18 (PWM)
* Include clear comments for wiring:

  * VCC (5V or external)
  * GND (shared)
  * Signal → GPIO18

---

## MOBILE APP (Flutter)

Requirements:

* Clean architecture
* Use HTTP package (no heavy frameworks)
* Base URL configurable (e.g., http://192.168.x.x:5000)

Screens:

1. Home Screen

   * “Feed Now” button (primary CTA)
   * Last fed time
   * Connection status (online/offline)

2. Schedule Screen

   * List of feeding times
   * Add schedule (time picker)
   * Delete schedule

UI Style:

* Minimal
* Smooth animations
* Rounded cards
* Subtle shadows
* Dark theme default
* Accent color (soft green or blue)

State management:

* Lightweight (Provider or Riverpod)

---

## NETWORKING

* Handle errors gracefully (Pi offline, timeout)
* Show user-friendly messages
* Retry logic for requests

---

## EXTRA ROBUSTNESS

* On backend startup:

  * Check if current time passed scheduled time and not executed → run once
* Store last_run per schedule
* Ensure idempotency (no duplicate feeding)

---

## OUTPUT FORMAT

Provide:

1. Full Raspberry Pi backend code (ready to run)
2. requirements.txt
3. systemd service file
4. Flutter app full code (main.dart + structure)
5. Clear instructions to run both

Do NOT skip implementation details.
Do NOT leave TODOs.
Everything must be runnable.

---

## GOAL

A working local smart cat feeder system with:

* Reliable scheduling
* Clean mobile UI
* No cloud dependency

---
