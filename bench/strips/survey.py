"""A world save looked over before an export: its spawn, version, the players' positions, its regions.
python survey.py sim <world save>"""
import sys, os, struct, zlib, collections
sys.path.insert(0, sys.argv[1])
from terrain import World, Reader
W = World(sys.argv[2])
# the player's position
import gzip
lvl = Reader(gzip.decompress(open(os.path.join(sys.argv[2], "level.dat"), "rb").read())).root()
d = lvl.get("Data", {})
print("spawn", d.get("SpawnX"), d.get("SpawnY"), d.get("SpawnZ"), "version", d.get("Version", {}).get("Name"))
p = d.get("Player")
if p: print("player at", p.get("Pos"))
for f in os.listdir(os.path.join(sys.argv[2], "playerdata")):
    if f.endswith(".dat"):
        r = Reader(gzip.decompress(open(os.path.join(sys.argv[2], "playerdata", f), "rb").read())).root()
        print("playerdata pos", r.get("Pos"))
# chunks by status
status = {}
for name in os.listdir(W.dir):
    parts = name.split(".")
    rx, rz = int(parts[1]), int(parts[2])
    data = W.region(rx, rz)
    if not data or len(data) < 8192: continue
    for i in range(1024):
        if int.from_bytes(data[4*i:4*i+3], "big"):
            status[(rx*32 + i % 32, rz*32 + i // 32)] = None
print("chunks", len(status))
xs = [c[0] for c in status]; zs = [c[1] for c in status]
print("cx", min(xs), max(xs), "cz", min(zs), max(zs))
# for every 25th cx: which cz present and full
full = {}
for cx in range(min(xs), max(xs)+1):
    rows = sorted(cz for (x, cz) in status if x == cx)
    fulls = []
    for cz in rows:
        root = W.chunk(cx, cz)
        st = root.get("Status") if root else None
        if st and st.endswith("full"): fulls.append(cz)
    full[cx] = fulls
    if cx % 40 == 0 or cx == max(xs):
        print(cx, "present", rows[:1], rows[-1:], len(rows), "full", fulls[:1], fulls[-1:], len(fulls))
import json
json.dump({str(k): v for k, v in full.items()}, open(os.path.join(os.path.dirname(__file__), "full.json"), "w"))
