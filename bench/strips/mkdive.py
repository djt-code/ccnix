"""The dive proxy: copies of the tall40 and wide40 strips in which, where the open sea reaches down to the tunnel,
the world is shifted up by DROP blocks, so the straight bench tunnel runs through what a tunnel DROP blocks lower
would meet (under the seabed).  python mkdive.py <sampleworld dir> <drop> <lead>
The rule (one a turtle's scans could apply): a z is in the sea where, in any of the tunnel's columns x 0..5, the
water that is open to the sea surface (rel y 22 = world 62) reaches down to rel y 6 (the shell over the tunnel's
top row, 5) or lower.  The dive covers those z, `lead` blocks either side, gaps under 48 closed.
Past the tall strip's x, the wide band's rows that would come from below its y -12 are plain stone."""
import re, sys

SW, DROP, LEAD = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
TALL, WIDE, TOUT, WOUT = (sys.argv[4:8] if len(sys.argv) > 7 else ["tall40", "wide40", "tall40dive", "wide40dive"])   # (the strips in, the strips out)
GAP = 48


def load(d):
    meta = open(f"{SW}/{d}/strip.lua", encoding="utf-8").read()
    x0, x1, y0, y1, _, z1 = map(int, re.search(r"box\s*=\s*\{([^}]*)\}", meta).group(1).split(","))
    pal = {int(i): n for i, n in re.findall(r'\[(\d+)\]\s*=\s*"([^"]*)"', meta)}
    return meta, bytearray(open(f"{SW}/{d}/strip.bin", "rb").read()), pal, x0, x1, y0, y1, z1


tmeta, tall, tpal, tx0, tx1, ty0, ty1, tz1 = load(TALL)
tnx, tny = tx1 - tx0 + 1, ty1 - ty0 + 1
WATER = bytearray(256)
for i, n in tpal.items():
    if n.startswith("minecraft:water") or n.endswith(":w") or "kelp" in n or "seagrass" in n:
        WATER[i] = 1


def t(x, y, z):
    return tall[(z - 1) * tnx * tny + (y - ty0) * tnx + (x - tx0)]


sea = [False] * (tz1 + 2)
for z in range(1, tz1 + 1):
    for x in range(6):
        y = 22
        if not WATER[t(x, y, z)]:
            continue
        while y > ty0 and WATER[t(x, y, z)]:
            y -= 1
        if y + 1 <= 6:
            sea[z] = True
            break

dive = [False] * (tz1 + 2)
for z in range(1, tz1 + 1):
    if sea[z]:
        for zz in range(max(1, z - LEAD), min(tz1, z + LEAD) + 1):
            dive[zz] = True
last = None
for z in range(1, tz1 + 1):                         # close short gaps
    if dive[z]:
        if last is not None and 1 < z - last <= GAP:
            for zz in range(last + 1, z):
                dive[zz] = True
        last = z
zones, z = [], 1
while z <= tz1:
    if dive[z]:
        a = z
        while z <= tz1 and dive[z]:
            z += 1
        zones.append((a, z - 1))
    else:
        z += 1
print("dive zones (z from..to, length):", [(a, b, b - a + 1) for a, b in zones])
print("total dive length", sum(b - a + 1 for a, b in zones))


def shift(buf, nx, ny, y0, fill):
    plane = nx * ny
    for a, b in zones:
        for z in range(a, b + 1):
            base = (z - 1) * plane
            old = bytes(buf[base: base + plane])
            for y in range(y0 + ny - 1, y0 - 1, -1):
                src = y - DROP
                row = (y - y0) * nx
                if src >= y0:
                    s = (src - y0) * nx
                    buf[base + row: base + row + nx] = old[s: s + nx]
                else:
                    buf[base + row: base + row + nx] = fill(src, nx)


BEDROCK = next(i for i, n in tpal.items() if n == "minecraft:bedrock")
shift(tall, tnx, tny, ty0, lambda src, nx: bytes([BEDROCK]) * nx)

wmeta, wide, wpal, wx0, wx1, wy0, wy1, wz1 = load(WIDE)
STONE = next(i for i, n in wpal.items() if n == "minecraft:stone")
shift(wide, wx1 - wx0 + 1, wy1 - wy0 + 1, wy0, lambda src, nx: bytes([STONE]) * nx)

import os
for d, meta, buf in ((TOUT, tmeta, tall), (WOUT, wmeta, wide)):
    os.makedirs(f"{SW}/{d}", exist_ok=True)
    open(f"{SW}/{d}/strip.lua", "w", encoding="utf-8").write(meta)
    open(f"{SW}/{d}/strip.bin", "wb").write(buf)

# how wet the tunnel's own cells are, before and after, in the dive zones
def wet(buf, z):
    n = 0
    for x in range(6):
        for y in range(0, 6):
            n += WATER[buf[(z - 1) * tnx * tny + (y - ty0) * tnx + (x - tx0)]]
    return n


orig = bytearray(open(f"{SW}/{TALL}/strip.bin", "rb").read())
zs = [z for a, b in zones for z in range(a, b + 1)]
print("tunnel cells wet in the dive zones: before", sum(wet(orig, z) for z in zs), "after", sum(wet(tall, z) for z in zs),
      "of", 36 * len(zs))
