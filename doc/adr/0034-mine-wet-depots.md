# ADR-0034: mine keeps a depot of bulk blocks and fuel at the wet front

**Status:** Accepted (2026-12-04). The design is the owner's, and the owner accepted D1 to D5 as built (2026-12-04). Released in
0.75.0.
**Date:** 2026-12-04
**Deciders:** Dan Theisen

## Context

ADR-0033's far and lean bench runs (the sim of the owner's world: a 6x6 tunnel at y=40, a Geo Scanner, shafts, a
bucket) both stopped at z=10,116, waiting at the start for fuel: the far run needed 20,392 and had 15,566. A traced
run of each logged every move by the 100-block stretch of tunnel it was spent for. The stop is fuel, not the ocean
(that starts past z=11,500), and the wet stretch from z=7,500 to 10,200 spent it:

- **Bulk blocks.** 873 trips for the shell's blocks, 802 of them past z=7,500. Most went to homes behind that had
  none. Meanwhile the wet stores behind the work (ADR-0029) were taken back on the trips to the start, and their bulk
  thrown away: 346,000 bulk blocks were thrown away in the run, and 40,000 were in the homes at its end.
- **Fuel.** The walks back for fuel went 3,000 to 9,000 blocks for 12,000 to 17,000 fuel each, about half of it
  burnt on the way. A fully wet 100 blocks cost 60,000 to 165,000 fuel; the digging itself about 20,000 of that, and
  the coal dug there gave 8,000 to 16,000. The homes' fuel stocks behind the stretch were drained: 64 were short at
  the end.

## Decision (the owner's)

Extra bulk blocks and fuel are always brought into chests and stored near the waterlogged sections being worked:

- **Bulk:** the homes are stocked before the turtle needs them, and the shell's blocks come a full load at a time, so
  one walk back covers many slices instead of one.
- **Fuel:** the homes are stocked with fuel before the turtle goes on into wet ground, so the fuel is at hand there,
  not thousands of blocks back.

### The wet front and its depot

The **wet front** is a home whose segment, or one of the few before it, had open water worked in it (`mine.spurs`
notes those segments, ADR-0033). The home the turtle works from there is a **depot**:

- its bulk chest (a wet store, ADR-0029) holds the shell's blocks;
- its valuables chest holds the fuel a leading home keeps (`LEAD_FUEL`, nine stacks of coal's worth: 46,080).

### Bulk blocks

- **Full loads.** A fetch for the shell's blocks at the wet front takes all the room it has, not what the next wall
  needs: from each home behind it walks to, from a spur (dug to its full length), and from the start's bottom chest.
  The next unload at the working home puts what's over the turtle's keep in the depot's bulk chest.
- **Carried forward, not thrown away.** A wet store the work has left behind is taken back on the walk out from the
  start, as before, but its bulk goes on to the depot, in the room the supplies leave. It isn't taken on the walk back
  any more (the valuables want those slots, and its bulk was thrown away there).
- **From the stores on the way.** The walk out to the wet front tops up from every bulk store it passes, in the room
  the supplies leave.

### Fuel

- **Topped up on every walk out.** What the depot is short of, by the ledger, is carried out from the start's top
  chest with the rest of the fuel, and left in the depot with the other supplies.
- **It pays for the way back.** At the start, the depot counts towards the way out and back: the turtle needs only
  the fuel to get to it. (The traced runs stopped at the start 4,826 and 2,708 short of the way out and back.)

### Decisions (the lead's, accepted by the owner)

- **D1.** The wet front reaches `bulkEvery()` segments behind the last open water (about 128 blocks). Shorter, and the
  dry gaps inside a wet stretch drop the depot. Longer, and dry tunnel carries it for nothing.
- **D2.** The depot's fuel is `LEAD_FUEL`, what the leading home already keeps (ADR-0031), so the walk back to the
  start never takes it away. A fully wet segment can burn more than that.
- **D3.** A full load leaves `UNLOAD_ROOM` (6) slots free, as an unload does.
- **D4.** A wet store's bulk goes forward on the walk out only. On the walk back, a store that holds bulk is passed.
- **D5.** A start trip with fuel for the way out and the depot's fuel for the way back goes, rather than waiting.

## Consequences

- Fewer and shorter trips for the shell's blocks and for fuel in wet ground. On the traced bench (#576), far reached
  z=11,700 and lean z=11,736 (both were at 10,116), delivering 16% more (79,298 against 68,558). The wet stretch from
  z=7,500 to 9,500 burned 22% less fuel (lean 29%), and the fuel on trips for bulk there fell by 43%. The fuel saved
  went into distance: in all the runs burned 14% more fuel for 16% more delivered, about the same fuel per valuable.
  Both stop, as before, waiting for fuel at the start: in the ocean (from z=11,500) a round trip (23,600) is more
  than a tank.
- Walks out at the wet front come back fuller, so more slots carry bulk and fuel. That leaves less room for
  valuables picked up on the way.
- The depot's fuel is in the tunnel, not at the start, where a player could use it. A finished tunnel's last haul
  brings it back, as it does a leading home's.
- Next to watch: whether open water still runs a depot dry, and whether the wet front should start one segment
  sooner, when the segment's first scan sees the water ahead.
