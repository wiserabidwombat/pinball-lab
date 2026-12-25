#!/usr/bin/env python3
"""Pinball Lab · 5-second flight-recorder & micro-replay inspector.

Works on:
  1. High-resolution 120 Hz flight-recorder dumps (`ShotLab/flight-*.json`), automatically saved on every
     PlayLab watchdog incident (and on drains when `FLIGHT_DRAINS=1`).
  2. Any PlayLab report (`ShotLab/playlab-*.json`), slicing a window around `--drain N`, `--incident N`,
     or `--at SEC` from the report's replay stream.

Examples:
    python3 tools/lab_replay.py ShotLab/flight-chomp-*.json
    python3 tools/lab_replay.py ShotLab/flight-chomp-*.json --html
    python3 tools/lab_replay.py ShotLab/playlab-chomp-*.json --game 1 --drain 1 --html
    python3 tools/lab_replay.py ShotLab/playlab-chomp-*.json --game 1 --at 42.5 --window 6 --html
"""
import argparse, json, math, os, subprocess, sys
import lab_reports


def load_flight(path):
    d = lab_reports.load(path)
    if "frames" in d and "reason" in d:
        return d, "flight"
    return d, "playlab"


def slice_from_playlab(d, game_idx, drain_idx, incident_idx, at_sec, window):
    games = d.get("games", [])
    if not games:
        sys.exit("PlayLab report has no games.")
    gi = max(0, min(len(games) - 1, game_idx - 1))
    g = games[gi]
    reason = "slice"
    target_t = at_sec
    if target_t is None and incident_idx is not None:
        incs = g.get("incidents", [])
        if not incs:
            sys.exit(f"Game {gi + 1} has no watchdog incidents.")
        inc = incs[max(0, min(len(incs) - 1, incident_idx - 1))]
        target_t = float(inc.get("time", 0))
        reason = f"incident-{inc.get('kind', '?')}"
    if target_t is None and drain_idx is not None:
        drains = g.get("drains", [])
        if not drains:
            sys.exit(f"Game {gi + 1} has no drains.")
        dr = drains[max(0, min(len(drains) - 1, drain_idx - 1))]
        target_t = float(dr.get("at", 0))
        reason = f"drain-{drain_idx}"
    if target_t is None:
        drains = g.get("drains", [])
        target_t = float(drains[0]["at"]) if drains else float(g.get("seconds", 10))
        reason = "drain-1" if drains else "end"

    raw = g.get("replay") or ""
    if not raw:
        sys.exit(f"Game {gi + 1} has no replay string.")
    lo = target_t - window
    hi = target_t + 0.5
    frames = []
    prev_pos = None
    prev_t = None
    for chunk in raw.split(";"):
        parts = chunk.split(",")
        if len(parts) < 2:
            continue
        t = float(parts[0])
        if t < lo or t > hi:
            continue
        btn = int(parts[1])
        balls = []
        for k in range(2, len(parts) - 2, 3):
            x, y, u = float(parts[k]), float(parts[k + 1]), float(parts[k + 2])
            vx, vy = 0.0, 0.0
            if prev_pos is not None and prev_t is not None and t > prev_t and len(balls) < len(prev_pos):
                dt = t - prev_t
                vx = round((x - prev_pos[len(balls)][0]) / dt)
                vy = round((y - prev_pos[len(balls)][1]) / dt)
            balls.append([x, y, vx, vy, u, 0])
        prev_pos = [(b[0], b[1]) for b in balls]
        prev_t = t
        frames.append({"t": round(t, 3), "b": btn, "m": "replay", "balls": balls})

    events = []
    for dr in g.get("drains", []):
        dt = float(dr.get("at", -999))
        if lo <= dt <= hi:
            after = ", ".join(dr.get("after", []))
            events.append({"t": dt, "kind": "drain", "text": f"drain x={dr.get('x')} v={dr.get('speed')} ({after})"})
    for inc in g.get("incidents", []):
        it = float(inc.get("time", -999))
        if lo <= it <= hi:
            events.append({"t": it, "kind": "incident", "text": f"{inc.get('kind')} ({inc.get('x')},{inc.get('y')})"})

    flippers = []
    for f in d.get("flippers", []):
        flippers.append({
            "name": f["name"],
            "pivot": f["pivot"],
            "length": f["length"],
            "restAngle": f["restAngle"],
            "pointsLeft": f["pointsLeft"],
            "rightButton": f["pointsLeft"],
            "upper": f.get("upper", False),
        })
    return {
        "table": d.get("table", "?"),
        "date": d.get("date", ""),
        "skill": g.get("skill", "?"),
        "pass": g.get("pass", "?"),
        "gameIndex": gi + 1,
        "reason": reason,
        "at": round(target_t, 2),
        "ballRadius": 12.0,
        "flippers": flippers,
        "frames": frames,
        "events": sorted(events, key=lambda e: e["t"]),
    }


