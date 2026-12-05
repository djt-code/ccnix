"""Seabed along the strip (relative y: 0 = world 40): the ocean's floor in the tunnel's columns, and how wet the
tunnel's own cells and the rows 10 and 20 blocks lower are."""
import re, sys, statistics
SW = sys.argv[1]
meta = open(f"{SW}/tall40/strip.lua", encoding="utf-8").read()
x0, x1, y0, y1, z0, z1 = map(int, re.search(r"box\s*=\s*\{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n for i, n in re.findall(r'\[(\d+)\]\s*=\s*"([^"]*)"', meta)}
raw = open(f"{SW}/tall40/strip.bin", "rb").read()
nx, ny = x1 - x0 + 1, y1 - y0 + 1
W = bytearray(256)
for i, n in pal.items():
    if n.startswith("minecraft:water") or n.endswith(":w") or "kelp" in n or "seagrass" in n: W[i] = 1
def c(x, y, z): return raw[(z - z0) * nx * ny + (y - y0) * nx + (x - x0)]
def wet(z, ya, yb):  # wet fraction of x 0..5, y ya..yb
    n = sum(W[c(x, y, z)] for x in range(6) for y in range(ya, yb + 1)); return n / (6 * (yb - ya + 1))
step = int(sys.argv[4])
for zb in range(int(sys.argv[2]), int(sys.argv[3]), step):
    floors, ocean = [], 0
    for z in range(zb, min(zb + step, z1 + 1)):
        for x in range(6):
            if W[c(x, 22, z)]:                     # sea surface (world 62) is water: an ocean column
                ocean += 1
                y = 22
                while y > y0 and W[c(x, y, z)]: y -= 1
                floors.append(y)                   # the first solid below the open water
    zs = range(zb, min(zb + step, z1 + 1))
    t = statistics.mean(wet(z, 0, 5) for z in zs)
    d10 = statistics.mean(wet(z, -12, -7) for z in zs)
    d20 = statistics.mean(wet(z, -22, -17) for z in zs)
    d30 = statistics.mean(wet(z, -32, -27) for z in zs)
    print(f"{zb:6d} ocean cols {ocean/(6*step):4.0%}  floor min/med {min(floors) if floors else '-':>4}/{statistics.median(floors) if floors else '-':>5}"
          f"  wet: tunnel {t:4.0%}  -10 {d10:4.0%}  -20 {d20:4.0%}  -30 {d30:4.0%}")
