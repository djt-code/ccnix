"""The trips for bulk blocks for a shell ("Out of blocks for the shell"), by 500 blocks: how many, their moves.
python bulktrips.py <run>/events.tsv"""
import sys, collections
rows=[l.rstrip("\n").split("\t",6) for l in open(sys.argv[1],encoding="utf-8")][1:]
rows=[r for r in rows if len(r)==7 and "map is over" not in r[6] and "lava source" not in r[6]]
by=collections.defaultdict(list)
for i,r in enumerate(rows):
    if r[6].startswith("Out of blocks for the shell"):
        j=i+1
        nxt=rows[j]
        mv=int(nxt[0])-int(r[0])
        by[int(r[5])//500*500].append((mv,nxt[6][:70]))
for b in sorted(by):
    v=by[b]; s=sorted(m for m,_ in v)
    print(b,len(v),"moves sum",sum(s),"median",s[len(s)//2],"max",s[-1])
big=[(m,b,t) for b in by for m,t in by[b] if m>1500]
for x in sorted(big)[-25:]: print(x)
