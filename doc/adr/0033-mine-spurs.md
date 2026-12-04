# ADR-0033: mine digs spurs for bulk blocks and fuel

**Status:** Accepted (2026-12-04). The design is the owner's, and the owner accepted D1 to D7 as built (2026-12-04).
**Date:** 2026-12-04
**Deciders:** Dan Theisen

## Context

ADR-0032's far run in the sim of the owner's world (SampleWorld: a 6x6 tunnel at y=40, a Geo Scanner, shafts, a
bucket) reached a lake at z=9,212. Two things then cost the most:

- **Bulk blocks.** The lake had used every bulk block in the homes' chests. 0.70.2 sends the turtle to the start for
  more. It went back three times, and each walk out and back cost about 18,500 fuel.
- **Fuel.** Those walks burnt the coal it had brought back. At z=9,252 it waited at the start for fuel: it needed
  18,696 and had 3,872.

Both are in the rock beside the tunnel. The segment before a lake is dry rock: every block dug there is a bulk block.
The Geo Scanner sees only 8 blocks round the turtle, so the tunnel's scans see a band 8 blocks either side of it.
Past that band, the ore and coal are unseen and unmined.

## Decision (the owner's)

A **spur** is a tunnel one block wide, dug out of a finished segment, clear of the homes' chests. A spur for bulk blocks
goes sideways from the right or left wall, half way along the segment. A spur for fuel goes from any of the tunnel's
four sides.

### Spurs for bulk blocks

- **When:** the turtle is short of bulk blocks for a shell in open water, and the homes it can reach have none.
- **Where:** in the nearest dry segment behind, the one before the lake. A segment where open water was worked is never
  used (it is noted in `mine.spurs`).
- **Before the long walk back:** deep in the tunnel, the homes behind are searched for bulk blocks only back to that
  segment. The spur comes next, and only then the homes further back and the start. (In the sim's first lean run, the
  walk back through 2,000 blocks of homes the lake had emptied burnt the fuel the spur needed, and no spur was dug.)
- **How:** three high, so each step out digs three blocks of rock. It goes out until it has what it wants and the
  blocks its foot takes back, at most 64 steps. (In the sim's lean run, a spur begun a few blocks short dug one step,
  filled its foot with what it had dug, and used up the place for nothing, many times over.) It goes further only
  while the fuel to go on and get back allows.
- **Short of the fuel for it:** the fuel from the homes behind first, as a trip for fuel takes it, then the spur. (In
  the lean run, 6 fuel short of a spur, it walked to the start for the blocks five times, each about 18,000 blocks
  there and back, with fuel in the homes behind.) The fuel is counted to the nearest dry segment that still has a
  place for a spur. (On the wide strip, the dry segments next to a lake's had no place left. Counted to the nearest
  dry one, the fuel looked enough, the spur fell short, and the turtle walked to the start for the blocks three times.)
- **After:** the foot of the spur is filled again.

### Spurs for fuel

- **When:** the turtle has a Geo Scanner, is short of fuel, and the homes behind that pay for the walk can't give it
  (the owner: the coal in the chests first, a hunt only once it's gone; see Depth). On a trip for fuel, that's after their fuel, before the start. Deep in
  the tunnel, it's also at a segment's end, with less than four segments' fuel at hand (aboard and in the home's stock)
  and less than that in the homes behind, while there is still fuel to dig with. A trip forced by low fuel leaves too
  little to dig a spur, so in the sim's first runs none was ever dug from one.
- **Where:** not in a segment where open water was worked: in the far run's first try, every spur there met water a
  block out.
- **Which sides (the owner):** all four: the right wall, the left, the ceiling and the floor. A segment may have
  more than one fuel spur. The places along it are `2 * SCAN_RADIUS + 1` apart, centred in the segment and clear of
  the homes' chests; a segment 32 long has two, so eight places in all.
