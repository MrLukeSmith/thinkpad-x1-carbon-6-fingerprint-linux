#!/usr/bin/env bash
# Step 5: create the StgWindsor DB2 storage container. Without this, enrollment
# captures fine but fails at commit time with 0x04b3 (ObjectNotFound) on freshly
# formatted flash. Safe to re-run.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user
ensure_sensor_present
ensure_sudo
ensure_python_env

log "Stopping fprintd and waiting for the sensor"
stop_fprintd
sleep 1
wait_for_sensor || die "Sensor did not re-appear after stopping fprintd"

log "Initializing sensor DB2 storage (StgWindsor)"
sudo "$VENV_DIR/bin/python" "$HELPERS_DIR/init_db.py" "$PYVALIDITY_DIR"

log "Waiting for the sensor to reboot after DB init"
wait_for_sensor || die "Sensor did not re-appear after DB init"

log "Step 5 complete"
