# ADR-0032: mine goes further on less: thrift, packing, wound-back trips, and walks past the tank

**Status:** Accepted (2026-12-04). The owner chose D1 to D7.
**Date:** 2026-12-04
**Deciders:** Dan Theisen

## Context

The owner's goal for `mine` is "mining forever with minimal upkeep while bringing back ample resources". Upkeep is
what the owner puts into the start's top chest (chests, coal, torches); the return is what the turtle brings to the
start's valuables chest.

A study measured 0.70.0 against that goal in the sim of the owner's world (SampleWorld): the save streamed into the
mine sim, with turtle 40's setup (a 6x6 tunnel at y=40, a Geo Scanner, shafts to bedrock, a bucket, the game's
27-slot chests). The kits were:

- **far**: 64 chests, 128 coal and 128 torches, on a 12,500-block strip;
- **lean**: 16 chests, 32 coal and no torches;
- **rich**: 640 of each, on 4,000 blocks;
- **mid**: the far kit on 1,950 blocks;
- **quick**: the far kit on 400 blocks.

Several strategies were built and measured, each on its own and then together.

On 0.70.0 the far kit stopped at z=1,584 and the lean one at z=1,440. Three things stopped it:

- **Chests.** Wet ground put a bulk chest under every home once the turtle had met water. Most of those chests grew
  into double chests, and none came back: 43 of the small kit's 76 chests ended there.
- **Fuel.** With its working home dry, it walked to the start and back out 15 times, 3,168 moves each, on fuel taken
  from the homes it passed.
- **Room.** 415 of a run's 711 trips for room came up out of a shaft, about 150 moves each, carrying six slots of
  rubble that the home then threw away.

Once those were fixed, three more limits showed:

- **Haul loads.** The hauls carried loose raw ore, so many walks back went for few slots of value.
- **Fetches.** A trip out of a fetch walked the whole way back from deposit to deposit, and out along it again
  (about 590 moves against 160 from the shaft alone).
- **The tank.** Past z=9,935 a haul needs more than the 20,000 the tank holds. The turtle waited at the start for
  ever with fuel in the chest.

The combined change, against 0.70.0:

| Kit | How far | Drawn from the start: chests / coal / torches | Delivered | Left in the tunnel | Moves |
|---|---|---|---|---|---|
| far | z=1,584 → 9,180 | 59 / −3,778 / 126 | 48,423 → 273,756 (7,678 diamonds) | 0 | 3.25M |
| lean | z=1,440 → 9,216 | 13 / −3,707 / −3 | 273,665 | 17 | 3.14M |
| rich | z=2,412 → finished | 70 / −6,255 / 369 | 120,736 | 0 | 908k → 814k |
| mid | finished | 46 / −5,601 / 97 | 58,104 | 0 | 597k → 316k |
| quick | finished | 15 / −1,286 / 38 | 1,481 → 12,714 | 11,177 → 0 | 108k → 59k |
| mid at y=6 | z=468 → finished | 34 / +42 / 120 | 25,397 | 7 | |

Negative coal means it brought back more than it drew. The far and lean runs stopped in a lake, out of bulk blocks for
the shell with the start out of fuel reach. 0.70.2 makes that a trip to the start for them instead of a stop. With it,
the far run went back three times for shell blocks, worked through the lake, and waited at the start for fuel at
z=9,252 (home 257: it needed 18,696 and had 3,872). By then it had delivered 275,864 valuables (7,736 diamonds), left
none in the tunnel, and drawn 63 chests and the whole kit's coal and torches: the walks to the start and back from
there burned the coal it had brought back.

Two strategies were measured and left out:

- **Moving the shaft to 2 blocks past its home.** It cost moves for no gain.
- **A haul budget** (spend a haul's fuel only on what pays). It left about 25,000 raw copper in the ground.

## Decision

The change lands in four parts, each with its own sims and release.

### Part 1: thrift (chests, fuel, room)

- **Rubble thrown away** (`mine.dump`, on): short of room, the bulk over what it keeps for sealing is thrown away where
  it stands. Outside the tunnel (a vein, a fetch, a shaft) this always happens. In the tunnel, only when its home would
  throw it away too. It never happens in open water, while it's after filler, or with `mine.bulkHaul`.
- **Lava from shafts** (`mine.lava`, on): with a bucket, the lava a shaft's scans show round it fills the tank.
- **Wet stores are temporary:** see D4.
- **Chests from behind:** on its way back out from the start, the turtle also takes back the valuables chests the
  hauls emptied. A craft the home's chest had no room for is done at the next home.
- **Fuel from behind:** short of fuel at its working home, the turtle takes the fuel the homes behind keep, nearest
  first, by the ledger and only as far as pays for the walk, before it goes to the start. The next trip out puts it
  back.
- **Spare coal goes home only while the start has room:** see D1.

### Part 2: packing for the haul (`mine.pack`)

- Valuables and spare coal go forward with the supplies to the newest home (D3).
- There, every nine of an ore's drop is crafted into its block, at a work chest over the home. Coal is crafted into coal
  blocks (D7).
- As soon as the home holds a load of whole stacks, the load goes to the start (`mine.packLoad`), the most valuable
  first.
- At the start the blocks stay packed (D6).
- `mine.pack=fuel` packs only the coal, and `mine.pack=false` carries everything as dug.

### Part 3: wound-back trips (`mine.windBack`, on)

Nearly full between two deposits of a fetch, the turtle first winds its way back, sealing as a step back does, and
makes the trip from the foot of that way: the shaft or the tunnel.

### Part 4: walks past the tank

A walk longer than the tank holds carries the rest of its fuel as fuel items, burnt as the tank runs down. This applies
at the start, on the walk back, and on hauls, fetches of what was left, and resumes. T.refuelTo ends at the tank's
limit, as the game's refuel does.

### D1 (the owner): ADR-0031 amended: spare coal goes back only while the start's chest has room

The spare coal goes to the start's top chest only while that chest had `START_FREE` (10) slots free when the turtle
last unloaded there. Otherwise the coal stays in the homes. With lava filling the tank, the coal to spare came to 50
stacks, filled the start's chest and stopped the run. The other choice, ADR-0031 as it was, sends it all back.

### D2 (the owner): stash fuel is used for work at the leading home

ADR-0031's stashes were for the walks. Out of fuel at the leading home, the turtle now takes their fuel to keep
working (fuel from behind), and a later trip out from the start puts it back. The other choice, keeping the stashes
for walks only, made the 15 walks to the start for fuel.

### D3 (the owner): valuables move forward to the newest home

Packing needs nine of a kind together, so a home's valuables go forward with the supplies until a haul. The other
choice, packing at each home, leaves part-packed homes and more chests in use.

### D4 (the owner): the wet-ground bulk chests aren't permanent

A wet store stays a single chest. Once the work is a regular store's spacing on (about 128 blocks), a trip to the
start takes it back: the bulk is thrown behind the home, the chest dug and its cell filled. This never happens while
the turtle works in open water, since a lake uses the filler of store after store. `mine.takeBack=false` keeps them.
The other choice keeps them for ever, which spent most of a small kit's chests.

### D5 (the owner): `mine.dump` on by default

The turtle throws rubble away rather than carry it home. Many dropped items can lag a server until they despawn
(5 minutes). The other choice, off, makes the trips for room that carry rubble.

### D6 (the owner): `mine.unpack` off by default

The blocks stay packed at the start: a sorting system or smelters unpack them as needed, and packed blocks take a ninth
of the chest space. `mine.unpack=true` crafts them back into items at the start.

### D7 (the owner): every ore's drop packs 3x3, coal too, never amethyst

The ore drops a turtle can pack:

- **What packs:** the raw metals, diamonds, emeralds, lapis, redstone, and modded ores' drops (zinc, platinum, ...);
  all of them pack 3x3 and unpack again.
- **How it finds out:** the turtle tries the 3x3 craft for any item tagged as a raw material, gem, redstone or coal,
  and remembers whether it crafts.
- **Amethyst:** amethyst shards pack 2x2 into a block that never crafts back, so the turtle never packs them.
- **Coal:** coal packs into coal blocks and unpacks again.

## Consequences

- One kit takes the far run from z=1,584 to z=9,180 (5.8 times as far), and it brings back 5.6 times as much. Both
  long runs return thousands of coal more than they draw.
- The start's chest gets packed blocks (a sorting system must handle the blocks, or `mine.unpack=true`), and coal that
  isn't needed stays in the tunnel's homes once the start's chest is filling.
- Thrown rubble drops items in the tunnel for 5 minutes at a time.
- The newest home holds the tunnel's valuables until the next haul: a turtle lost there loses more.
- More code paths for resume to cover: a work chest left by a power cut mid-craft is taken back by `mine reset` and
  `--resume`.
- What to watch in game: packing and unpacking with real recipes (modded ores especially), the lava fetch, and long
  hauls riding on coal.

## Action items

1. [x] Part 1: thrift (sims mine_thrift, mine_homes, mine_tunnel): 0.71.0, #557.
2. [x] Part 2: packing, with D6 (`mine.unpack` off) and D7 (packs found by trying the craft, never amethyst) (sim
   mine_pack): 0.72.0, #559.
3. [x] Part 3: wound-back trips (sim mine_tunnel): 0.73.0, #560.
4. [x] Part 4: walks past the tank (sim mine_hauls): 0.73.1, #562.
5. [x] In-game checks filed: #563, with #564 (thrift), #565 (packing), #566 (a modded ore's block) and #567 (wound-back
   trips). A haul past z=9,935 is the sims' alone.
