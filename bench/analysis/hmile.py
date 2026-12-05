"""The moves each run took to reach z = 2,000, 5,000 ... 12,400, side by side.
python hmile.py <run dir> ..."""
import sys
from pathlib import Path
MARKS = [2000, 5000, 8000, 10000, 11000, 11400, 12400]
print("run      " + "".join(f"{m:>11}" for m in MARKS))
for d in sys.argv[1:]:
    got, out = {}, []
    with open(Path(d) / "events.tsv", encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.split("\t", 6)
            mv, fr = int(p[0]), int(p[5])
            for m in MARKS:
                if m not in got and fr >= m:
                    got[m] = mv
    print(f"{d:8s} " + "".join(f"{got.get(m, '-'):>11}" for m in MARKS))
