"""Wood (planks + 4*logs, in planks) by strip segment and by how far outside the 6x6 tunnel box it is (|dx|+|dy|):
python wooddepth.py <strip dir> [segment]"""
import re, sys
d = sys.argv[1]; SEG = int(sys.argv[2]) if len(sys.argv) > 2 else 2500
meta = open(f"{d}/strip.lua", encoding="utf-8").read()
x0, x1, y0, y1, z0, z1 = map(int, re.search(r"box = \{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n.split(":w")[0] for i, n in re.findall(r'\[(\d+)\] = "([^"]+)"', meta)}
NX, NY = x1 - x0 + 1, y1 - y0 + 1; STEP = NX * NY
buf = open(f"{d}/strip.bin", "rb").read()
NZ = len(buf) // STEP
val = {}
for i, n in pal.items():
    if n.endswith("_planks"): val[i] = 1
    elif n.endswith("_log") or n.endswith("_wood"): val[i] = 4
BANDS = [(0, 8), (9, 24), (25, 72), (73, 999)]
print(f"{d.rstrip('/').split('/')[-1]}: wood in planks (a chest is 8) by distance outside the 6x6 box (|dx|+|dy|)")
print(f"{'z':>14s}" + "".join(f"{f'{lo}-{hi}':>10s}" for lo, hi in BANDS) + f"{'above':>10s}{'below':>10s}")
for s in range(0, NZ, SEG):
    e = min(NZ, s + SEG)
    row = [0] * len(BANDS); above = below = 0
    for iy in range(NY):
        y = y0 + iy
        for ix in range(NX):
            x = x0 + ix
            col = buf[s * STEP + iy * NX + ix: e * STEP: STEP]
            v = sum(col.count(bytes([i])) * k for i, k in val.items())
            if not v: continue
            dist = max(0, -x, x - 5) + max(0, -y, y - 5)
            for b, (lo, hi) in enumerate(BANDS):
                if lo <= dist <= hi: row[b] += v
            if y > 5: above += v
            if y < 0: below += v
    print(f"{z0 + s:>6,}-{z0 + e - 1:<7,}" + "".join(f"{v:>10,}" for v in row) + f"{above:>10,}{below:>10,}")
