# ADR-0031: mine sends its excess coal home, and keeps fuel stashes along the tunnel

**Status:** Accepted (2026-11-30). The owner gave the design and chose D1 to D3. Amended by ADR-0032 (D1: the spare
coal goes back only while the start's chest has room; D2: the stashes' fuel is used for work too).
**Date:** 2026-11-30
**Deciders:** Dan Theisen

## Context

With shafts (ADR-0030) at y=40, a tunnel digs much more coal than it burns. Turtle 40, a 6x6 with `mine.shaft=99`,
had about 22 stacks of coal in its leading home's valuables chest when it stopped at home 19, beside 3.5 stacks of
chests and 8 of raw copper.

The coal piles up because of how supplies move. Coal is a supply, like chests. Each time the turtle moves on to a new
home, `advance` takes every supply from the home it leaves into the new one, leaving `FUEL_STOCK` (8 fuel items),
and goes back for the rest if it can't carry it all. A walk back collects only valuables, so coal never goes back to
the start. Everything the turtle digs ends up in the leading chest, and it carries the lot forward, home after home.

The owner's design:
- the excess coal goes back to the start's valuables chest on the walks back (the haul runs);
- the turtle carries enough coal for a round trip to the tunnel's end;
- some earlier homes keep a fuel stash, to refuel on the way out and back, kept at a reasonable level;
- the leading chest never holds more than 9 stacks of coal.

## Decision

1. **The leading chest's cap:** moving on to a new home, the turtle takes forward at most 9 stacks of coal's worth of
   fuel (46,080: 576 coal, or 57 coal blocks). The rest is left where it was: no more trips back for it.
2. **Stashes:** every `bulkEvery()`-th home (the homes that keep a bulk chest, about every 128 blocks) is a fuel stash.
   It keeps `STASH_FUEL` (64) fuel items in its valuables chest, not `FUEL_STOCK`. The other homes keep `FUEL_STOCK`, as
   before. A stash's chest is never taken back.
3. **Excess home:** on a walk back, after a home's valuables, the turtle takes the fuel over that home's keep (its stock,
   its stash, or the cap for the leading home) into the room the valuables left. Valuables come first: excess coal on
   board gives way to a valuable later on the walk. At the start it all goes into the start's valuables chest, as now.
4. **Out again:** leaving the start, the turtle carries at least the fuel for a round trip to the last home, plus what
   the stashes it passes are short (by the ledger). On the way out it tops each stash up to `STASH_FUEL`.

### D1 (the owner): stashes at the bulk-chest homes

These homes are already about every 128 blocks (`mine.bulkEvery`), and the stash uses their valuables chest, so no
new chests are needed. The other choices were every 256 blocks, or every home.

### D2 (the owner): 64 fuel items a stash

64 coal is 5,120 fuel: from one stash to the next and back many times over, and it keeps the haul back light. The
other choices were 128 and 256.

### D3 (the owner): the overflow stays behind until the next walk back

Coal dug between moves can take the leading chest past 9 stacks. The turtle keeps to the cap when it moves on: it
takes 9 stacks forward and leaves the rest in the home it leaves, for the next walk back. The other choice, sending the
excess back at every unload, costs a short walk each time.

## Consequences

- The start's valuables chest gathers the coal the tunnel doesn't need: fuel for the next tunnel, or for the furnaces.
- Walks back carry more (coal in the room the valuables leave), and walks out carry fuel for the stashes.
- A resume from any home finds fuel no more than about 128 blocks back.
- More hauls with full inventories: valuables first, so coal never displaces them.

## Action items

1. [x] The cap in `advance` (`takeSupplies` with a fuel limit, fuel beyond it not counted as more to fetch).
2. [x] `stockOf(k)`: the stash, the stock, or nothing at the start; used by `takeSupplies`, `takeBack` and the refill.
3. [x] The walk back takes each home's excess fuel; `cheapestSlot` gives up excess fuel first.
4. [x] Out from the start: at least a round trip's fuel, plus the stashes' shortfall; the stashes topped up.
5. [x] Sims: a coal-rich tunnel (the cap, the overflow, the stashes, the excess at the start).
6. [ ] In game: turtle 40.

## Amendment (2026-12-01, 0.70.0)

The SampleWorld sim of 0.69.0 (a 6x6 with shafts) ran out of fuel at home 52 and walked to the start and back 46
times; 0.64 had reached home 71. The cap stopped the turtle going back for more fuel after one load, and a load is only
what fits aboard beside the chests, torches and filler: the leading homes got a third of their fuel. The cap is reached
now when the fuel taken forward over all the loads comes within a coal block of it. The same run to z=1950 then
finishes, burning 3% less fuel than 0.64.
