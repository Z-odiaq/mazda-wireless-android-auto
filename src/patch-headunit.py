#!/usr/bin/env python3
"""Makes usb/files/aa/headunit from the original Android Auto app.

The original is headunit v1.12-11-g9cadfdc (MZD-AIO's Android Auto v1.13)
Other versions have these two places somewhere else
Usage: patch-headunit.py ORIGINAL OUTPUT
"""
import sys

data = bytearray(open(sys.argv[1], "rb").read())
if data[1579976] != 1 or data[5302760:5302784] != b"/proc/sys/vm/drop_caches":
    sys.exit("the two places to change are not where this script expects them")
# The phone may send 8 pieces ahead instead of waiting after every one (max_unacked 1 -> 8).
data[1579976] = 8
# Do not empty the car's memory cache at every start (/proc/sys/vm/drop_caches -> /dev/null).
data[5302760:5302784] = b"/dev/null".ljust(24, b"\0")
open(sys.argv[2], "wb").write(data)
