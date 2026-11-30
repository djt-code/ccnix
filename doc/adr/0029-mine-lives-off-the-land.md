# ADR-0029: mine lives off the land: veins to their end on a quota, mineshafts walked for wood, one chest a home

**Status:** Accepted (2026-11-30). The owner gave the design. D1 to D7 are the lead's calls on the details; the owner
can reverse them.
**Date:** 2026-11-30
**Deciders:** Dan Theisen

## Context

The owner asked whether the miner can keep going forever on the coal and wood it finds. To answer it, the mine sim
was given a real world: a strip of the owner's test world 12,560 blocks long, east from spawn at y=6, with 24 blocks
of real terrain round the tunnel (a script reads the save into one byte a block; the sim reads it as the turtle
reaches it). `mine` 0.62.4 ran through it at 3x3, 6x6, 9x9 and 10x10, with and without a Geo Scanner.

- **A modest start** (1,000 fuel and 16 coal, 8 chests, a crafting table) ended within 256 blocks every time, out
  of fuel or out of chests.
- **Accounting runs** (unlimited fuel and chests, over the whole strip) measured the economy. The coal dug paid
  for 25 to 29% of the fuel burnt without a scanner, and 45 to 55% with one: the scanner's fetches find more coal,
  but they are also where most of the fuel goes (the 3x3 burnt 77 fuel a block with a scanner, 25 without).
- **Chests** were the harder limit. Each home takes two (valuables and bulk), 390 for the 3x3's 12,500 blocks and
  1,562 for the 9x9's, and the wood it dug made 0 to 64. The strip holds wood for 529 to 752 chests within 16
  blocks of the tunnel, mostly mineshaft planks.
- **Gathering with a scanner** went to segments where it had seen only openings (caves): about 1,000 fuel each
  time for 0 to 10 planks.
- **In the field**, turtle 23 left copper veins showing at the end of its fetch tunnels: ore is fetched to 6 blocks
  out (`SCAN_REACH`), and only coal and diamond veins are followed past that.

The owner's design, from those results:

- Follow all veins of valuable ore, not only coal and diamond.
- Gather from mineshafts that meet the tunnel, along their tops, collecting their wood; scan sparingly, to map the
  mineshaft and find more wood once it has taken what it can find by walking.
- Fetch valuables on a quota: of each kind, as many as the coal found, so the common ores don't eat the fuel and
  the rare ones are still taken.
- Up to two chests a home for valuables (as grown now); one bulk chest only every few homes, for bridges and
  sealing water; the rest of the bulk discarded. A bulk haul mode brings the excess bulk back to the start, with the
  emptied chests.

## Decision

### 1. Veins of valuable ore are followed to their end

`goesFar` takes every ore (`isOre`: an `_ore` name, ancient debris, an ores tag), not only coal and diamond. As
with those now: a scan's ore is fetched anywhere the scan saw (not only within 6 of the tunnel), and from an ore
block it goes on to the next however far out, so the vein comes out whole. Wood while it's wanted, as now. The quota
(2) can stop a kind.

### 2. The fetch quota

