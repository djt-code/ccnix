"""Wood blocks near z (strip coords), and what's around each: python woodnear.py <strip dir> z [z ...]"""
import re, sys
from collections import Counter
d = sys.argv[1]
meta = open(f"{d}/strip.lua", encoding="utf-8").read()
x0, x1, y0, y1, z0, z1 = map(int, re.search(r"box = \{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n for i, n in re.findall(r'\[(\d+)\] = "([^"]+)"', meta)}
buf = open(f"{d}/strip.bin", "rb").read()
NX, NY = x1 - x0 + 1, y1 - y0 + 1
STEP = NX * NY
def get(x, y, z):
    if not (x0 <= x <= x1 and y0 <= y <= y1 and z0 <= z <= z1): return "out"
    i = buf[(z - z0) * STEP + (y - y0) * NX + (x - x0)]
    return pal.get(i, "air")
WOOD = lambda n: any(n.split(":w")[0].endswith(s) for s in ("_planks", "_log", "_wood", "_fence"))
for zc in map(int, sys.argv[2:]):
    hits = []
    for z in range(zc - 24, zc + 25):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                n = get(x, y, z)
                if WOOD(n):
                    nb = Counter(get(x + a, y + b, z + c).split(":")[-1]
                                 for a, b, c in ((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)))
                    hits.append((x, y, z, n, dict(nb)))
    print(f"z={zc}: {len(hits)} wood blocks within 24 (y -30..35)")
    for h in hits[:12]: print("  ", h)
