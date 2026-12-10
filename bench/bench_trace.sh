#!/usr/bin/env bash
# The shared benchmark.  bench.sh <project dir> <out dir> <profile> [NAME=value ...]
#   <project dir>  the ccnix checkout (or worktree) whose turtle/mine.lua is measured
#   <out dir>      a new folder for progress.txt, tally.txt, metrics.json, out.txt
#   <profile>      quick | mid | far | lean | rich   (see BRIEF.md)
#   NAME=value     overrides, after the profile's: STRIP_SET=mine.shaft=99,mine.haulEvery=4  STRIP_SIZE=6 ...
# DO NOT EDIT: every experiment measures with it.
set -u
BENCH="$(cd "$(dirname "$0")" && pwd)"
# the strips (see README.md): BENCH_WORLD, else bench/world
export BENCH_WORLD="${BENCH_WORLD:-$BENCH/world}"
PROJ="${1:?project dir}"; OUT="${2:?out dir}"; PROFILE="${3:?profile}"; shift 3
# turtle 40's tunnel: 6x6 at y=40, a Geo Scanner, shafts to bedrock, a bucket
export STRIP_SIZE=6 STRIP_DIR=tall40 STRIP_SCANNER=1 STRIP_BUCKET=1 STRIP_SET="mine.shaft=99" STRIP_FUEL=1000
LIMIT=1800
case "$PROFILE" in
  quick) export STRIP_LENGTH=400   STRIP_CHESTS=64   STRIP_COAL=128  STRIP_TORCHES=128; LIMIT=600 ;;
  mid)   export STRIP_LENGTH=1950  STRIP_CHESTS=64   STRIP_COAL=128  STRIP_TORCHES=128; LIMIT=1800 ;;
  far)   export STRIP_LENGTH=12500 STRIP_CHESTS=64   STRIP_COAL=128  STRIP_TORCHES=128; LIMIT=7200 ;;
  lean)  export STRIP_LENGTH=12500 STRIP_CHESTS=16   STRIP_COAL=32   STRIP_TORCHES=0;   LIMIT=7200 ;;
  rich)  export STRIP_LENGTH=4000  STRIP_CHESTS=640  STRIP_COAL=640  STRIP_TORCHES=640;  LIMIT=7200 ;;
  *) echo "unknown profile $PROFILE" >&2; exit 2 ;;
esac
for kv in "$@"; do export "$kv"; done
mkdir -p "$OUT"
export BENCH_OUT="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)"
# (lupa: on PYTHONPATH, or installed)
cd "$PROJ" || exit 2
{ echo "profile $PROFILE; project $PROJ; $(git -C "$PROJ" rev-parse --short HEAD 2>/dev/null) $(git -C "$PROJ" status --short turtle sim 2>/dev/null | tr '\n' ' ')"; echo "BENCH_MAXSEC=${BENCH_MAXSEC:-6000}"; echo "LIMIT=$LIMIT"; env | grep '^STRIP_' | sort; } > "$OUT/run.txt"
timeout "$LIMIT" python sim/run.py --one "$BENCH/run_trace.lua" > "$OUT/out.txt" 2>&1
rc=$?
if [ $rc -eq 124 ]; then echo "TIMEOUT after $LIMIT s" >> "$OUT/out.txt"; fi
# (2026-12-04) the full trace is big (about 80 bytes a move): kept gzipped
if [ -f "$OUT/trace.tsv" ]; then gzip -f "$OUT/trace.tsv"; fi
tail -3 "$OUT/out.txt"
exit $rc