- **No scans overlapping (the owner):** a spur is dug only where the cube its end's scan sees overlaps no other scan's:
  - the tunnel's band (8 blocks round its cross-section);
  - a shaft's, down to its bottom (`mine.spurs` records each shaft's depth, so `--resume` knows it);
  - every earlier fuel spur's end.

  A spur from the floor beside a shaft is skipped, and the next place tried (sim S17).
- **How:** out past the band the tunnel's scans saw, `2 * SCAN_RADIUS + 1` blocks (17 with the scanner's free radius).
  A scan from its end sees a cube no scan has seen.
- **What it takes:** the lava the scan shows, with a bucket, and the coal. Then the other ore, while the fuel found so far
  pays for the moves.
- **A spur used again:** it goes on another 17 blocks, to the next unseen cube. The new end must be more than 2R from the
  end of every earlier fuel spur.

### The hunt never spends more than it finds

Each fuel spur's net is counted, less the walk to and from it: the fuel found against the fuel spent.

- **The next spur is dug only while it can pay.** The hunt's average so far must beat the spur's cost (1,600 before the
  first spur is measured).
- **The hunt ends** once its spurs together have found less than they spent. At first one spur that found less ended
  it. The far walk back then came next, and on the wide strip that walk was 5,000 blocks for 15,000 fuel, 10,000 of it
  burnt on the way. A spur that loses a few hundred is the cheaper risk (the owner: a spur near at hand before the
  long walk back).
- **Fresh rock:** 8 segments on from a spur that found less than it spent, the measure starts again, one spur at a
  time. In the sim's first lean run, one spur that found 56 less than it spent, at z=6,498, ended the hunting for the
  rest of the run. So the most that spurs that find nothing can cost is one spur per 8 segments.

### Water

Water met on the way out is sealed, and the spur is given up. It may be ahead, above or below, or in the next block as
the scans showed it. That place is noted as bad and never used again, and the next place is tried:

- for bulk: ±4 and ±8 blocks along the segment, then the other wall;
- for fuel: the other sides and places in the segment, then the segments further behind.

A spur that met water doesn't count in the fuel hunt.

A spur stopped by something it won't dig (a spawner, say) is given up the same way. It doesn't count in the hunt either,
since it says nothing about the rock out there.

### The ground (the owner)

Ground level is usually at y 60 to 70, so a spur from the ceiling has a range that depends on the tunnel's depth. On
the wide strip, the tunnel's top is at y=45, and a spur 17 up ends at y=62. The owner's rules: no holes in the surface;
dirt put back where one is made; and a surface isn't a cave (look for the grass beside it).

- **Grass and its like say the surface is there:** grass, podzol, mycelium, snow, sand, a tree's leaves or logs. A
  cave's open air isn't the surface, and neither is dirt underground.
- **A spur from the ceiling stops short of one** and is given up, as for water. The ground stays whole (sim S19).
- **Open air over the cell it dug, with grass beside it,** means it opened the ground's top from below. It steps back
  and puts dirt (else a bulk block) back in the hole (sim S20).
- **No ore near the ground a scan shows is fetched:** none within 2 blocks of its lowest grass, so the way to it
  leaves the ground whole.
- **No ceiling spur where the ground was seen** within a scan's reach over its end.
- **With the world's y known** (GPS or `--origin`), no spur from the ceiling ends at y=60 or above (sim S21). Without
  it, the turtle doesn't know its depth, and the stops above are what keep the surface whole.

### Depth

Deep in the tunnel (past `mine.spurDeep`, 500 blocks from the start), a spur for bulk comes before the trip to the
start. Nearer the start, the start gives the blocks.

A spur for fuel comes after the homes behind at any depth. At first it came before them deep in the tunnel. On the wide
strip, the far run then dug a spur at z=9,666 that lost 1,260 fuel, with about 180,000 in the homes' chests behind.

But only the homes behind that pay for the walk come first: a reach of homes whose walk there and back is at most an
eighth of the fuel they hold (`PAY_SHARE` = 8). A spur at hand costs about 100 moves for the 1,600 it is expected to
find, so a walk dearer than that waits. The order is:

