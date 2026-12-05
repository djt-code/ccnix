"""Which height would a tunnel east along the strip run at?  For candidate heights, sample every 4th block
along the strip (world z 396..405, the 10x10's width), and count what the tunnel's 10x10 face is made of
(solid, air, water) and the coal ore in the 49-high band round it (what a scanner can reach).

    python survey_y.py SIMDIR WORLD X0 Z0 LENGTH Y...
"""
import sys
from collections import Counter

sys.path.insert(0, sys.argv[1])
from terrain import World, simBlock  # noqa: E402

world = World(sys.argv[2])
X0, Z0, LENGTH = (int(v) for v in sys.argv[3:6])
YS = [int(v) for v in sys.argv[6:]]
decoded = {}


def names(cx, cy, cz):
    key = (cx, cy, cz)
    if key in decoded:
        return decoded[key]
    if key not in world.sections:
        world.load(cx, cz)
    sec = world.sections.get(key)
    if sec is None:
        ids = None
    else:
        pal, data = sec
        pn = [simBlock(p) for p in pal]
        if data is None:
            ids = [pn[0]] * 4096
        else:
            bits = max(4, (len(pal) - 1).bit_length())
            per, mask = 64 // bits, (1 << bits) - 1
            ids = []
            for word in data:
                word &= 0xFFFFFFFFFFFFFFFF
                for _ in range(per):
                    ids.append(pn[word & mask])
                    word >>= bits
            ids = ids[:4096]
    decoded[key] = ids
    return ids


def block(wx, wy, wz):
    ids = names(wx >> 4, wy >> 4, wz >> 4)
    if ids is None:
        return "missing"
    return ids[((wy & 15) * 16 + (wz & 15)) * 16 + (wx & 15)] or "air"


face = {y: Counter() for y in YS}
coal = {y: 0 for y in YS}
ores = {y: Counter() for y in YS}
segs = {y: Counter() for y in YS}     # per 512 blocks: how much of the face is open
for z in range(1, LENGTH + 1, 8):
    wx = X0 + z
    if z % 1000 < 8:
        print("z", z, flush=True)
        for key in [k for k in decoded if k[0] < (wx >> 4) - 1]:
            del decoded[key]
            world.sections.pop(key, None)
        for key in [k for k in world.regions if k[0] < (wx >> 9) - 1]:
            del world.regions[key]
    for y0 in YS:
        for dy in range(-20, 29):
            wy = y0 + dy
            for dx in range(-24, 33):
                b = block(wx, wy, Z0 + dx)
                inside = 0 <= dy < 10 and 0 <= dx < 10
                if inside:
                    kind = "air" if b in ("air", "minecraft:cave_air") else (
                        "water" if b in ("minecraft:water", "minecraft:lava") else (
                            "missing" if b == "missing" else "solid"))
                    face[y0][kind] += 1
                    if kind != "solid":
                        segs[y0][z // 512] += 1
                if "_ore" in b or b == "minecraft:ancient_debris":
                    ores[y0][b.replace("deepslate_", "")] += 1

print()
for y0 in YS:
    tot = sum(face[y0].values())
    print("y=%d: the face %s" % (y0, ", ".join("%s %.0f%%" % (k, 100.0 * v / tot) for k, v in face[y0].most_common())))
    print("   ore in the band (every 8th slice, x8 for the strip): %s" % ", ".join(
        "%s %d" % (k.split(":")[1], 8 * v) for k, v in ores[y0].most_common(8)))
    open_by_seg = " ".join("%d" % (100 * segs[y0][s] // (64 * 100)) for s in range(LENGTH // 512 + 1))
    print("   open %% of the face by 512 blocks: %s" % open_by_seg)
