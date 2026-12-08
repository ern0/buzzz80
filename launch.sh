#!/bin/bash
clear

function main {
    BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

    launch_mac
}

function launch_mac {
    /Applications/Fuse.app/Contents/MacOS/Fuse \
        --snapshot "$BASE/player/bin/xmas.sna"
}

main "$@"
