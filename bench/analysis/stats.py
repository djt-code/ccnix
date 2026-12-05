"""The stats a full trace gives: python stats.py <run dir> [segment, default 2500]
Reads trace.tsv(.gz), snapshots.jsonl, bins.jsonl, events.tsv; prints a report and writes stats.json beside them.
  1. chests: spent and got back, crafted, by segment; the wood dug for them (where), and gathers
  2. time: an estimate of the game time the run takes (ticks: see TICKS), by segment and by what it was spent on
  3. valuables over time: delivered to the start, waiting in the homes, aboard (from the snapshots)
  4. water: blocks placed into water and into lava, by segment and by the item used; lava taken
  5. overheads: scans, scanner swaps, chest (peripheral) calls, crafting, sleeps, the Lua calls that cost no tick
  6. failed actions: by op and by why
  7. trips: one record per trip (trips.tsv), and by reason: how many, their moves, the share of the run's"""
import gzip, json, re, sys
from collections import defaultdict, Counter
from pathlib import Path

d = Path(sys.argv[1])
SEG = int(sys.argv[2]) if len(sys.argv) > 2 else 2500
p = d / "trace.tsv.gz"
f = gzip.open(p, "rt", encoding="utf-8") if p.exists() else open(d / "trace.tsv", encoding="utf-8")
next(f)

# ---- game ticks (20 a second), CC:Tweaked 1.120: a turtle command that succeeds with an animation takes 8 ticks
# (move, turn, dig, place, drop, suck, refuel, equip, craft); one that fails, or has no animation (inspect, detect,
# compare, transferTo, attack, getEquipped*), takes 1; inventory peripheral methods run on the main thread: 1 tick
# each; sleep(s) at least 1 tick.  getItemCount/Space/Detail, select, getFuelLevel/Limit, getSelectedSlot cost none.
ANIM, ONE = 8, 1
ONE_TICK = {"inspect", "inspectUp", "inspectDown", "detect", "detectUp", "detectDown", "compare", "compareUp",
            "compareDown", "compareTo", "transferTo", "attack", "attackUp", "attackDown", "getEquippedLeft",
            "getEquippedRight"}
FREE = {"getItemCount", "getItemSpace", "getItemDetail", "select", "getFuelLevel", "getFuelLimit", "getSelectedSlot"}

VAL_RE = re.compile(r"(diamond|emerald|lapis|redstone|raw_|_ore$|quartz)")
def val_units(name, n):
    """Valuables in items (a storage block counts 9); 0 for anything else."""
    name = name.replace("minecraft:", "")
    if "coal" in name or not VAL_RE.search(name):
        return 0
    return n * (9 if name.endswith("_block") else 1)
def is_wood(name): return any(name.split("@")[0].endswith(s) for s in ("_planks", "_log", "_wood", "_hyphae", "crimson_stem", "warped_stem"))
def planks(name): return 1 if name.split("@")[0].endswith("_planks") else 4

seg = lambda z: max(0, int(z)) // SEG
S = defaultdict(lambda: defaultdict(float))       # S[seg][stat]
ticks_by = Counter()                              # what the time went on
fails = Counter()
water = defaultdict(Counter)                      # water[seg][item placed into water]
homes, trips, open_trip = [], [], None
last_pos = None
TRIP_RE = re.compile(r"^(.*?) at \((-?\d+),(-?\d+),(-?\d+)\): back to home (\d+)\.$")
HAUL_RE = re.compile(r"^(.*?): back to the start")

def where(x, y, z, fr):
    if z <= 0: return "start"
    if y < -1 or y > 6: return "shaft"
    if x < -1 or x > 6: return "spur"
    if any(abs(h - z) <= 3 for h in homes[-400:]): return "home"
    return "face" if z >= fr - 100 else "tunnel"

def close_trip(t, moves, fuel, how):
    t.update(end_moves=moves, moves=moves - t["start_moves"], ended=how)
    trips.append(t)

