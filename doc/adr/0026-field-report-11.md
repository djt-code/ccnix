# ADR-0026: What the turtle's own nether found: harvests that dig nothing, turtle calls nobody checked, big light boxes (eleventh pass)

**Status:** Accepted (2026-11-29): no owner decisions were needed. D1 was the lead's call, under the owner's standing
direction to improve the turtle on its own while the owner tests in game. The owner can still reverse it.
**Date:** 2026-11-29
**Deciders:** Dan Theisen

## Context

On 2026-11-29 the player gave turtle 10 the nether ("do everything you want") and went to sleep. From 09:00 UTC it ran
that goal alone, with `--steps 400 --cache 1h`. It built a fungus farm, lit a tunnel, the grove, a keep, a portal deck
and the castle grounds with flush shroomlights and lanterns, scanned a ring of the nether for an atlas, hunted ancient
debris, and charged the respawn anchor. It wrote a short eleventh report, `/claude/report_harness_v11.md`. The fetch at
10:23 caught it mid-goal.

The log, 08:59:52 to 10:22:49:
- 225 calls, 215 lua steps of 400, 9 memory calls, 5 chats.
- 21.9M tokens in, 99.0% from the cache, 218k written, 829 new. Out: 129k, 63k of them thinking.
- Two compactions (213 and 251 messages), no retries, no harness errors.
- Fuel went from 41,188 to 27,797.

A reviewer read the whole log against the report, with log times for each finding. It found the report right about
what hurt, and found more besides.

**What the field found:**

1. **`T.harvest` came back true when it dug nothing.** A tree grown since the map last saw the place isn't in the map.
   All four harvests of a fresh tree returned true with nothing gained. In later cycles the wart was left on the tree,
   again with no word. The model had to scan by hand before each pass. `opts.scan = true` already forces a fresh scan,
   but the reference never said so.
2. **The model's own turtle calls failed and it didn't look.** A 25-pass dig loop in a protected area dug nothing and
   spent 49 fuel. A torch swap failed the same way. Bone meal failed 10 times once roots filled the cells. Each call
   returned false with a reason; the code never read it.
3. **`T.darkCells` refused a box over 65,536 cells,** twice, before the model split the box into four by hand.
4. **`T.travel` refused goals inside rock,** three times in a row. The model then searched the map by hand for an open
   cell. 21 of 31 atlas legs failed, many from a single stuck cell.
5. **`tostring(T.protected(...))` raised "value expected",** twice. The function returned no value at all when no area
   held the cell.
6. **No composter recipe,** so the model wrote its own, for crimson slabs only. Bone meal from bones was missing too.
   When a craft's products didn't fit, the message didn't say how to get them out of the chest.
7. **What the model had to find out alone:**
   - bone meal used on an empty cell reaches the block beyond it;
   - a composter takes items only from above, or used on it, and gives bone meal only from below;
   - stems don't make charcoal.
8. **Set aside:**
   - The debris hunt read frame heights as world heights, so it scanned above the debris band. That is model knowledge;
     the prompt already names `T.toWorld`.
   - A stale skill of the model's own called a retired helper.
   - The ME bridge has no T wrapper. Its methods vary by mod version, so the model's own notes are the right place.
   - The map's 512 KB cap made the model keep its own atlas file. A coarse layer that survives eviction is a later idea.
   - Chat went unheard during digs, which is the listener's design (ADR-0012 D3).

## Decision

### Phase 1: defects (no decision needed)

1. `T.harvest` returns false with a reason when it dug nothing:
   - nothing matched on the map: "no stone there, as the map has it; opts.scan = true looks again, for what grew or
     changed since";
   - everything the map showed was gone: "dug none: the N it went to held none (the map was out of date)".

   Its reference says that `opts.scan = true` scans a known box again. `mine` and `farm` don't call it.
2. `T.protected` returns nil, a value, when no area holds the cell.
3. `T.darkCells` reads a box of up to 1,048,576 cells, 65,536 at a time; `info.parts` says how many parts. A bigger box
   is refused with a reason.
4. A route whose goal is in the rock names the nearest open cell the map knows, within 4 cells: "...; the nearest open
   cell the map knows is 2,0,2". This covers `T.path`, `T.travel` and `T.moveTo` with `path = true`.
5. Built-in recipes: the composter (seven wooden slabs of any wood) and bone meal from a bone (3). When a craft's
   products don't fit, the message ends "(free a slot, then T.pull("front", "minecraft:x", n))".

### Phase 2: what the model knows

1. A shipped skill, `grow-and-compost`. It covers:
   - bone meal, and its reach past an empty cell;
   - a composter's in and out;
   - huge nether fungi: nylium, planting, growing, harvesting with `scan = true`;
   - stems, which don't burn.
2. The storage skill names `tidy` and `T.compactContainer` (#474).
3. `T.here`'s reference says its fields are named (`p.x`, not `p[1]`).
4. The news for the next release.

### D1 (the lead's call): the lua result names the turtle calls that came back false

The code's `turtle` is the real one behind a thin layer. That layer counts each action (dig, place, move, drop, suck,
attack, equip, craft, refuel, transferTo) that returns false. After the result it says:

    note: turtle calls that came back false in this run, unchecked or not: turtle.dig 25 times (first: protected: grovewall)

The rules:
- T's own calls go to the real turtle and aren't counted.
- "Nothing to dig here", "Nothing to attack here" and "No items to take" aren't counted: a loop ends on them.
- A single failure whose reason the result already shows isn't named twice.
- What the code sets in `turtle` still goes to the real table.

The alternative was a line in the prompt asking the model to check each return. It already knows to, and the v11 log
shows it doesn't under load. A fact in the result, after the run, is what it reads.

## Consequences

- A harvest of a place that changed says so, and the fix is in the message itself.
- A loop of raw digs or places that does nothing shows up in the first result, not twenty calls later.
- Light checks over a whole castle or grove run in one call.
- **The next report should watch:**
  - whether the false-call note catches real mistakes or adds noise (a loop that expects failures, such as a dig
    loop for falling gravel);
  - whether the harvest's false return breaks a helper that took true for granted;
  - whether the model uses the nearest open cell that a refusal names.
