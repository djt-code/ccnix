"""What the strip holds near each tunnel: coal (as fuel) and wood (as chests) within d blocks of the tunnel's box."""
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
meta = open(os.path.join(HERE, "strip.lua"), encoding="utf-8").read()
x0, x1, y0, y1, _, z1 = (int(v) for v in re.search(r"box = \{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n for i, n in re.findall(r'\[(\d+)\] = "([^"]+)"', meta)}
buf = open(os.path.join(HERE, "strip.bin"), "rb").read()
NX, NY = x1 - x0 + 1, y1 - y0 + 1
STEP = NX * NY

KINDS = {
    "coal": lambda n: n.endswith("coal_ore"),
    "planks": lambda n: n.endswith("_planks"),
    "logs": lambda n: n.endswith("_log") or n.endswith("_wood"),
    "fences": lambda n: n.endswith("_fence"),
    "rails": lambda n: n.endswith("rail"),
}
ids = {k: [i for i, n in pal.items() if f(n.split(":w")[0])] for k, f in KINDS.items()}

# per (y, x) column, how many of each kind along z
col = {}
for iy in range(NY):
    for ix in range(NX):
        s = buf[iy * NX + ix::STEP]
        col[(iy + y0, ix + x0)] = {k: sum(s.count(bytes([i])) for i in v) for k, v in ids.items()}

for w in (3, 6, 9):
    print("%dx%d tunnel (x 0..%d, y 0..%d), along %d blocks:" % (w, w, w - 1, w - 1, z1))
    for d in (0, 1, 4, 8, 16):
        tot = {k: 0 for k in KINDS}
        for (y, x), c in col.items():
            dx = max(0 - x, x - (w - 1), 0)
            dy = max(0 - y, y - (w - 1), 0)
            if max(dx, dy) <= d:
                for k in KINDS:
                    tot[k] += c[k]
        chests = (tot["planks"] + 4 * tot["logs"]) // 8
        print("  within %2d: coal %6d (%7d fuel), planks %5d, logs %4d -> %5d chests; fences %5d, rails %5d"
              % (d, tot["coal"], 80 * tot["coal"], tot["planks"], tot["logs"], chests, tot["fences"], tot["rails"]))
