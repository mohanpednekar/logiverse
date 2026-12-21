#!/usr/bin/env python3
"""Decodes the screenshots the CI screenshot job prints into its log.

Usage: screenshots_from_log.py <job log file> <output folder>
"""
import base64
import pathlib
import re
import sys


def main():
    log, out = sys.argv[1], pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    name, chunks, count = None, [], 0
    for raw in pathlib.Path(log).read_text(errors="replace").splitlines():
        # GitHub prefixes every log line with a timestamp.
        line = re.sub(r"^\S+Z ", "", raw).strip()
        if line.startswith("SCREENSHOT-BEGIN "):
            name, chunks = re.sub(r"[^A-Za-z0-9.-]", "", line.split(" ", 1)[1]), []
        elif line == "SCREENSHOT-END" and name:
            (out / name).write_bytes(base64.b64decode("".join(chunks)))
            name, count = None, count + 1
        elif name:
            chunks.append(line)
    print(f"decoded {count} screenshots into {out}")


if __name__ == "__main__":
    main()
