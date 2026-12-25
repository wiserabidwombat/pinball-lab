"""The Naturalist: puts the drawn pictures in GreyInvasionPinball/Assets.xcassets/NatArt.   python3 tools/nat_pack.py <pictures dir>"""
import sys, os, glob, json, shutil, cv2
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../GreyInvasionPinball/Assets.xcassets/NatArt'); shutil.rmtree(root, ignore_errors=True); os.makedirs(root)
info = {'info': {'author': 'xcode', 'version': 1}}; json.dump(info, open(f'{root}/Contents.json', 'w'), indent=2); total = 0
for f in sorted(glob.glob(f'{sys.argv[1]}/nat_*.png') + glob.glob(f'{sys.argv[1]}/nat_*.jpg')):
    n, ext = os.path.splitext(os.path.basename(f)); d = f'{root}/{n}.imageset'; os.makedirs(d, exist_ok=True)
    if n in ('nat_page', 'nat_desk'): ext = '.jpg'; cv2.imwrite(f'{d}/{n}.jpg', cv2.imread(f), [cv2.IMWRITE_JPEG_QUALITY, 90])
    else: shutil.copy(f, f'{d}/{n}{ext}')
    total += os.path.getsize(f'{d}/{n}{ext}'); json.dump({'images': [{'filename': n + ext, 'idiom': 'universal'}], **info}, open(f'{d}/Contents.json', 'w'), indent=2)
print(len(os.listdir(root)) - 1, 'pictures', round(total / 1e6, 1), 'MB')
