# ADR-0035: mine keeps a footprint that doesn't grow with the tunnel

**Status:** Accepted (2026-12-05): D1 as the owner refined it, D2, D3, D4 with surface trees allowed, D5, and D7
(lava, the owner's); D6 stays open, with a proposal for the end state (D6a). The goal is the owner's: "keep the spend
graphs as flat as possible, and reduce the diminishing returns towards the ends of the runs ... an infinite miner that doesn't need too much to start".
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

### D1: stores and stashes only near the work (accepted)

The bulk chests and fuel stashes are kept only within a window behind the working home: `mine.storeWindow` store
spacings (default 8, about 1,150 blocks). The window is what keeps a walk for supplies short: what's behind it is
too far back to be worth a walk from the working home.

The owner: "always drain, consume up to the limit, pack, (and move forward) fuel and wood stashes that are further
back in the tunnel than are useful to the algorithm". So a walk that passes a store behind the window always takes
it in, every time:

- **fuel:** burned into the tank up to its limit, the rest packed (coal into coal blocks) and carried forward to the
  nearest stash in the window (on a walk back to the start, into the start's chest);
- **wood:** carried forward the same way, to the window's nearest stash, for D3's chests;
- **bulk:** thrown behind the home but a stack (it's filler for water sealed long ago);
- **the chest:** dug, its floor filled, and carried on with the supplies.

Standing chests are then about 16 plus the homes of the window, whatever the tunnel's length, and the chest wall is
gone. Wood is then wanted for torches' sticks and a few new chests, not for the tunnel's length.

(Rejected: shrinking the stores, fewer chests per 144 blocks but still a straight line.)

### D2: fuel for the way home (the owner's rule; accepted)

"We always need to have enough coal to bring the remaining resources in chests back to the start, along with the
chests themselves." Before it goes on from a home, the fuel it can reach (its tank, what it carries, its working
home and the stashes in the window) must cover bringing every standing chest's goods and the chests themselves back
to the start: the walks a haul would take, from how many loads stand where. Short of that, it fills it first (the
fuel ahead of hauls: spurs, lava, the homes), and says so. The trend of "Do coal and lava pay for it?" can then go
down without ending the run.

### D3: chests made before they're needed (accepted)

The working home crafts chests whenever it holds wood and its chests on hand are under WOOD_HOMES (8) homes' worth,
not only when it runs out. The 67 out-of-chests stops of the run each began with chests it could have made earlier
from wood it held.

### D4: wood spurs (after D1, measured; accepted, surface trees allowed)

With D1 the need for wood is small and steady. If a run still runs short, a spur for wood: while wood is wanted and
the scans see none, first a spur down from the floor to the mineshafts' depths, scanning there. The owner: "take
surface trees far out if needed": failing that, a spur up to the surface, to the trees (90% of the wood near the
F30-far stop was trees 24 to 63 blocks above the floor), far out from the tunnel if that's where they are. It goes up
a 1x1 shaft and stops a block under the ground's surface. From there it scans for logs, and fells a tree from
below or from beside the trunk. It then closes the hole it made in the surface with the block it dug, so ADR-0033's
whole surface is broken only where the trees are fetched, and only when it needs them.

The owner, on the stashes: "if the fuel items cannot be used then they are useless." A stash is worth its chest only
while a walk can refuel from it; 700,000 fuel stood in stashes the work had left thousands of blocks behind.

### D5: what rides aboard (the owner's; the packing kit accepted for the bench)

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

The owner keeps it open: a moving start is interesting, but its logistics are serious. If the one start is kept,
"we need to find a final end state, and then plan to haul EVERYTHING (with fuel budget, or fetching more fuel along
the way) back to the original start." The proposal for that:

**D6a (proposed): the end state, and everything home.**

1. **The end is decided, not hit.** The run ends at the first of these:
   - the length asked (`mine <length>`);
   - the strip's or world's end;
   - the owner's stop (a `mine stop` file or command, read at each home);
   - the reserve's end: D2 holds at every home, and the run measures, segment by segment, the fuel gained against
     the reserve's growth. When the trend says the next `mine.endLook` segments (default 4) can't keep the reserve
     from the fuel reachable (the tank, the window's stashes, the lava leads of D7), it ends there.

   It never ends on a missing chest or torch: D1 and D3 keep them made ahead.
2. **The final haul: everything home.** From the last home, it works back toward the start once:
   - **pack first:** at each home, everything packs into storage blocks where a recipe exists (coal, iron, gold,
     redstone, lapis, diamond, emerald, the raw ores' blocks: up to 9 times fewer slots), with D5's kit;
   - **the window swept toward the start:** each chest's goods are taken in (fuel into the tank up to its limit,
     the rest packed). The chest is dug, its floor filled, and the chests carried (64 to a slot). Everything is
     gathered into full loads at the window's back end (a walk of about the window's length a load);
   - **then the loads walk to the start,** full each time, about 2 x z a load (the last one doesn't come back).
     With D1 there's little left to carry: at F30-far's stop that's about ten packed loads at z=19,728, 0.4 million
     fuel against the 11 million the run took from the ground. That is D2's reserve, kept from home to home;
   - **short of fuel on the way** (a measurement was off), it burns the coal in its load first (the valuables'
     coal is fuel), then fills from the lava leads it knows near the tunnel (D7) before going on;
   - **bulk filler** stays (the bulk chests' cobblestone is thrown behind the homes, as D1 does), so it's only
     resources and chests that come home. Whether bulk comes home too is the owner's call (recommended: no);
   - **the turtle's own:** the chunk loader comes home with it, the torches stay (the tunnel is a road), and the
     homes' chests come home.
3. **At the start:** the start's chest (the player's) may not hold it all. The turtle places the chests it carried
   home as a store beside it, fills them, and says what's where. It ends with a report: what it delivered, the fuel
   left, the reach, and the reason it ended.

### D7: lava from further out (the owner's; accepted)

The owner: "there's lots of lava sources outside much of the tunnel. try to hone in on them (movement when you can
fill up from an underground lava lake afterwards is less expensive)." The F30-far numbers (`coallava.py`, in fuel,
1000 a source, flowing lava none) agree:

