#!/usr/bin/env bash
set -euo pipefail

APP_NAME="automated-cat-feeder"
INSTALL_DIR="/opt/${APP_NAME}"
DATA_DIR="/var/lib/${APP_NAME}"
SERVICE_FILE="/etc/systemd/system/${APP_NAME}.service"
ENV_FILE="/etc/default/${APP_NAME}"
PORT="${FEEDER_PORT:-6767}"
DRY_RUN="${FEEDER_DRY_RUN:-0}"
DEBOUNCE_SECONDS="${FEEDER_DEBOUNCE_SECONDS:-60}"
TIMEZONE="${FEEDER_TIMEZONE:-}"
SERVO_CONFIG_PATH="${FEEDER_SERVO_CONFIG_PATH:-${DATA_DIR}/servo_calibration.json}"
SERVO_CLOSED_DUTY="${FEEDER_SERVO_CLOSED_DUTY:-}"
SERVO_OPEN_DUTY="${FEEDER_SERVO_OPEN_DUTY:-}"
SERVO_CLOSED_ANGLE="${FEEDER_SERVO_CLOSED_ANGLE:-}"
SERVO_OPEN_ANGLE="${FEEDER_SERVO_OPEN_ANGLE:-}"
SERVO_MIN_DUTY="${FEEDER_SERVO_MIN_DUTY:-}"
SERVO_MAX_DUTY="${FEEDER_SERVO_MAX_DUTY:-}"
SERVO_MAX_ANGLE="${FEEDER_SERVO_MAX_ANGLE:-}"
SERVO_REVERSE="${FEEDER_SERVO_REVERSE:-}"
SERVO_MOVE_SECONDS="${FEEDER_SERVO_MOVE_SECONDS:-}"
SERVO_HOLD_SECONDS="${FEEDER_SERVO_HOLD_SECONDS:-}"
RUN_USER="${SUDO_USER:-$(id -un)}"
RUN_GROUP="$(id -gn "${RUN_USER}")"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "This installer is meant to run on Raspberry Pi OS/Linux."
  exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
  echo "sudo is required."
  exit 1
fi

echo "Installing ${APP_NAME} for user ${RUN_USER}..."

sudo apt-get update
sudo apt-get install -y \
  python3 \
  python3-dev \
  python3-pip \
  python3-venv \
  python3-rpi.gpio \
  build-essential \
  curl \
  sqlite3 \
  rsync

sudo mkdir -p "${INSTALL_DIR}" "${DATA_DIR}"
sudo rsync -a \
  --delete \
  --exclude ".git" \
  --exclude "backend/.venv" \
  --exclude "backend/feeder.sqlite3" \
  --exclude "mobile_app/build" \
  --exclude ".dart_tool" \
  "${REPO_ROOT}/" "${INSTALL_DIR}/"

sudo chown -R "${RUN_USER}:${RUN_GROUP}" "${INSTALL_DIR}" "${DATA_DIR}"

cd "${INSTALL_DIR}/backend"
sudo -u "${RUN_USER}" python3 -m venv --system-site-packages .venv
sudo -u "${RUN_USER}" .venv/bin/python -m pip install --upgrade pip
sudo -u "${RUN_USER}" .venv/bin/pip install -r requirements.txt

if getent group gpio >/dev/null 2>&1; then
  sudo usermod -aG gpio "${RUN_USER}"
  SUPPLEMENTARY_GROUPS="SupplementaryGroups=gpio"
else
  SUPPLEMENTARY_GROUPS=""
fi

sudo tee "${ENV_FILE}" >/dev/null <<EOF
FEEDER_HOST=0.0.0.0
FEEDER_PORT=${PORT}
FEEDER_DB_PATH=${DATA_DIR}/feeder.sqlite3
FEEDER_SERVO_CONFIG_PATH=${SERVO_CONFIG_PATH}
FEEDER_DRY_RUN=${DRY_RUN}
FEEDER_DEBOUNCE_SECONDS=${DEBOUNCE_SECONDS}
EOF

if [[ -n "${TIMEZONE}" ]]; then
  echo "FEEDER_TIMEZONE=${TIMEZONE}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_CLOSED_DUTY}" ]]; then
  echo "FEEDER_SERVO_CLOSED_DUTY=${SERVO_CLOSED_DUTY}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_OPEN_DUTY}" ]]; then
  echo "FEEDER_SERVO_OPEN_DUTY=${SERVO_OPEN_DUTY}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_CLOSED_ANGLE}" ]]; then
  echo "FEEDER_SERVO_CLOSED_ANGLE=${SERVO_CLOSED_ANGLE}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_OPEN_ANGLE}" ]]; then
  echo "FEEDER_SERVO_OPEN_ANGLE=${SERVO_OPEN_ANGLE}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_MIN_DUTY}" ]]; then
  echo "FEEDER_SERVO_MIN_DUTY=${SERVO_MIN_DUTY}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_MAX_DUTY}" ]]; then
  echo "FEEDER_SERVO_MAX_DUTY=${SERVO_MAX_DUTY}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_MAX_ANGLE}" ]]; then
  echo "FEEDER_SERVO_MAX_ANGLE=${SERVO_MAX_ANGLE}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_REVERSE}" ]]; then
  echo "FEEDER_SERVO_REVERSE=${SERVO_REVERSE}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_MOVE_SECONDS}" ]]; then
  echo "FEEDER_SERVO_MOVE_SECONDS=${SERVO_MOVE_SECONDS}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

if [[ -n "${SERVO_HOLD_SECONDS}" ]]; then
  echo "FEEDER_SERVO_HOLD_SECONDS=${SERVO_HOLD_SECONDS}" | sudo tee -a "${ENV_FILE}" >/dev/null
fi

sudo tee "${SERVICE_FILE}" >/dev/null <<EOF
[Unit]
Description=Local Smart Cat Feeder API
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=${RUN_USER}
Group=${RUN_GROUP}
${SUPPLEMENTARY_GROUPS}
WorkingDirectory=${INSTALL_DIR}/backend
EnvironmentFile=${ENV_FILE}
ExecStart=${INSTALL_DIR}/backend/.venv/bin/python ${INSTALL_DIR}/backend/feeder.py
Restart=on-failure
RestartSec=5
StateDirectory=${APP_NAME}

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now "${APP_NAME}"

echo
echo "Installed. Service status:"
sudo systemctl --no-pager --full status "${APP_NAME}" || true
echo
echo "Pi API URL:"
HOST_IP="$(hostname -I | awk '{print $1}')"
echo "  http://${HOST_IP:-PI_IP}:${PORT}"
echo
echo "Useful commands:"
echo "  sudo systemctl status ${APP_NAME}"
echo "  journalctl -u ${APP_NAME} -f"
echo "  curl http://localhost:${PORT}/status"
