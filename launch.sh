#!/bin/bash

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
FUSE_MAC=/Applications/Fuse.app/Contents/MacOS/Fuse

if [ -f "$FUSE_MAC" ]; then
    $FUSE_MAC --snapshot "$BASE/player/bin/xmas.sna"
    exit 0
fi

echo "ERROR: Add emulator to ${BASH_SOURCE[0]}..."
