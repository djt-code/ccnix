# ADR-0024: What the turtle's v8 test pass found: a torch's form, a stale chest list, the log's blind spots and options it ignores (ninth pass)

**Status:** Accepted (2026-11-28): the owner took the recommendations, D1 A and D2 A. Phase 1 and Phase 2's index and news ship in ccnix 0.58.0 (#450, #451, #452). D1 A is built after it, for the next release. Phase 2's v9 plan follows the release.
**Date:** 2026-11-29
**Deciders:** Dan Theisen

## Context

The castle turtle, based in the nether, ran the v8 test plan (`/claude/tests-v8.md`) against ccnix 0.57.1
on 2026-11-29. Apart from the start at 00:18, the pass ran from 02:31 to 02:45 UTC, with a reboot check at
its end. It wrote its results in `/claude/test-v8-results.md` and its ninth report in
`/claude/report_harness_v9.md`. Its tally: 21 PASS, 0 FAIL, 0 SKIP and 2 INCONCLUSIVE (B4's lint half,
E1). Ten check issues were closed with their evidence:
- #414, #415 and #416: the dimension, the start line, the map per dimension;
- #417 and #200: lava down to the nether's sea, and refuelFromLava's why;
- #418 and #419: an AE2 cable on the first try; placeAt turning round;
- #421, #422 and #423: dropInto, stow only and the dig of air; craftPlan's shortage; takeInto's pick.

