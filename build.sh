#!/bin/bash
clear
set -e

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

#rm -rf tmp bin
make -f $BASE/player/makefile.mk
