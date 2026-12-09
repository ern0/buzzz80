#!/bin/bash
clear
set -e

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

# touch $BASE/player/midi/dev/*.mid
# rm -rf $BASE/player/tmp
# make -f $BASE/player/makefile.mk $BASE/player/bin/dev.sna

# rm -rf $BASE/player/tmp $BASE/player/bin
make -j -f $BASE/player/makefile.mk all
