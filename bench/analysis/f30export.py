"""The fully traced run's own stats, as JSON files for the report: python f30export.py <run dir> <strip dir> <out dir>
Reads what stats.py wrote beside the run (stats.json at 500-block segments, trips.tsv), and the run's trace.tsv.gz,
snapshots.jsonl, bins.jsonl and metrics.json; the strip dir is the world the run tunnelled (for the wood in it).
Each file is {rows, meta}."""
import gzip, json, re, sys
from collections import defaultdict, Counter
from pathlib import Path

D, STRIP, OUT = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
SEG = 500
CODE = Path(__file__).read_text(encoding="utf-8")
ST = json.load(open(D / "stats.json"))
assert ST["segment"] == SEG, "run stats.py <run> 500 first"
M = json.load(open(D / "metrics.json"))
OUT.mkdir(parents=True, exist_ok=True)


def save(name, rows, inputs):
    meta = [{"label": "f30export.py", "value": CODE, "type": "code", "lang": "python"},
            {"label": "Input", "value": inputs}]
    json.dump({"rows": rows, "meta": meta}, open(OUT / f"{name}.json", "w"), separators=(",", ":"))
    print(name, len(rows))


# ---- one row a 500-block segment: chests, wood, time, water, overheads (stats.py's tables) + fuel taken on + reads
segs = defaultdict(dict)
for table, cols in (("chests", None), ("wood_where", "wood_"), ("time", None), ("water", None), ("overheads", None)):
    for r in ST[table]:
        for k, v in r.items():
            if k == "z0":
                continue
            key = (cols or "") + re.sub(r"[^a-z0-9]+", "_", k.lower()).strip("_")
            segs[r["z0"]][key] = round(v, 2) if isinstance(v, float) else v

