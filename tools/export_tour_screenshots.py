#!/usr/bin/env python3
"""Copies the screenshots attached to a result bundle into a folder, named as attached.

Usage: export_tour_screenshots.py <result.xcresult> <output folder> <prefix>
"""
import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile


def attachments(node):
    if isinstance(node, dict):
        if "exportedFileName" in node:
            yield node
        for value in node.values():
            yield from attachments(value)
    elif isinstance(node, list):
        for value in node:
            yield from attachments(value)


def main():
    bundle, out, prefix = sys.argv[1:4]
    out = pathlib.Path(out)
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", bundle, "--output-path", tmp], check=True)
        manifest = json.loads((pathlib.Path(tmp) / "manifest.json").read_text())
        count = 0
        for item in attachments(manifest):
            source = pathlib.Path(tmp) / item["exportedFileName"]
            name = item.get("suggestedHumanReadableName") or source.name
            # Keep only the tour's own screenshots ("01-today_0_<uuid>.png"), not the
            # debug descriptions XCTest attaches to failures.
            if source.suffix.lower() not in (".png", ".jpg", ".jpeg") or not name[:2].isdigit():
                continue
            stem = re.sub(r"[^A-Za-z0-9-]", "", name.split("_")[0])
            shutil.copy(source, out / f"{prefix}-{stem}{source.suffix}")
            count += 1
    print(f"exported {count} screenshots to {out}")


if __name__ == "__main__":
    main()
