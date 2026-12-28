#!/usr/bin/env python3
"""Pinball Lab · keeps lab runs on the Mac small enough to use the Mac beside them.

    tools/lab_load.py                    # is there room for a run now? exit 1 and the reason when not
    tools/lab_load.py run <command…>     # the same check, a turn, then the command
    tools/lab_load.py build <command…>   # waits until no lab app runs, and keeps new ones out until the build is done
    tools/lab_load.py danger             # should even a run that is going stop?

2026-12-28: nine games at once, an Xcode build and the sound service at 11 GB froze the Mac mini. Since then at most TURNS lab apps
run at once, whoever starts them (a file lock each, gone when the app ends), a build waits for all of them, and nothing new
starts while the Mac is busy, swapping, short of disk, or its sound service has swollen.
"""
import contextlib, fcntl, os, re, shutil, signal, subprocess, sys, time

TURNS = 2
MAX_LOAD, MAX_SWAP_GB, MIN_DISK_GB, MAX_SOUND_GB, MIN_MEMORY = 8, 4, 15, 1, 15
LOCKS = os.path.expanduser("~/Library/Caches/PinballLab")


def danger():
    """Why even a run that is going should stop now, or None."""
    said = lambda *c: subprocess.run(c, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True).stdout
    swap = re.search(r"used = ([\d.]+)M", said("sysctl", "vm.swapusage"))
    if swap and float(swap[1]) > MAX_SWAP_GB * 1024:
        return f"{float(swap[1]) / 1024:.0f} GB of memory is swapped out (limit {MAX_SWAP_GB})"
    left = re.search(r"free percentage: (\d+)%", said("memory_pressure", "-Q"))
    if left and int(left[1]) < MIN_MEMORY:
        return f"only {left[1]}% of the memory is free (limit {MIN_MEMORY}%)"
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
    """Why no lab run should start now, or None. A high load alone is waited out for `patience` seconds."""
    until = time.time() + patience
    while True:
        why, load = danger(), os.getloadavg()[0]
        if why or load <= MAX_LOAD:
            return why
        if time.time() >= until:
            return f"the load is {load:.0f} (limit {MAX_LOAD})"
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
    try:
        yield
    finally:
        for f in files:
            f.close()


def main():
    args = sys.argv[1:]
    if args[:1] == ["danger"]:
        sys.exit(danger())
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
    os.environ["LAB_TURN"] = "1"
    # Set here, last: macOS takes DYLD_… away from anything started through a system program such as perl, python3 or bash.
    insert, seconds = os.environ.pop("LAB_INSERT", None), int(os.environ.pop("LAB_SECONDS", 0))
    if insert:
        os.environ["DYLD_INSERT_LIBRARIES"] = insert
    signal.alarm(seconds)                        # 0: no limit
    os.execvp(args[1], args[1:])


if __name__ == "__main__":
    main()
