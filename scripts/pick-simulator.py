#!/usr/bin/env python3
"""Print the UDID of an available iPhone simulator on the newest iOS runtime.

Reads `xcrun simctl list devices available --json` from stdin.
"""
import json
import re
import sys

data = json.load(sys.stdin)
best = None  # (version tuple, preference, name, udid)

for runtime, devices in data.get("devices", {}).items():
    match = re.search(r"iOS-(\d+)(?:-(\d+))?(?:-(\d+))?$", runtime)
    if not match:
        continue
    version = tuple(int(part or 0) for part in match.groups())
    for device in devices:
        name = device.get("name", "")
        if not device.get("isAvailable", True) or not name.startswith("iPhone"):
            continue
        # Prefer a plain, current-size iPhone over Pro Max / SE / mini variants.
        preference = 0 if re.fullmatch(r"iPhone \d+( Pro)?", name) else 1
        candidate = (version, -preference, name, device["udid"])
        if best is None or candidate[:2] > best[:2]:
            best = candidate

if best is None:
    sys.exit("No available iPhone simulator found")

print(f"Using {best[2]} on iOS {'.'.join(map(str, best[0]))}", file=sys.stderr)
print(best[3])