1. the homes behind, as far as they pay;
2. spurs for fuel;
3. the homes further back;
4. the start.

With every home behind first, the lean run walked back to home 20 and to home 4 for about 19,000 fuel each, and the
walks cost nearly all of it. Its deep spurs for fuel never came.

At first the homes paid at half (`PAY_SHARE` = 2). Those homes also counted as fuel at hand, so the check at a
segment's end, where the spurs for fuel are dug, never fired. When the tank ran low, the spare above the walk back was
too small for a spur. The far run walked from home 279 back to home 196, and on down to home 56, about 3,000 blocks at
a time, and fuelSpurs was called once in the whole run. The owner: no walk of 5,000 blocks back for fuel where spurs
closer would give it (sim S22). The homes' coal isn't lost by waiting: the walks back to the start take it.

### Fuel at the start

The way out and back past z≈9,935 is more than the tank's 20,000, so the rest rides as coal. On the wide strip,
the runs went to the start for a haul or for chests with a full load of valuables. That left no slot for the coal on
the walk back. At the start the top chest was empty, and each run waited there, 74 to 290 fuel short, with 77,000 to
182,000 fuel in the homes. Base 0.73.1 did the same.

Now, short at the start, the turtle counts the fuel of the homes on the way out, by the ledger, as far as its own fuel
reaches there and back. It takes that fuel as it passes them. The stocks it borrows are put back from the start on a
later trip out, as for fuel from the homes behind.

### Settings

- `mine.spurs` (on): `false` digs none.
- `mine.spurDeep` (500).

## Choices (D1 to D7)

These were the lead's calls, and the owner accepted them as built (2026-12-04):

- **D1: `mine.spurDeep` = 500.** Below that, a walk to the start is cheaper than a spur. 0 makes spurs always come
  first. The sims run with 0.
- **D2: bulk spurs three high.** A 1x1 spur digs a third as much rock for each step, and leaves less open.
- **D3: 64 steps out for bulk, or as far as the room allows.** That's 192 blocks, three stacks, more than the wall at
  hand wants. In a lake, each wall asks for a few blocks; a spur that dug just those (on the wide strip, 2 out for
  3 blocks) sent the next wall 900 blocks back to the next spur.
- **D4: the side cells are checked only by scans and the looks up and down.** The turtle doesn't turn to look at the
  spur's walls. Water beside a spur, unscanned, stays in the rock, since the spur's wall is left standing.
- **D5: deep in the tunnel, fuel spurs keep four segments' fuel at hand,** once the homes behind that pay for the
  walk hold less than that. Fewer means hunts less often but each one more pressed; more means hunts sooner. "None at
  all in the homes" was tried: every home keeps a stock of 8 coal, so the hunt never began, and sim S8 waited at the
  start for fuel.
- **D7: the homes behind pay at an eighth (`PAY_SHARE` = 8).** At a half, the far run walked 3,000 blocks at a time
  and dug no spur. A larger share puts spurs before nearer homes; a smaller one puts longer walks before spurs.
- **D6: fresh rock 8 segments on.** That's how often a spur that finds nothing may be risked once the hunt as a whole
  has found less than it spent. Never would keep the owner's rule over the whole run, but one bad stretch of rock
  would end the hunting for good.

## The homes' fuel stock (the owner asked: does it help?)

Every home keeps 8 coal (a stash 64), from ADR-0031. The owner asked whether it helps, as a first attempt at the
fuel. On the wide strip, the same code with and without it (and the take-back fixed for a stock of 0):

| Run | Reached | Delivered |
|---|---|---|
| far, with the stock | z=10,008 | 69,028 |
| far, none | z=9,288 | 64,456 |
| lean, with the stock | z=9,288 | 63,506 |
| lean, none | z=8,496 | 59,069 |

It helps. The stocks are fuel spread along the tunnel, and the walks back out and the fetches from the homes behind
take it as they pass. So it stays.

## Fixes found on the way

