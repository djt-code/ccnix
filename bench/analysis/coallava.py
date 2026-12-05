"""Coal and lava left in the world along the strip, by distance outside the 6x6 tunnel, in fuel:
python coallava.py <run dir> <strip dir> <out dir>
Coal ore is 80 fuel a block (one coal, no Fortune), a lava source 1000 (a bucket); flowing lava is none.  What the run
took (a dig of coal ore, a bucket placed into a source, from the trace's turtle place, facing and side) is counted
apart, so `left_*` is what's still there.  Rows per 500-block segment: coal_<band>, lava_<band> (left), and
coal_taken, lava_taken.  Writes <out>/coallava.json as {rows, meta}."""
import gzip, json, re, sys
from collections import defaultdict
from pathlib import Path

D, STRIP, OUT = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
SEG = 500
CODE = Path(__file__).read_text(encoding="utf-8")
DELTA = {0: (0, 0, 1), 1: (1, 0, 0), 2: (0, 0, -1), 3: (-1, 0, 0)}
BANDS = [("in_8", 0, 8), ("in_24", 9, 24), ("in_72", 25, 72), ("beyond", 73, 9999)]
COAL, LAVA = 80, 1000

meta = open(STRIP / "strip.lua", encoding="utf-8").read()
x0, x1, y0, y1, z0_, z1 = map(int, re.search(r"box = \{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n.split(":w")[0] for i, n in re.findall(r'\[(\d+)\] = "([^"]+)"', meta)}
coalIds = {i for i, n in pal.items() if n.endswith("coal_ore")}
lavaIds = {i for i, n in pal.items() if n == "minecraft:lava:0"}
NX, NY = x1 - x0 + 1, y1 - y0 + 1
STEP = NX * NY
buf = open(STRIP / "strip.bin", "rb").read()
NZ = len(buf) // STEP


def band(x, y):
    d = max(0, -x, x - 5) + max(0, -y, y - 5)
    for b, lo, hi in BANDS:
        if lo <= d <= hi:
            return b


def at(x, y, z):
    if not (x0 <= x <= x1 and y0 <= y <= y1 and z0_ <= z <= z0_ + NZ - 1):
        return None
    return buf[(z - z0_) * STEP + (y - y0) * NX + (x - x0)]


# ---- what the run took: coal ore dug and lava sources scooped, cell by cell (each once)
took = {}
with gzip.open(D / "trace.tsv.gz", "rt") as f:
    next(f)
    for line in f:
        c = line.rstrip("\n").split("\t")
        op = c[7]
        if op not in ("dig", "pl") or c[8] != "1":
            continue
        if op == "pl" and c[10] != "bucket":
            continue
        x, y, z, d = int(c[2]), int(c[3]), int(c[4]), int(c[5])
        side = c[9]
        if side == "u":
            cell = (x, y + 1, z)
        elif side == "d":
            cell = (x, y - 1, z)
        else:
            dx, dy, dz = DELTA[d]
            cell = (x + dx, y, z + dz)
        b = at(*cell)
        if b in coalIds or b in lavaIds:
            took[cell] = b

rows = []
for s in range(0, NZ, SEG):
    e = min(NZ, s + SEG)
    row = {"z0": s, **{"coal_" + b: 0 for b, _, _ in BANDS}, **{"lava_" + b: 0 for b, _, _ in BANDS},
           "coal_taken": 0, "lava_taken": 0}
    for iy in range(NY):
        y = y0 + iy
        for ix in range(NX):
            x = x0 + ix
            col = buf[s * STEP + iy * NX + ix: e * STEP: STEP]
            nc = sum(col.count(bytes([i])) for i in coalIds)
            nl = sum(col.count(bytes([i])) for i in lavaIds)
            if nc or nl:
                b = band(x, y)
                row["coal_" + b] += nc * COAL
                row["lava_" + b] += nl * LAVA
    rows.append(row)
for (x, y, z), b in took.items():
    r = rows[(z - z0_) // SEG]
    kind = "coal" if b in coalIds else "lava"
    r[kind + "_taken"] += COAL if kind == "coal" else LAVA
    r[kind + "_" + band(x, y)] -= COAL if kind == "coal" else LAVA   # left = in the world - taken

meta = [{"label": "coallava.py", "value": CODE, "type": "code", "lang": "python"},
        {"label": "Input", "value": f"{STRIP.name}/strip.bin (the world the run tunnelled, x {x0}..{x1}, y {y0}..{y1} "
                                    f"about the tunnel's y=40 floor) and {D.name}/trace.tsv.gz (what it took)"}]
json.dump({"rows": rows, "meta": meta}, open(OUT / "coallava.json", "w"), separators=(",", ":"))
tot = defaultdict(int)
for r in rows:
    for k, v in r.items():
        if k != "z0":
            tot[k] += v
print(len(rows), dict(tot))
