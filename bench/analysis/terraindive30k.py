"""The strip's terrain along z, binned: water and air in the tunnel's own 6x6 (x 0..5, y 0..5) and in a band around
it (x -8..13, y -3..8), ore blocks in the tall strip (x -24..32, all y) and in the wide band (x -104..109, y -12..17).
python terrain.py <sampleworld dir> <out json>"""
import json, re, sys

SW, OUT = sys.argv[1], sys.argv[2]
BIN = 100


def load(d):
    meta = open(f"{SW}/{d}/strip.lua", encoding="utf-8").read()
    x0, x1, y0, y1, _, z1 = map(int, re.search(r"box\s*=\s*\{([^}]*)\}", meta).group(1).split(","))
    pal = {int(i): n for i, n in re.findall(r'\[(\d+)\]\s*=\s*"([^"]*)"', meta)}
    raw = open(f"{SW}/{d}/strip.bin", "rb").read()
    return raw, pal, x0, x1, y0, y1


def table(pal, pred, air=False):
    t = bytearray(256)
    for i, n in pal.items():
        if pred(n):
            t[i] = 1
    if air:
        t[0] = 1
    return bytes(t)


def is_water(n):
    return n.startswith("minecraft:water") or n.endswith(":w") or n in (
        "minecraft:kelp", "minecraft:kelp_plant", "minecraft:seagrass", "minecraft:tall_seagrass")


def is_ore(n):
    return "_ore" in n and "coal" not in n


def is_coal(n):
    return "coal_ore" in n


def profile(d, boxes):
    """boxes: name -> (xs, ys, table name); returns name -> per-z counts"""
    raw, pal, x0, x1, y0, y1 = load(d)
    nx, ny = x1 - x0 + 1, y1 - y0 + 1
    tabs = {"water": table(pal, is_water), "air": table(pal, lambda n: False, True),
            "ore": table(pal, is_ore), "coal": table(pal, is_coal)}
    nz = len(raw) // (nx * ny)
    out = {k: [0] * nz for k in boxes}
    for z in range(nz):
        base = z * nx * ny
        for k, ((xa, xb), (ya, yb), tn) in boxes.items():
            t, n = tabs[tn], 0
            if (xa, xb, ya, yb) == (x0, x1, y0, y1):
                n = raw[base: base + nx * ny].translate(t).count(1)
            else:
                for y in range(ya, yb + 1):
                    s = base + (y - y0) * nx + (xa - x0)
                    n += raw[s: s + xb - xa + 1].translate(t).count(1)
            out[k][z] = n
    return out, (x0, x1, y0, y1)


res, box = profile("tall40dive-30k", {"tunnel_water": ((0, 5), (0, 5), "water"), "tunnel_air": ((0, 5), (0, 5), "air"),
                              "band_water": ((-8, 13), (-3, 8), "water")})
res2, wbox = profile("wide40dive-30k", {"wide_ore": ((-104, 109), (-12, 17), "ore"), "wide_coal": ((-104, 109), (-12, 17), "coal"),
                                "wide_water": ((-104, 109), (-12, 17), "water")})
res.update(res2)
out = {"bin": BIN, "per_z_tunnel_wet": res["tunnel_water"]}
for k, v in res.items():
    bins = [0] * (len(v) // BIN + 2)
    for i, c in enumerate(v):
        bins[(i + 1) // BIN] += c
    out[k] = bins
json.dump(out, open(OUT, "w"))
print({k: sum(v) for k, v in out.items() if isinstance(v, list) and k != "per_z_tunnel_wet"})
