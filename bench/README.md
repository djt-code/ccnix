# bench: mine through a real world, measured

The simulators in `sim/` check what a program does in small, built scenes. This folder measures how well
`turtle/mine.lua` does over a long run, through terrain exported from a real world save: how far it gets on one
kit, what it draws from the start's chest, what it delivers, and where its moves and fuel go. Every ADR about
mine since ADR-0028 quotes these runs.

It runs under the same mock world as the sims (`sim/lib/mineworld.lua`, `Mine.strip` streams the terrain in), with
the game's chests (27 slots, 54 grown) and an advanced turtle's tank (100,000 fuel).

## Running it

```
pip install lupa                                   # (or put it on PYTHONPATH)
export BENCH_WORLD=/path/to/strips                 # default: bench/world (not in git; see below)
bash bench/bench.sh       <ccnix checkout> <out dir> <profile> [NAME=value ...]
bash bench/bench_trace.sh <ccnix checkout> <out dir> <profile> [NAME=value ...]   # the same, every call traced
```

- `<ccnix checkout>`: the tree (often a git worktree) whose `turtle/mine.lua` is measured.
- `<profile>`: `quick` (400 blocks), `mid` (1,950), `far` (12,500 on a full kit: 64 chests, 128 coal, 128
  torches), `lean` (12,500 on 16 chests and 32 coal), `rich` (4,000 on 640 of each).
- `NAME=value` overrides, after the profile's. The setup is the owner's turtle: a 6x6 tunnel at y=40, a Geo Scanner,
  a bucket, `mine.shaft=99`. Common overrides:
  - `STRIP_SET=mine.shaft=99,mine.wells=false` (mine's settings, comma-separated);
  - `STRIP_DIR=tall40-30k STRIP_WIDE=wide40-30k STRIP_LENGTH=30000` (the 30,000-block strips);
  - `STRIP_LIMIT=100000` (the tank; `python sim/run.py --fuel-limit N` sets the sims' the same way);
  - `BENCH_MAXSEC=86400` (the run's own cap: after that many seconds of CPU time it stops, as if by Ctrl+T, and is
    tallied where it stands, `timed_out` in the metrics; default 6000, which ends a 30k run at about z=24,000 to
    26,000, sooner with other runs beside it);
  - `LIMIT=90000` (wall-clock seconds before `timeout` kills the run outright, with no tally: set it above
    `BENCH_MAXSEC`).

  `run.txt` records both.

The out dir gets `run.txt` (the commit and the settings), `progress.txt` (a line a home), `tally.txt`,
`metrics.json` (the numbers runs are compared on) and `out.txt` (mine's own output). `bench_trace.sh` adds
`trace.tsv.gz` (every turtle call: about 35 MB for a 30k run), `snapshots.jsonl`, `events.tsv`, `bins.jsonl` and
`chests_end.jsonl`, written by `instrument.lua`, which only watches (a traced run's events are the same as an
untraced one's).

`BRIEF.md` is the brief the first experiments (2026-12) worked from: the goal, the three numbers, and the rules for
comparing runs (one run each; under 5% is noise).

## The strips (`BENCH_WORLD`)

A strip is a box of a world save, one byte a block (`strip.bin`) and its palette (`strip.lua`), east from a
turtle's start. They're made from the save with `sim/terrain.py`'s reader:

```
python bench/strips/export_strip.py sim <world save> <out dir> X0 Y0 Z0 LENGTH [BY0 BY1 [BX0 BX1]]
```

The bench's strips, from the owner's world (start at the turtle's position, facing east):

| strip | box (x, y about the turtle, z ahead) | made with |
|---|---|---|
| `tall40`, `tall40-30k` | x -24..32, y -99..84, z 1..12,560 / 30,060 | `BY0 BY1` = `-99 84` |
| `wide40`, `wide40-30k` | x -104..109, y -12..17 | `-12 17 -104 109` (spurs, wood, lava to the side) |
| `tall40dive`, `wide40dive` (-30k) | as above, the world raised 12 where the sea reaches the tunnel | `strips/mkdive.py` |

They're large (300 MB for `tall40-30k`) and come from one world, so they're not in git. Make your own from any save:
nothing in the bench depends on that world but the numbers. `strips/survey.py` and `survey_y.py` look a save over
before export; `near.py` and `summarize.py` say what a strip holds near the tunnel.

## Analysis (`analysis/`)

Each script reads a run's out dir (or several) and prints or writes JSON. `python <script>` with no arguments, or the
docstring at its top, says what it takes. The main ones:

- `stats.py`: a run's numbers per 500 blocks (`stats500.txt`); `table.py`, `mt.py`, `hsummary.py`: runs side by side.
- `chests.py`, `gathers.py`, `woodnear.py`, `wooddepth.py`: where the chests and the wood went (the chest wall of
  ADR-0035).
- `fuelmap.py`, `lavastats.py`, `coallava.py`, `lavawhere.py`: fuel in and out, and the coal and lava in the strip
  by distance from the tunnel (ADR-0035 D7).
- `analyze2.py`, `f30export.py`: the datasets of the reports (`results/report-out3`, `report-out5`).
- `terrainbins.py`, `terrain30k.py`, `seabed.py`, `seg30k.py`: the strip's terrain along the tunnel.

## Results (`results/`)

Each run's `run.txt`, `metrics.json`, `tally.txt`, `stats500.txt` and the last lines of `out.txt` (`end.txt`): the
evidence the ADRs quote. The names are the experiments' (2026-12, `doc/adr/0033` to `0035`):

- `mineopt-base-*`: the baseline of ccnix 0.70.0, every profile;
- `exp-B*`, `D*`, `L*`, `H*`, `C*`: base, dive, lava front and sea shafts, haul less, combined (12,500 blocks);
- `exp-*30-*`: the 30,000-block runs: `M30` main 0.75.2, `F30` the fixed combined kit (the report of ADR-0035),
  `D30` ADR-0035 D1 (`D30x-far` the same, run on to its own stop), `G30b` 0.77.2 (the walk-back fix), `W30` 0.78.0
  (the nearest well);
- `report-out3`, `report-out5`: the data behind the two reports' charts.

The traces themselves are too big for git.

## history/

What earlier experiments ran with: `run_strip*.lua` (the runners before `run_bench.lua`), the first workflow's
plan, and the one-off patches an experiment applied to a worktree.
