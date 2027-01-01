#!/usr/bin/env python3
"""Pinball Lab · keeps lab runs on the Mac small enough to use the Mac beside them.

    tools/lab_load.py                    # is there room for a run now? exit 1 and the reason when not
    tools/lab_load.py run <command…>     # the same check, a turn, then the command
    tools/lab_load.py build <command…>   # waits until no lab app runs, and keeps new ones out until the build is done
    tools/lab_load.py danger             # should even a run that is going stop?

2026-12-28: nine games at once, an Xcode build and the sound service at 11 GB froze the Mac mini. Since then at most TURNS lab apps
run at once, whoever starts them (a file lock each, gone when the app ends), a build waits for all of them, and nothing new
starts while the Mac is busy, swapping, short of disk, or its sound service has swollen.

Swap: macOS keeps swapped memory until its program quits, so swap over 4 GB alone may be hours old. Nothing starts over the lab's
8 GB swap limit, or over 4 GB while it is growing (256 MB in five minutes; the readings are kept beside the locks). While anything
runs, a watcher reads the Mac twice a minute: when load, free memory or swap growth turns bad, 4 GB is the limit again until midnight.
"""
import contextlib, fcntl, json, os, re, shutil, signal, subprocess, sys, time

TURNS = 2
MAX_LOAD, MIN_DISK_GB, MAX_SOUND_GB, MIN_MEMORY = 8, 15, 1, 15
MAX_SWAP_GB, STEADY_SWAP_GB = 8, 4               # over the second only while it doesn't grow
GROWTH_MB, SPAN, SHORTEST = 256, 300, 240        # so much more in SPAN seconds is growing; SHORTEST seconds of readings to say it isn't
LOCKS = os.path.expanduser("~/Library/Caches/PinballLab")


def said(*c):
    return subprocess.run(c, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True).stdout


def swap_used():
    m = re.search(r"used = ([\d.]+)M", said("sysctl", "vm.swapusage"))
    return float(m[1]) if m else None


def memory_low():
    left = re.search(r"free percentage: (\d+)%", said("memory_pressure", "-Q"))
    if left and int(left[1]) < MIN_MEMORY:
        return f"only {left[1]}% of the memory is free (limit {MIN_MEMORY}%)"


def swap_growth(mb, now=None):
    """Writes this reading down. → (MB more than the lowest of the last SPAN seconds, how many seconds the readings go back).
    With no reading in that time that is old enough, the last one before it counts too, up to three times as old."""
    now = now or time.time()
    os.makedirs(LOCKS, exist_ok=True)
    with open(os.path.join(LOCKS, "swap.json"), "a+") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        f.seek(0)
        try:
            old = [(t, m) for t, m in json.load(f) if 0 <= now - t <= 3 * SPAN]
        except ValueError:                       # new, or broken off
            old = []
        f.seek(0); f.truncate()
        json.dump(old + [(now, mb)], f)
    near = [(t, m) for t, m in old if now - t <= SPAN]
    if not near or now - near[0][0] < SHORTEST:
        near = old[-len(near) - 1:]
    return (mb - min(m for _, m in near), now - near[0][0]) if near else (0, 0)


def strict(why=None):
    """Whether 4 GB is the limit for the rest of today, and why; with `why`, makes it so."""
    path, today = os.path.join(LOCKS, "strict"), time.strftime("%Y-%m-%d")
    try:
        day, reason = open(path).read().split(" ", 1)
    except (OSError, ValueError):
        day, reason = "", ""
    if day == today:
        return reason
    if why:
        os.makedirs(LOCKS, exist_ok=True)
        with open(path, "w") as f:
            f.write(f"{today} {time.strftime('%H:%M')}, {why}")
    return why


def swapping(starting=False, tell=False):
    """What is wrong with the swap, or None. `starting`: too few readings to tell is wrong too."""
    mb = swap_used()
    if mb is None:
        return None
    (grown, span), gb = swap_growth(mb), mb / 1024
    if gb > MAX_SWAP_GB:
        return f"{gb:.1f} GB of memory is swapped out (limit {MAX_SWAP_GB})"
    if gb <= STEADY_SWAP_GB:
        return None
    if strict():
        return f"{gb:.1f} GB of memory is swapped out (limit {STEADY_SWAP_GB} until midnight: a run went badly at {strict()})"
    if grown > GROWTH_MB:
        return f"swap {gb:.1f} GB and growing: {grown:.0f} MB more in {span / 60:.0f} min"
    if span < SHORTEST:
        return f"swap {gb:.1f} GB, {WAIT_AND_SEE}: ask again in {(SHORTEST - span) / 60:.0f} min or a little later" if starting else None
    if tell:
        print(f"▶ swap {gb:.1f} GB, steady, allowed ({grown:+.0f} MB in {span / 60:.0f} min)", flush=True)


