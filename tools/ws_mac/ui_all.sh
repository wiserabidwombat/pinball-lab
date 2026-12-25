#!/bin/zsh
cd ~/Documents/GreyInvasionPinball/build/rw_art/mac; rm -rf ui
./ui.sh menu -tableWs pose -wsPose attract; ./ui.sh pause -tableWs pose -wsPose pause; ./ui.sh guide -tableWs guide -wsGuideEnd 1
cat ui/*.log | cut -c1-200 | sort | uniq -c | head -20; tar cf ui.tar ui; ls ui
