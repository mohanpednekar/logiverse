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
    # `simctl list` takes one section at a time; a second word would filter it.
    data = {}
    for section in ("devicetypes", "runtimes", "devices"):
        data.update(json.loads(simctl("list", "-j", section)))
    runtimes = [r for r in data["runtimes"]
                if r.get("isAvailable", True) and "iOS" in (r.get("platform") or r.get("name", ""))]
    if not runtimes:
        sys.exit("no iOS simulator runtime available")
    runtime = max(runtimes, key=version_key)
    iphones = [t for t in data["devicetypes"] if "iPhone" in t.get("name", "")]
    supported = {t.get("identifier") for t in runtime.get("supportedDeviceTypes", [])}
    if supported and any(t["identifier"] in supported for t in iphones):
        iphones = [t for t in iphones if t["identifier"] in supported]
    print(f"{runtime['name']}: {', '.join(t['name'] for t in iphones)}", file=sys.stderr)
    existing = [d for d in data.get("devices", {}).get(runtime["identifier"], []) if d.get("isAvailable", True)]
    small = pick(iphones, [r"iPhone SE", r"iPhone \d+ mini", r"iPhone \d+e\b"])
    large = pick(iphones, [r"Pro Max", r"Plus"])
    found = 0
    for label, device in (("small", small), ("large", large)):
        if device is None:
            print(f"no {label} iPhone type for {runtime['name']}", file=sys.stderr)
            continue
        same = next((d for d in existing if d.get("deviceTypeIdentifier") == device["identifier"]), None)
        udid = same["udid"] if same else simctl("create", f"Tour {device['name']}", device["identifier"], runtime["identifier"])
        print(label, udid, device["name"])
        found += 1
    if found < 2:
        sys.exit("could not find both a small and a large iPhone")


if __name__ == "__main__":
    main()
