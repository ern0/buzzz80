#!/bin/bash
clear
set -e

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

cat $BASE/player/tmp/song/dev/*.asm
touch $BASE/player/midi/dev/*.mid
make -f $BASE/player/makefile.mk $BASE/player/bin/dev.sna
# cat $BASE/player/tmp/target/sna/dev.asm

# rm -rf $BASE/player/tmp $BASE/player/bin
# make -j -f $BASE/player/makefile.mk all
