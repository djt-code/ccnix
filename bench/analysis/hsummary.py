"""Summaries of bench run dirs for experiment H.  python hsummary.py <run dir> ..."""
import json, re, sys
from collections import Counter
from pathlib import Path

for d in sys.argv[1:]:
    p = Path(d)
    m = json.loads((p / "metrics.json").read_text(encoding="utf-8"))
    trips, banks = Counter(), 0
    with open(p / "events.tsv", encoding="utf-8") as f:
        next(f)
        for line in f:
            s = line.rstrip("\n").split("\t", 6)[-1]
            if s.endswith(": back to the start with the valuables."):
                trips[re.sub(r"\d+", "N", s.split(":")[0])] += 1
            elif s.startswith("Walking back to the start, collecting"):
                trips["(walks back collecting)"] += 1
            if "it waits there (mine.haulFar)" in s:
                banks += 1
    dv, st = m["delivered"]["valuables"], m["stranded"]["valuables"]
    print(f"== {p.name}: reach_z {m['reach_z']}, finished {m['finished']}, timed_out {m['timed_out']}")
    print(f"   stopped: {m['stopped_waiting']}")
    print(f"   moves {m['moves']}, fuel_spent {m['fuel_spent']}, delivered {dv}, stranded {st}, both {dv + st}, "
          f"hauls {m['counts'].get('hauls')}, banks {banks}, home_chests {m.get('home_chests')}, "
          f"sim_seconds {m['sim_seconds']}")
    for k, v in trips.most_common():
        print(f"   {v:5d}  {k}")
