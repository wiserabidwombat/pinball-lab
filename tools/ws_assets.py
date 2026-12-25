"""Puts Window Seat's pictures in the asset catalog.   python3 tools/ws_assets.py <pictures dir> <Assets.xcassets>"""
import sys, os, glob, json, shutil
src, cat = sys.argv[1:3]; d = f'{cat}/WsArt'; os.makedirs(d, exist_ok=True); info = {'author': 'xcode', 'version': 1}
json.dump({'info': info}, open(f'{d}/Contents.json', 'w'), indent=2)
for f in sorted(glob.glob(f'{src}/ws_*.jpg')):
    n = os.path.basename(f)[:-4]; s = f'{d}/{n}.imageset'; os.makedirs(s, exist_ok=True); shutil.copy(f, s)
    json.dump({'images': [{'filename': os.path.basename(f), 'idiom': 'universal'}], 'info': info}, open(f'{s}/Contents.json', 'w'), indent=2)
print(len(glob.glob(f'{d}/*.imageset')), 'pictures')