homes = []
fuel_start = Counter()
f = gzip.open(D / "trace.tsv.gz", "rt", encoding="utf-8")
next(f)
for line in f:
    c = line.rstrip("\n").split("\t")
    op = c[7]
    if op == "msg" and c[9].startswith("Built home "):
        m = re.search(r"z=(\d+)", c[9])
        if m:
            homes.append(int(m[1]))
        continue
    if op != "rf":
        continue
    x, y, z, fr = int(c[2]), int(c[3]), int(c[4]), int(c[6])
    item, gain = c[9].replace("_bucket", ""), int(c[11])
    if z <= 0:
        fuel_start[item] += gain
        continue
    where = ("shaft" if y < -1 or y > 6 else "spur" if x < -1 or x > 6 else
             "home" if any(abs(h - z) <= 3 for h in homes[-400:]) else "face" if z >= fr - 100 else "tunnel")
    s = segs[z // SEG * SEG]
    s["in_" + item] = s.get("in_" + item, 0) + gain
    s["at_" + where] = s.get("at_" + where, 0) + gain
    t = segs[fr // SEG * SEG]
    t["for_" + item] = t.get("for_" + item, 0) + gain

ONE_TICK = {"inspect", "inspectUp", "inspectDown", "detect", "detectUp", "detectDown", "compare", "compareUp",
            "compareDown", "compareTo", "transferTo", "attack", "attackUp", "attackDown", "getEquippedLeft",
            "getEquippedRight"}
tank = []
for l in open(D / "bins.jsonl", encoding="utf-8"):
    b = json.loads(l)
    z0 = b.get("z0", b["bin"] * 100)
    s = segs[z0 // SEG * SEG]
    calls = b.get("calls") or {}
    s["reads"] = s.get("reads", 0) + sum(n for k, n in calls.items() if k in ONE_TICK)
    s["inspects"] = s.get("inspects", 0) + sum(n for k, n in calls.items() if k.startswith("inspect"))
    s["detects"] = s.get("detects", 0) + sum(n for k, n in calls.items() if k.startswith("detect"))
    if b.get("fuelMin", -1) >= 0:
        tank.append({"z0": z0, "fuel_min": b["fuelMin"], "fuel_max": b["fuelMax"]})

KEYS = sorted({k for s in segs.values() for k in s})
rows = []
for z0 in sorted(segs):
    if z0 > M["reach_z"] + SEG:
        continue
    r = {"z0": z0, **{k: 0 for k in KEYS}, **segs[z0]}
    r["fuel_in"] = sum(v for k, v in r.items() if k.startswith("in_"))
    rows.append(r)
save("segs", rows, f"{D.name}: stats.json (stats.py at {SEG}-block segments), trace.tsv.gz (rf lines), bins.jsonl (calls)")
save("tank", tank, f"{D.name}: bins.jsonl (the tank's lowest and highest reading while the face was in each 100 blocks)")

# ---- what the game time went on
save("timeon", [{"on": k, "hours": round(v, 1)} for k, v in sorted(ST["time_on"].items(), key=lambda kv: -kv[1])],
     f"{D.name}: stats.json (time_on: ticks by what they went on, 20 a second)")
save("freecalls", [{"call": k, "n": v} for k, v in sorted(ST["free_calls"].items(), key=lambda kv: -kv[1])],
     f"{D.name}: stats.json (free_calls, counted in bins.jsonl)")
save("fails", [{"what": f"{r['op']} {r['side']} {r['why']}".strip(), "op": r["op"], "n": r["n"]} for r in ST["fails"][:15]],
     f"{D.name}: stats.json (fails: failed turtle actions, op, side, block or item)")

# ---- trips: by reason, and their moves along the strip
def reason_kind(r):
    for k, pat in (("valuables chest full", "valuables chest"), ("out of chests", "Out of chests"),
                   ("inventory nearly full", "Inventory nearly full"), ("a load packed", "load of valuables"),
                   ("bulk for the shell", "blocks for the shell"), ("bulk to seal", "seal water"),
                   ("low on fuel", "uel")):
        if pat in r:
            return k
    return "other"


by = defaultdict(lambda: {"n": 0, "moves": 0})
along = defaultdict(lambda: defaultdict(int))
for i, line in enumerate(open(D / "trips.tsv", encoding="utf-8")):
    if i == 0:
        continue
    sm, z, fr, kind, reason, moves, fuel0, ended = line.rstrip("\n").split("\t")
    k = reason_kind(reason)
    by[(k, kind)]["n"] += 1
    by[(k, kind)]["moves"] += int(moves)
    along[int(fr) // SEG * SEG][k] += int(moves)
save("trips", [{"reason": k, "to": kind, "n": v["n"], "moves": v["moves"]} for (k, kind), v in
               sorted(by.items(), key=lambda kv: -kv[1]["moves"])],
     f"{D.name}: trips.tsv (stats.py: a trip from 'back to home N' or 'back to the start' till it is at the same spot)")
RK = ["valuables chest full", "out of chests", "inventory nearly full", "a load packed", "bulk for the shell",
      "bulk to seal", "low on fuel", "other"]
save("tripsalong", [{"z0": z0, **{k.replace(" ", "_"): along[z0].get(k, 0) for k in RK}} for z0 in sorted(along)],
     f"{D.name}: trips.tsv, moves of each trip by the face's 500-block segment when it left")

# ---- the snapshots over the run: valuables, chests and wood in stock, coal in stock, the tank
VAL_RE = re.compile(r"(diamond|emerald|lapis|redstone|raw_|_ore$|quartz)")


def val_units(name, n):
    name = name.replace("minecraft:", "")
    if "coal" in name or not VAL_RE.search(name):
        return 0
    return n * (9 if name.endswith("_block") else 1)


def planks(bag):
    return sum(n * (4 if k.endswith(("_log", "_wood", "_hyphae", "crimson_stem", "warped_stem")) else 1) for k, n in bag.items()
               if k.endswith(("_log", "_wood", "_hyphae", "crimson_stem", "warped_stem", "_planks")))


snaps = []
for l in open(D / "snapshots.jsonl", encoding="utf-8"):
    s = json.loads(l)
    bags = [s.get(k, {}) for k in ("aboard", "start", "homes")]
    snaps.append({
        "moves": s["moves"], "frontier": s["frontier"], "why": re.sub(r"\d+", "N", s.get("why", "")),
        "delivered": sum(val_units(n, v) for n, v in s.get("swept", {}).items()),
        "in_homes": sum(val_units(n, v) for n, v in s.get("homes", {}).items()),
        "aboard": sum(val_units(n, v) for n, v in s.get("aboard", {}).items()),
        "chests_spare": sum(b.get("chest", 0) for b in bags),
        "wood_planks": sum(planks(b) for b in bags),
        "chests_standing": s.get("home_chests", 0), "homes_built": s.get("homes_built", 0),
        "coal_fuel": sum((b.get("coal", 0) + 9 * b.get("coal_block", 0)) * 80 for b in bags),
        "tank": s.get("fuel", 0),
    })
save("snaps", snaps, f"{D.name}: snapshots.jsonl (every chest and the turtle at each home built, each trip and every "
     "250,000 moves)")

# ---- ores: found and delivered by kind; the fuel by item and where
save("ores", [{"kind": k, "found": M["dug"][k], "delivered": M["delivered"][k]} for k in
              sorted(M["dug"], key=lambda k: -M["dug"][k]) if k != "valuables"],
     f"{D.name}: metrics.json (dug and delivered, items; delivered counts a storage block as one)")
fw = []
for where, items in M["fuel_by_where"].items():
    for item, v in items.items():
        fw.append({"where": where, "item": item.replace("_bucket", ""), "fuel": v})
save("fuelwhere", fw, f"{D.name}: metrics.json (fuel_by_where: fuel gained by where the turtle was and the item)")

# ---- every gather: where, what it cost, what it got
gat, cur = [], None
f = gzip.open(D / "trace.tsv.gz", "rt", encoding="utf-8")
next(f)


def done():
    global cur
    if cur:
        cur["cost"] = cur.pop("last") - cur["moves"]
        gat.append(cur)
    cur = None


for line in f:
    c = line.rstrip("\n").split("\t")
    if len(c) < 10:
        continue
    mv, x, y, z, op = int(c[0]), int(c[2]), int(c[3]), int(c[4]), c[7]
    if op == "msg":
        a = c[9]
        if m := re.match(r"Gathering round z=(\d+) \((\d+) wood, (\d+) rails, (\d+) openings", a):
            done()
            cur = {"moves": mv, "home_z": z, "find_z": int(m[1]), "seen_wood": int(m[2]), "last": mv,
                   "far": 0, "depth": 0, "wood": 0, "digs": 0}
        elif cur and (a.startswith("Gathered") or a.startswith("Not enough fuel")):
            done()
        continue
    if cur:
        cur["last"] = mv
        cur["far"] = max(cur["far"], abs(z - cur["home_z"]))
        cur["depth"] = max(cur["depth"], max(0, -x, x - 5) + max(0, -y, y - 5))
        if op == "dig" and c[8] == "1":
            cur["digs"] += 1
            n = c[10].split("@")[0]
            cur["wood"] += 4 if n.endswith(("_log", "_wood", "_hyphae", "crimson_stem", "warped_stem")) else 1 if n.endswith("_planks") else 0
done()
save("gathers", gat, f"{D.name}: trace.tsv.gz (each 'Gathering round' line to its 'Gathered' line; wood in planks, a "
     "log is 4)")

# ---- the wood in the world the run tunnelled, by distance outside the 6x6
meta = open(STRIP / "strip.lua", encoding="utf-8").read()
x0, x1, y0, y1, z0_, z1 = map(int, re.search(r"box = \{([^}]*)\}", meta).group(1).split(","))
pal = {int(i): n.split(":w")[0] for i, n in re.findall(r'\[(\d+)\] = "([^"]+)"', meta)}
NX, NY = x1 - x0 + 1, y1 - y0 + 1
STEP = NX * NY
buf = open(STRIP / "strip.bin", "rb").read()
NZ = len(buf) // STEP
val = {i: (1 if n.endswith("_planks") else 4) for i, n in pal.items() if n.endswith(("_planks", "_log", "_wood"))}
BANDS = [("in_8", 0, 8), ("in_24", 9, 24), ("in_72", 25, 72), ("beyond", 73, 9999)]
wood = []
for s in range(0, NZ, SEG):
    e = min(NZ, s + SEG)
    row = {"z0": s, **{b: 0 for b, _, _ in BANDS}}  # strip index s is z0_ + s; the 500-block bins start at 0
    for iy in range(NY):
        y = y0 + iy
        for ix in range(NX):
            x = x0 + ix
            col = buf[s * STEP + iy * NX + ix: e * STEP: STEP]
            v = sum(col.count(bytes([i])) * k for i, k in val.items())
            if not v:
                continue
            dist = max(0, -x, x - 5) + max(0, -y, y - 5)
            for b, lo, hi in BANDS:
                if lo <= dist <= hi:
                    row[b] += v
    wood.append(row)
save("woodworld", wood, f"{STRIP.name}/strip.bin (the exported world the run tunnelled: planks, and logs as 4 planks, "
     f"by distance outside the 6x6 tunnel, x {x0}..{x1}, y {y0}..{y1})")

# ---- the run in one row
t = ST["time_on"]
one = {
    "run": D.name, "reach_z": M["reach_z"], "homes": M["homes"], "moves": M["moves"], "digs": M["digs"],
    "turns": M["turns"], "scans": M["scans"],
    "fuel_gained": M["fuel_gained"], "fuel_lava": M["fuel_by_item"]["lava_bucket"]["gained"],
    "fuel_coal": M["fuel_by_item"]["coal"]["gained"], "fuel_coal_block": M["fuel_by_item"]["coal_block"]["gained"],
    "lava_buckets": M["fuel_by_item"]["lava_bucket"]["items"], "coal_dug": M["coal_dug"],
    "fuel_at_start": sum(fuel_start.values()),
    "valuables_found": M["dug"]["valuables"], "valuables_delivered": M["delivered"]["valuables"],
    "diamonds_found": M["dug"]["diamond"], "thrown_away": M["thrown_away"],
    "game_hours": round(sum(t.values()), 1), "game_days": round(sum(t.values()) / 24, 1),
    "chests_placed": sum(r["placed"] for r in ST["chests"]), "chests_dug_back": sum(r["dug back"] for r in ST["chests"]),
    "chests_standing": M["home_chests"], "chests_crafted": M["crafted_chests"], "chests_kit": M["kit"]["chests"],
    "wet_stores": sum(r["wet stores"] for r in ST["chests"]),
    "wood_dug_chests": round(sum(r["wood(chests)"] for r in ST["chests"]), 1),
    "gathers": len(gat), "gathers_empty": sum(1 for g in gat if g["wood"] == 0),
    "gather_moves": sum(g["cost"] for g in gat), "gather_planks": sum(g["wood"] for g in gat),
    "out_of_chests": sum(r["out of"] for r in ST["chests"]),
    "into_water": sum(r["into water"] for r in ST["water"]), "into_lava": sum(r["into lava"] for r in ST["water"]),
    "trips": sum(v["n"] for v in by.values()), "trip_moves": sum(v["moves"] for v in by.values()),
    "chest_calls": sum(r["chest calls"] for r in ST["overheads"]), "crafts": sum(r["crafts"] for r in ST["overheads"]),
    "free_calls": sum(ST["free_calls"].values()),
    "fails": sum(r["n"] for r in ST["fails"]),
    "ended": M["stopped_waiting"],
}
save("run", [one], f"{D.name}: metrics.json, stats.json, trips.tsv, trace.tsv.gz")
