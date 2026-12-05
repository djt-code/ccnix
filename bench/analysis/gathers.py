"""Every gather in a run, from its full trace: python gathers.py <run dir>
For each 'Gathering round z=N' (one find gone out to): where the turtle was, the moves it cost, how far from the
tunnel and how deep it got, what it dug (wood in planks), and why it stopped (the next line)."""
import gzip, re, sys
from pathlib import Path

d = Path(sys.argv[1])
p = d / "trace.tsv.gz"
f = gzip.open(p, "rt", encoding="utf-8") if p.exists() else open(d / "trace.tsv", encoding="utf-8")
next(f)
def wood(n):
    n = n.split("@")[0]
    return 4 if n.endswith(("_log", "_wood", "_hyphae", "crimson_stem", "warped_stem")) else 1 if n.endswith("_planks") else 0
cur, rows, fuel_low = None, [], []
print(f"{'moves':>10s}{'home z':>8s}{'find z':>8s} {'seen':<16s}{'cost':>6s}{'far z':>7s}{'min y':>6s}"
      f"{'max out':>8s}{'digs':>6s}{'wood':>5s}  then")
def done(nxt):
    global cur
    if cur:
        r = cur
        print(f"{r['moves']:>10,}{r['home']:>8,}{r['find']:>8,} {r['seen']:<16s}{r['last'] - r['moves']:>6,}"
              f"{r['farz']:>7,}{r['miny']:>6}{r['out']:>8}{r['digs']:>6}{r['wood']:>5}  {nxt[:60]}")
        rows.append(r)
    cur = None
for line in f:
    c = line.rstrip("\n").split("\t")
    if len(c) < 10: continue                      # (a run still writing: its last line cut short)
    mv, x, y, z, op = int(c[0]), int(c[2]), int(c[3]), int(c[4]), c[7]
    if op == "msg":
        a = c[9]
        if m := re.match(r"Gathering round z=(\d+) \((\d+) wood, (\d+) rails, (\d+) openings", a):
            done(a)
            cur = {"moves": mv, "home": z, "find": int(m[1]), "seen": f"{m[2]}w {m[3]}r {m[4]}o", "last": mv,
                   "farz": z, "miny": y, "out": 0, "digs": 0, "wood": 0}
        elif cur and (a.startswith("Gathered") or a.startswith("Not enough fuel")):
            done(a)
        elif a.startswith("Not enough fuel to gather"):
            fuel_low.append((mv, z, c[1]))
        continue
    if cur:
        cur["last"] = mv
        cur["farz"] = z if abs(z - cur["home"]) > abs(cur["farz"] - cur["home"]) else cur["farz"]
        cur["miny"] = min(cur["miny"], y)
        cur["out"] = max(cur["out"], max(0, -x, x - 5) + max(0, -y, y - 5))
        if op == "dig" and c[8] == "1":
            cur["digs"] += 1; cur["wood"] += wood(c[10])
done("(end)")
n0 = sum(1 for r in rows if r["wood"] == 0)
print(f"\n{len(rows)} finds gone out to; {n0} got no wood; {sum(r['last'] - r['moves'] for r in rows):,} moves in all;"
      f" {sum(r['wood'] for r in rows):,} planks' worth of wood")
for mv, z, fu in fuel_low:
    print(f"'Not enough fuel to gather' at moves {mv:,}, z {z:,}, fuel {fu}")