for line in f:
    c = line.rstrip("\n").split("\t")
    while len(c) < 13: c.append("")
    moves, fuel = int(c[0]), c[1]
    x, y, z, fr = int(c[2]), int(c[3]), int(c[4]), int(c[6])
    op, ok, a, b, cc, e = c[7], c[8], c[9], c[10], c[11], c[12]
    s = S[seg(z)]
    pos = (x, y, z)
    if open_trip and op != "msg" and pos == open_trip["pos"] and open_trip.get("left"):
        close_trip(open_trip, moves, fuel, "back")
        open_trip = None
    if open_trip and pos != open_trip["pos"]:
        open_trip["left"] = True
    if op == "msg":
        if m := re.match(r"Built home (\d+) at z=(\d+)", a):
            homes.append(int(m[2])); S[seg(int(m[2]))]["homes"] += 1
        elif a.startswith("Wet ground: a bulk chest"): s["chest_wet_store"] += 1
        elif "is a double chest now" in a: s["chest_doubled"] += 1
        elif "is a single chest again" in a: s["chest_singled"] += 1
        elif m := re.match(r"\s*Crafted (\d+) chests", a): s["chests_crafted"] += int(m[1])  # what was made, not tried
        elif re.match(r"Crafting \d+ chests", a): s["craft_tries"] += 1
        elif m := re.match(r"Took (\d+) chests back", a): s["chests_taken_back"] += int(m[1])
        elif m := re.match(r"Gathered (\d+) blocks of wood", a):
            s["gathers"] += 1; s["wood_gathered"] += int(m[1]); s["gathers_empty"] += int(m[1]) == 0
        elif a.startswith("Out of chests"): s["out_of_chests"] += 1
        m1, m2 = TRIP_RE.match(a), HAUL_RE.match(a)
        if m1 or m2:
            if open_trip: close_trip(open_trip, moves, fuel, "another trip")
            reason = (m1 or m2)[1]
            reason = re.sub(r"\d+", "N", reason)
            open_trip = {"start_moves": moves, "z": z, "frontier": fr, "pos": pos, "kind": "home" if m1 else "start",
                         "reason": reason, "fuel_at_start": int(fuel)}
        continue
    if op == "mv":
        n = int(b); s["moves"] += n; s[f"moves_{where(x, y, z, fr)}"] += n
        ticks_by["move"] += ANIM * n; s["ticks"] += ANIM * n
    elif op == "mvx":
        fails[("move", a, b)] += 1; s["ticks"] += ONE; ticks_by["failed"] += ONE
    elif op == "tn":
        ticks_by["turn"] += ANIM; s["ticks"] += ANIM
    elif op in ("dig", "pl", "dr", "sk", "rf", "eq", "cr"):
        good = ok == "1"
        t = ANIM if good else ONE
        ticks_by[{"dig": "dig", "pl": "place", "dr": "inventory", "sk": "inventory", "rf": "refuel", "eq": "equip",
                  "cr": "craft"}[op] if good else "failed"] += t
        s["ticks"] += t
        if not good:
            fails[(op, a, (b if op in ("dig", "pl") else "") + ("" if not cc else " / " + cc))] += 1
        if op == "dig" and good:
            s["digs"] += 1
            if is_wood(b):
                s["wood_dug_planks"] += planks(b); s[f"wood_dug_{where(x, y, z, fr)}"] += planks(b)
            if b.split("@")[0].endswith("chest"): s["chests_dug"] += 1
        if op == "pl" and good:
            if b.endswith("chest"): s["chests_placed"] += 1
            if cc.startswith("water"):
                water[seg(z)][b] += 1; s["placed_in_water"] += 1
            elif cc.startswith("lava"):
                if b == "bucket": s["lava_taken"] += 1
                else: s["placed_in_lava"] += 1
        if op == "eq" and good and "geo_scanner" in (b + cc): s["scanner_swaps"] += 0.5
    elif op == "pc":
        ticks_by["chests/peripherals"] += ONE; s["ticks"] += ONE; s["peripheral_calls"] += 1
        if b == "scanBlocks": s["scans"] += 1
        if b == "craft": s["crafts"] += 1
    elif op == "slp":
        sec = float(a or 0)
        t = max(1, round(sec * 20)); ticks_by["sleep"] += t; s["ticks"] += t; s["sleep_s"] += sec
    elif op == "call":
        fails[("call", a, "")] += ok != "1"
    last = (moves, fuel)
