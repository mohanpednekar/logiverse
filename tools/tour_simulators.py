#!/usr/bin/env python3
"""Creates the two iPhone simulators and an available iPad for the screenshot tour.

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
            # simctl lists device types newest first.
            return found[0]
    return None


def main():
    # `simctl list` takes one section at a time; a second word would filter it.
    data = {}
    for section in ("devicetypes", "runtimes", "devices"):
        data.update(json.loads(simctl("list", "-j", section)))
    runtimes = [r for r in data["runtimes"]
                if r.get("isAvailable", True) and "iOS" in (r.get("platform") or r.get("name", ""))]
    if not runtimes:
        sys.exit("no iOS simulator runtime available")
    runtimes.sort(key=version_key, reverse=True)
    iphone_types = [t for t in data["devicetypes"] if "iPhone" in t.get("name", "")]
    ipad_types = [t for t in data["devicetypes"] if "iPad" in t.get("name", "")]

    def types_for(runtime, types=iphone_types):
        supported = {t.get("identifier") for t in runtime.get("supportedDeviceTypes", [])}
        return [t for t in types if not supported or t["identifier"] in supported]

    for runtime in runtimes:
        print(f"{runtime['name']}: {', '.join(t['name'] for t in types_for(runtime))}", file=sys.stderr)

    wanted = (("small", [r"iPhone SE", r"iPhone \d+ mini", r"iPhone \d+e\b"]),
              ("large", [r"Pro Max", r"Plus"]),
              ("ipad", [r"iPad mini", r"iPad Air", r"iPad Pro"]))
    found = 0
    for label, patterns in wanted:
        # The newest runtime that has a phone of this size; hosted runners may ship a
        # newest runtime with only a few device types.
        device_types = ipad_types if label == "ipad" else iphone_types
        choice = next(((r, d) for r in runtimes if (d := pick(types_for(r, device_types), patterns))), None)
        if choice is None:
            print(f"no {label} device on any runtime", file=sys.stderr)
            continue
        runtime, device = choice
        existing = [d for d in data.get("devices", {}).get(runtime["identifier"], [])
                    if d.get("isAvailable", True) and d.get("deviceTypeIdentifier") == device["identifier"]]
        udid = existing[0]["udid"] if existing else simctl(
            "create", f"Tour {device['name']}", device["identifier"], runtime["identifier"])
        print(label, udid, f"{device['name']} ({runtime['name']})")
        if label != "ipad":
            found += 1
    if found < 2:
        sys.exit("could not find both a small and a large iPhone")


if __name__ == "__main__":
    main()
