#!/bin/bash
clear

BASE=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )

alias s='$BASE/launch.sh'
alias p='$BASE/build.sh'

cd $BASE
basename $BASE
echo -ne "\033]0;`basename $BASE`\007"
