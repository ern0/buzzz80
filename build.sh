#!/bin/bash
clear
set -e

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

make -f $BASE/player/makefile.mk
