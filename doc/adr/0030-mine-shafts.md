# ADR-0030: mine digs a shaft from each segment, for the ore that's commoner deep

**Status:** Accepted (2026-11-30). The owner gave the design. D1 to D5 are the lead's calls on the details; the owner
can reverse them.
**Date:** 2026-11-30
**Deciders:** Dan Theisen

## Context

ADR-0029's sim of the owner's world (a strip 12,560 blocks long) ran the tunnel at y=6. There the coal it dug paid
for 15 to 90% of the fuel it burnt, and every modest start (1,000 fuel, 128 coal, 64 chests) ended out of fuel within
30 homes. Taking the ores and valuables out of the start's chest as they arrived (a sorting system, say) changed
nothing: the runs ended where they had, out of fuel.

The strip was exported again, every block from y=-59 to y=124, and surveyed at four heights:

| Height | The 10x10's face | Coal ore within scanner reach |
|---|---|---|
| y=6 | 96% solid | about 75,700 |
| y=40 | 99% solid | about 157,000 |
| y=64 | 24% solid | about 86,900 |
| y=96 | 1% solid | about 11,000 |

At y=96 the tunnel is open sky over the strip's lowlands and sea: every run dug nothing and stopped out of fuel by
home 11. At y=40 the coal the scanner runs dug paid for 225 to 318% of what they burnt, and they stopped only out
of chests. But y=40 is above where the valuable ores are common: those runs brought back copper, iron and lapis,
and no diamond, redstone or gold.

The owner's design: at y=40, with a Geo Scanner on board, dig a shaft down to y=-59 at every home, to collect the
valuable resources that are more plentiful at the lower levels.

## Decision

### 1. A shaft from each segment

`mine.shaft` (0): with a Geo Scanner on board, once a segment is dug and its ore fetched, the turtle digs a shaft
that many blocks down, scans on the way, fetches the ore the scans show, comes back up and fills the shaft's top
(the tunnel's floor whole again). Then the segment ends as before (lights, the home). 0 is off.

### D1 (the lead's call): depth in blocks, not a height

The turtle knows its height only with GPS, so the setting is how far down. From a tunnel at y=40, 99 reaches y=-59,
just above bedrock. Bedrock (or anything it can't dig) ends the shaft sooner.

### D2 (the lead's call): where

In the far wall's bottom lane, half way along the segment: clear of the home's chests (the valuables chest in the
near wall at the home, the bulk chest under the floor at its start column).

### D3 (the lead's call): the scans

Every 2 x SCAN_RADIUS + 1 (17) blocks down, the first where the segment's own scans stop seeing below the floor, and
one at the bottom if the last was more than SCAN_RADIUS above it. The ore is fetched from the shaft (the nearest
shaft block to each find, not the tunnel), on the quota (ADR-0029), coal first when fuel is low.

### D4 (the lead's call): fuel and trips

Going down, it tops the tank up from the fuel it carries, and stops when there isn't enough to come back up and get
home with half a segment's fuel to spare. A trip from the shaft (room, fuel, filler) goes up the shaft first and
along the tunnel's floor lane, never across at depth.

A trip now also counts the way back out to where it was (and the path from it, there and back) on top of the work
when it decides whether to go on to the start for fuel. Without it, a trip for fuel from deep in a shaft's fetch
(86 blocks down, 118 steps along) came back to the spot short of fuel at once, and went round and round, using the
homes' fuel stocks, until it ran dry on the way to the start. That fix holds without shafts too.

### D5 (the lead's call): off by default

The shafts cost two to five times the fuel, and at the break-even (the 9x9 at spacing 64) they turn a run that ended
out of chests into one that ends waiting at the start for fuel. They are the owner's to turn on.

## The sim (0.64.0, the strip at y=40, a Geo Scanner, the modest start, the start's chest emptied of valuables)

| Size | Without shafts | With shafts (99 down) |
|---|---|---|
| 3x3 | home 37, coal paid 318%; no diamond, redstone or gold | home 44, 160%; 47 shafts; diamond 1,416, redstone 7,308, gold 1,391 |
| 6x6 | home 46, 299% | home 71, 115%; 82 shafts; diamond 2,163, redstone 11,932, gold 2,198 |
| 9x9 | home 87, 225% | home 53, 97%: waits at the start for fuel; diamond 1,520, redstone 7,976, gold 1,468 |
| 10x10, spacing 16 | home 84, 286% | home 83, 134%; 84 shafts; diamond 2,227, redstone 12,292, gold 2,146 |

Lapis is four to six times as much, iron three to four. Each shaft brought up 330 to 390 ore blocks. All but the 9x9
still ended out of chests, as without them.

## Consequences

- With shafts on, a run brings back the deep ores, at two to five times the fuel; at y=40 the coal still pays for it
  in all but the 9x9.
- A reboot in a shaft is `mine reset` (it climbs straight out, as from a vein), then `mine --resume`.
- The shaft's own blocks (deepslate, mostly) are bulk: kept for filler, or thrown away where a home has no bulk chest.
- To watch in game: lava lakes near the bottom (sealed, they cost filler), and the shaft's top filled again.
