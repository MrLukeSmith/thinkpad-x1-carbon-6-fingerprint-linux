#!/usr/bin/env bash
# Run all setup steps in order. Run as your normal desktop user.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user
ensure_sensor_present

echo "This will:"
echo "  1. install libfprint-2-tod1-synaptics009a (AUR) + deps"
echo "  2. pair the sensor flash if it is unpartitioned (one-time, destructive to sensor flash)"
echo "  3. upload the QMatcher firmware extension"
echo "  4. calibrate the sensor (keep hands off the reader)"
echo "  5. initialize DB2 storage (StgWindsor)"
echo "  6. start fprintd, enroll a finger and verify it"
echo
read -rp "Continue? [y/N] " answer
case "$answer" in
  y|Y|yes|YES) ;;
  *) echo "Aborted."; exit 0 ;;
esac

sudo -v || die "sudo authentication failed"

log "Step 1/6: packages"
"$SCRIPTS_DIR/01-install-packages.sh"

log "Step 2/6: pairing sensor"
"$SCRIPTS_DIR/02-pair-sensor.sh"

log "Step 3/6: firmware upload"
"$SCRIPTS_DIR/03-upload-firmware.sh"

log "Step 4/6: calibration"
"$SCRIPTS_DIR/04-calibrate.sh"

log "Step 5/6: DB2 storage init"
"$SCRIPTS_DIR/05-init-db.sh"

log "Step 6/6: enrollment and verification"
"$SCRIPTS_DIR/06-enroll-verify.sh"

log "All steps finished"