Of each kind of ore other than coal, the blocks dug outside the tunnel are capped at `mine.quota` (1) times the coal
ore blocks dug so far, anywhere, plus QUOTA_BASE (16) (D1). A deepslate ore counts as its stone one. Ore inside the
tunnel is dug whatever the quota (it's in the way). A kind at its quota isn't fetched, and its veins aren't followed
further, until more coal is found. The counts are kept in `mine.quota` (the file), so a resume goes on with them;
`--new` clears them. `sysctl mine.quota=0` turns the quota off: every ore is fetched.

### 3. Gathering walks mineshafts

A gather goes only to segments where wood or rails were found, the signs of a mineshaft; an opening alone isn't
reason enough (D2). At each, with or without a scanner, it walks first: out to the find, then through the
mineshaft's open cells, going up first, so it goes along the tops of the corridors, where their planks are,
digging the wood it sees (logs and planks) and the rails and cobwebs in its way. With a Geo Scanner, once the walk
finds nothing more, it scans once, goes to the nearest wood the scan shows (tunnelling to it if it must), and walks
again from there; GATHER_SCANS (2) scans a find at most (D3). The fuel budget, the free-slot stop and the radius stay
as they are.

### 4. One valuables chest a home; a bulk chest every few homes

A home gets its valuables chest, which grows into a double chest when it fills, as now. A bulk chest is built only
at every `mine.bulkEvery`-th home: 0 (the default) means about every 128 blocks, `max(1, round(128 / spacing))`
homes (D4). The start keeps its bulk chest. At a home without one, the bulk the turtle doesn't keep on board for
filler is thrown away behind the home (it despawns), as a full bulk chest's overflow is now. Filler for sealing
water and filling holes comes from the nearest bulk chest behind, as now. Homes built before this keep the bulk
chests they have, and use them.

### 5. The bulk haul mode

`mine.bulkHaul` (false). On, every home gets a bulk chest again and nothing is thrown away. A walk back to the start
then brings bulk back too: from each home's bulk chest it passes, after the valuables, as much as fits; the bulk
chests it empties are taken back, as emptied valuables chests are now, except the bulk stores (every
`mine.bulkEvery`-th home); and it all goes into the start's bulk chest. What doesn't fit stays (D5).

### D1 (the lead's call): what the quota counts

Blocks dug outside the tunnel, per kind, against the coal ore dug anywhere (in the tunnel too: coal is coal).
QUOTA_BASE (16) of each kind are allowed before any coal is found, so a run's first diamonds aren't passed by for want
of coal. Wood isn't under the quota: it's for chests.

### D2 (the lead's call): what a mineshaft is

Wood (logs or planks) or a rail seen outside the tunnel. ADR-0028 took an opening alone, with a scanner; in the
owner's world that sent it to caves.

### D3 (the lead's call): the scans in a gather

Two at most a find, only after the walk ran out of wood to see; each one's wood fetched nearest first.

### D4 (the lead's call): how often a bulk chest

About every 128 blocks, so the filler it needs for water is never far behind: every 8 homes at spacing 16, every 2
at 64.

### D5 (the lead's call): bulk on the way back

Valuables first; bulk only in the room left. The bulk stores stay where they are, full or not.

### D7 (the lead's call, from the sim): a store where the water is

With the stores about 128 blocks apart, the 6x6 to 10x10 runs met open water and stopped, out of filler for the
shell: the nearest store was too far back to fetch from on the fuel they had. So on wet ground (the turtle keeps
more filler on board, or wants some) at a home with no bulk chest, one is put in under it from the spare chests (two
kept for the next home), and the bulk goes there instead of being thrown away.

### D6 (the lead's call): the defaults

The owner's design is on by default: `mine.quota` 1, `mine.bulkEvery` 0 (auto), `mine.bulkHaul` false. A tunnel dug
before keeps its chests; only new homes are built the new way.

## Consequences

- A home costs one chest (and an eighth of one for its share of a bulk store) instead of two.
- Fetches of common ore are bounded by the coal found; rare ore is still fetched.
- The bulk thrown away is gone (it despawns). The bulk haul mode keeps it, for players who want it.
- **The sim, with this built** (the strip, 1,000 fuel, 128 coal, 64 chests, a crafting table): no run is out of
  chests any more; every one ends out of fuel, about where 0.62 did (the 3x3 with a scanner at home 29, the 10x10 at
  24; 9 to 13 homes for the rest). At y=6 the coal pays 38 to 90% of the fuel, and the quota rarely binds: there is
  coal enough for it. Fuel, not chests, is now what stops it.
- **To watch in game**: the vein ends turtle 23 leaves; how many chests a gather in a real mineshaft makes.
