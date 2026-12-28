#!/usr/bin/env bash
# Shared helpers for the ThinkPad X1 Carbon 6th Gen (06cb:009a) fingerprint setup scripts.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPTS_DIR="$REPO_ROOT/scripts"
HELPERS_DIR="$SCRIPTS_DIR/helpers"

USB_VID="06cb"
USB_PID="009a"
USB_ID="${USB_VID}:${USB_PID}"

PKG_NAME="libfprint-2-tod1-synaptics009a"
FW_FILE="/usr/share/libfprint-2-tod1-synaptics009a/6_07f_lenovo_mis_qm.xpfwext"
CALIB_FILE="/var/lib/fprint/.synaptics_06cb_009a_calib.bin"

WORK_DIR="${TMPDIR:-/tmp}/thinkpad-06cb009a-fp"
VENV_DIR="$WORK_DIR/venv"
PYVALIDITY_DIR="$WORK_DIR/python-validity"
PYVALIDITY_COMMIT="a6bbc21dce7b8b3c3cd92378a0b2579a2fb45920"

log()  { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

ensure_normal_user() {
  if [[ ${EUID} -eq 0 ]]; then
    die "Run this as your normal desktop user, not with sudo/root. The script calls sudo where needed (and yay/paru refuse to run as root)."
  fi
}

ensure_sudo() {
  sudo -v || die "sudo authentication failed"
}

ensure_sensor_present() {
  lsusb -d "$USB_ID" >/dev/null 2>&1 \
    || die "Synaptics $USB_ID fingerprint reader not found on USB. Check 'lsusb' and BIOS settings."
}

# Wait until the sensor is on the USB bus and stable for 2 seconds.
wait_for_sensor() {
  local tries="${1:-60}"
  local line i
  for ((i = 1; i <= tries; i++)); do
    line="$(lsusb -d "$USB_ID" 2>/dev/null || true)"
    if [[ -n "$line" ]]; then
      sleep 2
      line="$(lsusb -d "$USB_ID" 2>/dev/null || true)"
      if [[ -n "$line" ]]; then
        printf '    sensor ready: %s\n' "$line"
        return 0
      fi
    fi
    sleep 0.5
  done
  return 1
}

stop_fprintd() {
  sudo systemctl stop fprintd.service 2>/dev/null || true
}

start_fprintd() {
  sudo systemctl start fprintd.service
}

# Clone python-validity at a pinned commit into a temporary directory and create a
# virtualenv with pyusb/cryptography. python-validity is NOT installed as a daemon
# (it conflicts with fprintd); we only reuse its one-time pairing/DB helpers.
ensure_python_env() {
  mkdir -p "$WORK_DIR"

  if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    log "Creating temporary Python virtualenv in $VENV_DIR"
    python3 -m venv "$VENV_DIR"
    "$VENV_DIR/bin/pip" install --quiet pyusb cryptography
  fi

  if [[ ! -d "$PYVALIDITY_DIR/.git" ]]; then
    log "Cloning python-validity into $PYVALIDITY_DIR"
    git clone --quiet https://github.com/uunicorn/python-validity.git "$PYVALIDITY_DIR"
  fi
  git -C "$PYVALIDITY_DIR" fetch --quiet origin "$PYVALIDITY_COMMIT" 2>/dev/null || true
  git -C "$PYVALIDITY_DIR" checkout --quiet "$PYVALIDITY_COMMIT" \
    || die "Could not check out python-validity commit $PYVALIDITY_COMMIT"
}
