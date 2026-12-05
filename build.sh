#!/bin/bash
clear
set -e

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

#rm -rf tmp bin
touch $BASE/player/midi/dev/*.mid
make -f $BASE/player/makefile.mk $BASE/player/bin/dev.sna
cat $BASE/player/tmp/song/dev/*asm