WAIT_AND_SEE = "not known yet whether it is growing"


def watch(pid):
    """Beside a run or a build, until `pid` ends."""
    n = 0
    while True:
        try:
            os.kill(pid, 0)
        except OSError:
            return
        if n % 6 == 0:                           # each half minute
            mb = swap_used()
            grown, span = swap_growth(mb) if mb is not None else (0, 0)
            load = os.getloadavg()[1]            # of five minutes: a build's short peak is no harm
            why = memory_low() or (f"the load was {load:.0f} for five minutes" if load > MAX_LOAD else None) \
                or (f"swap grew {grown:.0f} MB in {span / 60:.0f} min, to {mb / 1024:.1f} GB" if grown > GROWTH_MB and mb > STEADY_SWAP_GB * 1024 else None)
            if why:
                strict(why)
        n += 1
        time.sleep(5)


def watcher():
    """Starts it for this process, which may turn into the run itself (exec)."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("DYLD_") and k != "LAB_INSERT"}
    return subprocess.Popen([sys.executable, os.path.abspath(__file__), "watch", str(os.getpid())], env=env, start_new_session=True,
                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def danger(starting=False, tell=False):
    """Why even a run that is going should stop now, or None."""
    why = swapping(starting, tell) or memory_low()
    if why:
        return why
    free = shutil.disk_usage(os.path.expanduser("~")).free / 1e9
    if free < MIN_DISK_GB:
        return f"only {free:.0f} GB of disk is free (limit {MIN_DISK_GB})"
    for line in said("top", "-l", "1", "-stats", "command,mem").splitlines():
        m = re.match(r"coreaudiod\s+(\d+)([KMG])", line)
        if m and int(m[1]) * {"K": 1e-6, "M": 1e-3, "G": 1}[m[2]] >= MAX_SOUND_GB:
            return f"the Mac's sound service holds {m[1]}{m[2]} of memory: restart the Mac"
    for line in said("ps", "-Axo", "%cpu=,comm=").splitlines():
        if line.endswith("coreaudiod") and float(line.split()[0]) > 100:
            return f"the Mac's sound service uses {float(line.split()[0]):.0f}% of a core"
    return None


def busy(patience=0):
    """Why no lab run should start now, or None. A high load, or too few swap readings, is waited out for `patience` seconds."""
    until = time.time() + patience
    while True:
        why, load = danger(starting=True, tell=True), os.getloadavg()[0]
        if (why and WAIT_AND_SEE not in why) or (not why and load <= MAX_LOAD):
            return why
        if time.time() >= until:
            return why or f"the load is {load:.0f} (limit {MAX_LOAD})"
        time.sleep(20)


def _locks():
    os.makedirs(LOCKS, exist_ok=True)
    return [open(os.path.join(LOCKS, f"turn{i}.lock"), "w") for i in range(TURNS)]


def take(everything=False):
    """Waits for a turn (or for all of them) and returns the open locks: the turn lasts until they are closed."""
    if os.environ.get("LAB_TURN"):               # started by something that has the turn already: waiting would never end
        return []
    files = _locks()
    if everything:
        for f in files:
            fcntl.flock(f, fcntl.LOCK_EX)
        return files
    while True:
        for f in files:
            try:
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                continue
            for other in files:
                if other is not f:
                    other.close()
            return [f]
        time.sleep(1)


@contextlib.contextmanager
def turn():
    files = take()
    beside = watcher() if files else None
    try:
        yield
    finally:
        if beside:
            beside.kill(); beside.wait()
        for f in files:
            f.close()


def main():
    args = sys.argv[1:]
    if args[:1] == ["danger"]:
        sys.exit(danger())
    if args[:1] == ["watch"]:
        return watch(int(args[1]))
    everything = args[:1] == ["build"]
    held = take(everything) if args else []
    why = busy(900 if args else 0)
    if why:
        sys.exit("▶ Not started: " + why)
    if not args:
        print("▶ There is room for a lab run")
        return
    for f in held:
        os.set_inheritable(f.fileno(), True)     # the turn goes with the command, and ends with it
    if held:
        watcher()
    os.environ["LAB_TURN"] = "1"
    # Set here, last: macOS takes DYLD_… away from anything started through a system program such as perl, python3 or bash.
    insert, seconds = os.environ.pop("LAB_INSERT", None), int(os.environ.pop("LAB_SECONDS", 0))
    if insert:
        os.environ["DYLD_INSERT_LIBRARIES"] = insert
    signal.alarm(seconds)                        # 0: no limit
    os.execvp(args[1], args[1:])


if __name__ == "__main__":
    main()
