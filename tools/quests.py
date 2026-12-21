#!/usr/bin/env python3
"""Play the quest scenarios (godot/mm6_redux/tests/quests_test.gd) in several Godot
processes at once, and pick them by what they go through.

    tools/quests.py [--jobs N] [--quests "83 126 seed=655024"] [--where "d06 house:49"]

The quests are shared out among --jobs processes (4 by default), the longest first, by
how long each took the last time it was played here.  A quest that plays a blocked one
first (89 after 88) goes into the same process right after it, where the test reports it
without playing it again.  The seed is the same in every process (a map's creatures
depend only on the seed and the map), so `seed=<n>` plays any quest of a run again.

--where picks the quests that went through a map (its code, e.g. outd3 or d06) or a
building (house:<id>), as `tests/quest_maps.json` records them.  A quest without a
record is always played.  Every run brings the record up to date for the quests it played
in full: commit the change with the scenario that made it.

The result lines come as the processes report them; at the end the log of every quest
that was not solved or blocked as expected is shown, then the summary line.  The whole
log of each process is kept in godot/mm6_redux/.godot/quests/.  Exits non-zero if a quest
was not solved (or got through where it should be blocked), or a process ended without
reporting all of its quests.
"""
import argparse
import collections
import json
import os
import random
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "godot" / "mm6_redux"
MAPS_FILE = PROJECT / "tests" / "quest_maps.json"
TIMES_FILE = PROJECT / ".godot" / "quest_times.json"       # this machine's, not committed
LOGS = PROJECT / ".godot" / "quests"
RESULT = re.compile(r"^(SOLVED|BLOCKED|NOT SOLVED|UNBLOCKED) quest (\d+)")
GUESS_MS = 60_000       # a quest never timed here


class Lines:
    """The lines of every process as they come, for the main thread.  (Not the standard
    `queue` module: tools/queue.py, beside this script, would be imported instead.)"""

    def __init__(self):
        self.items = collections.deque()
        self.ready = threading.Condition()

    def put(self, item):
        with self.ready:
            self.items.append(item)
            self.ready.notify()

    def get(self):
        with self.ready:
            while not self.items:
                self.ready.wait()
            return self.items.popleft()


def godot_cmd(godot, *args, fixed=True):
    cmd = [godot, "--headless"] + (["--fixed-fps", "60"] if fixed else [])
    return cmd + ["--path", str(PROJECT), "-s", "tests/quests_test.gd", "--", *args]


def quest_list(godot):
    out = subprocess.run(godot_cmd(godot, "list", fixed=False), capture_output=True, text=True)
    for line in out.stdout.splitlines():
        if line.startswith("QUEST_LIST "):
            info = json.loads(line[len("QUEST_LIST "):])
            return ([q["quest"] for q in info["quests"]],
                    {int(k): int(v) for k, v in info["after"].items()},
                    {int(q) for q in info["blocked"]})
    sys.exit("quests_test.gd -- list printed no QUEST_LIST:\n" + out.stdout + out.stderr)


