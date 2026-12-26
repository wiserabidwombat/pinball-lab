#!/usr/bin/env python3
"""Pinball Lab · launches the app on a Simulator, writes what it prints to a log, and never waits for ever.

    tools/lab_watch.py --udid UDID --bundle ID --log FILE --cap SECONDS --stall SECONDS -- <the app's arguments>

It ends the launch when it has run for `--cap` seconds, or has printed nothing for `--stall` seconds. The app normally
holds its lines back until it quits, so it is launched on a terminal of its own (--console-pty), which makes them arrive
one by one. If not one line has arrived, that alone proves nothing: then it is only ended when it is also idle.

Only the app process this launch started is killed (by pid, and only while it is still the same program). The last lines
of the log then say why: "RULES TIMEOUT <why>" and the last things it printed. Exit code: the app's, or 124.
Its RULES and SHOT LAB lines are also printed here as they arrive.
"""
import argparse, collections, os, signal, subprocess, sys, threading, time

APP = ".app/GreyInvasionPinball"


def apps(udid):
    """{pid: command} of the pinball app's processes on this Simulator."""
    out = subprocess.run(["ps", "-Axo", "pid=,command="], capture_output=True, text=True).stdout
    found = {}
    for line in out.splitlines():
        pid, _, command = line.strip().partition(" ")
        if f"/Devices/{udid}/" in command and APP in command and pid.isdigit():
            found[int(pid)] = command
    return found


def cpu_seconds(pid):
    """Processor time a process has used, or None when it is gone."""
    t = subprocess.run(["ps", "-o", "time=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    if not t:
        return None
    days, _, rest = t.rpartition("-")
    s = 0.0
    for part in rest.split(":"):
        s = s * 60 + float(part)
    return s + 86400 * int(days or 0)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--udid", required=True)
    ap.add_argument("--bundle", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--cap", type=float, required=True)
    ap.add_argument("--stall", type=float, required=True)
    ap.add_argument("app", nargs=argparse.REMAINDER)
    a = ap.parse_args()
    args = a.app[1:] if a.app[:1] == ["--"] else a.app
    before = set(apps(a.udid))
    start = time.time()
    p = subprocess.Popen(["xcrun", "simctl", "launch", "--console-pty", a.udid, a.bundle] + args, stdin=subprocess.DEVNULL,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    last, state = collections.deque(maxlen=12), dict(at=start, lines=0)
    log = open(a.log, "w")

    def read():
        for line in p.stdout:
            line = line.replace("\r", "").rstrip("\n")
            log.write(line + "\n")
            log.flush()
            state["at"] = time.time()
            if "RULES " in line or "SHOT LAB" in line:
                print(line, flush=True)
            if line.startswith("RULES "):
                state["lines"] += 1
            last.append(line)
    reader = threading.Thread(target=read, daemon=True)
    reader.start()
    mine = {}                                       # the app this launch started

    def look():
        if not mine:
            for pid, command in apps(a.udid).items():
                if pid not in before and all(x in command for x in args[:2]):
                    mine[pid] = command

    def end():
        look()
        now = apps(a.udid)
        ours = [pid for pid, command in mine.items() if now.get(pid) == command]
        for sig in (signal.SIGTERM, signal.SIGKILL):
            for pid in ours:
                try:
                    os.kill(pid, sig)
                except ProcessLookupError:
                    pass
            time.sleep(1.5)
            now = apps(a.udid)
            ours = [pid for pid in ours if now.get(pid) == mine[pid]]
            if not ours:
                break
        if not set(now) - set(ours):                # nobody else's launch of the app is on this Simulator
            try:
                subprocess.run(["xcrun", "simctl", "terminate", a.udid, a.bundle], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, timeout=20)
            except subprocess.TimeoutExpired:
                pass
        if p.poll() is None:
            p.terminate()
            try:
                p.wait(5)
            except subprocess.TimeoutExpired:
                p.kill()

    def stopped(*_):
        end()
        os._exit(130)
    signal.signal(signal.SIGTERM, stopped)
    signal.signal(signal.SIGINT, stopped)

    why, idle_from = None, None                     # idle_from: (time, processor time) when the silence was last measured
    while p.poll() is None:
        time.sleep(0.5)
        look()
        t = time.time()
        if t - start > a.cap:
            why = f"still running after {a.cap:.0f} s"
        elif t - state["at"] > a.stall:
            if state["lines"]:
                why = f"nothing printed for {a.stall:.0f} s"
            else:
                pid = next(iter(mine), None)
                used = cpu_seconds(pid) if pid else None
                if used is None:
                    why = f"the app didn't start in {a.stall:.0f} s"
                elif idle_from is None:
                    idle_from = (t, used)
                elif t - idle_from[0] >= min(20, a.stall):
                    if used - idle_from[1] < 0.1 * (t - idle_from[0]):
                        why = f"nothing printed for {t - start:.0f} s, and the app is idle"
                    idle_from = (t, used)
        else:
            idle_from = None
        if why:
            said = [line for line in list(last) if line.strip()][-6:]     # before the end, which prints lines of its own
            end()
            break
    reader.join(5)
    if why:
        end_lines = f"RULES TIMEOUT {why}\n" + "".join(f"RULES LAST {line[:300]}\n" for line in said)
        log.write(end_lines)
        print(end_lines, end="", flush=True)
    log.close()
    sys.exit(124 if why else max(0, p.returncode))


if __name__ == "__main__":
    main()
