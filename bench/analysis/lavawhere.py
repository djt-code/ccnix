"""Where the lava sources are about the 6x6 tunnel (x 0..5, y 0..5 relative), in the tall and wide strips:
python lavawhere.py <strip dir> ...  Prints sources by direction (below / side / above) and distance bands."""
import re, sys
from collections import Counter
from pathlib import Path
for d in map(Path, sys.argv[1:]):
    meta = open(d / "strip.lua", encoding="utf-8").read()
    x0, x1, y0, y1, z0, z1 = map(int, re.search(r"box = \{([^}]*)\}", meta).group(1).split(","))
    pal = {int(i): n.split(":w")[0] for i, n in re.findall(r'\[(\d+)\] = "([^"]+)"', meta)}
    lava = [i for i, n in pal.items() if n == "minecraft:lava:0"]
    buf = open(d / "strip.bin", "rb").read()
    NX, NY = x1 - x0 + 1, y1 - y0 + 1
    STEP = NX * NY
    c = Counter()
    for iy in range(NY):
        y = y0 + iy
        for ix in range(NX):
            x = x0 + ix
            col = buf[iy * NX + ix::STEP]
            n = sum(col.count(bytes([i])) for i in lava)
            if not n: continue
            dx, dy = max(0, -x, x - 5), max(0, -y, y - 5)
            way = "below" if y < 0 and dy >= dx else ("above" if y > 5 and dy >= dx else "side")
            dd = dx + dy
            band = "in_8" if dd <= 8 else "9-24" if dd <= 24 else "25-72" if dd <= 72 else "73+"
            c[(way, band)] += n
            if way == "below": c[("below-y", y // 10 * 10)] += n
            if way == "side": c[("side-dx", min(dx, 120) // 8 * 8)] += n
    print(d.name, f"x {x0}..{x1} y {y0}..{y1}")
    for k in sorted(c, key=str): print("  ", k, c[k])
