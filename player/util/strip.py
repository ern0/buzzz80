#!/usr/bin/env python3
"""Remove unused PITCH table entries from an assembly source file."""

import re
import sys
from pathlib import Path


PITCH_INDEX_RE = re.compile(r"\bPITCH_INDEX_\d+\b")


def strip_pitch_entries(path: Path) -> None:
    lines = path.read_text().splitlines(keepends=True)

    used_pitch_indices = {}
    for line in lines:
        if "stac" not in line or "PITCH_INDEX_" not in line:
            continue

        fields = line.split(";")
        if len(fields) < 2:
            continue
        pitch_index = fields[1].strip()
        if PITCH_INDEX_RE.fullmatch(pitch_index):
            used_pitch_indices[pitch_index] = True

    kept_lines = []
    for line in lines:
        if "PITCH_INDEX_" in line:
            match = PITCH_INDEX_RE.search(line)
            if match and match.group(0) not in used_pitch_indices:
                continue
        kept_lines.append(line)

    path.write_text("".join(kept_lines))


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(f"usage: {Path(sys.argv[0]).name} FILE")

    path = Path(sys.argv[1])
    if not path.is_file():
        raise SystemExit(f"file does not exist: {path}")
    strip_pitch_entries(path)


if __name__ == "__main__":
    main()
