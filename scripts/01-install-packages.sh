#!/usr/bin/env bash
# Step 1: install the AUR package that provides the native libfprint TOD driver
# plus the firmware uploader/calibrator helpers.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

ensure_normal_user
ensure_sensor_present

# shellcheck disable=SC1091
. /etc/os-release
case " ${ID:-} ${ID_LIKE:-} " in
  *arch*|*endeavouros*) ;;
  *) warn "This guide targets Arch-based systems; ${PRETTY_NAME:-this OS} may not have the AUR packages." ;;
esac

AUR_HELPER="$(command -v yay || command -v paru || true)"
[[ -n "$AUR_HELPER" ]] || die "No AUR helper found. Install yay or paru first."

log "Installing $PKG_NAME from the AUR (pulls in libfprint-tod-git, fprintd and build deps)"
echo "    Note: if stock 'libfprint' is installed, the AUR helper may replace it with libfprint-tod-git."
"$AUR_HELPER" -S --needed --noconfirm "$PKG_NAME"

log "Installed fingerprint packages"
pacman -Q "$PKG_NAME" libfprint-tod-git fprintd
