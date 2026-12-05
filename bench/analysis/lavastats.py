"""A row per bench run: python lavastats.py <run dir> ...  (metrics.json, events.tsv)"""
import json, re, sys

print("run | reach_z | finished | moves | fuel_spent | delivered | stranded | lava sources | shafts | 2nd shafts (sea/lava) | stopped")
for d in sys.argv[1:]:
    try:
        m = json.load(open(f"{d}/metrics.json"))
    except OSError:
        print(d, "| (no metrics yet)")
        continue
    burned = filled = shafts = sea = front = 0
    with open(f"{d}/events.tsv", encoding="utf-8") as f:
        next(f)
        for line in f:
            s = line.rstrip("\n").split("\t", 6)[-1]
            if s.startswith("Burned a lava source"):
                burned += 1
            elif s.startswith("Shaft at z="):
                shafts += 1
            elif s.startswith("A second shaft"):
                sea += "below the sea" in s
                front += "for lava at the front" in s
    print(f"{d.rstrip('/').split('/')[-1]} | {m['reach_z']} | {m['finished']} | {m['moves']} | {m['fuel_spent']} | "
          f"{m['delivered']['valuables']} | {m['stranded']['valuables']} | {burned} | {shafts} | {sea}/{front} | "
          f"{m.get('stopped_waiting') or ('timed out' if m.get('timed_out') else '')}")
