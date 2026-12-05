p = "export_strip.py"
s = open(p, encoding="utf-8").read()
old = '''    if b not in index:
        if len(palette) >= 256:
            sys.exit("more than 255 kinds of block")
'''
new = '''    if b not in index and len(palette) >= 256:
        b = fallback(b)
    if b not in index:
        if len(palette) >= 256:
            sys.exit("more than 255 kinds of block")
'''
assert old in s
s = s.replace(old, new)
old2 = '''def code(block, missing=False):'''
new2 = '''FELL = {}
SOFT = ("flower", "grass", "fern", "vine", "mushroom", "carpet", "torch", "sapling", "bush", "lichen", "petals",
        "tulip", "orchid", "allium", "bluet", "daisy", "dandelion", "poppy", "cornflower", "lily", "roots", "moss_carpet")


def fallback(b):
    """With the palette full: the nearest kind already in it (the export prints how many fell back)."""
    was, tries = b, []
    if b.endswith(":w"):
        tries.append(b[:-2])
    parts = b.split(":")
    if parts[1] in ("water", "lava") and len(parts) > 2:
        tries += ["%s:%s:1" % (parts[0], parts[1]), "%s:%s:0" % (parts[0], parts[1])]
    if any(w in b for w in SOFT):
        tries.append(None)
    tries.append("minecraft:stone")
    for t in tries:
        if t in index:
            FELL[(was, t)] = FELL.get((was, t), 0) + 1
            return t
    return b


def code(block, missing=False):'''
assert old2 in s
s = s.replace(old2, new2)
old3 = '''counts = [0] * len(palette)'''
new3 = '''for (was, t), n in sorted(FELL.items(), key=lambda kv: -kv[1]):
    print("fell back: %s -> %s, %d sections' worth" % (was, t or "air", n))
counts = [0] * len(palette)'''
assert old3 in s
s = s.replace(old3, new3)
open(p, "w", encoding="utf-8", newline="\n").write(s)
print("ok")