if open_trip: close_trip(open_trip, last[0], last[1], "run ended")

# reads from the bins (counted, not traced): their ticks
free_calls = Counter()
for l in (open(d / "bins.jsonl", encoding="utf-8") if (d / "bins.jsonl").exists() else []):
    bn = json.loads(l)
    z0 = bn.get("z0", bn["bin"] * 100)
    for name, n in (bn.get("calls") or {}).items():
        if name in ONE_TICK:
            S[seg(z0)]["ticks"] += n; ticks_by["reads (inspect, detect...)"] += n
        elif name in FREE:
            free_calls[name] += n

snaps = [json.loads(l) for l in open(d / "snapshots.jsonl", encoding="utf-8")]
m = json.load(open(d / "metrics.json")) if (d / "metrics.json").exists() else {}

# ---- report
def k(v): return f"{v:,.0f}" if v else "-"
out = {"run": d.name, "segment": SEG}
segs = sorted(S)
def table(title, cols, fmt=k, note=""):
    print(f"\n{title}" + (f"  ({note})" if note else ""))
    print(f"{'z':>14s}" + "".join(f"{h:>13s}" for h, _ in cols))
    rows = []
    for g in segs:
        r = {h: fn(S[g]) for h, fn in cols}
        rows.append({"z0": g * SEG, **r})
        print(f"{g * SEG:>6,}-{(g + 1) * SEG - 1:<7,}" + "".join(f"{fmt(v):>13s}" for v in r.values()))
    tot = {h: sum(r[h] for r in rows) for h, _ in cols}
    print(f"{'all':>14s}" + "".join(f"{fmt(v):>13s}" for v in tot.values()))
    return rows

print(f"{d.name}: stats from the full trace (segments of {SEG:,})")
out["chests"] = table("1. Chests", [
    ("homes", lambda s: s["homes"]), ("placed", lambda s: s["chests_placed"]), ("dug back", lambda s: s["chests_dug"]),
    ("left", lambda s: s["chests_placed"] - s["chests_dug"]),
    ("wet stores", lambda s: s["chest_wet_store"]), ("doubled", lambda s: s["chest_doubled"] - s["chest_singled"]),
    ("crafted", lambda s: s["chests_crafted"]), ("wood(chests)", lambda s: s["wood_dug_planks"] / 8),
    ("gathers", lambda s: s["gathers"]), ("empty", lambda s: s["gathers_empty"]),
    ("out of", lambda s: s["out_of_chests"])],
    note="placed/dug back: every chest put down and taken up (work chests too); left: still standing; wood: all wood dug, as chests (8 planks)")
out["wood_where"] = table("   the wood dug, by where (in chests' worth)", [
    (w, (lambda w: lambda s: s[f"wood_dug_{w}"] / 8)(w)) for w in ("face", "tunnel", "home", "shaft", "spur", "start")])

out["time"] = table("2. Game time, estimated (hours at 20 ticks a second)", [
    ("hours", lambda s: s["ticks"] / 72000), ("moves", lambda s: s["moves"]), ("digs", lambda s: s["digs"])],
    fmt=lambda v: f"{v:,.1f}" if isinstance(v, float) and v < 1000 else k(v))
