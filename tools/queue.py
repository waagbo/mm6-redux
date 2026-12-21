#!/usr/bin/env python3
"""Run a heavy command (a build, Godot's import, the self-test, the quest tests) in turn
with the heavy commands of every other session on this repository, once the machine has
room for it.

Several agents work on this project at once (CLAUDE.md), in one checkout or in worktrees. One
Godot test or build takes one to three cores and 1-3 GB of memory. Started together,
seven of them filled the 16 GB machine's memory and its swap, the load average reached
190, a windowed self-test lost its GPU, and runs that take 13 minutes took 80. So a
command run through this script:

- waits for one of SLOTS places (2; MM6_QUEUE_SLOTS) shared by all sessions, in the
  order the commands asked. A windowed command (--window: the self-test, whose window
  must stay visible) also needs the single window place, and waits while a test window
  opened outside the queue is up; a command without a window goes past one that waits
  for the window.
- then waits until the kernel sees memory to spare: no memory pressure warning, and at
  least --free-mem percent of memory available. Programs outside the queue can keep the
  memory taken for good, so after --wait-mem minutes it starts anyway and says so.
- does not start with less than --free-disk GB free on the disk: waiting would not
  help. A full disk stops every session's commands, its own shell included.
- stops the command when it runs longer than --limit minutes: it has hung, and it would
  keep its place for everyone else.

A place is an flock on a file in <git common dir>/mm6-queue, shared by the main
checkout and every worktree. However the command ends, the lock goes with it. The file
says who holds it, for those who wait.

    tools/queue.py [--window] [--limit MIN] [--free-mem PCT] [--free-disk GB] -- command ...
    tools/queue.py --status         who runs and who waits

MM6_QUEUE_OFF=1 runs the command at once, as before; the queue sets it for the command
it starts, so what that command queues in turn does not wait for a second place.
"""

import argparse
import fcntl
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

POLL = 5.0          # seconds between looks at the places
SAY_EVERY = 120.0   # seconds between "still waiting" lines when nothing changed


def say(line):
    print(f"queue: {line}", flush=True)


def queue_dir():
    try:
        common = subprocess.run(["git", "rev-parse", "--git-common-dir"], capture_output=True,
                                text=True, check=True).stdout.strip()
        base = Path(common).resolve()
    except (subprocess.CalledProcessError, FileNotFoundError):
        base = Path(os.environ.get("TMPDIR", "/tmp"))
    d = base / "mm6-queue"
    (d / "wait").mkdir(parents=True, exist_ok=True)
    return d


def take(path, note=None):
    """The lock on `path` if it is free (an open file that holds it), else None."""
    f = open(path, "a+")
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        f.close()
        return None
    if note is not None:
        f.seek(0)
        f.truncate()
        f.write(note)
        f.flush()
    return f


def holder(path):
    """What the file of a held place says, or None if nobody holds it."""
    f = take(path)
    if f is not None:
        f.close()
        return None
    try:
        return path.read_text().strip() or "(someone)"
    except OSError:
        return "(someone)"


def sysctl(name):
    try:
        return int(subprocess.run(["sysctl", "-n", name], capture_output=True, text=True,
                                  check=True).stdout.strip())
    except (subprocess.CalledProcessError, FileNotFoundError, ValueError):
        return None


def memory():
    """(percent of memory available, pressure: 1 normal, 2 warning, 4 critical)."""
    level, pressure = sysctl("kern.memorystatus_level"), sysctl("kern.memorystatus_vm_pressure_level")
    if level is None:       # not macOS: Linux's own estimate
        try:
            info = dict(l.split(":", 1) for l in Path("/proc/meminfo").read_text().splitlines())
            kb = lambda k: int(info[k].split()[0])
            level = round(100 * kb("MemAvailable") / kb("MemTotal"))
        except (OSError, KeyError, ValueError):
            level = 100
    return level, pressure or 1


def pressure_name(pressure):
    return {1: "normal", 2: "warning"}.get(pressure, "critical")


