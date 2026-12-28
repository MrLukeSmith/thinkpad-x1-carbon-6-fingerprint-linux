#!/usr/bin/env python3
"""Format the sensor flash and create host-sensor TLS pairing for Synaptics 06cb:009a.

This is only needed once, when the fingerprint sensor has never been paired
(e.g. blank/uninitialised flash, 0 partitions). It reuses python-validity's
`init_flash()` logic against a temporary checkout of python-validity.

Usage: sudo <venv>/bin/python pair_sensor.py /path/to/python-validity
"""
import logging
import sys
import time
import traceback

if len(sys.argv) < 2:
    print("usage: pair_sensor.py /path/to/python-validity", file=sys.stderr)
    sys.exit(2)

sys.path.insert(0, sys.argv[1])
logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

from validitysensor.blobs import init_hardcoded, init_hardcoded_clean_slate
from validitysensor.flash import get_flash_info
from validitysensor.init_data_dir import init_data_dir
from validitysensor.init_flash import init_flash
from validitysensor.sensor import RebootException
from validitysensor.usb import usb
from validitysensor.util import assert_status, unhex


def st(r):
    return int.from_bytes(r[:2], "little") if len(r) >= 2 else None


def cmd_retry(label, data, retries=20):
    r = b""
    for i in range(retries):
        r = usb.cmd(data)
        s = st(r)
        if s == 0x0104:  # transient busy after wake-up
            print(f"  {label}: sensor busy (0x0104), retry {i + 1}")
            time.sleep(0.5)
            continue
        print(f"  {label}: status=0x{s:04x} len={len(r)}")
        return r
    return r


def main():
    print("Opening sensor and resetting USB device for a clean start...")
    usb.open()
    print("  opened %#x:%#x" % (usb.usb_dev().idVendor, usb.usb_dev().idProduct))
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
        "  reopened %#x:%#x addr %d"
        % (usb.usb_dev().idVendor, usb.usb_dev().idProduct, usb.usb_dev().address)
    )
    init_data_dir()

    print("Running pre-TLS init sequence...")
    assert_status(cmd_retry("01 RomInfo", unhex("01")))
    assert_status(cmd_retry("19 GetConfig", unhex("19")))
    r4302 = cmd_retry("4302 GetFwextInfo", unhex("4302"))
    assert_status(cmd_retry("0x06 init_hardcoded", init_hardcoded()))
    if st(r4302) != 0:
        print("No firmware extension (clean slate); sending clean-slate init blob")
        cmd_retry("0x06 init_clean_slate", init_hardcoded_clean_slate())

    info = get_flash_info()
    print("FlashInfo:", info)

    if len(info.partitions) > 0:
        print(f"Flash is already partitioned ({len(info.partitions)} partitions); refusing to reformat.")
        try:
            usb.cmd(unhex("050200"))
        except Exception:
            pass
        print("PAIRING_SKIPPED_ALREADY_PARTITIONED")
        return

    print("Flash is unpartitioned; formatting and creating host-sensor TLS pairing...")
    try:
        init_flash()
    except RebootException:
        print("Sensor rebooted after pairing (expected).")
    else:
        print("init_flash returned normally (unexpected but continuing).")
    print("PAIRING_OK")


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:
        print("PAIRING FAILED:", repr(e))
        traceback.print_exc()
        try:
            usb.close()
        except Exception:
            pass
        sys.exit(1)
