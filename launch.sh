#!/bin/bash

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
FUSE_MAC=/Applications/Fuse.app/Contents/MacOS/Fuse

SELECT=int2

if [ -f "$FUSE_MAC" ]; then
    if [ -z "$SELECT" ]; then
        $FUSE_MAC --snapshot `ls -tA -- $BASE/player/bin/*.sna | head -n 1`
    else
        $FUSE_MAC --snapshot $BASE/player/bin/$SELECT.sna
    fi
    exit 0
fi

echo "ERROR: Add emulator to ${BASH_SOURCE[0]}..."