def load():
    try:
        return os.getloadavg()[0]
    except OSError:
        return 0.0


OUTSIDE_HUNG = 60.0  # minutes after which a test window outside the queue counts as hung


def minutes(etime):
    """ps's elapsed time, [[dd-]hh:]mm:ss, in minutes."""
    days, _, clock = etime.rpartition("-")
    parts = [int(x) for x in clock.split(":")]
    while len(parts) < 3:
        parts.insert(0, 0)
    return (int(days or 0) * 24 + parts[0]) * 60 + parts[1] + parts[2] / 60.0


def other_windows():
    """Godot windows that a test opened without the queue (--always-on-top), by whoever.
    Two at once cover each other, and a covered window stops drawing. One that has been
    up for over an hour has hung, and is not waited for."""
    # The program itself must be Godot: the shells and queues that start one (this script
    # included) carry the same words in their arguments.
    try:
        out = subprocess.run(["ps", "-Ao", "etime=,args="], capture_output=True, text=True).stdout
    except FileNotFoundError:
        return []
    found = []
    for line in out.splitlines():
        words = line.split()
        if len(words) > 1 and os.path.basename(words[1]).startswith("Godot") and "--always-on-top" in words \
                and minutes(words[0]) < OUTSIDE_HUNG:
            found.append(describe(words[1:]))
    return found


def describe(cmd):
    words = [os.path.basename(cmd[0])] + cmd[1:]
    line = " ".join(words)
    return line if len(line) < 110 else line[:107] + "..."


