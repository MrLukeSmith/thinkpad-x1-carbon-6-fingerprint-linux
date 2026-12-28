#!/usr/bin/env bash
# Step 4: generate the per-sensor host calibration (sensor must be uncovered).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user
ensure_sensor_present
ensure_sudo

if sudo test -f "$CALIB_FILE"; then
  log "Host calibration already exists at $CALIB_FILE; skipping"
  exit 0
fi

[[ -x /usr/bin/synaptics009a-calibrate ]] \
  || die "synaptics009a-calibrate not found. Run scripts/01-install-packages.sh first."

log "Stopping fprintd and waiting for the sensor"
stop_fprintd
sleep 1
wait_for_sensor || die "Sensor did not re-appear after stopping fprintd"

log "Calibrating host sensor - KEEP YOUR HANDS COMPLETELY OFF THE READER"
sudo install -d -m 0700 /var/lib/fprint
sudo /usr/bin/synaptics009a-calibrate --output "$CALIB_FILE"

log "Waiting for the sensor to reboot after calibration"
wait_for_sensor || die "Sensor did not re-appear after calibration"

log "Step 4 complete"
