cd /home/user/rw; cp -r ws_layout.py ws_table.py ws_table_sets.py ws_render.py art fonts full/ ; mkdir -p full/x; cd full
nice -n 5 python3 ws_render.py -- art fonts x 2868 96 layers > l.log 2>&1
for k in 1 2 3 4 5 6 7; do nice -n 5 python3 ws_render.py -- art fonts x 2868 96 moves $k > m$k.log 2>&1; done; echo DONE > done
