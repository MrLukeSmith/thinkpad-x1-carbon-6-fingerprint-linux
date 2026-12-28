#!/usr/bin/env bash
# Read-only diagnostic summary for the fingerprint stack.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user

echo "=== System ==="
. /etc/os-release
echo "OS:       ${PRETTY_NAME:-unknown}"
echo "Kernel:   $(uname -r)"
echo "Product:  $(cat /sys/class/dmi/id/product_name 2>/dev/null || echo unknown) / $(cat /sys/class/dmi/id/product_version 2>/dev/null || echo unknown)"
echo "BIOS:     $(cat /sys/class/dmi/id/bios_version 2>/dev/null || echo unknown)"

echo
echo "=== USB fingerprint device ==="
lsusb -d "$USB_ID" 2>/dev/null || echo "NOT FOUND (expected 06cb:009a)"

echo
echo "=== Packages ==="
for p in "$PKG_NAME" libfprint-tod-git fprintd libfprint libfprint-git python-validity open-fprintd; do
  if pacman -Q "$p" >/dev/null 2>&1; then
    pacman -Q "$p"
  fi
done

echo
echo "=== Services / status ==="
echo -n "fprintd active: "; systemctl is-active fprintd 2>/dev/null || true
echo -n "fprintd enabled: "; systemctl is-enabled fprintd 2>/dev/null || true
echo
echo "=== Enrolled fingerprints ==="
fprintd-list "$USER" 2>&1 || true

echo
echo "=== PAM ==="
grep -H pam_fprintd /etc/pam.d/system-auth /etc/pam.d/sudo 2>/dev/null || echo "pam_fprintd not found in system-auth/sudo"

echo
echo "=== Fingerprint files (may prompt for sudo) ==="
sudo -v 2>/dev/null || true
sudo ls -la /var/lib/fprint 2>/dev/null || true

echo
echo "=== Recent fprintd log ==="
journalctl -u fprintd -b --no-pager 2>/dev/null | tail -25 || true
