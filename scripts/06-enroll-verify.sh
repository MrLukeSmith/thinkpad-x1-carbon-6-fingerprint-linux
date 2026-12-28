#!/usr/bin/env bash
# Step 6: start fprintd, enroll a finger if none is enrolled, and verify it.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

FINGER="${FINGER:-right-index-finger}"

ensure_normal_user
ensure_sensor_present
ensure_sudo

log "Starting fprintd"
start_fprintd
sleep 3
systemctl is-active --quiet fprintd || die "fprintd failed to start. Check: journalctl -u fprintd -b"
wait_for_sensor || die "Sensor not present after starting fprintd"
sleep 2

if fprintd-list "$USER" 2>/dev/null | grep -qE '^[[:space:]]*-[[:space:]]*#[0-9]+'; then
  log "A fingerprint is already enrolled for $USER; skipping enrollment"
else
  log "Enrolling $FINGER for $USER"
  echo "    Press the reader 12 times. Put your finger flat on the oval, press firmly,"
  echo "    hold about 1 second, then lift. Vary the angle between presses."
  echo
  fprintd-enroll -f "$FINGER"
fi

log "Verifying the enrolled fingerprint"
for attempt in 1 2 3; do
  echo
  echo "Attempt $attempt/3: press the reader firmly and hold ~1 second when 'Verifying' appears."
  read -rp "Press Enter when you are ready... " _
  if fprintd-verify; then
    log "Fingerprint verification succeeded (verify-match)"
    echo
    grep -H pam_fprintd /etc/pam.d/system-auth /etc/pam.d/sudo 2>/dev/null \
      || warn "pam_fprintd was not found in system-auth/sudo. You can enable it with: sudo synaptics009a-pam"
    echo
    echo "Done. Keep password authentication available as a fallback."
    exit 0
  fi
  echo "No match - a quick/light tap is often rejected. Try again with a firmer, ~1 second press."
done

die "Verification failed 3 times. Try re-enrolling: fprintd-delete \"$USER\", then re-run scripts/06-enroll-verify.sh"
