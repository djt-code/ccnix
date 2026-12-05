"""Side by side: each run's reach, fuel and wood economy, and what it collected."""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def parse(run):
    text = open(os.path.join(HERE, run, "tally.txt"), encoding="utf-8").read()
    out = {"run": run, "sections": {}}
    m = re.search(r"fuel spent (\d+) \(burnt (\d+).*?the furthest home (\d+); coal dug (\d+)", text)
    out["spent"], out["burnt"], out["home"], out["coal"] = (int(v) for v in m.groups())
    m = re.search(r"ended at z=(-?\d+), fuel (\d+), job (\w+); (\d+) s; moves (\d+), digs (\d+), scans (\d+)", text)
    out["endz"], out["fuel"], out["job"], out["secs"], out["moves"], out["digs"], out["scans"] = m.groups()
    m = re.search(r"waiting at the start: (.*)", text)
    out["why"] = m.group(1) if m else ""
    last = [l.strip() for l in text.split("The last lines:")[-1].splitlines() if l.strip()]
    out["last"] = last[-1] if last else ""
    sec = None
    for line in text.splitlines():
        h = re.match(r"^(Dug|Burnt for fuel|Crafted|In start|In homes|In board)", line)
        if h:
            sec = h.group(1)
            out["sections"][sec] = {}
            continue
        m = re.match(r"^\s+(\d+)  (\S+)$", line)
        if sec and m:
            out["sections"][sec][m.group(2)] = int(m.group(1))
        elif not line.strip():
            sec = None
    return out


runs = sys.argv[1:]
for r in runs:
    d = parse(r)
    dug = d["sections"].get("Dug", {})
    planks = sum(v for k, v in dug.items() if k.endswith("_planks"))
    logs = sum(v for k, v in dug.items() if k.endswith("_log") or k.endswith("_wood"))
    total = sum(dug.values())
    print("== %s: home %s (z=%s at the end), job %s, %s s" % (r, d["home"], d["endz"], d["job"], d["secs"]))
    print("   fuel spent %d; coal dug %d = %d fuel (%.0f%% of what it spent); burnt %d" % (
        d["spent"], d["coal"], 80 * d["coal"], 100.0 * 80 * d["coal"] / max(1, d["spent"]), d["burnt"]))
    print("   moves %s, digs %s, scans %s; wood dug: %d planks, %d logs (%d chests' worth); chests crafted %d" % (
        d["moves"], d["digs"], d["scans"], planks, logs, (planks + 4 * logs) // 8,
        d["sections"].get("Crafted", {}).get("minecraft:chest", 0)))
    print("   collected %d items: %s" % (total, ", ".join("%s %d" % (k.split(":")[1], v) for k, v in sorted(
        dug.items(), key=lambda kv: -kv[1]))))
    if d["why"]:
        print("   ended waiting: " + d["why"])
    else:
        print("   last line: " + d["last"])
