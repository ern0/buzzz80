#!/bin/bash
clear

function main {
    BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

    launch_sna
    # dev_convert
}

function dev_convert {

    $BASE/player/util/midi-converter.py \
        $BASE/player/midi/dev/*.mid \
        /dev/stdout
}

function launch_sna {
    /Applications/Fuse.app/Contents/MacOS/Fuse \
        --snapshot "$BASE/player/bin/dev.sna"
}

main "$@"
