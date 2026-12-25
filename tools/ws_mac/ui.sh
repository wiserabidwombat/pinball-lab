#!/bin/zsh
# ui.sh <name> <launch arguments…>: opens the app, has it save a picture of its own window, and closes it
cd ~/Documents/GreyInvasionPinball/build/rw_art/mac; mkdir -p ui
./WindowSeat.app/Contents/MacOS/WindowSeat -wsSnap $PWD/ui/$1.jpg ${@:2} > ui/$1.log 2>&1
