"""The traced bench runs, along the strip, as JSON files for the report.
python analyze2.py <out dir> <terrain.json> <profile>=<run dir> ...
A run dir holds bins.jsonl (fuel = moves, charged to the frontier's 100-block bin, and digs), events.tsv (every log
line, stamped with moves, fuel, x, y, z and the frontier) and metrics.json, from the traced copy of the bench driver.
(analyze2, 2026-12-04: the 100k-tank experiments.  Lava burned is counted by the frontier's bin, from the "Burned a lava
source" lines, 1,000 fuel each, and goes into the fuel balance; the summary says how each run ended, not the fuel the
next trip needed; the bins run as far as the longest run.)"""
import json, re, sys
from pathlib import Path

OUT, TERRAIN, RUNS = Path(sys.argv[1]), json.load(open(sys.argv[2])), dict(a.split("=", 1) for a in sys.argv[3:])
BIN = 100
NB = max(126, *(1 + max(json.loads(l)["bin"] for l in open(Path(d) / "bins.jsonl", encoding="utf-8")) for d in RUNS.values()))
CODE = Path(__file__).read_text(encoding="utf-8")

# The bench's own kinds (run_bench.lua): a supply, bulk, or a valuable (everything else).
BULKY = set("cobblestone cobbled_deepslate andesite diorite granite tuff gravel dirt sand deepslate stone calcite "
            "clay_ball smooth_basalt dripstone_block moss_block asurine limestone ochrum crimsite veridium sandstone "
            "flint".split())


def supply(n):
    return (n in ("minecraft:coal", "minecraft:charcoal", "minecraft:coal_block", "minecraft:chest",
                  "minecraft:crafting_table", "advancedperipherals:geo_scanner", "minecraft:stick", "minecraft:torch",
                  "minecraft:soul_torch", "minecraft:bucket", "minecraft:lava_bucket")
            or n.endswith(("_log", "_wood", "_planks")))


def valuable(n):
    return not supply(n) and n.split(":")[-1] not in BULKY


FUEL_KINDS = {  # the report's kinds of fuel use, from the trace's move kinds
    "face": "face", "spur": "sideways", "shaft": "vertical",
    "travel:start-valuables": "trip_valuables", "travel:start-chests": "trip_valuables",
    "travel:start-bulk": "trip_bulk", "travel:home-bulk": "trip_bulk",
    "travel:start-fuel": "trip_fuel", "travel:home-fuel": "trip_fuel",
}
KINDS = ["face", "sideways", "vertical", "trip_valuables", "trip_bulk", "trip_fuel", "trip_other"]


