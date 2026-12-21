#!/usr/bin/env python3
"""Creates the two iPhone simulators the screenshot tour runs on and prints them.

Picks the smallest iPhone the newest iOS runtime supports (an SE if there is one, else
the "e" or mini model) and the largest (the newest Pro Max). Prints one line per device:
"<label> <udid> <device name>".
"""
import json
import re
import subprocess
import sys


def simctl(*args):
    return subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True).stdout.strip()


def version_key(runtime):
    return tuple(int(p) for p in re.findall(r"\d+", runtime.get("version", "0")))


def pick(types, patterns):
    for pattern in patterns:
        found = [t for t in types if re.search(pattern, t["name"])]
        if found:
            # Device types list oldest first; the newest model of a family is the last.
            return found[-1]
    return None


def main():
    data = json.loads(simctl("list", "-j", "devicetypes", "runtimes"))
    runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and r.get("platform", r.get("name", "")).startswith("iOS")]
    if not runtimes:
        sys.exit("no iOS simulator runtime available")
    runtime = max(runtimes, key=version_key)
    supported = {t["identifier"] for t in runtime.get("supportedDeviceTypes", [])} or None
    types = [t for t in data["devicetypes"]
             if t["name"].startswith("iPhone") and (supported is None or t["identifier"] in supported)]
    small = pick(types, [r"^iPhone SE", r"^iPhone \d+ mini$", r"^iPhone \d+e$"])
    large = pick(types, [r"Pro Max$", r"Plus$"])
    for label, device in (("small", small), ("large", large)):
        if device is None:
            print(f"no {label} iPhone type for {runtime['name']}", file=sys.stderr)
            continue
        udid = simctl("create", f"Tour {device['name']}", device["identifier"], runtime["identifier"])
        print(label, udid, device["name"])


if __name__ == "__main__":
    main()
