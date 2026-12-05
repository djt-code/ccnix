# Brief: making `mine` run forever on little upkeep, and bring back plenty

Every agent in this workflow reads this first. `SC` below is this scratchpad:
the scratch folder the workflow ran in (2026-12; its paths are given as `$SC`)

## The goal (the owner's words)

"Mining forever with minimal upkeep while bringing back ample resources."

`turtle/mine.lua` (ccnix 0.70.0, about 6,600 lines) drives a ComputerCraft turtle that digs a long tunnel. It builds a
"home" (chests in the wall) every so many blocks, fetches the ore its Geo Scanner sees around the tunnel, digs a shaft
down from each segment for the deep ores, lights and seals the tunnel, and walks back to the start with valuables.
The owner (a player) stocks the chest at the start with a kit: chests, coal, torches. Upkeep is what the owner must
keep putting into that chest. What the owner gets out is what the turtle drops into the start's valuables chest (a
sorting system empties it).

Three numbers matter, and each proposal is compared on them:
1. **How far it gets** on one kit before it stops and waits at the start for supplies (homes built, z reached).
2. **How much it draws** from the start's kit to keep running (chests, coal, torches; less is better, negative means it
   brought back more than it took).
3. **How much it delivers** to the start (valuables there at the end), and how much is left stranded in the tunnel's
   chests. Moves are the measure of time (a move or a dig is about 0.4 s in game).

## Where things are

- `turtle/mine.lua`: the miner. Its long header comment is the design; read it first. Settings are `T.setting("mine.*")`
  near line 476 (run `grep -n 'T.setting("mine\.' turtle/mine.lua`).
- `turtle/turtlelib.lua`, `turtle/tl/*.lua`: the library under it (`T.*`).
- `doc/adr/0028` to `0031`: the recent decisions (gathering wood and the ledger; living off the land; shafts; coal
  stashes). `doc/claude-news.txt`: what each release changed.
- `sim/`: the simulators. `sim/lib/mineworld.lua` is the mine world (the turtle API, chests, water, crafting).
  `sim/mine_*.lua` are mine's scenarios. `python sim/run.py` runs them all (88 ok on main), `python sim/run.py --check`
  the static checks. Both need `PYTHONPATH="$SC/py"` (lupa lives there).
- `$SC/sampleworld/tall40/`: the owner's SampleWorld save, a strip 12,560 blocks long east from spawn, y=-59..124, with
  the tunnel at y=40. Read-only.

## The benchmark (the only way numbers are measured)

```
bash "$SC/mineopt/bench.sh" <project dir> <out dir> <profile> [NAME=value ...]
```
It runs `mine` through SampleWorld with turtle 40's setup (a 6x6 tunnel at y=40, a Geo Scanner, `mine.shaft=99`, a
bucket, 1,000 fuel in the tank), the game's real chests (27 slots; a home's chest grows into a double chest), and a
start whose top chest is emptied of everything but supplies. It writes into `<out dir>`:
`metrics.json` (the comparison numbers), `tally.txt` (everything dug, burnt, crafted, delivered, stranded, and the
last 40 log lines), `progress.txt` (one line a home, haul, walk back, with the move count), `out.txt`, `run.txt`.

| Profile | Length | Kit in the start chest | What it measures |
|---|---|---|---|
| `quick` | 400 | 64 chests, 128 coal, 128 torches | iteration (about 1 minute) |
| `mid` | 1,950 | the same | a confirming run (several minutes) |
| `far` | 12,500 | the same | how far one normal kit gets |
| `lean` | 12,500 | 16 chests, 32 coal, no torches | how far a small kit gets |
| `rich` | 4,000 | 640 chests, 640 coal, 640 torches | what it draws when nothing runs out (upkeep per block) |

A run ends when the job is done, or when the turtle waits at the start for supplies (`stopped_waiting` in the metrics).
Overrides go after the profile, for knobs: `STRIP_SET=mine.shaft=99,mine.haulEvery=4` (this replaces the default
`mine.shaft=99`, so repeat it), `STRIP_SIZE=6`, `STRIP_HEIGHT=6`, `STRIP_SPACING=36`, `STRIP_SCANNER=0`,
`STRIP_CHESTS=..`, `STRIP_COAL=..`, `STRIP_TORCHES=..`, `STRIP_LENGTH=..`, and `STRIP_DIR=tall6` for the same world
with the tunnel at y=6 (its baseline: `$SC/mineopt/base/mid-y6/`). `STRIP_DIR=tall` is y=96, open sky over this
strip: don't use it (where an instruction says "STRIP_DIR=tall, y=6", it means `tall6`).

**The baseline (main, 0.70.0)** is in `$SC/mineopt/base/<profile>/`. If a profile's `metrics.json` isn't there yet, that
run is still going (look at its `progress.txt`); come back to it.

