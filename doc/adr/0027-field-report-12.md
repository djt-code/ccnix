# ADR-0027: The v10 test pass and the end of the nether night: what a swap drops, a plan's base, a recipe that hides another (twelfth pass)

**Status:** Accepted (2026-11-30). D1 and D2 were the lead's calls, under the owner's standing direction to improve the
turtle on its own while the owner tests in game. The owner can still reverse them.
**Date:** 2026-11-30
**Deciders:** Dan Theisen

## Context

On 2026-11-30, 02:32 to 02:54 UTC, turtle 10 ran the v10 test plan for ccnix 0.60.0 and mod 0.27.11 with
`--steps 400 --cache 5m`. It covered ADR-0025's and ADR-0026's in-game checks. The result was 13 PASS, 0 FAIL, 0 SKIP
and 2 INCONCLUSIVE, and the pass used 856 fuel, over the plan's budget of 600. The turtle wrote
`report_harness_v12.md`. The fetch also brought the end of `report_harness_v11.md`, written after ADR-0026's fetch,
from 10:23 to 10:43 on 2026-11-29: three frictions from the last hour of its lighting pass.

The log for the pass:
- 6.40M tokens in, 98.3% of them from the cache, 106k written to the cache and 168 new; 34k tokens out;
- one syntax error in the model's own code; no retries and no harness errors.

The evidence was small enough that one reader (the lead) went through all of it, with no separate reviewers: the
results file, the report, the new lines of v11 and the log around each friction. Every finding below was checked
against the code.

**What the pass found:**

1. **Both INCONCLUSIVEs were caused by the plan, not the code.**
   - D (#479): the harvest's new why showed, quoted whole, but only on a box the map knew in full. On a fresh tree,
     `T.harvest` scanned the box by itself, because the map didn't know all of it, and dug the tree. Its reference
     already says so. The fault in the night (true with nothing dug) is gone.
   - E3 (#482): `T.recipe("minecraft:composter")` returned the turtle's own crimson-only recipe. The helper that added it
     was retired in check 02, but it had loaded at the start of the session. **The built-in recipe was hidden without
     a word.** That part is a real gap (item 3 below).
2. **"Skills that may fit: storage" fired for the test-plan goal.** The turtle thought the release news had caused it.
   The real cause was the player's line itself, pasted with its framing: "Give it this goal: Run the test plan...". The
   storage skill's description says "give each a category".
3. **Code execution entries share one timestamp.** Server tools run inside one API request, so the harness logs them
   when the response arrives. Set aside.

**From the end of the nether night (v11's last lines):**

4. **`T.replace` dropped a soul lantern** hanging under a floor block it swapped. `T.attachedTo` knows that relation,
   and `T.digCell` has `opts.attached`, but `T.replace` never asked. The turtle found the lantern in its inventory
   later and hung it again.
5. **`T.replace`'s false return said "0 swapped, 0 with no free side, 1 failed"** and nothing more. The reason
   ("protected: grovewall", where two areas overlap) sat in `info.failed[1].why`, and the model had to print it.
6. **`T.craftPlan({ crimson_sign = 3 })` said ok, then `T.craftBatch` failed with "short of crimson_planks".** The
   turtle thought planks from stems weren't planned. They are. The plan had counted 5 crimson planks and 7 sticks in a
   catalogued chest nearby (`plan.base`), and `T.prepare{ need = plan.base }`, which fetches them, was never run. The
   batch failed a step in, with a why that didn't name the cause.
7. **Set aside:**
   - The wart yield "often 0 per cycle" in the night predates ADR-0026's harvest fix; watch it.
   - A harvest's "couldn't get next to it" for a top stem walled in by wart names its own fix (`opts.move = { dig = true }`).
   - The plan's own faults (no spare chest at home, the budget) go into the next plan.

## Decision

### Phase 1: feedback (no decision needed)

1. `T.replace`'s false return ends with the first failed or trapped cell's why: "...1 failed; the first, x,y,z:
   protected: grovewall".
2. `T.craftBatch(plan)` refuses a plan whose base isn't at the chest yet, before anything moves: "the plan's base isn't
   all here: crimson_planks 5 (have 0); T.prepare{ need = plan.base } brings it from the chests first (opts.partial
   crafts what it can)".
3. `T.addRecipe`'s second value says when the new recipe is tried before a built-in one for the same item.
4. The skills hint leaves out "give" and "goal".

### D1 (the lead's call): T.replace leaves a block that holds something

Before it swaps a block, `T.replace` asks `T.attachedTo` what the block holds in the map. If anything (a lantern
under it, a torch on it, a sign on its side; a "maybe" too, as `T.digCell`'s "refuse" does), the cell is left and
listed in `info.failed`, naming what would drop: "digging x,y,z would drop minecraft:soul_lantern at ... (below)
(opts.attached = "warn" swaps it anyway)". With `opts.attached = "warn"` it swaps the block, and `info.dropped` lists
what was held.

This changes what an existing call does by default. No program calls `T.replace`; only the model does, and the field
showed it wanted the refusal ("Suggest replace refuse/warn when attachedTo lists something"). The alternative, warning
only, would still drop the lantern.

### D2 (the lead's call): T.forgetRecipe(name)

It takes away every recipe `T.addRecipe` added for an item, so the built-in recipe is used again within the same
session. It returns true and how many went, or false and why. This is a new function, but a small one, the undo of
`T.addRecipe`. A recipe a helper added stays loaded until a reboot, and the model had no way to take it back.

## Consequences

- A swap round a hung lantern or a torch leaves the block and says why; the model chooses to drop it or not.
- A batch failure says what failed first, not only how many.
- The plan, prepare and batch order is now taught by the refusal itself.
- **The next report should watch:**
  - whether D1's refusal gets in the way of real swaps, for example "maybe"s from a map with no states, which
    `T.inspectAll` settles;
  - whether the composter is right after a reboot (#482);
  - whether the wart yield of a farm cycle is still 0 now that harvests say when they dig nothing.
