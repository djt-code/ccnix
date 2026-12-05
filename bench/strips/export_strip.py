"""Export a long strip of a world save, east from a start, as one byte a block.

    python export_strip.py SIMDIR WORLD OUTDIR X0 Y0 Z0 LENGTH [BY0 BY1 [BX0 BX1]]

The turtle stands at world X0,Y0,Z0 facing east: tunnel x (its right) is world +z, y is up, z (ahead) is world +x.
The box: x -24..32 (or BX0..BX1), y -20..28 (or BY0..BY1), z 1..LENGTH.  Writes strip.bin (bytes, z outermost,
then y, then x) and strip.lua (the box and the palette: index 0 is air).  Sections never generated are stone; it
prints how many.
"""
import os
import sys

sys.path.insert(0, sys.argv[1])
from terrain import World, simBlock  # noqa: E402

world = World(sys.argv[2])
out = sys.argv[3]
X0, Y0, Z0, LENGTH = (int(v) for v in sys.argv[4:8])
BX0, BX1, BY0, BY1 = -24, 32, -20, 28
if len(sys.argv) > 9:          # (another band of heights, relative to Y0)
    BY0, BY1 = int(sys.argv[8]), int(sys.argv[9])
if len(sys.argv) > 11:         # (another width)
    BX0, BX1 = int(sys.argv[10]), int(sys.argv[11])
NX, NY = BX1 - BX0 + 1, BY1 - BY0 + 1

palette, index = [None], {None: 0}
decoded = {}
MISSING = [0, 0]               # sections never generated, and all sections


def section(cx, cy, cz):
    key = (cx, cy, cz)
    if key in decoded:
        return decoded[key]
    if key not in world.sections:
        world.load(cx, cz)
    sec = world.sections.get(key)
    MISSING[1] += 1
    if sec is None:
        MISSING[0] += 1
        ids = [code(None, True)] * 4096
    else:
        pal, data = sec
        codes = [code(p) for p in pal]
        if data is None:
            ids = [codes[0]] * 4096
        else:
            bits = max(4, (len(pal) - 1).bit_length())
            per, mask = 64 // bits, (1 << bits) - 1
            ids = []
            for word in data:
                word &= 0xFFFFFFFFFFFFFFFF
                for _ in range(per):
                    ids.append(codes[word & mask])
                    word >>= bits
            ids = ids[:4096]
    decoded[key] = ids
    return ids


FELL = {}
SOFT = ("flower", "grass", "fern", "vine", "mushroom", "carpet", "torch", "sapling", "bush", "lichen", "petals",
        "tulip", "orchid", "allium", "bluet", "daisy", "dandelion", "poppy", "cornflower", "lily", "roots", "moss_carpet")


WET = ("coral", "sea_pickle", "kelp", "seagrass", "ladder", "iron_bars", "roots") + SOFT   # not solid: water where waterlogged
FAMILY = (                     # (a name part, the kind it stands for), first match wins
    ("mushroom", None), ("coral_block", "minecraft:stone"),
    ("_log", "minecraft:oak_log"), ("_wood", "minecraft:oak_log"), ("_stem", "minecraft:oak_log"),
    ("_leaves", "minecraft:oak_leaves"), ("_planks", "minecraft:oak_planks"),
    ("minecraft:red_sandstone", "minecraft:sandstone"), ("minecraft:red_sand", "minecraft:sand"),
    ("minecraft:mud", "minecraft:dirt"), ("minecraft:coarse_dirt", "minecraft:dirt"), ("minecraft:rooted_dirt", "minecraft:dirt"),
)


def fallback(b):
    """With the palette full: the nearest kind already in it (the export prints how many fell back).
    Waterlogged plants and fittings are water, wood stays wood (the miner makes chests of it), red sand stays sand."""
    was, tries = b, []
    if b.endswith(":w"):
        b = b[:-2]
        tries.append(b)
        if any(w in b for w in WET) and "coral_block" not in b:
            tries.append("minecraft:water:0")
    parts = b.split(":")
    if parts[1] in ("water", "lava") and len(parts) > 2:
        tries += ["%s:%s:1" % (parts[0], parts[1]), "%s:%s:0" % (parts[0], parts[1])]
    for part, kind in FAMILY:
        if part in b and not (part == "minecraft:mud" and b != "minecraft:mud"):
            tries.append(kind)
            break
    if any(w in b for w in SOFT):
        tries.append(None)
    tries.append("minecraft:stone")
    for t in tries:
        if t in index:
            FELL[(was, t)] = FELL.get((was, t), 0) + 1
            return t
    return b


def code(block, missing=False):
    b = "minecraft:stone" if missing else simBlock(block)
    if b not in index and len(palette) >= 256:
        b = fallback(b)
    if b not in index:
        if len(palette) >= 256:
            sys.exit("more than 255 kinds of block")
        index[b] = len(palette)
        palette.append(b)
    return index[b]


buf = bytearray(LENGTH * NY * NX)
i = 0
for z in range(1, LENGTH + 1):
    wx = X0 + z
    if z % 1000 == 0:
        print("z", z, "kinds", len(palette) - 1, flush=True)
        # (sections behind are done with)
        for key in [k for k in decoded if k[0] < (wx >> 4) - 1]:
            del decoded[key]
            world.sections.pop(key, None)
        for key in [k for k in world.regions if k[0] < (wx >> 9) - 1]:
            del world.regions[key]
    for y in range(BY0, BY1 + 1):
        wy = Y0 + y
        for x in range(BX0, BX1 + 1):
            wz = Z0 + x
            ids = section(wx >> 4, wy >> 4, wz >> 4)
            buf[i] = ids[((wy & 15) * 16 + (wz & 15)) * 16 + (wx & 15)]
            i += 1

with open(os.path.join(out, "strip.bin"), "wb") as f:
    f.write(buf)
with open(os.path.join(out, "strip.lua"), "w", encoding="utf-8", newline="\n") as f:
    f.write("return {\n    box = { %d, %d, %d, %d, 1, %d },\n    palette = {\n" % (BX0, BX1, BY0, BY1, LENGTH))
    for n, b in enumerate(palette[1:], 1):
        f.write('        [%d] = "%s",\n' % (n, b))
    f.write("    },\n}\n")
print("sections never generated (stone): %d of %d" % (MISSING[0], MISSING[1]))
for (was, t), n in sorted(FELL.items(), key=lambda kv: -kv[1]):
    print("fell back: %s -> %s, %d sections' worth" % (was, t or "air", n))
counts = [0] * len(palette)
for v in buf:
    counts[v] += 1
for n in sorted(range(len(palette)), key=lambda n: -counts[n]):
    print("%10d  %s" % (counts[n], palette[n] or "air"))