In the 0.73.1 far run, a trip to the start for fuel, made while the turtle carried bulk blocks for a shell, left them
in the start's bottom chest. Back at work it stopped for them, then ran dry walking back (#571). The trip for fuel now
brings them back out (sim S9).

Once bulk spurs dug their whole length, the lean run ended at z=8,388, out of chests, with 7,452 coal at the start. It
had matched the run before it move for move up to home 233. Three faults on the way to a chest:

- **A valuables chest with a stray cobblestone in it was never taken back.** Homes with no bulk chest keep it in the
  valuables chest. The ledger counts bulk as nothing, so the way out counted on that chest, but the take-back refused
  any chest holding more than fuel: about a hundred times in the run. The bulk now comes aboard with the fuel, as
  filler (sim T5 in `mine_thrift`).
- **Out of chests after a haul brought too few, it skipped the wood again.** The wood is skipped when the tunnel behind
  is to give chests; once a haul has been and they came to too few, the wood comes first.
- **The trip to the start for chests brought only the way out and back and 100.** It was then "Not enough fuel to
  gather" for wood 21 blocks away. It brings a gather's fuel (400) on top.

## The sim's strip

The SampleWorld strip was 57 blocks wide: x from −24 to 32, the tunnel at 0 to 5. Past that the sim gave plain rock,
with no ore and no water. In the first runs with spurs, every fuel spur scanning inside the strip found more than it
spent (3 spurs, +6,498), and every one scanning outside it found none (9 spurs, −1,170).

So the runs now read a second, wide band at the tunnel's height beside the tall strip: x from −104 to 109, y from
−12 to 17 (relative to the tunnel's floor). Spurs from the walls see the owner's real rock and water all the way out.
Spurs from the ceiling and the floor reach past that band's height into the tall strip, which covers only its 57
blocks of width; that's where they go, so they see real rock too.

## Consequences

- A lake far from the start no longer means walks to the start for bulk blocks.
- Fuel comes from unseen rock rather than from the start.
- The rock beside the tunnel gets holes. Each is one block wide, with its foot filled, so water in them stays out of the
  tunnel.
- `mine.spurs` is a new data file. A new job clears it, and `--resume` keeps it.
- What to watch in game:
  - a bulk spur before a real lake;
  - a fuel spur's scan and fetch;
  - water met by a spur.

## Action items

1. [x] Spurs in `turtle/mine.lua`, with the sim `sim/mine_spurs.lua` (S1 to S13: bulk, bulk past water, fuel, fuel past
   water, no fuel out there, bulk before the walk back, a blocked fuel spur, fresh rock, a trip for fuel with the
   shell's blocks, a spur begun a few blocks short, a spur short of fuel, the homes' coal before a fuel spur, the
   homes' fuel on the way out from the start) and S14 to S17 (a fuel spur from the ceiling, from the floor, several
   in a segment with no scans overlapping, none where a shaft's scans saw), S18 (a hunt that's ahead goes on past
   a spur that found less than it spent), S19 to S21 (the ground: stopped short of grass, dirt back in a hole
   opened, none ending at y=60 or above) and S22 (spurs before a walk dearer than an eighth of the fuel); and T5 in
   `mine_thrift` (a chest with bulk in it taken back): 0.74.0.
2. [x] The far and lean runs in SampleWorld (the wide strip), against ADR-0032's 0.73.1:

   | Run | Reached | Delivered | Fuel spurs |
   |---|---|---|---|
   | far, 0.73.1 | z=10,224 | 70,032 | — |
   | far, 0.74.0 | z=10,116 | 68,558 | 2 (+744) |
   | lean, 0.73.1 | z=9,900 | 67,717 | — |
   | lean, 0.74.0 | z=10,116 | 69,010 | 2 (+4,630) |

   Lean goes further and brings more. Far ends about 100 blocks short, about 2% less delivered. Both end at the start
   waiting for fuel: past z≈10,100 the walk out and back is more than the tank and the tunnel's coal give. The spurs'
   rock on this strip is poor (+266 to +478 a spur), and the lake segments past z=9,500 take none.
3. [x] An in-game check issue: #572.
