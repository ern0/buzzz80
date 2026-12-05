#!/bin/bash
clear
set -e

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

rm -rf tmp
rm -rf bin
make -f $BASE/player/makefile.mk
