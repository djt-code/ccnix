---
name: light-an-area
description: Light a place so mobs can't spawn and it still looks good: spawn-proof floors first, then few lights placed as design, T.darkCells per dimension, what-if lights, recheck.
---
# Lighting an area

Use when the player asks that nothing spawns in a place (a base, walls, a room, a path, a town), or
when you change lights (remove torches, swap a fire for a campfire, put furniture over a floor
light).

**Looks come first.** A light on every post or every few blocks reaches the count and looks busy
and cheap: the player has said so twice. Stop spawns with the floor where you can, and use light
as part of the design: few lights, in a rhythm, where they make sense.

## Facts
- `T.darkCells(box, opts)` floods block light over the map and lists the cells where a mob could
  spawn: a feet cell with room (it and the cell over it) above a full, sturdy floor, at or under
  the dimension's limit. Its `info.floors` counts what those cells stand on. Sky light isn't
  modelled, so treat the result as a roofed place, or any place at night.
- **No mob spawns on these, light or not:** a bottom slab, a right-way-up stair, glass, leaves,
  glowstone, or a cell with a carpet, rail, button or pressure plate in it. A top slab and an
  upside-down stair are full floors, and mobs spawn there.
- The dimension is `T.dimension()`'s (the setting `turtle.dimension`, else the blocks round the
  turtle), which `T.darkCells` and `T.planLights` use on their own; `opts.dimension` overrides it.
  If it says it isn't sure (`info.sure` false), ask the player.
  - **Overworld and End:** block light 0 spawns, so any light at all makes a cell safe. One
    lantern keeps a circle about 14 blocks across safe, so lights can be far apart.
  - **Nether:** light 7 or less spawns skeletons, wither skeletons and endermen; 11 or less
    spawns zombified piglins, piglins, hoglins and blazes (`info.groups`). Reaching 12 everywhere
    by light alone needs a 15-light within 3 steps of every cell: a dense grid that looks busy.
    Ghasts and magma cubes spawn whatever the light (`info.anyLight`). **In the nether, make
    walkways and open floors spawn-proof by their blocks** (bottom slabs, stairs, carpets
    indoors), and keep the light low and deliberate.
- Light levels: torch and end rod 14; lantern, glowstone, shroomlight, sea lantern and froglight
  15; soul torch, soul lantern and soul campfire 10; redstone torch 7. Light drops by 1 a step.
- Mods in a pack can change spawning: the model is a guide, and the game decides.

## Steps
1. **Box:** the area's air and floor cells, at most 65536 cells; use several boxes for a big
   place.
2. **Make the map know it:** `T.scanBox(box)` (names only). Then `T.darkCells(box)`, and read
   `info.summary` and `info.floors`.
   - `info.unseen` > 0: scan more.
   - `info.unsure` lists cells over a slab or stair whose half the map lacks: `T.inspectAll`
     them (a top one is a floor).
3. **Decide the look before the count.**
   - **Floors:** where can the surface itself stop spawns? A bridge deck or walkway of bottom
     slabs, steps of stairs, carpets in rooms, glass in a skylight. In the nether, do this for
     every walkway that fits the design.
   - **Lights as features:** a lamp post at each corner or crossing; lights at one even spacing
     along a road (matched on both sides, or alternating); flush lights in a floor pattern down a
     centre line; a chandelier in a hall; a lit fountain. Pick one or two kinds of light for the
     place and repeat them in a rhythm.
   - **Not:** a light on every post or merlon, mixed kinds of light at random spacing, a wall torch
     sticking into a walkway (T.lint's "light" rule), or a lantern at head height ("lantern"
     rule).
4. **Try them before placing:** `T.darkCells(box, { with = { { x, y, z, "minecraft:glowstone" },
   ... } })`; `{ x, y, z, "air" }` takes a light away. `T.planLights(cells, candidates)` picks the
   fewest from candidates you chose for the look (your rhythm's places, not every free cell).
   - What's still dark after that: change its floor (a slab or a carpet), or add a light that
     fits the pattern.
   - Never fill the gaps with one-off lights at random spots.
5. **Place,** then `T.darkCells` again from the map, and `T.lint(box)` for lights in the way.
6. **Keep a list** of the lights you placed in a file under /claude/, so a later change can be
   checked against it.

## Pitfalls from the field
- **Lighting for the count only.** Wall torches everywhere, then a lantern on every fence post
  of a bridge over lava: both lit the place, and the player found them ugly and busy. A
  bottom-slab deck with a lamp post every 8 blocks would have done.
- **Covering a floor light.** A floor light under furniture or a carpet goes dark above: keep
  those cells clear, and recheck after anything is placed over a light.
- **Lights outside the box.** `T.light` and `T.darkCells` count lights up to 14 cells outside the
  box, but a light the map never saw doesn't count, so scan round the box too.
- **Your own routes.** Torches you placed on landings block your own routes (see
  build-for-player).
- **Weaker lights.** Swapping a light for a weaker one (fire 15 to soul campfire 10) can open
  dark cells: recheck.

## Tell the player
- the dark cells before and after (by group in the nether);
- which floors you made spawn-proof, and what lights you placed where, and why there;
- what the model can't see (sky light, ghasts, mods);
- then ask them to say where mobs still appear.
