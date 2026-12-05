"""The chest economy of a run, by strip segment, from its events.tsv (every run has one):
python chests.py <run dir> [segment, default 1000]
Columns: homes built; chests spent (+1 a home's valuables chest, +1 a wet home's bulk chest, +1 a chest made double,
-1 one made single again); chests in (crafted, taken back on the way out); wood gathered and gathers that got none;
the depots; the 'out of chests' stops."""
import re, sys
from collections import defaultdict
from pathlib import Path

d = Path(sys.argv[1])
SEG = int(sys.argv[2]) if len(sys.argv) > 2 else 1000
R = defaultdict(lambda: defaultdict(int))
pending_gather = None
for line in open(d / "events.tsv", encoding="utf-8").readlines()[1:]:
    p = line.rstrip("\n").split("\t", 6)
    z, text = int(p[4]), p[6]
    s = R[max(0, z) // SEG]
    if m := re.match(r"Built home (\d+) at z=(\d+)", text):
        R[int(m[2]) // SEG]["homes"] += 1
        R[int(m[2]) // SEG]["spent"] += 1
    elif text.startswith("Wet ground: a bulk chest"):
        s["wet"] += 1; s["spent"] += 1
    elif re.search(r"chest is a double chest now", text):
        s["double"] += 1; s["spent"] += 1
    elif re.search(r"is a single chest again", text):
        s["single"] += 1; s["spent"] -= 1
    elif m := re.match(r"Crafting (\d+) chests", text):
        s["crafted"] += int(m[1])
    elif m := re.match(r"Took (\d+) chests back", text):
        s["back"] += int(m[1])
    elif text.startswith("Took back the wet store"):
        s["wetback"] += 1
    elif m := re.match(r"Gathering round z=(\d+) \((\d+) wood", text):
        s["gathers"] += 1
        pending_gather = int(m[1]) // SEG
    elif m := re.match(r"Gathered (\d+) blocks of wood", text):
        s["wood"] += int(m[1])
        if int(m[1]) == 0:
            s["gather0"] += 1
    elif text.startswith("Not enough fuel to gather"):
        s["nofuel"] += 1
    elif text.startswith("The depot at home"):
        s["depot"] += 1
    elif text.startswith("Out of chests"):
        s["outof"] += 1
COLS = ["homes", "wet", "double", "single", "spent", "crafted", "back", "wetback", "gathers", "wood", "gather0",
        "nofuel", "depot", "outof"]
print(f"{d.name}: chests by segment of {SEG}")
print(f"{'z':>12s}" + "".join(f"{c:>8s}" for c in COLS))
tot = defaultdict(int)
for k in sorted(R):
    print(f"{k * SEG:>6,}-{(k + 1) * SEG:<6,}" + "".join(f"{R[k][c] or '':>8}" for c in COLS))
    for c in COLS:
        tot[c] += R[k][c]
print(f"{'all':>12s}" + "".join(f"{tot[c]:>8}" for c in COLS))
