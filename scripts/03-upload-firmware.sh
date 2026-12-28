#!/usr/bin/env bash
# Step 3: upload the QMatcher firmware extension (6_07f_lenovo_mis_qm.xpfwext)
# into sensor flash partition 2. Uses the uploader directly (not the packaged
# synaptics009a-setup wrapper, whose --check call reboots the sensor and races
# with the immediately following upload).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user
ensure_sensor_present
ensure_sudo

[[ -x /usr/bin/synaptics009a-upload-fwext ]] \
  || die "synaptics009a-upload-fwext not found. Run scripts/01-install-packages.sh first."
[[ -f "$FW_FILE" ]] \
  || die "Firmware image $FW_FILE not found. Reinstall $PKG_NAME."

log "Stopping fprintd and waiting for the sensor"
stop_fprintd
sleep 1
wait_for_sensor || die "Sensor did not re-appear after stopping fprintd"

log "Uploading firmware extension to flash partition 2"
sudo /usr/bin/synaptics009a-upload-fwext "$FW_FILE"

log "Waiting for the sensor to reboot after firmware upload"
wait_for_sensor || die "Sensor did not re-appear after firmware upload"

log "Step 3 complete"
