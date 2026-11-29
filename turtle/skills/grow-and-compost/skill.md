---
name: grow-and-compost
description: Grow things with bone meal, run a composter, and farm the nether's huge fungi for stems, wart and shroomlights.
---
# Grow and compost

Use when a goal needs bone meal, a composter, saplings or fungi grown on purpose, or a renewable
supply of stems, nether wart blocks or shroomlights (flush light sources).

## Bone meal
- Making it: `T.craft("minecraft:bone_meal", n)` from bones (one bone, 3 bone meal) or bone
  blocks (one block, 9). Bone blocks come from nether fossils: `T.harvest("bone_block", box)`.
- Using it: select it and `turtle.place()` (or `placeUp` / `placeDown`) at the block to grow.
  The turtle reaches one cell past an empty one, so `placeDown` from two cells above a plant or
  a nylium block still works.
- Each use comes back true or false: count them. Bone meal on nylium sprouts roots and fungi
  round it, and once those fill the cells a further use fails. Clear or harvest first.

## A composter
- Its recipe is built in: seven wooden slabs of any wood, the nether's too
  (`T.craft("minecraft:composter", 1)`).
- In: it takes items only from above, or used on it. Stand under it and `turtle.placeUp()` each
  item, or above it and `turtle.dropDown()`. `turtle.drop()` into its side says "No space for
  items".
- Out: at level 8 the bone meal comes out at the bottom only. From under it, `turtle.suckUp()`.
  A place at level 8 doesn't take it out.
- Good food for it: nether wart blocks, warped wart blocks, roots, fungi, seeds, leaves. A
  huge fungus's wart pays back more bone meal than growing it took.
- Put it where the turtle can stand under it, and keep that cell free.

## Huge nether fungi (stems, wart, shroomlights)
1. Nylium: bone meal on netherrack beside nylium of a colour turns it into that nylium.
2. A fungus: bone meal on nylium sprouts small fungi of its colour round it. Take one with
   `turtle.dig` (it drops as an item).
3. Grow: plant the fungus on nylium of its own colour (crimson on crimson) with room above
   (most grow 4 to 13 tall, a few twice that), then bone meal on it until it grows (a few tries;
   each can fail).
4. Harvest: the map hasn't seen the tree that just grew. `T.harvest("*_stem", box, nil,
   { scan = true })`, then the wart and `shroomlight` the same way, `scan = true` each time.
   The box covers the whole crown. A harvest that digs nothing comes back false and says why.
5. Keep what's needed (stems for planks, shroomlights for lights), compost the wart, replant.

Stems, hyphae and the nether's planks don't burn: no charcoal and no furnace fuel from them.
Use overworld logs for charcoal (`T.smelt`).

## Before and after
- Check fuel for the round trips (`T.fuelFor` or a count of the moves); a farm cycle costs
  fuel for each tree.
- The cells round a farm are the player's unless they said otherwise: protect what you build
  (`T.protect`), and don't dig nylium or floors you didn't lay.
- Tell the player what the farm makes each cycle, and where the composter and its chest are.