def print_summary(flight, path):
    frames = flight.get("frames", [])
    events = flight.get("events", [])
    if not frames:
        print(f"No frames in {path}")
        return
    t0, t1 = frames[0]["t"], frames[-1]["t"]
    dt_avg = (t1 - t0) / max(1, len(frames) - 1)
    hz = round(1.0 / dt_avg) if dt_avg > 0 else 0
    peak_v = 0.0
    peak_at = t0
    l_presses = r_presses = 0
    prev_b = 0
    for fr in frames:
        b = fr["b"]
        if (b & 1) and not (prev_b & 1):
            l_presses += 1
        if (b & 2) and not (prev_b & 2):
            r_presses += 1
        prev_b = b
        for bl in fr["balls"]:
            v = math.hypot(bl[2], bl[3])
            if v > peak_v:
                peak_v = v
                peak_at = fr["t"]

    print(f"\n== Flight Replay · {flight.get('table')} · game {flight.get('gameIndex')} ({flight.get('skill')} · {flight.get('pass')}) ==")
    print(f"  reason: {flight.get('reason')} at t={flight.get('at')}s · {len(frames)} frames ({t0:.2f}s → {t1:.2f}s, ~{hz} Hz)")
    print(f"  peak speed: {peak_v:.0f} pt/s (at t={peak_at:.2f}s) · flipper presses: L={l_presses} R={r_presses} · events: {len(events)}")
    if events:
        print("\n  Events:")
        for e in events[-20:]:
            print(f"    t={e['t']:6.2f}s  [{e['kind']:8}]  {e['text']}")
    print("\n  Final 10 frames:")
    for fr in frames[-10:]:
        btns = ("L" if fr["b"] & 1 else ".") + ("R" if fr["b"] & 2 else ".")
        bs = " | ".join(
            f"({bl[0]:.1f},{bl[1]:.1f}) v=({bl[2]:.0f},{bl[3]:.0f}){' U' if bl[4] else ''}"
            for bl in fr["balls"]
        )
        print(f"    t={fr['t']:6.3f}s  {btns}  {fr['m']:8}  {bs}")


