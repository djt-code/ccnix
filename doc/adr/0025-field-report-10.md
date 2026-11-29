# ADR-0025: What the turtle's v9 test pass found: the log's missing stdout, a nudge on everyday words, positional chest spots, the mod's version (tenth pass)

**Status:** Accepted (2026-11-29): no decisions were needed. Phase 1 (#465, ccnix-mod #35), Phase 2's prompt line (#467) and news, ADR-0024 D1 (#466) and the tidy program (#474) ship in ccnix 0.59.0 with mod 0.27.10. Phase 2's v10 plan follows the release.
**Date:** 2026-11-29
**Deciders:** Dan Theisen

## Context

The castle turtle, based in the nether, ran the v9 test plan (`/claude/tests-v9.md`) against ccnix 0.58.0 on
2026-11-29, from 07:45 to 07:54 UTC, then Part H as three short goals up to 08:11. It wrote its results in
`/claude/test-v9-results.md` and its tenth report in `/claude/report_harness_v10.md`. Its tally: 11 PASS, 2 FAIL, no
SKIP and no INCONCLUSIVE. Eight check issues were closed with their evidence:
- #454, #455 and #456: the torch stands, the chest list follows the turtle's moves, refuelFromLava's short why;
- #457: the clip's range (the turtle's FAIL was the plan's arithmetic, below);
- #420, #424, #425 and #426: ADR-0023's last checks (the lint line, `--confirm` not kept, the compaction on a cold
  cache, no nudge on "great work buddy!").

This pass reads the results, the report and the whole log of the session (the log covers it all: from 02:34, before
the v8 pass ended).

**The log**, the test plan's goal:
- 44 calls: 39 lua calls, 6 memory calls, 3 chat calls (5 asks in all), 2 web searches run from code.
- 3.00M tokens in, 97.2% from the cache, 83k written, 100 uncached, 21k out. No lua call failed, no retries, no
  clears.
- **The cold-cache compaction worked:** with `--cache 5m`, 375 s idle compacted 90 messages into 2040 tokens, and the
  next goal's first call read 31k from the cache.

**What the review found:**

1. **The log has no stdout for a code execution (#461; D1 FAIL, #458 open).** Both runs logged their return codes
   and the first ran's stderr, but neither logged what it printed, though the model saw it. `codeResultWords` reads
   `content.stdout`. The docs show stdout as a plain field, yet these blocks evidently carry it under another name,
   or encrypted, as web content is. The traceback was also cut at its first 600 characters, which clipped the
   exception line, the one that matters.
2. **The clip was right (05).** The turtle marked 05 FAIL because M (15565) was one below the file's size (15566).
   Printed output is kept as lines, so the file's final newline isn't part of the result: characters 3001 to 12565
   are exactly the plan's own. The plan's range was wrong, not the clip.
3. **The skills nudge matches on everyday words (#462).** "Run the test plan /claude/tests-v9.md: read it whole
   first, ..." got three skills, and "Do H1 of /claude/tests-v9.md" one, on "test" (from the file's name too),
   "first" and "read".
4. **`T.catalogue`'s spots are read by name only (#463).** `T.catalogue({ { x, y, z, side } })` with the numbers
   in order failed with "a chest's side is ... not nil", though its index line reads like a list, and most T
   functions take cells and boxes in order.
5. **`/ccnix` doesn't name the mod's version (ccnix-mod #34).** Check 04 asked the player for both versions;
   `/ccnix` showed only the ROM's.
6. **The chat listener and the model's own swap.** The model's code put the chat box on by hand
   (`turtle.equipLeft()`) while the listener already had it on, which took it off again; the listener then said so
   ("left as it was, and the minecraft:diamond_pickaxe not put back"). It worked as designed, loudly; the prompt
   says the chat box is on while code runs, but not to leave it alone.
7. **Set aside:** the tick-rate ratio read 4.5 at the start of both v8 and v9 (the server runs above 20 tps between
   tests: the player's `/tick rate`, not the code's). Nothing this pass timed.

## Decision

### Phase 1: defects (no decision needed)

1. **The log keeps a code execution's stdout (#461).** `codeResultWords` names the content's type when it isn't one
   it knows, takes stdout from any field with "stdout" in its name, says when that is encrypted (only the model can
   read it), and keeps stderr's last lines, where the exception is, rather than its first.
2. **The nudge leaves out paths and everyday test words (#462).** A word with a `/` in it gives nothing to match;
   "test", "first", "read", "run", "follow", "whole" and "end" join `SKILLS.STOP`.
3. **`T.catalogue` takes a spot in order too (#463):** `{ x, y, z, side }` as `s[1]` to `s[4]` when the names
   aren't there.
4. **`/ccnix` names the mod (ccnix-mod #34):** a first line "ccnix mod <version>". In ccnix-mod, by its own pull
   request; it rides the next lockstep bump.

ADR-0024's D1 (#439, every T function refuses an option it doesn't take) is built in the same release.

### Phase 2: what the model knows (no decision needed)

1. The prompt: the chat box the listener put on comes off by itself; don't swap it on or off by hand.
2. The news: stdout in the log; the nudge; `T.catalogue`'s spots; D1's refusals (with the helpers to check).
3. The next test plan (v10):
   - #461's check with a run that prints and one that fails, the exception line whole;
   - the clip's M is the printed text's length (a file's final newline not counted);
   - check 04 reads the mod's version from `/ccnix`'s first line;
   - D1's refusal, and the turtle's helpers checked for options a T function doesn't take.

### Decisions

None: every item fixes a defect or adds an accepted form. D1 was decided in ADR-0024.

## Consequences

- A failed or filtered code execution can be read back from the log, so the next report can say why it failed.
- Goals about test plans stop pulling in unrelated skills; a goal still matches a skill by the words that name the
  work ("doors", "lights").
- With D1, a typo in an option fails loudly everywhere. A helper that passed a stray option starts failing: the news
  says so, and the v10 plan checks the helpers first.
- **The next report should watch:** whether the log's code execution results explain the model's own slips; whether
  the nudge still offers the right skill for a building goal; and whether D1's refusals catch a real mistake or only
  get in the way.