def events(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        next(f)
        for line in f:
            p = line.rstrip("\n").split("\t", 6)
            if len(p) == 7:
                rows.append({"moves": int(p[0]), "fuel": int(p[1]), "x": int(p[2]), "y": int(p[3]), "z": int(p[4]),
                             "frontier": int(p[5]), "line": p[6]})
    return rows


def b(z):
    return max(0, z // BIN)


bins_out, stretch_out, summary_out = [], [], []
for prof, d in RUNS.items():
    d = Path(d)
    bins = {}
    for l in open(d / "bins.jsonl", encoding="utf-8"):
        r = json.loads(l)
        bins[r["bin"]] = r
    m = json.load(open(d / "metrics.json"))
    ev = events(d / "events.tsv")
    last = max(bins)
    rows = {k: {"profile": prof, "z0": k * BIN, **{f"fuel_{x}": 0 for x in KINDS}, "valuables": 0, "diamonds": 0,
                "coal": 0, "valuables_here": 0, "tank_min": None,
                "trips_start": 0, "trips_start_bulk": 0, "trips_home_bulk": 0, "trips_fuel": 0, "bulk_pickups": 0,
                "bulk_blocks": 0, "spurs_bulk": 0, "spurs_fuel": 0, "spur_fuel_net": 0, "spurs_given_up": 0,
                "shell_chunks": 0, "shelled_length": 0, "open_water": 0, "sealed": 0, "low_fuel": 0,
                "homes_fuel": 0, "homes_short": 0, "lava": 0,
                "tunnel_water": TERRAIN["tunnel_water"][k] if k < len(TERRAIN["tunnel_water"]) else 0,
                "band_water": TERRAIN["band_water"][k] if k < len(TERRAIN["band_water"]) else 0,
                "wide_ore": TERRAIN["wide_ore"][k] if k < len(TERRAIN["wide_ore"]) else 0}
            for k in range(0, NB)}
    for k, r in bins.items():
        o = rows[k]
        for kind, n in r["moves"].items():
            o["fuel_" + FUEL_KINDS.get(kind, "trip_other")] += n
        for item, n in r["dugFor"].items():
            if valuable(item):
                o["valuables"] += n
            if item == "minecraft:diamond":
                o["diamonds"] += n
            if item == "minecraft:coal":
                o["coal"] += n
        o["valuables_here"] = sum(n for item, n in r["dugAt"].items() if valuable(item))
        if r["fuelMin"] >= 0:
            o["tank_min"] = r["fuelMin"]
    # the log's events, by the frontier's bin when they happened; the shell by where it is
    covered = set()
    chunks = []
    for e in ev:
        s, o = e["line"], rows[b(e["frontier"])]
        if ": back to the start" in s:
            o["trips_start"] += 1
            why = s.split(": back to the start")[0]
            if "bulk" in why or "blocks" in why:
                o["trips_start_bulk"] += 1
            elif "uel" in why:
                o["trips_fuel"] += 1
        elif re.search(r": back to home \d+\.$", s) and not s.startswith("Inventory nearly full"):
            why = s.split(" at ")[0]
            if "bulk" in why or "blocks" in why:
                o["trips_home_bulk"] += 1
            elif "uel" in why:
                o["trips_fuel"] += 1
        if s.startswith("Low on fuel"):
            o["low_fuel"] += 1
        if s.startswith("Burned a lava source"):
            o["lava"] += 1
        mt = re.match(r"Took (\d+) bulk blocks from home", s)
        if mt:
            o["bulk_pickups"] += 1
            o["bulk_blocks"] += int(mt.group(1))
        if s.startswith("Spur for bulk blocks"):
            o["spurs_bulk"] += 1
        mf = re.match(r"Spur for fuel at z=\d+ \(.*?\): \d+ out, fuel ([+-]\d+) net", s)
        if mf:
            o["spurs_fuel"] += 1
            o["spur_fuel_net"] += int(mf.group(1))
        if re.match(r"Spur at z=\d+ .*given up", s):
            o["spurs_given_up"] += 1
        mh = re.match(r"Fuel from the homes (?:behind \(\d+ back to \d+\)|on the way): (\d+) \(fuel", s)
        if mh:
            o["homes_fuel"] += int(mh.group(1))
        ms = re.match(r"(\d+) homes are short of their fuel stock", s)
        if ms:
            o["homes_short"] = max(o["homes_short"], int(ms.group(1)))
        if "working it as open water" in s and s.startswith("Water at z="):
            rows[b(int(re.match(r"Water at z=(\d+)", s).group(1)))]["open_water"] += 1
        elif "tunnelling on, sealing as it goes" in s and s.startswith("Water at z="):
            rows[b(int(re.match(r"Water at z=(\d+)", s).group(1)))]["sealed"] += 1
        mo = re.match(r"Open water at z=(\d+)\.\.(\d+):", s)
        if mo:
            a, z2 = int(mo.group(1)), int(mo.group(2))
            rows[b(a)]["shell_chunks"] += 1
            chunks.append((a, z2))
            for z in range(a, z2 + 1):
                if z not in covered:
                    covered.add(z)
                    rows[b(z)]["shelled_length"] += 1
    # shell segments: runs of shelled z with gaps of at most GAP blocks merged
    GAP = 8
    segs = []
    for z in sorted(covered):
        if segs and z <= segs[-1][1] + GAP + 1:
            segs[-1][1] = z
        else:
            segs.append([z, z])
    for a, z2 in segs:
        n = sum(1 for c in chunks if c[0] >= a and c[1] <= z2)
        stretch_out.append({"profile": prof, "z_start": a, "z_end": z2, "length": z2 - a + 1, "chunks": n,
                            "shelled": sum(1 for z in covered if a <= z <= z2)})
    # running totals along the frontier
    cf = cv = 0
    used = []
    for k in range(0, NB):
        o = rows[k]
        fuel = sum(o[f"fuel_{x}"] for x in KINDS)
        o["fuel_total"] = fuel
        o["coal_fuel"] = o["coal"] * 80  # what the coal dug here burns for
        o["lava_fuel"] = o["lava"] * 1000  # the lava burned while the face was here
        if k > last:
            continue
        cf += fuel
        cv += o["valuables"]
        o["cum_fuel"], o["cum_valuables"] = cf, cv
        o["per_1000_fuel"] = round(o["valuables"] * 1000 / fuel, 1) if fuel else None
        o["cum_per_1000_fuel"] = round(cv * 1000 / cf, 1) if cf else None
        used.append(o)
    bins_out += used
    trips = lambda key: sum(o[key] for o in used)
    summary_out.append({
        "profile": prof, "reach_z": m["reach_z"], "homes": m["homes"], "finished": m["finished"],
        "stopped": m["stopped_waiting"], "fuel_burned": m["moves"], "valuables_found": m["dug"]["valuables"],
        "valuables_delivered": m["delivered"]["valuables"], "stranded": m["stranded"]["valuables"],
        "diamonds_found": m["dug"]["diamond"], "per_1000_fuel": round(m["dug"]["valuables"] * 1000 / m["moves"], 1),
        "shell_segments": len(segs), "shell_chunks": trips("shell_chunks"), "shelled_length": len(covered),
        "open_water_calls": trips("open_water"), "sealed_calls": trips("sealed"),
        "trips_start": trips("trips_start"), "trips_start_bulk": trips("trips_start_bulk"),
        "trips_home_bulk": trips("trips_home_bulk"), "bulk_pickups": trips("bulk_pickups"),
        "spurs_bulk": trips("spurs_bulk"), "spurs_fuel": trips("spurs_fuel"), "spur_fuel_net": trips("spur_fuel_net"),
        "fuel_trip_bulk": trips("fuel_trip_bulk"), "fuel_trip_valuables": trips("fuel_trip_valuables"),
        "fuel_trip_fuel": trips("fuel_trip_fuel"), "coal_dug": m["coal_dug"], "homes_fuel": trips("homes_fuel"),
        "homes_short": max(o["homes_short"] for o in used), "tank": 100000,
        "lava_sources": trips("lava"), "lava_fuel": trips("lava") * 1000,
        "stranded": m["stranded"]["valuables"], "valuables_kept": m["delivered"]["valuables"] + m["stranded"]["valuables"],
        "diamonds_delivered": m["delivered"]["diamond"], "home_chests": m["home_chests"],
        "chests_crafted": m["crafted_chests"], "chests_from_kit": m["net_drawn"]["chests"],
        "ended": "finished" if m["finished"] else (m["stopped_waiting"] or next(
            (e["line"][len("Stopped because: "):] for e in reversed(ev) if e["line"].startswith("Stopped because: ")),
            m["job"])),
    })
    # the cross-check: the trace's fuel adds up to the run's moves
    assert sum(o["fuel_total"] for o in used) == m["moves"], (prof, sum(o["fuel_total"] for o in used), m["moves"])

meta = [{"label": "analyze2.py", "value": CODE, "type": "code", "lang": "python"},
        {"label": "Input", "value": "bins.jsonl, events.tsv and metrics.json of each traced bench run (" +
         ", ".join(RUNS) + "), and terrain.json (the strip's water and ore, from the exported world)"}]
OUT.mkdir(parents=True, exist_ok=True)
terrain_out = [{"z0": k * BIN, "tunnel_water_pct": round(TERRAIN["tunnel_water"][k] * 100 / (36 * BIN), 1),
                "band_water_pct": round(TERRAIN["band_water"][k] * 100 / (22 * 12 * BIN), 1),
                "wide_ore": TERRAIN["wide_ore"][k], "wide_coal": TERRAIN["wide_coal"][k]}
               for k in range(0, min(NB, len(TERRAIN["tunnel_water"])))]
for name, rows in (("bins", bins_out), ("shells", stretch_out), ("summary", summary_out), ("terrain", terrain_out)):
    json.dump({"rows": rows, "meta": meta}, open(OUT / f"{name}.json", "w"), separators=(",", ":"))
    print(name, len(rows))
for s in summary_out:
    print(s)
