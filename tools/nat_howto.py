"""The Naturalist: How to Play's pictures and the home card's, from clean top-down poses of the game.
   nat_mac -natPose map,plunge,bait,... -natClean 1 -natOut <dir>      then   python3 tools/nat_howto.py <dir>
Writes nat_howto_* (JPEG) into Assets.xcassets/NatArt. Run it after nat_pack.py."""
import json, math, os, sys, cv2, numpy as np
D = sys.argv[1]; ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../GreyInvasionPinball/Assets.xcassets/NatArt')
K = 3 / 1.5378; RED, WHITE, INK = (32, 44, 190), (240, 250, 255), (28, 34, 45)
class Pic:
    def __init__(s, pose, x0, y0, x1, y1, w=900):
        im = cv2.imread(f'{D}/{pose}.jpg'); H, W = im.shape[:2]
        px = lambda x, y: (W / 2 + (x - 320) * K, H - (y + 12) * K)
        a, b = px(x0, y1), px(x1, y0); s.k = w / (b[0] - a[0]); s.a = a; s.px0 = px
        s.im = cv2.resize(im[max(0, int(a[1])):int(b[1]), max(0, int(a[0])):int(b[0])], None, fx=s.k, fy=s.k, interpolation=cv2.INTER_AREA if s.k < 1 else cv2.INTER_CUBIC)
    def p(s, x, y): q = s.px0(x, y); return ((q[0] - s.a[0]) * s.k, (q[1] - s.a[1]) * s.k)
    def path(s, pts, arrow=True, color=RED):
        """A dashed line along a smooth curve through pts, with an arrowhead."""
        P = np.array([s.p(*q) for q in pts]); n = len(P)
        if n > 2:
            Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]]); C = []
            for i in range(1, n):
                t = np.linspace(0, 1, 40)[:, None]; a, b, c, d = Q[i - 1:i + 3]; C.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
            P = np.vstack(C)
        else: P = np.linspace(P[0], P[1], 80)
        L = np.r_[0, np.cumsum(np.hypot(*np.diff(P, axis=0).T))]; at = lambda l: np.array([np.interp(l, L, P[:, 0]), np.interp(l, L, P[:, 1])])
        end = L[-1] - (16 if arrow else 0)
        for th, c in [(13, WHITE), (7, color)]:
            l = 0
            while l < end: cv2.polylines(s.im, [np.round([at(q) * 8 for q in np.linspace(l, min(l + 20, end), 6)]).astype(int)], False, c, th, cv2.LINE_AA, 3); l += 34
        if arrow:
            e = at(L[-1]); d = e - at(L[-1] - 12); d /= np.hypot(*d); nrm = np.array([-d[1], d[0]])
            for g, c in [(1.35, WHITE), (1, color)]: cv2.fillPoly(s.im, [np.round((np.array([e + d * 10 * g, e - d * 22 * g + nrm * 17 * g, e - d * 22 * g - nrm * 17 * g])) * 8).astype(int)], c, cv2.LINE_AA, 3)
        return s
    def ring(s, x, y, r):
        c = tuple(int(v) for v in s.p(x, y)); R = int(r * K * s.k)
        for th, col in [(11, WHITE), (6, RED)]: cv2.circle(s.im, c, R, col, th, cv2.LINE_AA)
        return s
    def num(s, n, x, y, r=21):
        c = tuple(int(v) for v in s.p(x, y)); cv2.circle(s.im, c, r + 4, WHITE, -1, cv2.LINE_AA); cv2.circle(s.im, c, r, RED, -1, cv2.LINE_AA)
        t = str(n); f = r / 21 * .95; (w, h), _ = cv2.getTextSize(t, cv2.FONT_HERSHEY_DUPLEX, f, 2); cv2.putText(s.im, t, (c[0] - w // 2, c[1] + h // 2), cv2.FONT_HERSHEY_DUPLEX, f, WHITE, 2, cv2.LINE_AA); return s
def save(name, im):
    d = f'{ROOT}/{name}.imageset'; os.makedirs(d, exist_ok=True); cv2.imwrite(f'{d}/{name}.jpg', im, [cv2.IMWRITE_JPEG_QUALITY, 84])
    json.dump({'images': [{'filename': name + '.jpg', 'idiom': 'universal'}], 'info': {'author': 'xcode', 'version': 1}}, open(f'{d}/Contents.json', 'w'), indent=2); print(name, im.shape[1], 'x', im.shape[0], os.path.getsize(f'{d}/{name}.jpg') // 1000, 'kB')

L, R = (226, 215), (374, 215)                                     # where a held ball lies on each flipper
m = Pic('clear', 0, 0, 640, 1360, 1000)
for i, (x, y) in enumerate([(46, 815), (180, 860), (300, 865), (432, 850), (560, 850), (205, 1095), (75, 1262), (400, 1290), (318, 1182), (47, 318)]): m.num(i + 1, x, y, 27)
save('nat_howto_map', m.im)
save('nat_howto_skill', Pic('plunge', 60, 900, 640, 1350).path([(617, 920), (612, 1130), (560, 1270), (440, 1332), (300, 1300)]).im)
b = Pic('bait', 0, 150, 640, 970)
b.path([R, (46, 770)]).path([R, (180, 800)]).path([L, (432, 790)]).path([L, (552, 790)]); save('nat_howto_bait', b.im)
save('nat_howto_hunt', Pic('chase', 120, 420, 640, 830).path([(345, 480), (415, 610)]).im)
save('nat_howto_net', Pic('net', 60, 160, 640, 980).path([L, (300, 885)]).im)
save('nat_howto_pond', Pic('pond', 20, 960, 480, 1350).ring(82, 1232, 34).ring(365, 1262, 58).im)
save('nat_howto_expedition', Pic('expedition', 0, 480, 640, 980).im)
save('nat_howto_super', Pic('legend', 60, 480, 560, 1000).path([(385, 500), (330, 885)]).im)
save('nat_howto_migration', Pic('migration', 0, 420, 640, 980).im)
save('nat_howto_station', np.hstack([Pic(f'station{i}', 195, 830, 425, 1110, 300).im for i in range(1, 6)])[:, :1500])
save('nat_howto_supplies', Pic('station2', 60, 640, 540, 1000).path([(300, 660), (300, 880)]).im)
save('nat_howto_lanes', Pic('lanes', 0, 310, 640, 560).im)
save('nat_howto_saves', Pic('saves', 0, 60, 400, 460).ring(47, 365, 30).ring(300, 128, 34).im)
save('nat_howto_night', Pic('menu-night', 0, 560, 640, 1360).im)
t = Pic('expedition', 0, 217, 640, 1360, 420).im[:750]
save('nat_lab_thumb', cv2.resize(t, (420, 750), interpolation=cv2.INTER_AREA))
