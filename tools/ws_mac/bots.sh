#!/bin/zsh
# the four robots at once, 60 games each
cd ~/Documents/GreyInvasionPinball/build/rw_art/mac
for s in 0 1 2 3; do nice -n 5 ./ws_mac -tableWs play -wsGames ${1:-60} -wsSkill $s -wsMinutes 3000 ${@:2} > p$s.txt 2>&1 & done; wait
python3 sum.py; python3 dr.py; grep -h -E "WSSTUCK|WSTUNNEL|TIME|WSHANG" p*.txt | cut -c1-200; for s in 1 3; do grep WSA p$s.txt | tr '\n' ' '; echo; done
