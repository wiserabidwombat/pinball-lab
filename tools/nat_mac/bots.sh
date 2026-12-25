#!/bin/zsh
# The four robots at once: bots.sh <games> [more arguments]
T=${0:A:h}; cd $T/../../build/nat_mac
for s in 0 1 2 3; do nice -n 5 ./Nat.app/Contents/MacOS/nat_mac -tableNat play -natGames ${1:-40} -natSkill $s -natMinutes 6000 ${@:2} > p$s.txt 2>&1 & done; wait
python3 $T/sum.py p0.txt p1.txt p2.txt p3.txt
