#!/usr/bin/env python3
"""Capture the module's console without a terminal (for checks and logs).

    console.py PORT SECONDS [--reset]

On the ESP32-S3 USB-Serial-JTAG the modem lines drive the chip: the state
DTR=0, RTS=1 holds it in reset, and DTR=1 at the moment reset ends selects the
ROM download mode. The kernel asserts both lines on open; releasing DTR first
would pass through DTR=0, RTS=1 and reset the chip. So RTS is released first
(DTR=1, RTS=0 is harmless while the chip runs), then DTR: opening the console
never disturbs the running application. --reset then pulses RTS with DTR
released, so the application restarts and its boot log is captured.
A USB re-enumeration during the capture is followed by reopening the port.
"""
MARKER = "--- console {path} ---"
import os
import sys
import time

import serial


def open_port(path: str) -> serial.Serial:
    s = serial.Serial()
    s.port, s.baudrate, s.timeout = path, 115200, 0.2
    s.dtr = True   # as the kernel leaves them on open: no transition
    s.rts = True
    s.open()
    s.rts = False  # (1, 0): GPIO0 is sampled only when reset ends
    s.dtr = False  # (0, 0): idle
    return s


def main() -> int:
    if len(sys.argv) not in (3, 4) or (len(sys.argv) == 4 and sys.argv[3] != "--reset"):
        print(__doc__, file=sys.stderr)
        return 2
    path, seconds = sys.argv[1], float(sys.argv[2])
    print(MARKER.format(path=path), flush=True)
    port = open_port(path)
    if len(sys.argv) == 4:
        port.rts = True   # (0, 1): reset, GPIO0 high
        time.sleep(0.1)
        port.rts = False  # (0, 0): run the application
    end = time.time() + seconds
    while time.time() < end:
        try:
            if port is None:
                if not os.path.exists(path):
                    time.sleep(0.2)
                    continue
                port = open_port(path)
            data = port.read(4096)
            if data:
                sys.stdout.write(data.decode(errors="replace"))
                sys.stdout.flush()
        except (serial.SerialException, OSError):
            try:
                port.close()
            except Exception:  # noqa: BLE001 — the port is gone anyway
                pass
            port = None
            time.sleep(0.2)
    return 0


if __name__ == "__main__":
    sys.exit(main())
