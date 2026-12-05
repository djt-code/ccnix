# ADR-0035: mine keeps a footprint that doesn't grow with the tunnel

**Status:** Proposed (2026-12-05). The goal is the owner's: "keep the spend graphs as flat as possible, and reduce
the diminishing returns towards the ends of the runs ... an infinite miner that doesn't need too much to start".
**Date:** 2026-12-05
**Deciders:** Dan Theisen

## Context

The bench (the sim of the owner's world, a 6x6 tunnel at y=40 with a Geo Scanner, shafts and a bucket, a 100,000
fuel tank) ran 30,000 blocks of terrain with the fixes of 0.75.1 and 0.75.2 and the combined kit of the 2026-12
experiments (`mine.shaft=99`, `mine.lavaFront`, `mine.seaShafts`, `mine.haulFar=5000`). A trace of every call
showed where its time and fuel went. The best run stopped at z=19,728, "Out of chests to build the next home",
with 157,000 valuables delivered. Every other 30k run stopped the same way, between z=16,300 and 19,700.

**The chests are spent in a straight line.** 278 chests came into the run (64 in the kit, 214 crafted). At its end
276 were standing, and they were one bulk chest and one fuel stash every 144 blocks (every fourth home), all the way
back to the start:

- 140 bulk chests (ADR-0029 D4), holding 86,000 cobblestone and 40,000 other bulk blocks: filler for water that
  was sealed long before;
- 137 fuel stashes (ADR-0031), each 4 coal and 6 coal blocks (5,120 fuel, 10 items in 27 slots), 700,000 fuel in
  all, while the start's chest held 125,000 more.

So reach is about 144 blocks times half the chests: 278 / 2 x 144 = 20,000. More wood only moves the line. The
run on main's code (no `mine.haulFar`: every packed load walks to the start) ended the same way: 244 chests standing,
120 bulk chests and 123 stashes, 244 / 2 x 144 = 17,600 against its reach of 16,704. No
chest anywhere held wood at the end: the wood dug was crafted into these chests. The wood in the ground near the
stop is out of reach as the run works: 90% of it is surface trees 24 to 63 blocks above the tunnel's floor, the
rest mineshaft planks 30 to 100 blocks below. The scanner sees 8.

**The walks to the start grow with the tunnel.** Trips are 43% of all moves (4.1 million of 9.5 million). Past
z=5,000, `mine.haulFar` keeps a packed load in its home instead of walking it to the start, so the walks come later:
when a valuables chest is full, and, at the end, out of chests (each of those hauls everything behind and brings the
emptied chests forward). Out-of-chests walks went from 3 per 2,500 blocks at z=7,500 to 16 at z=17,500, 37,000 moves
each. A waiting load holds its valuables chest, so the shortage bites sooner: 67 out-of-chests stops with
`mine.haulFar`, 22 without. The owner: "packing shouldn't wait". `mine.haulFar` (an experiment's setting, off by
default, never on main) is dropped from the bench's kit.

**Smaller things the trace showed** (fixed in Phase 1, below):

- 240,000 digs at water and lava, each answered "Nothing to dig here": a move into a fluid T.diggable lists dug
  first. One tick each in the game, 3.3 hours of the run's estimated 1,737.
- 380,000 `sleep(0)` yields from the tl modules' breathe (the map's saves, path searches): a tick each, 5.3 hours.
  mine.lua's own breathe already yields with a queued event, which takes no tick.

## Decision

### Phase 1 (a fix, no change in what mine does; #584)

- turtlelib's wrapped dig answers a dig of a fluid "Nothing to dig here" itself, as it does air, without the turtle
  command.
- The tl modules' breathe yields with a queued event, not `sleep(0)`.

### D1: stores and stashes only near the work (recommended)

The bulk chests and fuel stashes are kept only within a window behind the working home: `mine.storeWindow` store
spacings (default 8, about 1,150 blocks). Further back, a walk that passes one takes it back as a wet store is taken
(ADR-0029): the bulk thrown behind the home but a stack, the fuel aboard (forward on the way out, to the start's
chest on the way back), the chest dug and its floor filled, and the chest goes on with the supplies. Standing chests
are then about 16 plus the homes of the window, whatever the tunnel's length, and the chest wall is gone. Wood is
then wanted for torches' sticks and a few new chests, not for the length of the tunnel.

Alternative: shrink the stores (a stash in a single chest's worth of a home's valuables chest, no bulk chest at all
behind the wet front). Fewer chests per 144 blocks, but still a straight line.

### D2: fuel for the way home (the owner's rule)

"We always need to have enough coal to bring the remaining resources in chests back to the start, along with the
chests themselves." Before it goes on from a home, the fuel it can reach (its tank, what it carries, its working
home and the stashes in the window) must cover bringing every standing chest's goods and the chests themselves back
to the start: the walks a haul would take, from how many loads stand where. Short of that, it fills it first (the
fuel ahead of hauls: spurs, lava, the homes), and says so. The trend of "Do coal and lava pay for it?" can then go
down without ending the run.

### D3: chests made before they're needed

The working home crafts chests whenever it holds wood and its chests on hand are under WOOD_HOMES (8) homes' worth,
not only when it runs out. The 67 out-of-chests stops of the run each began with chests it could have made earlier
from wood it held.

### D4: wood spurs (after D1, measured)

With D1 the need for wood is small and steady. If a run still runs short, a spur for wood: while wood is wanted and
the scans see none, a spur down from the floor to the mineshafts' depths, scanning there (the scanner can't see
the trees, and a spur up to them would open the ground's surface, which ADR-0033 keeps whole). A spur up to the
trees is the owner's call.

The owner, on the stashes: "if the fuel items cannot be used then they are useless." A stash is worth its chest only
while a walk can refuel from it; 700,000 fuel stood in stashes the work had left thousands of blocks behind.

### D5: what rides aboard (the owner's)

The owner: the tools don't need to travel with the turtle when it keeps track of where they are; only what it can't
work without rides aboard: the pickaxe, the Geo Scanner (when it has one) and the chunk loader. Every other slot is
for hauling and mining. Today, out of chests, it walks to the start and leaves the crafting table, the bucket and the
scanner in its working home's chest (F30-far ended with them at z=19,728), which fits this, but it should also take
the scanner when it has one.

Open (the owner's suggestion): a packing kit aboard, the crafting table and one chest, so it can pack (coal into
blocks, ores into storage blocks) wherever it fills up rather than only at a home. Two slots against packing
anywhere; a craft wants the inventory clear but for the recipe, which the one chest gives it. Recommended: try it on
the bench, measuring trips for a full inventory (5,272 short trips to a home in F30-far, 0.73 million moves).

### D6: the walk to the start (open)

With D1 to D3 the footprint is flat, but each load still walks to one start, and that walk grows with the tunnel:
the last limit to a flat spend. The ways out are the owner's to choose:

- a start that moves: the owner names a new start (a chest the player empties) every so many thousand blocks;
- a mod's linked storage (an ender-chest kind a turtle can drop into), if the pack has one: no walks at all;
- or accept it: `mine.haulFar` as it is, with D2's reserve.

## Consequences

- The bench's reach no longer follows the chest count; the next stop shows the next wall. A 30k strip may then be
  too short: a fresh world (a new 30,000-block stretch) is planned for testing.
- D1 takes chests back on walks that already happen; it adds moves only where a store is out of the walk's way.
- The water mechanics in the sim are the least proven part of it; none of this decision depends on them.