def load(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def touches(record, where):
    for w in where:
        if w.startswith("house:"):
            if int(w[len("house:"):]) in record.get("houses", []):
                return True
        elif w in record.get("maps", []):
            return True
    return False


def groups_of(chosen, after, blocked):
    """Each quest that plays a blocked one first goes with it, in the table's order."""
    head = {}
    for q in chosen:
        h = q
        while h in after and after[h] in blocked and after[h] in chosen:
            h = after[h]
        head.setdefault(h, []).append(q)
    return list(head.values())


def share(groups, jobs, times):
    """The longest groups first, each to the process with the least to do so far."""
    cost = lambda g: sum(times.get(str(q), GUESS_MS) for q in g)
    loads = [[0, []] for _ in range(jobs)]
    for g in sorted(groups, key=cost, reverse=True):
        least = min(loads, key=lambda l: l[0])
        least[0] += cost(g)
        least[1].extend(g)
    return [l[1] for l in loads if l[1]]


def processes(n):
    return "1 process" if n == 1 else "%d processes" % n


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--quests", default="", help="quest numbers to play, and seed=<n>")
    ap.add_argument("--where", default="", help="map codes and house:<id> the quests have to go through")
    args = ap.parse_args()

    order, after, blocked = quest_list(args.godot)
    words = args.quests.split()
    seed = next((w for w in words if w.startswith("seed=")), "seed=%d" % random.randint(1, 1000000))
    named = [int(w) for w in words if w.isdigit()]
    unknown = [q for q in named if q not in order]
    if unknown:
        sys.exit("no scenario for quest %s" % ", ".join(map(str, unknown)))
    chosen = [q for q in order if not named or q in named]
    records = load(MAPS_FILE)
    where = args.where.split()
    if where:
        chosen = [q for q in chosen if str(q) not in records or touches(records[str(q)], where)]
        print("QUESTS through %s: %s" % (" ".join(where), " ".join(map(str, chosen)) or "none"))
    if not chosen:
        return 0

    times = load(TIMES_FILE)
    work = share(groups_of(chosen, after, blocked), max(1, args.jobs), times)
    print("QUESTS %s, %d quest%s in %s (play one again with: QUESTS=\"<quest> %s\")"
          % (seed, len(chosen), "" if len(chosen) == 1 else "s", processes(len(work)), seed))
    LOGS.mkdir(parents=True, exist_ok=True)
    for old in LOGS.glob("worker-*.log"):
        old.unlink()

    lines = Lines()
    procs = []
    for i, quests in enumerate(work):
        p = subprocess.Popen(godot_cmd(args.godot, seed, *map(str, quests)), stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True, bufsize=1)
        procs.append(p)

        def read(i=i, p=p):
            with open(LOGS / ("worker-%d.log" % i), "w") as log:
                for line in p.stdout:
                    log.write(line)
                    lines.put((i, line.rstrip("\n")))
            lines.put((i, None))
        threading.Thread(target=read, daemon=True).start()
        print("  process %d: %s" % (i, " ".join(map(str, quests))))

    start = time.time()
    results, found, sections, errors = {}, {}, {}, 0
    current = {}
    open_procs = len(procs)
    while open_procs:
        i, line = lines.get()
        if line is None:
            open_procs -= 1
            continue
        m = re.match(r"^quest (\d+): ", line)
        if m:
            current[i] = int(m.group(1))
            sections[current[i]] = []
        if i in current:
            sections[current[i]].append(line)
        if "SCRIPT ERROR" in line:
            errors += 1
        m = RESULT.match(line)
        if m:
            results[int(m.group(2))] = m.group(1)
            print("[%d] %s" % (i, line), flush=True)
        if line.startswith("QUEST_RECORD "):
            r = json.loads(line[len("QUEST_RECORD "):])
            found[r["quest"]] = r
    for p in procs:
        p.wait()

    missing = [q for q in chosen if q not in results]
    for q in chosen:
        if results.get(q) not in ("SOLVED", "BLOCKED"):
            print("\n---- quest %d %s" % (q, "(no result: its process ended first)" if q in missing else ""))
            print("\n".join(sections.get(q, [])[-60:]))

    # A quest reported from the blocked one before it took no time of its own, and went
    # where that one went.
    for q, r in found.items():
        times[str(q)] = r["ms"]
        records[str(q)] = {"maps": r["maps"], "houses": r["houses"]}
    TIMES_FILE.write_text(json.dumps(times, indent=1, sort_keys=True))
    rows = ['  "%s": %s' % (q, json.dumps(records[str(q)])) for q in order if str(q) in records]
    MAPS_FILE.write_text("{\n" + ",\n".join(rows) + "\n}\n")      # a line per quest, to review

    solved = [q for q in chosen if results.get(q) == "SOLVED"]
    blocked_ok = [q for q in chosen if results.get(q) == "BLOCKED"]
    bad = [q for q in chosen if q not in solved and q not in blocked_ok]
    took = time.time() - start
    print("\nQUESTS %d of %d solvable%s; %d blocked as TODO.md says%s; %d:%02d in %s%s" % (
        len(solved), len(chosen) - len(blocked_ok),
        (", not: %s" % ", ".join(map(str, bad))) if bad else "",
        len(blocked_ok), (" (%s)" % ", ".join(map(str, blocked_ok))) if blocked_ok else "",
        took // 60, took % 60, processes(len(procs)),
        ("; %d script errors (logs in %s)" % (errors, LOGS.relative_to(ROOT))) if errors else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
