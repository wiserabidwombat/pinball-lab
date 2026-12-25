#!/bin/zsh
cd ~/Documents/GreyInvasionPinball/build/rw_art/mac; mkdir -p shots; rm -rf shots; mkdir shots
./ws_mac -tableWs pose -wsAssets ${2:-.} -wsLib ws.metallib -wsOut shots -wsPose ${1:-watch,blind,call,name,hide,visitor,arrest,storm,lanes,block,attract} ${@:3}
sips -Z 1434 shots/*.jpg --out shots >/dev/null; python3 - <<'P'
P
ls -la shots
