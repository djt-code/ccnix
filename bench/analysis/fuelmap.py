"""Where along the strip a run takes on fuel, and with what:  python fuelmap.py <run dir> [segment, default 1000]
From the full trace (trace.tsv[.gz], its "rf" lines: item, items burnt, fuel gained, fuel wasted at a full tank).
  1. By where the turtle was when it refuelled: the start, then each segment of the strip by its z
     (and of that, how much in a shaft, a spur, at a home, at the face, or elsewhere in the tunnel).
  2. By the stretch it was fuelling: the frontier's segment when it refuelled, the start's share shown apart.
Fuel is in fuel units (a move is one); lava is lava buckets (1,000 each)."""
import gzip, sys
from collections import defaultdict
from pathlib import Path

d = Path(sys.argv[1])
SEG = int(sys.argv[2]) if len(sys.argv) > 2 else 1000
p = d / "trace.tsv.gz"
f = gzip.open(p, "rt", encoding="utf-8") if p.exists() else open(d / "trace.tsv", encoding="utf-8")
next(f)
homes = []
at = defaultdict(lambda: defaultdict(int))        # at[seg or "start"][item] = fuel
place = defaultdict(lambda: defaultdict(int))     # place[seg][where] = fuel
for_ = defaultdict(lambda: defaultdict(int))      # for_[frontier seg][item or "@start"] = fuel
wasted, items = defaultdict(int), set()
for line in f:
    c = line.rstrip("\n").split("\t")
    op = c[7]
    if op == "msg" and c[9].startswith("Built home "):
        try:
            homes.append(int(c[9].split("z=")[1].split()[0].rstrip(".,:")))
        except (IndexError, ValueError):
            pass
        continue
    if op != "rf":
        continue
    x, y, z, fr = int(c[2]), int(c[3]), int(c[4]), int(c[6])
    item, gain, waste = c[9].replace("_bucket", ""), int(c[11]), int(c[12] or 0)
    items.add(item)
    wasted[item] += waste
    if z <= 0:
        key, where = "start", "start"
    else:
        key = z // SEG
        if y < -1 or y > 6:
            where = "shaft"
        elif x < -1 or x > 6:
            where = "spur"
        elif any(abs(h - z) <= 3 for h in homes[-400:]):
            where = "home"
        elif z >= fr - 100:
            where = "face"
        else:
            where = "tunnel"
    at[key][item] += gain
    place[key][where] += gain
    for_[fr // SEG][item] += gain
    if key == "start":
        for_[fr // SEG]["@start"] += gain

items = sorted(items, key=lambda i: (i != "lava", i))
WH = ["shaft", "spur", "home", "face", "tunnel"]
def k(v): return f"{v / 1000:,.0f}k" if v else "-"

print(f"{d.name}: fuel taken on, by where the turtle was (k = 1,000 fuel)")
print(f"{'where':>14s}" + "".join(f"{i:>10s}" for i in items) + f"{'total':>10s}  |" + "".join(f"{w:>9s}" for w in WH))
for key in ["start"] + sorted(x for x in at if x != "start"):
    if key not in at:
        continue
    row = at[key]
    label = "start" if key == "start" else f"{key * SEG:,}-{(key + 1) * SEG:,}"
    print(f"{label:>14s}" + "".join(f"{k(row.get(i, 0)):>10s}" for i in items) + f"{k(sum(row.values())):>10s}  |"
          + ("" if key == "start" else "".join(f"{k(place[key].get(w, 0)):>9s}" for w in WH)))
tot = defaultdict(int)
for row in at.values():
    for i, v in row.items():
        tot[i] += v
print(f"{'all':>14s}" + "".join(f"{k(tot[i]):>10s}" for i in items) + f"{k(sum(tot.values())):>10s}")
print(f"{'wasted (full)':>14s}" + "".join(f"{k(wasted[i]):>10s}" for i in items))
print()
print(f"{d.name}: the same fuel, by the stretch it was for (the frontier's segment when it refuelled)")
print(f"{'frontier':>14s}" + "".join(f"{i:>10s}" for i in items) + f"{'total':>10s}{'at start':>10s}")
for key in sorted(for_):
    row = for_[key]
    tot_ = sum(v for i, v in row.items() if i != "@start")
    print(f"{key * SEG:>6,}-{(key + 1) * SEG:<7,}" + "".join(f"{k(row.get(i, 0)):>10s}" for i in items)
          + f"{k(tot_):>10s}{(100 * row.get('@start', 0) / tot_ if tot_ else 0):>9.0f}%")