HTML_TEMPLATE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Flight Replay · __TITLE__</title>
<style>
  :root { color-scheme: dark; }
  body { margin: 0; background: #0c0f14; color: #e6edf3; font-family: -apple-system, BlinkMacSystemFont, "SF Mono", Menlo, monospace; display: flex; height: 100vh; overflow: hidden; }
  #left { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; padding: 12px; gap: 10px; }
  canvas { background: #11161f; border: 1px solid #263042; border-radius: 10px; max-height: calc(100vh - 110px); max-width: 100%; }
  #controls { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; background: #151b26; border: 1px solid #263042; border-radius: 10px; padding: 8px 12px; width: min(680px, 95%); }
  button { background: #212a3a; color: #e6edf3; border: 1px solid #35445e; border-radius: 6px; padding: 5px 10px; cursor: pointer; font: inherit; font-size: 12px; }
  button:hover { background: #2b374c; }
  button.active { background: #2f6feb; border-color: #58a6ff; }
  input[type=range] { flex: 1; min-width: 160px; accent-color: #58a6ff; }
  #right { width: 340px; border-left: 1px solid #263042; background: #11161f; display: flex; flex-direction: column; padding: 14px; gap: 12px; overflow: hidden; }
  h1 { font-size: 14px; margin: 0; color: #58a6ff; }
  .meta { font-size: 11px; color: #8b949e; line-height: 1.5; }
  .hud { background: #161c27; border: 1px solid #263042; border-radius: 8px; padding: 10px; font-size: 12px; line-height: 1.6; }
  .pill { display: inline-block; padding: 2px 7px; border-radius: 5px; font-weight: 600; font-size: 11px; margin-right: 6px; background: #212a3a; color: #8b949e; }
  .pill.on { background: #2ea043; color: #fff; }
  #events { flex: 1; overflow-y: auto; border: 1px solid #263042; border-radius: 8px; padding: 6px; background: #0e131b; font-size: 11px; }
  .ev { padding: 4px 6px; border-radius: 4px; cursor: pointer; display: flex; gap: 6px; }
  .ev:hover { background: #1b2434; }
  .ev.now { background: #1f3557; color: #fff; }
  .ev .t { color: #79c0ff; min-width: 52px; }
  .ev .k { color: #d2a8ff; min-width: 58px; }
  .ev.drain .k, .ev.incident .k { color: #ff7b72; font-weight: 700; }
</style>
</head>
<body>
<div id="left">
  <canvas id="c" width="540" height="960"></canvas>
  <div id="controls">
    <button id="play">▶ Play</button>
    <button id="prev">◀</button>
    <button id="next">▶</button>
    <input id="scrub" type="range" min="0" max="1" value="0">
    <button class="spd" data-s="0.1">0.1×</button>
    <button class="spd active" data-s="0.25">0.25×</button>
    <button class="spd" data-s="0.5">0.5×</button>
    <button class="spd" data-s="1">1×</button>
  </div>
</div>
<div id="right">
  <div>
    <h1 id="title"></h1>
    <div class="meta" id="meta"></div>
  </div>
  <div class="hud" id="hud"></div>
  <div id="events"></div>
</div>
<script>
const DATA = __DATA__;
const frames = DATA.frames || [];
const events = DATA.events || [];
const flippers = DATA.flippers || [];
const canvas = document.getElementById('c');
const ctx = canvas.getContext('2d');
const scrub = document.getElementById('scrub');
scrub.max = Math.max(0, frames.length - 1);

document.getElementById('title').textContent = `${DATA.table} · ${DATA.reason}`;
document.getElementById('meta').textContent =
  `Game ${DATA.gameIndex} · ${DATA.skill} · ${DATA.pass} · ${frames.length} frames · at t=${DATA.at}s`;

// World bounds from flippers + balls
let minX = 0, maxX = 620, minY = 0, maxY = 1320;
for (const fr of frames) for (const b of fr.balls) {
  if (b[0] < minX) minX = b[0] - 40;
  if (b[0] > maxX) maxX = b[0] + 40;
  if (b[1] > maxY) maxY = b[1] + 40;
}
const W = maxX - minX, H = maxY - minY;
const scale = Math.min((canvas.width - 24) / W, (canvas.height - 24) / H);
const ox = (canvas.width - W * scale) / 2 - minX * scale;
const oy = (canvas.height - H * scale) / 2;
const wx = x => ox + x * scale;
const wy = y => canvas.height - oy - (y - minY) * scale;

const evBox = document.getElementById('events');
const evEls = events.map((e, i) => {
  const div = document.createElement('div');
  div.className = 'ev ' + e.kind;
  div.innerHTML = `<span class="t">${e.t.toFixed(2)}s</span><span class="k">${e.kind}</span><span>${e.text}</span>`;
  div.onclick = () => {
    const idx = frames.findIndex(f => f.t >= e.t);
    if (idx >= 0) { cur = idx; playing = false; syncPlay(); draw(); }
  };
  evBox.appendChild(div);
  return div;
});

function speedColor(v) {
  const f = Math.min(1, v / 2200);
  const r = Math.round(60 + 195 * f);
  const g = Math.round(180 - 90 * Math.abs(f - 0.5) * 2);
  const b = Math.round(255 - 200 * f);
  return `rgb(${r},${g},${b})`;
}

let cur = Math.max(0, frames.length - 1);
let playing = false;
let speed = 0.25;
let lastReal = 0;
let accum = 0;

function draw() {
  if (!frames.length) return;
  const fr = frames[cur];
  scrub.value = cur;
  ctx.clearRect(0, 0, canvas.width, canvas.height);

  // Subtle grid
  ctx.strokeStyle = '#1b2333';
  ctx.lineWidth = 1;
  for (let x = 0; x <= maxX; x += 100) { ctx.beginPath(); ctx.moveTo(wx(x), wy(minY)); ctx.lineTo(wx(x), wy(maxY)); ctx.stroke(); }
  for (let y = 0; y <= maxY; y += 100) { ctx.beginPath(); ctx.moveTo(wx(minX), wy(y)); ctx.lineTo(wx(maxX), wy(y)); ctx.stroke(); }

  // Flippers
  const lDown = (fr.b & 1) !== 0, rDown = (fr.b & 2) !== 0;
  for (const f of flippers) {
    const pressed = f.rightButton ? rDown : lDown;
    const ang = pressed ? (f.restAngle - 0.85) : f.restAngle;
    const s = f.pointsLeft ? -1 : 1;
    const tx = f.pivot[0] + s * f.length * Math.cos(ang);
    const ty = f.pivot[1] - f.length * Math.sin(ang);
    ctx.strokeStyle = pressed ? '#58a6ff' : '#8b949e';
    ctx.lineWidth = 7 * scale;
    ctx.lineCap = 'round';
    ctx.beginPath(); ctx.moveTo(wx(f.pivot[0]), wy(f.pivot[1])); ctx.lineTo(wx(tx), wy(ty)); ctx.stroke();
  }

  // Speed-colored trail over the last 90 frames (~0.75s at 120 Hz)
  const trailStart = Math.max(0, cur - 90);
  for (let i = trailStart + 1; i <= cur; i++) {
    const a = frames[i - 1], b = frames[i];
    const n = Math.min(a.balls.length, b.balls.length);
    for (let k = 0; k < n; k++) {
      const p0 = a.balls[k], p1 = b.balls[k];
      if (Math.hypot(p1[0] - p0[0], p1[1] - p0[1]) > 120) continue;
      const v = Math.hypot(p1[2], p1[3]);
      ctx.strokeStyle = speedColor(v);
      ctx.globalAlpha = 0.2 + 0.8 * ((i - trailStart) / Math.max(1, cur - trailStart));
      ctx.lineWidth = 2.5;
      ctx.beginPath(); ctx.moveTo(wx(p0[0]), wy(p0[1])); ctx.lineTo(wx(p1[0]), wy(p1[1])); ctx.stroke();
    }
  }
  ctx.globalAlpha = 1;

  // Current balls + velocity vectors
  const rPx = Math.max(4, (DATA.ballRadius || 12) * scale);
  for (const bl of fr.balls) {
    const cx = wx(bl[0]), cy = wy(bl[1]);
    const v = Math.hypot(bl[2], bl[3]);
    ctx.strokeStyle = '#ffd33d';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(cx, cy);
    ctx.lineTo(cx + bl[2] * 0.04 * scale, cy - bl[3] * 0.04 * scale);
    ctx.stroke();

    ctx.fillStyle = bl[4] ? '#d2a8ff' : '#f0f6fc';
    ctx.strokeStyle = speedColor(v);
    ctx.lineWidth = 2;
    ctx.beginPath(); ctx.arc(cx, cy, rPx, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
  }

  // HUD
  const ballLines = fr.balls.map((bl, idx) =>
    `Ball ${idx + 1}: (${bl[0].toFixed(1)}, ${bl[1].toFixed(1)}) · v=${Math.hypot(bl[2], bl[3]).toFixed(0)} pt/s (${bl[2].toFixed(0)}, ${bl[3].toFixed(0)})${bl[4] ? ' [UPPER]' : ''}`
  ).join('<br>');
  document.getElementById('hud').innerHTML =
    `<div><span class="pill ${lDown ? 'on' : ''}">LEFT</span><span class="pill ${rDown ? 'on' : ''}">RIGHT</span>` +
    `<b>t = ${fr.t.toFixed(3)}s</b> · frame ${cur + 1}/${frames.length} · mode: ${fr.m}</div>` +
    `<div style="margin-top:6px">${ballLines || 'No balls'}</div>`;

  // Highlight active event
  let activeEv = -1;
  for (let i = 0; i < events.length; i++) if (events[i].t <= fr.t + 0.02) activeEv = i;
  evEls.forEach((el, i) => el.classList.toggle('now', i === activeEv));
}

function syncPlay() { document.getElementById('play').textContent = playing ? '⏸ Pause' : '▶ Play'; }
document.getElementById('play').onclick = () => {
  if (cur >= frames.length - 1) cur = 0;
  playing = !playing; syncPlay(); lastReal = performance.now();
};
document.getElementById('prev').onclick = () => { playing = false; syncPlay(); cur = Math.max(0, cur - 1); draw(); };
document.getElementById('next').onclick = () => { playing = false; syncPlay(); cur = Math.min(frames.length - 1, cur + 1); draw(); };
scrub.oninput = () => { playing = false; syncPlay(); cur = parseInt(scrub.value, 10); draw(); };
document.querySelectorAll('.spd').forEach(b => b.onclick = () => {
  speed = parseFloat(b.dataset.s);
  document.querySelectorAll('.spd').forEach(x => x.classList.toggle('active', x === b));
});
window.addEventListener('keydown', e => {
  if (e.code === 'Space') { e.preventDefault(); document.getElementById('play').click(); }
  else if (e.code === 'ArrowLeft') { e.preventDefault(); document.getElementById('prev').click(); }
  else if (e.code === 'ArrowRight') { e.preventDefault(); document.getElementById('next').click(); }
});

function tick(now) {
  if (playing && frames.length > 1) {
    const dt = Math.min(0.05, (now - lastReal) / 1000) * speed;
    accum += dt;
    while (cur < frames.length - 1) {
      const step = Math.max(0.002, frames[cur + 1].t - frames[cur].t);
      if (accum < step) break;
      accum -= step;
      cur++;
    }
    if (cur >= frames.length - 1) { playing = false; syncPlay(); }
    draw();
  }
  lastReal = now;
  requestAnimationFrame(tick);
}
draw();
requestAnimationFrame(tick);
</script>
</body>
</html>
"""


def write_html(flight, out_path):
    html = HTML_TEMPLATE.replace("__TITLE__", f"{flight.get('table')} · {flight.get('reason')}")
    html = html.replace("__DATA__", json.dumps(flight, separators=(",", ":")))
    with open(out_path, "w") as f:
        f.write(html)
    print(f"  HTML replay: {out_path}")


def main():
    ap = argparse.ArgumentParser(description="Inspect 5-second flight-recorder dumps or slice PlayLab replays")
    ap.add_argument("path", help="ShotLab/flight-*.json or ShotLab/playlab-*.json")
    ap.add_argument("--game", type=int, default=1, help="1-based game index (for playlab-*.json)")
    ap.add_argument("--drain", type=int, default=None, help="1-based drain index (for playlab-*.json)")
    ap.add_argument("--incident", type=int, default=None, help="1-based incident index (for playlab-*.json)")
    ap.add_argument("--at", type=float, default=None, help="timestamp in seconds (for playlab-*.json)")
    ap.add_argument("--window", type=float, default=5.0, help="seconds before target time (default 5.0)")
    ap.add_argument("--html", action="store_true", help="generate interactive slow-motion HTML player")
    ap.add_argument("--out", help="output HTML path (default: beside input JSON)")
    ap.add_argument("--no-open", action="store_true", help="do not open the HTML in the browser")
    args = ap.parse_args()

    data, kind = load_flight(args.path)
    if kind == "flight":
        flight = data
    else:
        flight = slice_from_playlab(data, args.game, args.drain, args.incident, args.at, args.window)

    print_summary(flight, args.path)
    if args.html or args.out:
        out = args.out or (lab_reports.stem(args.path) + f"-{flight['reason']}-replay.html")
        write_html(flight, out)
        if not args.no_open:
            subprocess.Popen(["open", out], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    main()
