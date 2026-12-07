#!/usr/bin/env python3
"""Grey Invasion gravity trial (2026-11-24): make Table 02's gravity a what-if, so Aaron can feel the real-scale tables'
-6.0 against today's -9.2 in one Debug build. Pause card -> What-if -> `Gi.gravity=-6` (Clear = back to -9.2).

Three anchored edits (each anchor must match exactly once, or nothing is written):
  TableLayout.swift  gravity: static let -9.2  ->  computed, LabOverrides.cg("Gi.gravity", -9.2)
  TableScene.swift   update(): re-applies TableLayout.gravity to physicsWorld when it changes (the what-if field
                     applies mid-game; didMove still sets it once at build)
  TableScene.swift   build tag: version +1 and the gravity in use (" · g -6.0"), so the phone shows which it runs
Release builds ignore overrides, so they always play at -9.2. No other table is touched.

Run from the project root:  python3 tools/gi_gravity_trial.py GreyInvasionPinball
Backups go to ~/bak_gi_gravity_trial/.
"""
import os
import re
import shutil
import sys

src = sys.argv[1] if len(sys.argv) > 1 else "GreyInvasionPinball"
layout_path = os.path.join(src, "TableLayout.swift")
scene_path = os.path.join(src, "TableScene.swift")
bak = os.path.expanduser("~/bak_gi_gravity_trial")


def once(text, old, new, what):
    n = text.count(old)
    if n != 1:
        sys.exit(f"ABORT: {what}: anchor found {n} times (want 1); nothing written")
    return text.replace(old, new)


layout = open(layout_path, encoding="utf-8").read()
scene = open(scene_path, encoding="utf-8").read()

if "Gi.gravity" in layout or "Gi.gravity" in scene:
    sys.exit("ABORT: already patched (Gi.gravity found); nothing written")

# 1. TableLayout: the what-if gravity.
m = re.findall(r"^( *)static let gravity: CGFloat = -9\.2[^\n]*\n", layout, flags=re.M)
if len(m) != 1:
    sys.exit(f"ABORT: TableLayout gravity line found {len(m)} times (want 1); nothing written")
layout = re.sub(r"^( *)static let gravity: CGFloat = -9\.2[^\n]*\n",
                lambda mm: (f"{mm.group(1)}/// 2026-11-24 gravity trial: a what-if (Debug), `Gi.gravity=-6` = the real-scale tables' pull\n"
                            f"{mm.group(1)}/// (CHOMP!, Neon, Quest, 9 to Alive). Default -9.2 = POC -6 x k, every window tuned there.\n"
                            f"{mm.group(1)}static var gravity: CGFloat {{ LabOverrides.cg(\"Gi.gravity\", -9.2) }}\n"),
                layout, count=1, flags=re.M)

# 2. TableScene.update(): re-apply when the what-if changes it.
scene = once(scene,
             "        gameTime += step\n        let now = gameTime\n",
             "        gameTime += step\n        let now = gameTime\n"
             "        let g = TableLayout.gravity                 // gravity trial (2026-11-24): a what-if applies at once\n"
             "        if physicsWorld.gravity.dy != g { physicsWorld.gravity = CGVector(dx: 0, dy: g) }\n",
             "TableScene update() start")

# 3. Build tag: next version, plus the gravity in use.
tags = re.findall(r"Lab v(\d+) \\\(effectiveCameraMode\.tag\)", scene)
if len(tags) != 1:
    sys.exit(f"ABORT: build tag found {len(tags)} times (want 1); nothing written")
v = int(tags[0]) + 1
scene = re.sub(r"Lab v\d+ \\\(effectiveCameraMode\.tag\)",
               lambda _: f"Lab v{v} g \\(TableLayout.gravity) \\(effectiveCameraMode.tag)", scene, count=1)

os.makedirs(bak, exist_ok=True)
shutil.copy2(layout_path, os.path.join(bak, "TableLayout.swift"))
shutil.copy2(scene_path, os.path.join(bak, "TableScene.swift"))
open(layout_path, "w", encoding="utf-8").write(layout)
open(scene_path, "w", encoding="utf-8").write(scene)
print(f"OK: build tag Lab v{v}; Gi.gravity in {layout_path} and {scene_path}; backups in {bak}")
