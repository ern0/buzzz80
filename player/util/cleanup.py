#!/usr/bin/env python3

import sys
import shutil
from pathlib import Path


def remove_unlisted(files, listed_names):
    for path in files:
        if path.stem not in listed_names:
            path.unlink()
            print(f"removed {path}")


def main():
    if len(sys.argv) != 4:
        raise SystemExit(f"usage: {Path(sys.argv[0]).name} MIDI_DIR BIN_DIR TMP_DIR")

    MIDI_DIR = Path(sys.argv[1])
    BIN_DIR = Path(sys.argv[2])
    TMP_DIR = Path(sys.argv[3])
    if not MIDI_DIR.is_dir():
        raise SystemExit(f"MIDI source directory does not exist: {MIDI_DIR}")

    # Bundle names are immediate child directories; song names are flat across
    # all bundles, as the generated song assembly is named from the MIDI stem.
    bundles = {path.name for path in MIDI_DIR.iterdir() if path.is_dir()}
    songs = {
        path.stem
        for path in MIDI_DIR.rglob("*.mid")
        if path.is_file()
    }

    if BIN_DIR.exists():
        for path in BIN_DIR.iterdir():
            if path.is_file() and "." in path.name:
                bundle_name = path.name.rsplit(".", 1)[0]
                if bundle_name not in bundles:
                    path.unlink()
                    print(f"removed {path}")

    target_dir = TMP_DIR / "target"
    if target_dir.exists():
        remove_unlisted(
            (path for path in target_dir.rglob("*.asm") if path.is_file()),
            bundles,
        )

    song_dir = TMP_DIR / "song"
    if song_dir.exists():
        remove_unlisted(
            (path for path in song_dir.rglob("*.asm") if path.is_file()),
            songs,
        )
        for path in song_dir.iterdir():
            if path.is_dir() and path.name not in bundles:
                shutil.rmtree(path)
                print(f"removed {path}")


if __name__ == "__main__":
    main()

