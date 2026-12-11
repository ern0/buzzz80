#!/usr/bin/env python3

import sys
import shutil
from pathlib import Path


def display_path(path, root, max_parts):

    parts = (root.name, *path.relative_to(root).parts)
    return Path(*parts[:max_parts])

def get_bundle_names(midi_dir):

    bundles = set()
    for path in midi_dir.iterdir():
        if path.is_dir():
            bundles.add(path.name)

    return bundles

def get_song_names(midi_dir):

    songs = set()
    for path in midi_dir.rglob("*.mid"):
        if path.is_file():
            songs.add(path.stem)

    return songs

def get_files(directory, pattern):

    files = []
    for path in directory.rglob(pattern):
        if path.is_file():
            files.append(path)

    return files

def remove_unlisted(files, listed_names, root):

    for path in files:
        if path.stem not in listed_names:
            path.unlink()
            print(f"removing {display_path(path, root, 4)}")

def main():

    if len(sys.argv) != 4:
        raise SystemExit(f"usage: {Path(sys.argv[0]).name} MIDI_DIR BIN_DIR TMP_DIR")

    MIDI_DIR = Path(sys.argv[1])
    BIN_DIR = Path(sys.argv[2])
    TMP_DIR = Path(sys.argv[3])
    if not MIDI_DIR.is_dir():
        raise SystemExit(f"MIDI source directory does not exist: {MIDI_DIR}")

    bundles = get_bundle_names(MIDI_DIR)
    songs = get_song_names(MIDI_DIR)

    if BIN_DIR.exists():
        for path in BIN_DIR.iterdir():
            if path.is_file() and path.suffix in {".bin", ".hex", ".sna"}:
                if path.stem not in bundles:
                    print(f"removing {display_path(path, BIN_DIR, 2)}")
                    path.unlink()

    target_dir = TMP_DIR / "target"
    unlisteds = get_files(target_dir, "*.asm")
    if target_dir.exists():
        remove_unlisted(unlisteds, bundles, TMP_DIR)

    song_dir = TMP_DIR / "song"
    unlisteds = get_files(song_dir, "*.asm")
    if song_dir.exists():
        remove_unlisted(unlisteds, songs, TMP_DIR)
        for path in song_dir.iterdir():
            if path.is_dir() and path.name not in bundles:
                print(f"removing {display_path(path, TMP_DIR, 3)}/")
                shutil.rmtree(path)

if __name__ == "__main__":
    main()

