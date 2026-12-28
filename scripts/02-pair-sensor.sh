#!/usr/bin/env bash
# Step 2 (one-time, only needed on a blank/unpaired sensor): format the sensor
# flash and create host-sensor TLS pairing credentials using python-validity's
# init_flash logic. Safe to re-run: refuses to reformat an already partitioned flash.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user
ensure_sensor_present
ensure_sudo
ensure_python_env

log "Stopping fprintd and waiting for the sensor to re-enumerate"
stop_fprintd
sleep 1
wait_for_sensor || die "Sensor did not re-appear after stopping fprintd"

log "Pairing sensor (formats flash only if it has no partition table)"
sudo "$VENV_DIR/bin/python" "$HELPERS_DIR/pair_sensor.py" "$PYVALIDITY_DIR"

log "Waiting for the sensor after pairing"
if ! wait_for_sensor; then
  warn "Sensor did not re-appear after pairing helper exited."
  warn "If the flash was already partitioned this is unexpected; check 'lsusb' and 'journalctl -u fprintd'."
  exit 1
fi

log "Step 2 complete"
