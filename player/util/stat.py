#!/usr/bin/env python3
"""Count lines starting with 'db ' in files inside bundle subdirectories."""

import sys
from pathlib import Path

PREFIX = "db "


def count_matching_lines(path: Path) -> int:
    count = 0
    try:
        with path.open("r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if line.strip().startswith(PREFIX):
                    count += 1
    except OSError as exc:
        print(f"  !! {path}: {exc}", file=sys.stderr)
    return count


def main() -> None:
    if len(sys.argv) not in (2, 3):
        print(f"usage: {sys.argv[0]} DIR [BUNDLE]", file=sys.stderr)
        sys.exit(1)

    root = Path(sys.argv[1])
    if not root.is_dir():
        print(f"not a directory: {root}", file=sys.stderr)
        sys.exit(1)

    only = sys.argv[2] if len(sys.argv) == 3 else None

    bundles = sorted(p for p in root.iterdir() if p.is_dir())
    if only is not None:
        bundles = [b for b in bundles if b.name == only]
        if not bundles:
            print(f"no such bundle: {only}", file=sys.stderr)
            sys.exit(1)

    # First pass: gather data and compute column widths.
    results = []
    name_w = 20  # minimum (name) width
    count_w = 0
    for bundle in bundles:
        entries = []
        for f in sorted(p for p in bundle.rglob("*") if p.is_file()):
            n = count_matching_lines(f)
            rel = str(f.relative_to(bundle)).replace(".asm", "")
            entries.append((rel, n))
            name_w = max(name_w, len(rel))
            count_w = max(count_w, len(str(n)))
        total = sum(n for _, n in entries)
        count_w = max(count_w, len(str(total)))
        results.append((bundle.name, entries, total))

    indent = "  "
    gap = "    "
    total_w = len(indent) + name_w + len(gap) + count_w

    grand_total = 0
    for bname, entries, total in results:
        head = f"---- {bname} "
        print(head + "-" * max(0, total_w - len(head)))
        for rel, n in entries:
            print(f"{indent}{rel:<{name_w}}{gap}{n:>{count_w}}")
        if len(entries) > 1:
            print(f"{indent}{' total:':<{name_w}}{gap}{total:>{count_w}}")
        if only is None:
            print()
        grand_total += total

if __name__ == "__main__":
    main()