`metrics.json` fields: `homes`, `reach_z`, `job`, `finished`, `stopped_waiting`, `moves`, `digs`, `fuel_spent`,
`net_drawn.{chests,coal,torches}`, `supplies_left_in_tunnel`, `delivered.*` and `stranded.*` and `dug.*` (diamond,
raw_iron, raw_gold, raw_copper, redstone, lapis, zinc, platinum, emerald, and `valuables` = every item that is neither
a supply nor filler rock), `coal_dug`, `crafted_chests`, `crafted_torches`, `thrown_away`, `home_chests`,
`counts.{lowFuel,walksBack,hauls,gathers,noRoom}`, `delivered_per_1000_moves`.

## Rules

- **Never edit** `bench.sh`, `run_bench.lua`, anything under `base/` or `sampleworld/`, or another agent's folder. For
  extra instrumentation, copy `run_bench.lua` into your own folder and run the copy
  (`python sim/run.py --one <your copy>` with the same environment); report numbers from the unmodified benchmark only.
- **Never push, never open a pull request, never touch the game server**, and never change the main checkout at
  the ccnix checkout. Code changes happen only in your own git worktree.
- Your own outputs go under `$SC/mineopt/exp/<your slug>/` (one sub-folder a benchmark run).
- At most 3 sims running at once per agent, always through `bench.sh` (it has a time limit) or with `timeout`. A sim
  that hangs can eat tens of GB of memory: never start one without a time limit.
- Never edit a file's text that holds a backslash with Python or sed inside a Bash heredoc (an escaping level is lost).
  Use the Edit tool.
- Lua style in this repo: no magic Lua patterns for parsing where `lib/scan`, `lib/text` have a function; comments in
  the file's own plain style; `python sim/run.py --check` must pass.

## What counts as a real improvement

A change may adjust any knob (a `mine.*` setting, the size, the spacing) and may add, rewrite or delete code in
`mine.lua` (and the library or the sims when needed). But the tunnel is still the product:
- the tunnel is dug to its full size with no blocks left, lit, and sealed against water and lava, as now;
- valuables aren't thrown away or left behind to make a number look better (stranded valuables count against you);
- the turtle is a real turtle: 16 slots, a 20,000 fuel tank (100,000 for an advanced one is NOT assumed), the game's
  recipes, real chests;
- a knob change is reported as a knob change, apart from code changes, so the owner can tell them apart;
- the sim suite still passes, or each changed expectation is explained (an old sim that pins an old behaviour may be
  updated; a check of correctness may not be weakened).

The owner made these choices earlier. A proposal may challenge one, but must say so plainly:
- ADR-0031: the leading home holds at most 9 stacks of coal; a fuel stash of 64 coal at every bulk-chest home (about
  every 128 blocks); overflow coal goes back to the start on walks back.
- Lanes are dug bottom-up (`mine.bottomUp`), torches sit a block up the wall, water is sealed as it's met.
- A 6x6 tunnel at y=40 with shafts is turtle 40's setup, the reference. Other sizes are fair to test as knobs.

## What the sim can't show

- Its water flows at the instant of a dig; in game it arrives a few ticks later. Water-sealing changes can't be judged
  by intrusion counts here, only by moves and by the tunnel ending sealed.
- Time doesn't pass: moves, digs and turns are the proxy. The Geo Scanner's cooldown isn't modelled as time.
- Mobs, chunk loading, the server's tick rate and the "Too long without yielding" limit (about 7 s of Lua without a
  yield; `Mine.watchYields` in the sims checks for it) aren't in the benchmark.
- One world, one strip. A gain that depends on this strip's luck (a mineshaft's wood, say) should be named as such.

## Known from earlier runs (data, not conclusions)

- Earlier runs used home chests of 300 slots (an accounting setup: nothing filled, so nothing was hauled). There, at
  y=40 with a scanner, the tunnel dug more coal than it burnt and runs ended out of chests. The benchmark here uses
  the game's chests, and its baseline differs: `mid` and `far` both stop at home 44 (z=1,584), waiting at the start
  for fuel after 103 walks back and 32 "Low on fuel" turns; `lean` stops at home 40 out of chests.
- At y=6 runs ended out of fuel. At y=96 this strip is open sky.
- A home's valuables chest that fills grows into a double chest; `mine.haul` (on) hauls to the start when a chest is
  full, `mine.haulEvery` (0) hauls every N homes; `mine.bulkEvery` and `mine.bulkHaul` decide what happens to filler
  rock; `mine.quota` limits how much of each ore but coal is fetched; `mine.gather` crafts chests from wood it passed.
- In the baseline `quick` run, 1,481 valuables reached the start and 11,177 stayed in the tunnel's chests.
