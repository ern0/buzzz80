#!/bin/bash
clear

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

/Applications/Fuse.app/Contents/MacOS/Fuse \
    --snapshot "$BASE/player/bin/example1.sna"