Part H, which tests the cold cache and `--confirm` (#425, the rest of #424 and #426), comes as later goals.

This pass takes the report's friction, a read of the whole session's log, and two issues from the fetch
before: #438 (a torch hung on a wall) and #439 (options the T functions don't take).

**The log**, two goals (the plan, then its resume after the reboot):
- 76 of 400 steps in the first goal, 11 in the second: 70 lua calls, 8 memory calls, 9 chat asks.
- 6.01M tokens in, 97.9% from the cache, 123k written, 176 uncached, 33k out (8k of it thinking).
- The first call was cold (34k written). The 1h cache outlived the reboot (31k read on its first call).
- The largest context was 96k, so no compaction. No retries and no API errors.
- **No lua call failed.** Every `false` was one the plan expected. The one real error was in the web tools'
  code execution (the model's own Python slip), and the log has no record of it: it logs that code, not what
  it printed.
- The log rotated in the middle of the goal (02:34), so the model's search for "the newest start line"
  found one in each file and guessed the rotation came with the reboot.

**What the review found:**

1. **#438, the torch on a wall, reproduced (B4).** `T.placeAt` sorts its ways in by distance, so with a block
   beyond the cell on the near side, the sideways approach hangs a wall torch there. One from a side with
   nothing beyond (or from above) would stand it on the block below. `T.verify` accepts the wall form now
   (0.56.0), so a build verifies with the torch on the wrong block.
2. **The chest list goes stale under the turtle's own hands.** `T.dropInto`, `T.pull` and `T.takeInto` move
   items in and out of a chest without updating the list (`T.recount`'s help asks the caller to). After the
   pass, the list showed every chest the model took from at its lower count: 52 netherrack where 60 are,
   and no entry for the chest it put back. A bucket it listed at the craft chest, from an earlier session,
   wasn't there. `T.fetch` then got none, and its why ("the chests hold no more bucket") didn't say that the
   list had been wrong. The model ran `T.recount`, found nothing, and crafted a bucket from the player's iron.
3. **`T.refuelFromLava`'s why when it took lava but fell short reads as a give-up.** D1's second run took the
   source for +998, missed the +1000 target by the fuel for its two moves, and returned
   `false, "no more lava sources it could reach; 492 beyond opts.within (8)"`. The model worked out why
   itself. Its two return shapes (`true, fuel, info` and `false, why, fuel, info`) also cost it a call:
   it read `info` from the wrong place.
4. **The output clip doesn't say where the cut is.** A tool result over 6000 characters keeps its start and
   its end, with "(N characters left out)" in between. Reading the 20.7 KB plan took four calls. After the
   reboot, two ranges of it were never read again: the model couldn't tell which characters it had missed.
5. **The log doesn't record what a code execution printed or the error it hit.** Each `code execution:`
   entry logs the code alone. The `*_code_execution_tool_result` blocks carry stdout, stderr and the return
   code, or an error code.
6. **E1 (#217) can't be set up with a player, or with any entity, on this server.** CC:Tweaked 1.120.2's
   `TurtleMoveCommand` refuses a move for an entity in the way only when `turtle.can_push` is false, or when
   the entity ignores pushing. The dev server has `can_push = true`, the default, so `T.cfg.waitBeforeHit`
   is never reached there: the turtle pushes players, and goes through a player it can't push.
7. **`T.dimension()` writes `T.cfg.dimension`, by design:** "T.cfg.dimension follows it", and a value a program
   sets itself is still heard. The plan's D2 expected `nil` after a call: a fault of the plan, but the news
   never said so.
8. **#439, options the T functions don't take.** `T.placeAt` refuses one, naming it. Every other T function
   with an opts table ignores a misspelt or unknown option without a word (v7: `T.stow{only = ...}` on
   0.55.0 did nothing and said nothing).
9. **Smaller things, left as they are.**
   - The model's `T.moveTo` was blocked by the block it had just placed, and it didn't check the return. The why
     already names `opts.path`.
   - `T.craftPlan`'s why names a far chest by its cell, while `T.where` names the cell the turtle stands in to
     reach it.
   - Check 04 recorded the ROM's version as the mod's. The plan should ask for `/ccnix` in chat, by name.
   - The model's notes gained no general lessons from the pass, only its status.

## Decision

### Phase 1: defects (no decision needed)

1. **A torch or sign asked for no form stands where it can (#438).** `T.placeAt` sorts a way in whose row gives
   a wall form not asked for after the rest, so a block under the cell that holds the item wins over a nearer
   block beyond. A facing asked for still hangs it.
2. **The chest list follows the turtle's own moves.** `T.dropInto`, `T.pull` and `T.takeInto` count a chest the
   list knows again after they move items (one `list()`). A chest the list doesn't know is left out of it.
   `T.fetch`'s why names a listed chest that held less than the list said: "the list had 1 at <cell>; counted
   again: none".
3. **`T.refuelFromLava` says what it took when it falls short:** "took 1 source (+998); 2 short of the target:
   the moves there and back".
4. **The clip says where:** "(characters 3001 to 17752 of 20752 left out)", so a range can be read again.
5. **The log records a code execution's result:** its return code, then stdout and stderr (cut to a few
   lines), or its error code, on tab-indented lines under a `code execution result:` entry.

### Phase 2: what the model knows (no decision needed)

1. The index: `T.refuelFromLava`'s two return shapes.
2. The news: `T.cfg.dimension` follows `T.dimension()` (set it, or the setting, to override); the chest list now
   follows the turtle's own drops and pulls; the clip's range; the log's code results; the torch.
3. The next test plan (v9):
   - #438's case, checked to stand;
   - B4's lint half, with a build that has a warning;
   - Part H if it hasn't run;
   - check 04 asks for `/ccnix` by name;
   - a search for the newest start line looks in `claude.log` and `claude.log.1`, anchored at the line's start.

### Decisions (the owner's)

- **D1 (#439). Options a T function doesn't take.** Answer: **A**.
  - **A (recommended):** refused, named, as `T.placeAt` does: nil (or the function's failure shape) and
    "<fn> has no option <name> (it takes: ...)". There is one shared check in turtlelib, and each function
    gives it its list. The sims run every program in the repo (`mine`, `farm`, `mow`, `build`), so a
    program that passes a stray option fails there first.
  - **B:** warned, not refused: the same words printed once per name, and the call goes on.
  - **C:** as today.
- **D2 (#217). The wait before hitting, in game.** Answer: **A**: #217's in-game half is closed, and turtlelib's comments on `T.cfg.waitBeforeHit` name `turtle.can_push`.
  - **A (recommended):** close its in-game half. With `can_push = true`, the default, nothing waits: the
    turtle pushes. The help says the wait matters only on a server with `turtle.can_push = false`, and the
    sim's check stays.
  - **B:** turn `can_push` off on the dev server for one test. Turtles then stop for players and mobs
    everywhere until it's turned back on, and the miner too.

## Consequences

- A plan's torches stand where they can. A wall torch comes only where nothing below holds one, or where a
  facing is asked for.
- `T.where`, `T.fetch` and `T.craftPlan` count what the turtle itself left in a chest. What a player moves is
  still seen only at the next read.
- With D1 A, a typo in an option fails loudly in every T function. A program or helper that passed a stray
  option starts failing until it's fixed: the news says so, and the turtle's helpers get checked at the start
  of the next pass.
- **The next report should watch:** whether the clip's range is enough to read a long file in one go; whether
  the code execution's result in the log explains its failures; and whether the chest list stays true over a
  session of fetches and stows.
