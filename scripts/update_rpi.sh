#!/usr/bin/env bash
set -euo pipefail

APP_NAME="automated-cat-feeder"
INSTALL_DIR="/opt/${APP_NAME}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_USER="${SUDO_USER:-$(id -un)}"
RUN_GROUP="$(id -gn "${RUN_USER}")"

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "This update script is meant to run on the Raspberry Pi."
  exit 1
fi

if [[ ! -d "${INSTALL_DIR}/backend/.venv" ]]; then
  echo "Existing install not found. Run ./scripts/install_rpi.sh once first."
  exit 1
fi

echo "Updating ${APP_NAME} from ${REPO_ROOT}..."

sudo rsync -a \
  --delete \
  --exclude ".git" \
  --exclude "backend/.venv" \
  --exclude "backend/feeder.sqlite3" \
  --exclude "mobile_app/build" \
  --exclude "mobile_app/.dart_tool" \
  "${REPO_ROOT}/" "${INSTALL_DIR}/"

sudo chown -R "${RUN_USER}:${RUN_GROUP}" "${INSTALL_DIR}"

cd "${INSTALL_DIR}/backend"
sudo -u "${RUN_USER}" .venv/bin/pip install -r requirements.txt

sudo systemctl daemon-reload
sudo systemctl restart "${APP_NAME}"

echo
echo "Updated. Current status:"
sudo systemctl --no-pager --full status "${APP_NAME}" || true
echo
curl -s "http://localhost:6767/status" || true
echo
