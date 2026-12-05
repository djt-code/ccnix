"""terrain30k.py's bins summed per 2,500 blocks, with how wet the tunnel's own cells are.
python seg30k.py <terrain30k json>"""
import json, sys
d = json.load(open(sys.argv[1]))
B = d["bin"]; SEG = 2500
keys = [k for k in d if isinstance(d[k], list) and k != "per_z_tunnel_wet"]
print("z from..to      " + "".join(f"{k:>14s}" for k in keys) + "   tunnel wet%")
for a in range(0, 30060, SEG):
    b = min(a + SEG, 30060)
    row = [sum(d[k][a // B: b // B]) for k in keys]
    wet = sum(d["per_z_tunnel_wet"][a:b]) / (36 * (b - a)) * 100
    print(f"{a:6d}..{b:6d}  " + "".join(f"{v:>14,d}" for v in row) + f"   {wet:6.1f}")