| lava sources, by distance outside the tunnel | left in the ground | taken |
|---|---|---|
| within 8 (the scanner's radius) | 0.59 million | 5.61 million in all |
| 9 to 24 | 2.5 million | |
| 25 to 72 | 23 million | |

The run took nearly all the lava it saw. It saw only what a scan from the tunnel or a shaft reaches (8 blocks), and
lava is taken only from the shafts. Lakes of a million fuel stood 25 to 72 blocks off the tunnel at z=11,000,
13,000 and 15,000, and 314,000 fuel lay 9 to 24 off it at z=18,500.

**Measured (2026-12-05), before building it.** Where that lava is (`lavawhere.py`, the 30k strips): of the tall
strip's 217,000 sources, 196,000 lie more than 72 blocks *below* the tunnel, at world y of about -30 to -60, the
deep lava the shafts go down to (87 to 99 blocks, all along the run); about 2,700 lie 9 to 72 to the side. And the
shafts weren't short of it: every one of the 364 shaft fills in F30-far left the tank at 99,000 or more of 100,000,
lava still in its scans. The tank is the cap, not the lava. Past z=12,500 it stood at a median 21,000 to 32,000 at
the homes: the long walks between the shafts drained it. So the honing that pays is on the walks:

1. **Lava wells** (built, `mine.wells`): a shaft whose scans saw `mine.wellMin` (4) or more lava cells it had no
   room for is kept as a well in the spur ledger. A walk (back to the start, or out) that passes a well with
   `mine.wellRoom` (20,000, at most half the tank) free in the tank goes down it, scans at the bottom, fills the tank
   (fetchLava, as the shaft did) and fills the shaft's top again. With a well to draw, the bucket rides on the walks
   (D5: the scanner always does).
   **Refined by the owner (2026-12-09):** "the turtle should keep track of the closest well with lava and use that;
   it should only refuel from lava closer to the start when walking back for something else", and on the way out "it
   may top up at previous wells containing lava if it must". The 0.77.1 bench had drawn every well a walk passed with
   room in the tank, and reached them by way of the front (fixed in 0.77.2). Built in 0.78.0:
   - **the nearest well** (`nearestWell`): of the wells with lava, the one nearest the furthest home;
   - **a trip for fuel** from the work goes down it first, before the homes behind, spurs or the start, when the lava
     it expects there is more than the walk;
   - **the reserve:** the walk to it and back is kept in the tank on top of the way to the start (the margin every
     trip for fuel is measured with), so the trip can reach it and still get home if the well is dry;
   - **the way out** tops up only at it; a well nearer the start only when the fuel (the tank and aboard) is short of
     the way to the nearest and down it;
   - **the walks back** draw the wells they pass, as before, but only with the fuel for the visit and the way to the
     start after it (a well whose count is stale is drawn dry, about one visit in seven on the bench).
2. **Known lakes as fuel** for D2's reserve and D6a's way home: the wells.
3. **Leads and spurs to the side** (every scan's lava kept as a lead, a 1x1 spur to it when the lava it expects is 3
   times the spur's moves): only if a run with wells still runs short. Wider scans (Advanced Peripherals charges fuel
   over radius 8) are measured then.

## Consequences

- The bench's reach no longer follows the chest count; the next stop shows the next wall. A 30k strip may then be
  too short: a fresh world (a new 30,000-block stretch) is planned for testing.
- D1 takes chests back on walks that already happen; it adds moves only where a store is out of the walk's way.
- The water mechanics in the sim are the least proven part of it; none of this decision depends on them.

## Order of work

Each a pull request with its sim scenario first (failing on the code before it), the bench's 30k far and lean runs
after the ones that change reach, and the report's charts redrawn from them:

1. [x] Phase 1: no digs at fluids, tick-free yields (#584, 0.75.3).
2. [x] D1: stores behind the window taken in on every walk that passes them (fuel burned to the limit, packed, carried
   forward with the wood; bulk thrown; the chest carried).
3. [x] D3: chests crafted ahead (under WOOD_HOMES homes' worth, with wood at hand).
4. [ ] D2: the reserve for the way home, checked at each home, and said when it's short.
5. [x] D7: lava wells drawn on the walks (the measurements showed the tank, not the lava, is the cap); leads and side
   spurs only if a run still runs short.
6. [ ] D5: only the pickaxe, scanner and chunk loader aboard; the packing kit benched against the inventory-full trips.
7. [ ] D4: wood spurs down, then up to the surface trees, if a run is still short of wood after D1 and D3.
8. [ ] D6a, if the owner accepts it: the end decided, the final haul home.
