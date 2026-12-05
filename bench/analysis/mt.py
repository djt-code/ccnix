"""Each run's metrics.json on a line: homes, reach, finished, moves, delivered, drawn.
python mt.py <run dir> ..."""
import json,sys,os
def row(d):
    try: m=json.load(open(os.path.join(d,'metrics.json')))
    except Exception as e: return f"{d}: no metrics"
    nd=m['net_drawn']
    return f"{d}: homes {m['homes']} z {m['reach_z']} fin {m['finished']} moves {m['moves']} deliv {m['delivered']['valuables']} dia {m['delivered'].get('diamond')} strand {m['stranded']['valuables']} drawn {nd['chests']}/{nd['coal']}/{nd['torches']} per1k {m.get('delivered_per_1000_moves')} thrown {m.get('thrown_away')} hc {m.get('home_chests')} cc {m.get('crafted_chests')} ct {m.get('crafted_torches')} | {str(m.get('stopped_waiting'))[:90]}"
for d in sys.argv[1:]: print(row(d))