def status(d, slots):
    for k in range(slots):
        print(f"place {k + 1}: {holder(d / f'slot{k}.lock') or 'free'}")
    outside = [f"{w}  [outside the queue]" for w in other_windows()]
    print(f"window: {holder(d / 'window.lock') or (outside or ['free'])[0]}")
    for p in sorted((d / "wait").iterdir()):
        if not p.name.startswith(".") and (who := holder(p)):
            print(f"waiting: {who}")
    level, pressure = memory()
    print(f"memory {level}% available, pressure {pressure_name(pressure)}; "
          f"load {load():.1f} on {os.cpu_count()} cores; disk {shutil.disk_usage('.').free / 2**30:.1f} GB free")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--window", action="store_true", help="the command opens a window that must stay visible")
    ap.add_argument("--limit", type=float, default=60.0, help="minutes after which the command has hung and is stopped")
    ap.add_argument("--free-mem", type=float, default=20.0, help="percent of memory that must be available")
    ap.add_argument("--wait-mem", type=float, default=30.0, help="minutes to wait for memory before starting anyway")
    ap.add_argument("--free-disk", type=float, default=3.0, help="GB that must be free on the disk")
    ap.add_argument("--status", action="store_true", help="show who runs and who waits, and the machine's room")
    ap.add_argument("command", nargs=argparse.REMAINDER)
    a = ap.parse_args()
    slots = max(1, int(os.environ.get("MM6_QUEUE_SLOTS", "2")))
    d = queue_dir()
    if a.status:
        status(d, slots)
        return 0
    cmd = a.command[1:] if a.command[:1] == ["--"] else a.command
    if not cmd:
        ap.error("no command given")
    if os.environ.get("MM6_QUEUE_OFF") == "1":
        return subprocess.call(cmd)

    free = shutil.disk_usage(".").free / 2**30
    if free < a.free_disk:
        say(f"not started: {free:.1f} GB free on the disk, {a.free_disk:.0f} GB needed. "
            "A full disk stops every session; free space first (ask the user before deleting anything not yours).")
        return 1

    since = time.strftime("%H:%M")
    note = f"{describe(cmd)}  [{os.getcwd()}, pid {os.getpid()}, since {since}]"
    # The ticket is locked under a hidden name and then renamed into the line, so that
    # nobody finds it there unlocked and takes it for one left behind.
    name = f"{time.time_ns()}-{os.getpid()}-{'w' if a.window else 'h'}"
    ticket = take(d / "wait" / f".{name}", note)
    os.rename(d / "wait" / f".{name}", d / "wait" / name)
    mine = d / "wait" / name
    places = []
    said, said_at = "", 0.0
    try:
        # A place, in turn.
        while True:
            outside = other_windows()
            window_busy = bool(outside) or holder(d / "window.lock") is not None
            line = []
            for p in sorted((d / "wait").iterdir()):
                if p.name.startswith("."):
                    continue
                if p == mine:
                    break
                if holder(p) is None:
                    p.unlink(missing_ok=True)       # left by a waiter that has gone
                elif not a.window and p.name.endswith("-w") and window_busy:
                    continue        # it waits for the window, not for a place: go past it
                else:
                    line.append(p)
            busy = [h for k in range(slots) if (h := holder(d / f"slot{k}.lock"))]
            if a.window and outside:
                busy.append("a window outside the queue: " + outside[0])
            if not line and not (a.window and outside):     # first in line: try for the places
                window = take(d / "window.lock", note) if a.window else None
                if not a.window or window is not None:
                    for k in range(slots):
                        f = take(d / f"slot{k}.lock", note)
                        if f is not None:
                            places = [f] + ([window] if window else [])
                            break
                    else:
                        if window:
                            window.close()
                elif a.window:
                    busy.append("the window: " + (holder(d / "window.lock") or "?"))
            if places:
                break
            now = f"{len(line) + 1}. in line; running: " + ("; ".join(busy) or "nothing")
            if now != said or time.time() - said_at > SAY_EVERY:
                say(f"waiting ({now})")
                said, said_at = now, time.time()
            time.sleep(POLL)
        mine.unlink(missing_ok=True)
        ticket.close()
        ticket = None

        # Room in memory.
        started = time.time()
        said_at = 0.0
        while True:
            level, pressure = memory()
            if pressure < 2 and level >= a.free_mem:
                break
            waited = (time.time() - started) / 60.0
            if waited >= a.wait_mem:
                say(f"starting anyway after {waited:.0f} min: memory {level}% available, pressure "
                    f"{pressure_name(pressure)}; something outside the queue holds it "
                    "(see Activity Monitor, or ps -Ao pid,etime,pcpu,command -r | head)")
                break
            if time.time() - said_at > SAY_EVERY:
                say(f"waiting for memory: {level}% available (need {a.free_mem:.0f}%), pressure "
                    f"{pressure_name(pressure)}, load {load():.0f}")
                said_at = time.time()
            time.sleep(POLL * 3)

        # Run, within the limit.
        level, pressure = memory()
        say(f"start ({level}% memory available, load {load():.1f}): {describe(cmd)}")
        # What the command itself runs through the queue (make build's import) runs at
        # once: it already has this place, and waiting for a second could wait forever.
        began = time.time()
        child = subprocess.Popen(cmd, env=dict(os.environ, MM6_QUEUE_OFF="1"))
        stop = lambda sig, frame: child.send_signal(sig)
        signal.signal(signal.SIGTERM, stop)
        signal.signal(signal.SIGINT, stop)
        try:
            code = child.wait(timeout=a.limit * 60.0)
            if code < 0:        # stopped by a signal, by whoever sent it: say so, as a shell would
                try:
                    name = signal.Signals(-code).name
                except ValueError:
                    name = f"signal {-code}"
                say(f"the command was stopped by {name} after {(time.time() - began) / 60.0:.0f} min, "
                    "not by the queue")
                return 128 - code
            return code
        except subprocess.TimeoutExpired:
            say(f"stopped after {a.limit:.0f} min: it has hung (the limit is --limit)")
            child.terminate()
            try:
                child.wait(timeout=15)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
            return 124
    finally:
        if ticket is not None:
            mine.unlink(missing_ok=True)
            ticket.close()
        for f in places:
            f.close()


if __name__ == "__main__":
    sys.exit(main())
