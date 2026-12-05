"""The experiments side by side: python table.py <run dir> ...  (moves = fuel burned; lava counted from the log)"""
import json, re, sys
from pathlib import Path

MARKS = [5000, 8000, 10000, 11400, 12400]
print(f"{'run':8s} {'reach':>6s} {'fin':>4s} {'moves':>10s} {'valuables':>10s} {'per1k':>6s} {'lava':>6s} "
      + "".join(f"{'@' + str(m):>10s}" for m in MARKS) + "  stopped")
for d in map(Path, sys.argv[1:]):
    if not (d / "metrics.json").exists():
        print(f"{d.name:8s} (running)")
        continue
    m = json.load(open(d / "metrics.json"))
    got, lava = {}, 0
    with open(d / "events.tsv", encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.rstrip("\n").split("\t", 6)
            mv, fr, text = int(p[0]), int(p[5]), p[6]
            for mk in MARKS:
                if mk not in got and fr >= mk:
                    got[mk] = mv
            if text.startswith("Burned a lava source"):      # (every source has this line; the "Filled the tank
                lava += 1                                     # from the lava: N sources" lines total the same again)
    if "fuel_by_item" in m:                                   # (the full trace's count, where the run has it)
        lava = m["fuel_by_item"].get("lava_bucket", {}).get("items", 0)
    val = m["delivered"]["valuables"] + m["stranded"]["valuables"]
    stop = m.get("stopped_waiting") or ("done" if m["finished"] else m.get("job", ""))
    print(f"{d.name:8s} {m['reach_z']:>6d} {('yes' if m['finished'] else 'no'):>4s} {m['moves']:>10,d} {val:>10,d} "
          f"{val * 1000 / m['moves']:>6.1f} {lava:>6d} " + "".join(f"{got.get(mk, '-'):>10}" for mk in MARKS)
          + "  " + str(stop)[:60])
