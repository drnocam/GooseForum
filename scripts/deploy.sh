#!/usr/bin/env bash
# Copies a built binary to a server and restarts the service.
#
# Usage:
#   scripts/deploy.sh user@host [remote_dir] [service_name]
#   BINARY=dist/gooseforum_v1.2.3_linux_amd64/gooseforum scripts/deploy.sh user@host
#
# Defaults: remote_dir=/opt/gooseforum, service_name=gooseforum (systemd).
# The old binary is kept as gooseforum.prev for a quick rollback.
# config.toml and storage/ on the server are never touched.
set -euo pipefail

HOST="${1:?usage: scripts/deploy.sh user@host [remote_dir] [service_name]}"
REMOTE_DIR="${2:-/opt/gooseforum}"
SERVICE="${3:-gooseforum}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "${BINARY:-}" ]]; then
  BINARY="$(ls -td "$ROOT"/dist/gooseforum_*_linux_amd64/gooseforum 2>/dev/null | head -n1 || true)"
fi
[[ -f "${BINARY:-}" ]] || { echo "error: no binary; run scripts/build-release.sh linux/amd64 or set BINARY" >&2; exit 1; }

echo "==> Uploading $BINARY to $HOST:$REMOTE_DIR"
scp "$BINARY" "$HOST:$REMOTE_DIR/gooseforum.new"

echo "==> Swapping binary and restarting $SERVICE"
ssh "$HOST" "set -e
  cd '$REMOTE_DIR'
  chmod +x gooseforum.new
  [ -f gooseforum ] && cp -p gooseforum gooseforum.prev
  mv gooseforum.new gooseforum
  sudo systemctl restart '$SERVICE'
  sleep 2
  systemctl is-active '$SERVICE'"

echo "==> Done. Rollback: ssh $HOST 'cd $REMOTE_DIR && mv gooseforum.prev gooseforum && sudo systemctl restart $SERVICE'"