tt = sum(ticks_by.values())
print(f"   all: {tt / 72000:,.1f} hours ({tt / 1728000:,.1f} days) at 20 TPS; on: " +
      ", ".join(f"{n} {100 * v / tt:.0f}%" for n, v in ticks_by.most_common()))
out["time_on"] = {n: v / 72000 for n, v in ticks_by.items()}

print("\n3. Valuables over time (items, a storage block = 9)")
print(f"{'moves':>12s}{'frontier':>10s}{'delivered':>12s}{'in homes':>10s}{'aboard':>9s}  why")
vrows = []
step = max(1, len(snaps) // 25)
for i, sn in enumerate(snaps):
    dv = sum(val_units(n, v) for n, v in sn.get("swept", {}).items())
    hv = sum(val_units(n, v) for n, v in sn.get("homes", {}).items())
    av = sum(val_units(n, v) for n, v in sn.get("aboard", {}).items())
    vrows.append({"moves": sn["moves"], "frontier": sn["frontier"], "delivered": dv, "homes": hv, "aboard": av,
                  "why": sn.get("why", "")})
    if i % step == 0 or i == len(snaps) - 1:
        print(f"{sn['moves']:>12,}{sn['frontier']:>10,}{dv:>12,}{hv:>10,}{av:>9,}  {sn.get('why', '')}")
out["valuables"] = vrows

out["water"] = table("4. Water and lava", [
    ("into water", lambda s: s["placed_in_water"]), ("into lava", lambda s: s["placed_in_lava"]),
    ("lava taken", lambda s: s["lava_taken"])])
wi = Counter()
for g in water.values(): wi.update(g)
print("   placed into water, by item: " + ", ".join(f"{n} {v:,}" for n, v in wi.most_common(6)))

out["overheads"] = table("5. Overheads", [
    ("scans", lambda s: s["scans"]), ("swaps", lambda s: s["scanner_swaps"]),
    ("chest calls", lambda s: s["peripheral_calls"] - s["scans"] - s["crafts"]), ("crafts", lambda s: s["crafts"]),
    ("sleep (s)", lambda s: s["sleep_s"])])
print("   calls that cost no game time (Lua time only): " + ", ".join(f"{n} {v:,}" for n, v in free_calls.most_common()))
out["free_calls"] = dict(free_calls)

print("\n6. Failed actions (op, side, the block or item / why)")
for (op, side, why), n in fails.most_common(15):
    print(f"   {n:>9,}  {op} {side} {why}")
out["fails"] = [{"op": o, "side": s_, "why": w, "n": n} for (o, s_, w), n in fails.most_common()]

print("\n7. Trips (a trip: from 'back to home N' or 'back to the start' till it's at the same spot again)")
with open(d / "trips.tsv", "w", encoding="utf-8") as tf:
    tf.write("start_moves\tz\tfrontier\tkind\treason\tmoves\tfuel_at_start\tended\n")
    for t in trips:
        tf.write(f"{t['start_moves']}\t{t['z']}\t{t['frontier']}\t{t['kind']}\t{t['reason']}\t{t['moves']}\t"
                 f"{t['fuel_at_start']}\t{t['ended']}\n")
by = defaultdict(lambda: [0, 0])
for t in trips:
    by[(t["kind"], t["reason"])][0] += 1; by[(t["kind"], t["reason"])][1] += t["moves"]
allm = max(1, sum(s["moves"] for s in S.values()))
print(f"{'trips':>8s}{'moves':>13s}{'share':>7s}{'mean':>9s}  to   reason")
for (kind, r), (n, mv) in sorted(by.items(), key=lambda kv: -kv[1][1])[:15]:
    print(f"{n:>8,}{mv:>13,}{100 * mv / allm:>6.1f}%{mv / n:>9,.0f}  {kind:<5s}{r[:70]}")
out["trips"] = [{"kind": kd, "reason": r, "n": n, "moves": mv} for (kd, r), (n, mv) in by.items()]

json.dump(out, open(d / "stats.json", "w"), indent=0)
