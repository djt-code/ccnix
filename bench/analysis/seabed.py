"""Seabed along the strip: for z bins, the lowest water and the lava, in the tunnel's columns x 0..5."""
import re, sys
SW = sys.argv[1]
meta = open(f"{SW}/tall40/strip.lua", encoding="utf-8").read()
x0, x1, y0, y1, z0, z1 = map(int, re.search(r"box\s*=\s*\{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n for i, n in re.findall(r'\[(\d+)\]\s*=\s*"([^"]*)"', meta)}
raw = open(f"{SW}/tall40/strip.bin", "rb").read()
nx, ny = x1 - x0 + 1, y1 - y0 + 1
print("box", x0, x1, y0, y1, z0, z1, "nz", len(raw) // (nx * ny))
W = {i for i, n in pal.items() if n.startswith("minecraft:water") or n.endswith(":w") or "kelp" in n or "seagrass" in n}
L = {i for i, n in pal.items() if "lava" in n}
A = {0} | {i for i, n in pal.items() if n.endswith(":air") or n == "minecraft:air"}
def cell(x, y, z):
    return raw[z * nx * ny + (y - y0) * nx + (x - x0)]
for zb in range(int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])):
    low, top_solid, lava_y, wet_rows = None, None, [], 0
    for z in range(zb, zb + int(sys.argv[4])):
        if z - z0 >= len(raw) // (nx * ny): break
        zi = z - z0
        for x in range(0, 6):
            for y in range(y0, y1 + 1):
                c = raw[zi * nx * ny + (y - y0) * nx + (x - x0)]
                if c in W:
                    low = y if low is None else min(low, y)
                elif c in L:
                    lava_y.append(y)
    print(zb, "lowest water y", low, "lava cells", len(lava_y), "lava y", (min(lava_y), max(lava_y)) if lava_y else None)
