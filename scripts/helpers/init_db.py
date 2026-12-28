#!/usr/bin/env python3
"""Create the `StgWindsor` DB2 storage container on a freshly flashed 06cb:009a sensor.

After pairing + firmware extension + calibration, the on-flash biometric database
is still empty. The native libfprint TOD driver expects the `StgWindsor` container
to exist and fails enrollment with 0x04b3 (ObjectNotFound) otherwise.

Reuses python-validity's TLS + DB2 code against a temporary checkout.

Usage: sudo <venv>/bin/python init_db.py /path/to/python-validity
"""
import logging
import sys
import time
import traceback

if len(sys.argv) < 2:
    print("usage: init_db.py /path/to/python-validity", file=sys.stderr)
    sys.exit(2)

sys.path.insert(0, sys.argv[1])
logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

from validitysensor.blobs import init_hardcoded, init_hardcoded_clean_slate
from validitysensor.db import db
from validitysensor.flash import get_fw_info, read_tls_flash
from validitysensor.init_data_dir import init_data_dir
from validitysensor.sensor import RebootException, reboot
from validitysensor.tls import tls
from validitysensor.usb import usb
from validitysensor.util import assert_status, unhex


def st(r):
    return int.from_bytes(r[:2], "little") if len(r) >= 2 else None


def cmd_retry(label, data, retries=20):
    r = b""
    for i in range(retries):
        r = usb.cmd(data)
        s = st(r)
        if s == 0x0104:
            print(f"  {label}: sensor busy (0x0104), retry {i + 1}")
            time.sleep(0.5)
            continue
        print(f"  {label}: status=0x{s:04x} len={len(r)}")
        return r
    return r


def main():
    print("Opening sensor and resetting USB device for a clean start...")
    usb.open()
    try:
        usb.dev.reset()
    except Exception as e:
        print("  reset warning:", repr(e))
    try:
        usb.close()
    except Exception:
        pass
    time.sleep(2.0)
    usb.open()
    print(
        "  opened %#x:%#x addr %d"
        % (usb.usb_dev().idVendor, usb.usb_dev().idProduct, usb.usb_dev().address)
    )
    init_data_dir()

    print("Running pre-TLS init...")
    assert_status(cmd_retry("01 RomInfo", unhex("01")))
    assert_status(cmd_retry("19 GetConfig", unhex("19")))
    r4302 = cmd_retry("4302 GetFwextInfo", unhex("4302"))
    assert_status(cmd_retry("0x06 init_hardcoded", init_hardcoded()))
    if st(r4302) != 0:
        print("GetFwextInfo status non-zero before init; sending clean-slate blob")
        cmd_retry("0x06 init_clean_slate", init_hardcoded_clean_slate())

    print("Establishing TLS session from sensor pairing partition...")
    tls.parse_tls_flash(read_tls_flash())
    tls.open()
    print("  TLS session established")
    print("  fwext info:", get_fw_info(2))

    s = db.get_user_storage(name="StgWindsor")
    print("  StgWindsor storage before:", s)
    if s is None:
        print("Creating StgWindsor DB2 storage container...")
        db.new_user_storate()
        time.sleep(0.5)
        s = db.get_user_storage(name="StgWindsor")
        print("  StgWindsor storage after:", s)
        if s is None:
            raise RuntimeError("StgWindsor still missing after creation")
    try:
        print("  DB info:", db.db_info())
    except Exception as e:
        print("  DB info warning:", repr(e))

    try:
        reboot()
    except RebootException:
        print("Sensor rebooted (expected).")
    print("DB_INIT_OK")


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:
        print("DB_INIT FAILED:", repr(e))
        traceback.print_exc()
        try:
            usb.close()
        except Exception:
            pass
        sys.exit(1)
