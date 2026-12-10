-- mine.lua -- tunnel-mining turtle for CC:Tweaked
--
-- Needs a pickaxe (any *_pickaxe upgrade), equipped or in the inventory.
-- Any other tool is parked in the inventory while it runs and put back
-- afterwards.  Optional: Advanced Peripherals Chunky Turtle upgrade so it
-- keeps running unattended.
--
-- Usage:  mine [<width> <height> [length]] [--spacing N] [--no-lights] [--here]
--              [--origin x,y,z[,facing]]
--         mine --resume          keep digging the tunnel it stopped in (from
--                                the start, or from the last home)
--         mine ... --new         start a fresh tunnel, forgetting the old one
--         mine haul              shuttle the valuables in the homes back to
--                                the start, as many trips as it takes
--         mine haul --supplies   ...and the supplies in the last home too
--         mine gather            go back to where it found wood, gather
--                                it, and craft chests at the last home (a
--                                crafting table in the start's top chest
--                                goes out with it)
--         mine gather --at x,y,z ...from that world cell first (wood seen
--                                there before mine noted finds; needs the
--                                world origin: GPS, or --origin)
--         mine reset             back to the last home it built, after a
--                                Ctrl+T or restart (to the start, when the
--                                tunnel is finished)
--         mine reset --to-start  back to the start instead
--         mine reset --here      turtle was put back at the start by hand
--         mine where             where it is along the tunnel: at which home,
--                                or between which two; the tunnel's homes,
--                                and what each home's chest held
--                                (it reads the saved job and position, so it
--                                works while mine runs, as a service say)
--
-- --origin gives the world cell of the start (what F3 shows for the block
-- the turtle stands in) and the compass way it faces, north, east, south or
-- west (left out, it is worked out from a Geo Scanner scan), for a run from
-- the start.  The map then knows where it is in the world (T.toWorld,
-- T.toLocal), for claude and the other programs.  GPS overrides it, with a
-- warning, where they disagree.
--
-- With a wireless modem on the turtle (or in its inventory: it's swapped
-- in for the check) and GPS hosts in range, its saved
-- position is checked against GPS when it starts and at `reset`: put
-- right if it's up to 16 blocks off, found if it was lost; farther off
-- (carried away, or another dimension) it stops and says where GPS
-- puts it.  The first check sets the world origin, if there's none
-- (`help turtlelib`; sysctl turtle.gps=false turns it off).
--
-- A tunnel saved before a re-zero that moved the start (another program
-- started away from home, T.clearPos) is in the old frame: --resume, haul
-- and reset refuse it, say why and mark it stale; a fresh tunnel replaces it.
--
-- width  = blocks to the RIGHT of the turtle (negative = to the LEFT)
-- height = blocks UP from the turtle (negative = DOWN)
-- length = blocks the tunnel runs ahead; leave it out to keep going until
--          the turtle can't (the start's chest full, bedrock)
--
-- With no size, it digs the one in the settings: 3x3, 32 long unless
-- changed (`sysctl mine.width=5`, `sysctl mine.length=0` for no end; also
-- mine.height, mine.spacing, mine.lights).  A size given here is saved
-- there, so the next `mine` (or the autostart) digs the same.
--
-- Asked for again from the same start (`mine 10 10 --new`, or the
-- settings' tunnel), a tunnel of the same width and height is carried on
-- from its last home, as `--resume` does, keeping its own spacing: the
-- part dug already is gone over, not dug again.  A finished tunnel is
-- carried on when the length asked for now is longer (or has no end).
--
-- It keeps going rather than stopping (each a setting):
--  * A home's chest that fills grows into a double chest: a second chest
--    put beside it joins it (only from chests to spare beyond the next
--    home's two).  When a haul empties a grown valuables chest, its second
--    chest is picked up again, so homes use as few chests as they can; and
--    leaving a home (or passing it on a walk back with room aboard), a
--    grown valuables chest whose stacks fit in one chest is tidied into
--    the home's own half and its second chest taken along.
--  * A home's valuables chest full with nothing to grow it: the turtle
--    hauls every home's valuables to the start (as many trips as it
--    takes), goes straight back out and carries on (`sysctl
--    mine.haul=false` stops instead).  Only the start's chest being full
--    stops it.  `sysctl mine.haulEvery=N` hauls after every N homes too:
--    one load (what doesn't fit on board waits in its home for the next
--    haul), as each trip is twice the tunnel's length.  On the walk back
--    it tops up its fuel from each home's stock, a full inventory leaving
--    its cheapest stack in that home to make room.
--  * A walk longer than the tank holds (a trip out and back is twice
--    the tunnel's length, the tank 20,000): the rest of its fuel rides
--    as fuel items, burnt as the tank runs down.
--  * Valuables are packed for the haul (`sysctl mine.pack=false` doesn't):
--    with a crafting table, every nine of an ore's drop (raw copper, iron
--    and gold, redstone, lapis, diamonds, emeralds, and a modded ore's,
--    found by trying the craft once: mine.packs) are crafted into their
--    block at the newest home, where the valuables all travel to, and the
--    spare coal into coal blocks, so a walk back carries several homes'
--    worth.  Never amethyst shards: their block doesn't craft back.
--    As soon as that home holds a load of whole stacks, the load goes to
--    the start, one trip, every slot full, and the turtle comes back and
--    carries on (`sysctl mine.packLoad=false`: only when the chest is
--    full).  At the start the blocks go in the top chest as they are
--    (`sysctl mine.unpack=true` crafts them back into items first;
--    `mine.pack=fuel` packs only the coal).
--  * A bulk chest full with nothing to grow it: what doesn't fit is
--    thrown on the floor behind the home (it despawns), and the run goes
--    on.
--  * Out of chests for the next home, with a crafting table at hand: it
--    first goes back to where it found wood (see Gathering), crafts what
--    it brings into chests, and carries on (`sysctl mine.gather=false`
--    doesn't).  Not when the homes behind have chests a haul would free:
--    it hauls, and takes those (below).
--  * Out of fuel at the home it works from: it takes the fuel the homes
--    behind keep (their stocks and stashes), the nearest first, and
--    carries on; the next trip out from the start puts it back.
--  * Spurs (`sysctl mine.spurs=false` digs none): a spur is a tunnel one
--    block wide dug out of a finished segment.  Out of bulk blocks for a
--    shell in open water, it digs one three high sideways from a wall,
--    half way along the dry segment before the water, for the rock.
--    Short of fuel, with a Geo Scanner, it digs one out past what the
--    tunnel's scans saw (17 blocks), from either wall, the ceiling or the
--    floor, and from as many places along a segment as fit with no two
--    scans overlapping (nor a shaft's); it scans the cube there no scan
--    has seen, and fetches its coal (and lava, with a bucket).  Once its
--    spurs together have found less fuel than they spent, it hunts no
--    further till the tunnel is 8 segments on, in fresh rock.  Deep in the tunnel, with
--    the homes behind out of fuel, it hunts while less than 4 segments'
--    fuel is at hand.  Water met on the way out is sealed and the spur
--    given up for another place.  A spur from the ceiling leaves the
--    ground's surface whole: it stops short of grass, snow, sand or a
--    tree, and where it opens the ground's top from below (open air over
--    it, grass beside it) it puts dirt back in the hole; no ore is
--    fetched near the ground a scan shows.  With the world's y known (GPS
--    or --origin), none is dug that would end at y=60 or above.  Deep in
--    the tunnel (past
--    `mine.spurDeep`, 500 blocks) a spur for bulk blocks comes before the
--    start; nearer the start, the start gives them.  Short of fuel, it
--    takes the homes behind first, as far back as their fuel is worth the
--    walk (eight times the walk there and back), then spurs, then the homes
--    further back, then the start.
--  * Out of chests for the next home, or of fuel with none in the homes
--    behind either: it goes back to the
--    start (hauling on the way, and taking fuel from the homes it passes),
--    says what it needs (and tells the player, with mine.report), and
--    looks in the top chest every minute until it's there, then goes back
--    out and on (`sysctl mine.wait=false` stops instead).
--  * Chests come back from the tunnel behind before it asks for more.  A
--    wet store (the bulk chest wet ground puts under a home that keeps
--    none, for the filler) stays a single chest, and once the work is a
--    regular store's spacing on (about 128 blocks), a trip to the start
--    takes it back: emptied (the bulk thrown behind the home), dug, its
--    floor cell filled.  Not while it works in open water: a lake uses
--    the filler of store after store behind it.  At the wet front (open
--    water worked in its segment or the three before it), a store holding
--    bulk is taken only on the way back out, and its bulk goes on to the
--    depot (below), not thrown away.  On its way back out
--    from the start, its inventory all but empty, it also takes the
--    valuables chests the hauls have emptied (the walk back takes one
--    only with room aboard).  Out of chests, it hauls every home's
--    valuables first (on the fuel the start has: it waits for none), so
--    those chests come too and its home's chest has room to craft in, and
--    it waits at the start only if they, the start's, and what the wood
--    at its home will make still aren't two.  A craft the home's chest
--    had no room for is done at the next home, as soon as it's built.
--    (`sysctl mine.takeBack=false`: the chests stay where they are.)
--  * A finished tunnel brings its last home's supplies (chests, fuel,
--    torches, wood, the crafting table) back to the start, for the next
--    tunnel; one that stopped leaves them there for `--resume`.  Either
--    way it brings every home's valuables to the start, in as many loads
--    as it takes, while there's fuel for the trips (`sysctl
--    mine.haul=false`: one load, the rest for `mine haul`).
--
-- A spawner in the way (a dungeon's) doesn't stop it either: it's left
-- standing (never dug), lit with a torch beside each of its sides that's
-- in the tunnel and one on top, and the tunnel goes round it.  So do a
-- chest, barrel or shulker box in the way.  Only a 1x1 tunnel, with no
-- way round, stops there.
--
-- Through open water (an ocean, a lake, an aquifer, a lava lake), where
-- nearly every block is wet, it works another way: from the home, a
-- chunk at a time, it puts a shell of bulk blocks round the tunnel first
-- (on the floor, walls and ceiling where water or lava may touch them:
-- a scan says, else what it has seen), then fills the water inside in
-- and digs it out dry, the blocks coming back.  Meanwhile, when more
-- than half of the tunnel ahead is water, a bulkhead across the tunnel
-- behind the home keeps the tunnel behind it dry, and a segment that
-- ends in water gets an end cap, which the next one starts from.  It
-- needs bulk blocks for that (cobblestone, from the homes behind, then
-- the start's bottom chest).  At the wet front the home it works from is
-- a depot: every fetch of bulk blocks for the shell takes a full load
-- (all the room but six slots), from the homes behind, a spur or the
-- start, and what the wall doesn't need waits in the home's bulk chest;
-- every walk out from the start brings the bulk the stores on the way can
-- spare and tops the home's fuel up to a leading home's (nine stacks of
-- coal's worth), and at the start that fuel counts for the way back.
-- With none in the homes it can reach, it
-- digs a spur for them (above), or goes back to the start for them, hauling the valuables, and takes them
-- from the start's bottom chest or the homes' bulk chests on the way out;
-- with none anywhere, it waits at the start for some (mine.wait; else it
-- stops).  With a Geo Scanner, the scans say where
-- that is and how much of it is water.  Without one, it counts the water
-- it digs next to, by where it is across the tunnel (a source counts
-- far more than flowing water), so that a few stray sources don't count
-- for much; once there's enough of it close together, it digs the next
-- few blocks of the tunnel's top row and sides first (they're dug
-- anyway), to see how full of water the tunnel is there.  More than
-- half, and it goes on in open water; less, and it tunnels on as ever,
-- sealing the water as it meets it.
--
-- Water coming into the tunnel from outside it (falling through a hole
-- in the ceiling, or running in through a wall) is followed out, the way
-- it flows (up a falling column, then along to stronger water), to its
-- source, which is filled, so it stops for good.  It goes only through
-- the water (no digging), never into a protected area, and no more than
-- 16 blocks out, and comes back the way it went.  Where that doesn't
-- stop it (a body of water, more than one source) or can't be done,
-- water falling in through the ceiling is caught right over the hole in
-- a bowl of bulk blocks: four sides (and a rim on them, where it's open
-- round them), the hole filled as its bottom.  The water lands in it and
-- stays there (water never overflows: it only runs down).  Falling
-- columns side by side get one trough round them all.  Water it can't
-- trace that runs in through a wall, a source, and lava are sealed where
-- they come in, as before.
--
-- The turtle's own column and row are part of the tunnel: it stands in
-- the mouth at one bottom (or top, for negative heights) corner, and the
-- tunnel starts with the block in front of it.  `mine 3 3 32` digs a 3x3
-- tunnel 32 long, up and to the right of the turtle.
--
-- Placement: put the turtle where the tunnel's corner should start,
-- facing along it.  Put a chest directly ABOVE the start for valuables and
-- one directly BELOW it for bulk (stone, cobblestone, deepslate, dirt,
-- gravel, sand...; magma blocks and mossy cobblestone are rare, so they
-- count as valuables).  Stock the top chest with fuel and with CHESTS: the
-- turtle builds a new home out of two of them every `spacing` blocks.
-- Torches in it too, and it lights the tunnel (unless --no-lights).  And a
-- crafting table, so it can craft more chests and torches from wood it
-- finds (see Crafting below).  And an empty bucket, so it burns the lava
-- it meets for fuel (see Lava below).
--
-- How it works:
--  * Homes: the tunnel is dug a segment at a time.  At the end of each
--    segment the turtle builds a home there: a chest set into the wall
--    beside its start column (valuables and supplies; it grows into a
--    double chest when it fills), and at every `mine.bulkEvery`-th home
--    (0, the default: about every 128 blocks) one under the floor (bulk;
--    over the ceiling for a downward tunnel), a store of filler for sealing
--    water and bridging.  Elsewhere the bulk it doesn't keep on board is
--    thrown away behind the home.  With `sysctl mine.bulkHaul=true` every
--    home gets a bulk chest, and the walks back bring their bulk to the
--    start and take back the bulk chests they empty (not the stores).
--    Spacing is chosen so a segment's bulk fits in its home's chest (at
--    most 64), and trips to unload or refuel only ever go back to the
--    nearest home.  Short of room, the bulk it carries over what it keeps
--    for sealing is thrown away where it stands when its home would throw
--    it away too (no bulk chest there, or a full one), and always outside
--    the tunnel (a vein, a fetch, a shaft): a trip home is for valuables
--    (`sysctl mine.dump=false` carries it home, and so does the bulk
--    haul mode, which wants it at the start).
--  * Supplies move forward: building a home, the turtle carries the spare
--    chests, the fuel, the torches, all the wood it has mined (logs,
--    planks, sticks) and the crafting table from the old home to the new
--    one, as many trips as it takes.  Bulk stays near where it was mined
--    (bulk only ever goes in bulk chests, or is thrown away where there's
--    none): walking back, it leaves the bulk it carries at each bulk chest
--    it passes, keeping a stack of filler for water on the way until home
--    1, so none reaches the start (but in the bulk haul mode); bulk found
--    in a valuables chest goes down into the bulk chest.
--    Valuables go forward too, to be packed and hauled from the newest
--    home's chest (see Packing; this replaces "valuables stay in their
--    home's chest until the end", which still holds with `sysctl
--    mine.pack=false`, packing only the coal, or no crafting table: they
--    then stay in their home's chest until a haul).  It
--    checks each chest it places is really there: in a mineshaft, a
--    minecart standing where a chest goes is broken and picked up first.
--  * Packing: a walk back to the start costs twice the tunnel's length,
--    so at the home's valuables chest, with the crafting table, it crafts
--    every nine raw copper, raw iron, raw gold, redstone, lapis, diamonds
--    or emeralds into their block (when the chest is filling, and on
--    leaving the home), and the spare coal into coal blocks, all but a
--    loose stack (a coal block is fuel as it is, 800 against its nine
--    coal's 720).  It works at a chest of its own, put down over the home
--    for the moment to hold its inventory, and taken back.  Building a new
--    home, it carries the valuables forward to it with the supplies, so
--    they are all in one chest, whole stacks of blocks, and the homes
--    behind hold their fuel stock and nothing else: their chests come
--    along on the next walk out from the start, for the homes ahead.
--    Leaving a home whose chest holds as many whole stacks of valuables
--    as a load has slots, it takes that load to the start first: the
--    whole stacks only, the most valuable first, so every slot of the
--    trip is a full one, and what is left of each kind waits for the rest
--    of its stack.  For the trip the torches and fuel it carries, the Geo
--    Scanner and the bucket stay in the home's chest, and are taken again
--    when it is back.  (`sysctl mine.packLoad=false`: no such trips.)  When
--    the chest is full all the same, it hauls a load, part stacks too.
--    One slot of a load is kept for the coal blocks to spare, while there
--    are any (over the leading home's nine stacks' worth, or over the
--    stock of a home behind) and the start's chest has room: they come to
--    the start on these walks, and the homes they leave give their chests
--    back.  Going back out, it takes no fuel from the start that the
--    tunnel holds already (in its working home's chest, and to spare
--    behind it), so the spare coal gathers at the start; and at a finish
--    it fills the tank at the last home before it takes the supplies (with
--    every slot full of them, no fuel comes out of a chest on the way).
--    At the start the blocks go in the top chest as blocks, for a sorting
--    system or smelters to unpack (ADR-0032 D6).  With `sysctl
--    mine.unpack=true` they are crafted back into items first, at a
--    chest put down in the tunnel's first block for it and taken back (the
--    crafting table comes along from the home; a chest stays in the
--    start's top chest for the next time, and builds a home when there is
--    no other).  It unpacks only into room the top chest has, keeping a
--    slot free there for each stack of blocks still to do; a top chest
--    that is filling is given five minutes to empty, then the rest goes in
--    as blocks.
--    `mine.pack=fuel` packs only the coal; `mine.pack=false` nothing.
--    Without a crafting table nothing is packed (it says so once), and the
--    valuables stay in their homes.  If the computer goes down in the
--    middle of a craft, the chest it worked at is left standing with the
--    inventory in it, the crafting table on and the pickaxe in the chest
--    it crafted from: `mine reset` and `mine --resume` take all that back
--    first.
--  * Crafting: at the newest home, when it has fewer chests than two more
--    homes take, or fewer torches than two segments do, it crafts its wood
--    into as many chests as it can, keeping back planks for the torches
--    those homes' segments need, and crafts the torches from coal it can
--    spare.  The wood for the sticks of eight homes' torches is kept from
--    the chests too, but for the two chests the next home takes when the
--    tunnel behind has none to give.  It swaps the crafting table in for the pickaxe to craft, and
--    empties its inventory into the home's chests for it (a turtle crafts
--    from its inventory); then everything goes back.  No table: it says
--    so, and stops when it's out of chests.
--  * Seeking wood: with a crafting table (on board, equipped, or in its
--    working home), while the wood and chests at its working home and on
--    board would build fewer than WOOD_HOMES (8) more homes (or, with
--    chests enough, there's no wood for those homes' torches), it treats
--    logs and planks (mineshafts) like coal: one it touches is followed
--    to the end of its run, and with a Geo Scanner one a scan shows is
--    fetched from anywhere in the scan.  It notes what its working home
--    holds each time it's there.
--  * Gathering: it notes the wood (logs, planks) and rails it sees
--    outside the tunnel, and the openings past its walls, segment by
--    segment (mine.finds).  Out of chests, or with `mine gather`, it goes
--    back to the nearest places where it saw wood or rails, the signs of a
--    mineshaft (three at most; an opening alone is as often a cave), out
--    from the tunnel to the find, and gathers there, spending up to 400
--    fuel at each and going no further than 24 blocks from it: it walks
--    the mineshaft's open cells, up first and down last, so along the tops
--    of its corridors, looking round each and digging the wood it sees
--    (and a rail or cobweb in its way).  With a Geo Scanner, once the walk
--    finds nothing more, a scan (two at most) shows it wood the walk
--    couldn't see, and it tunnels to the nearest and walks on from there.
--    It comes back the way it went, and stops once there's wood for 8
--    homes' chests.
--  * The ledger: what each home's valuables chest held when it last read
--    it (mine.ledger; `mine where` lists it), so the walks out and back
--    pass a home without turning to its chest when there's nothing there
--    for them (`sysctl mine.ledger=false` reads every chest).  On the walk
--    back, a home's valuables chest that's left with nothing but its fuel
--    stock is taken back (not the working home's or the last home's): the
--    fuel comes aboard, the wall is filled, and the chest goes to the start
--    to build homes with (`sysctl mine.takeBack=false` leaves them).  A trip
--    that wants the chest there again puts one back from the chests it
--    carries.
--  * Stopping: the start's chest full, a home chest missing, or something
--    it can't dig through (and, with mine.wait or mine.haul off, out of
--    chests or fuel, or a home's valuables chest full).  Then (or once
--    the tunnel is as long as asked) it
--    walks back to the start, collecting the valuables from every home on
--    the way, the most valuable first when it can't carry them all, and
--    leaves them in the top chest at the start; then out again for the
--    rest, the furthest home first, till the homes are empty (with
--    mine.haul, and fuel for the trips: the homes', then the start's top
--    chest; what stays, it says).  Supplies stay in the last
--    home, so `mine --resume` can carry on from there (bringing any new
--    chests from the start's top chest with it, and of its fuel only what
--    it needs: the tank filled for the trip out and back, and a segment's
--    work carried for each home the chests on board will build).  Resumed from an earlier home (after `mine reset --home
--    N`, or a restart on the way out), it walks out the same way; without
--    the fuel to get out to the last home and back, it goes back to the
--    start for it first (mine.wait: waiting there if there's none).  On that walk out, in one go, it keeps the valuables it carries
--    on board, takes what's useful from each home it passes (fuel,
--    torches, chests, wood, the crafting table, as much as fits: the rest
--    stays there; and bulk blocks, for sealing water and filling holes),
--    and goes over each segment on the way, in one straight walk along
--    the middle of its floor (water getting in anywhere ends up on the
--    floor and spreads across it to there), filling any hole under it.
--    Only where it meets water does it stop to work: it follows the water
--    to where it gets in and seals that (water coming from the segment
--    after is left to that one, gone over next, rather than chased, or
--    the segment walked again for it), then goes over the stretch round
--    it along the floor by the lit wall, putting back any torch the water
--    washed off (one that's there, a wall torch as the game calls it once
--    hung, is left alone); where the floor there has a hole, or a patch
--    (cobblestone: a hole filled before, a bridge), it goes along the
--    other columns' floor there too and fills what's open.  Torches in
--    the dry part aren't looked at;
--    at each home it moves any bulk in the valuables chest down into the
--    bulk chest.  It stops to work only where water gets in (trips then
--    for bulk blocks or fuel go to the home ahead).
--  * Fuel: the tank always keeps enough to get back to the start; the
--    turtle refuels from each home's chest, and coal it mines lands there.
--    Going back to the start to haul or for supplies, it tops up from the
--    homes it passes (their fuel stock too) for the trip back out, and
--    only asks for fuel at the start when the tunnel has none left.  The
--    stock it took is put back on the way out, from the start's top chest.
--    Short of fuel at its working home, it goes back along the tunnel for
--    the homes' fuel (by the ledger: only as far as pays for the walk) and
--    not to the start, which is last.
--    It only burns coal, charcoal and the like, never wood or chests.
--  * Coal to spare (ADR-0031, the owner): moving on, it takes at most 9
--    stacks of coal's worth of fuel forward to the new home; the rest
--    stays behind.  Every home about every 128 blocks is a fuel stash,
--    kept at 64 coal's worth: topped up on the way out from the start,
--    never taken back.  Walking back, it brings the fuel over what each
--    home keeps (its stock, a stash's 64, the leading home's 9 stacks) to
--    the start's chest, in the room the valuables leave: while that chest
--    has room (20 slots free when the turtle last unloaded there).  With
--    less, the fuel to spare stays in the homes, so coal nothing takes out
--    of the start's chest never fills it and stops the run.
--  * Mineshafts: rails in the tunnel, its walls or floor are dug out (and
--    the wall or floor filled), and minecarts in its way broken; both are
--    valuables, brought back to the start.
--  * Lanes: each segment is mined in lanes running along it, digging the
--    rows above and below each lane as it goes.  With a Geo Scanner, as few
--    lanes as cover the rows (rows 1, 4, 7...: a 6x6 in two a column), the
--    walls, floor and ceiling left to the scans once the segment is dug;
--    where a torch is due it steps down into the floor row to put it in.
--    Without one, every third row plus the top and bottom ones (it looks at
--    the floor and ceiling from those as it goes), and one per row in the
--    two side columns, so it can turn to look at every wall block from
--    beside it.  The lanes go a row at a time, the floor's first and the
--    ceiling's last, across the columns and back (about 5% fewer moves than
--    a column at a time; water through the ceiling comes in last).
--    `sysctl mine.bottomUp=false` digs a column at a time, as before 0.68.
--    A segment stopped part way carries on in the order it was begun in.
--  * Geo Scanner (Advanced Peripherals): put one in the start's top chest
--    and the turtle takes it along and uses it instead of looking at the
--    walls.  It digs a segment out first (fewer lanes, no turning to the
--    walls), then surveys it: it swaps the scanner in for its pickaxe (a
--    chunk controller on the other side stays put), scans (radius 8, no
--    fuel) from spots that cover the segment's walls, floor and ceiling
--    (the tunnel's middle when it's no more than 9 across and up; spots
--    round its sides, at its corners, when it's wider or taller, so they
--    see less of the dug-out air and more of the rock past the walls: a
--    10x10 scans from its four corners), and swaps back.  Then it seals the lava, water and
--    waterlogged or thin blocks the scans show in the walls, looks by hand
--    at any wall block no scan covered, and tunnels out to the ore they
--    found, anywhere in the scan, and follows each vein to its end.
--    Short of room between two finds, it steps back to the tunnel (or the
--    shaft) first and makes its trip home from there, so the way out to
--    them isn't walked back and out again after (`sysctl
--    mine.windBack=false`: the trip from where it stands).  Of
--    each kind of ore but coal it fetches at most `mine.quota` (1) times
--    the coal ore it has dug, plus 16, so the common ores don't eat the
--    fuel and the rare ones are still taken; ore in the walls themselves
--    is dug whatever the quota (`sysctl mine.quota=0` fetches every ore).
--    The counts are kept in mine.quota, for a resume.
--    If water got in while it dug, it walks the floor after, as on a
--    resume, for any still getting in.  Low on fuel, it scans as it digs
--    and fetches the coal first.  See the Geo Scanner section for how it
--    lines the scan's world directions up with the tunnel.  What a scan
--    sees also goes in the map (T.map, kept on the disk, so later runs,
--    `--resume` and the other programs know what has been seen); `sysctl
--    mine.map=false` leaves it out.  A scan whose directions mine had to
--    work out from the dug tunnel (an older scanner without right, up and
--    forward) is not kept.
--  * Shafts (ADR-0030): with a Geo Scanner and `sysctl mine.shaft=N`, once
--    a segment is dug the turtle digs a shaft N blocks down from it (in the
--    far wall's bottom lane, half way along: clear of the homes' chests),
--    for the ore that's commoner deep: diamond, redstone, gold, lapis.
--    Bedrock ends it sooner.  It scans every 17 blocks on the way down and
--    at the bottom, fetches the ore the scans show (on the quota, as from
--    the tunnel), and fills the shaft's top again.  A trip from the shaft
--    goes up it first.  From a tunnel at y=40, N=99 reaches y=-59, just
--    above bedrock.  0 (the default): no shafts.  After a reboot in a
--    shaft, `mine reset` climbs out of it to the last home, as from a vein.
--    With a bucket on board, the lava the shaft's scans show round it (a
--    lake down by bedrock) fills the tank, before the fetch and after it:
--    it goes to the nearest, takes up each source beside it, steps into
--    what it emptied for the next, and plugs the way behind it as it comes
--    back (`sysctl mine.lava=false`: only the lava its way touches).
--  * Veins: an ore it touches (anything tagged as an ore, *_ore blocks,
--    ancient debris) is mined along with its whole vein: the turtle
--    follows it block by block, looking all round each one, up to
--    VEIN_REACH blocks out from the tunnel, never back past the start.
--  * Lava and water touching the tunnel or a vein are sealed with a bulk
--    block, and so is anything that lets them through: waterlogged blocks
--    (glow lichen, dripstone... with water in them, which look like blocks
--    but are water sources), water plants, and thin things that aren't
--    solid (lichen, vines, grass) in the walls, floor or ceiling: those are
--    dug out first.  The bulk comes from the inventory (it keeps a stack
--    for this).  With an empty bucket on board (it takes one from the
--    start's top chest and keeps it), a lava source is taken up and
--    burned first, 1000 fuel each, when the tank has room for it: inside
--    the tunnel that's all it takes, and in a wall the hole it leaves is
--    filled as any other.  Flowing lava can't be taken up: it's sealed.
--    Turtles take
--    no harm from lava, but lava burns any item that falls in it and
--    makes the tunnel deadly for players.  Lava or water inside the
--    tunnel is dried out (see dry): filled and dug out, and if it comes
--    back, what feeds it is sealed first.
--  * Floor: the turtle doesn't need one, but a player does.  Every block
--    under the tunnel's bottom row that's a hole (a crevasse, a cave, where
--    floor ore was), a fluid, or something not to stand on (grass, snow,
--    cobwebs, dripstone) is filled with a bulk block; a crevasse across the
--    tunnel gets a bridge.  The turtle tops its stack of bulk up from each
--    home's bulk chest, and fetches more if it runs out mid-crevasse:
--    from the homes behind, when a cavern has left its own home's chest
--    without any.
--  * Lighting: with torches, it keeps every floor block of the tunnel at
--    block light 2 or more (mobs spawn at 0, since 1.18), using as few as
--    that takes: one in a niche dug into the wall one row up from the
--    floor (out of the way of water running along the floor; at floor
--    level in a tunnel 1 high) every 17 blocks or so for a 3-wide tunnel
--    (fewer the narrower), on both walls when it's wider than 8 (wider
--    than about 22, the middle of the floor can't be kept at 2: it says
--    so).  In the niche the torch is out of the tunnel's way; a niche that opens into a cave gets a bulk block under
--    it to stand the torch on.  A scan's fetch or a vein can still go
--    through a niche, or dig the block a torch rests on: it notes that and
--    puts the torch back afterwards (after the fetch, and at the end of
--    the segment).  With water beside it (above, along or across the
--    tunnel), it leaves the torch out, since the water would flow in and
--    wash it away once the turtle moved on, and puts it in at the end of
--    the segment, or the next, once the water's seen to.  Torches are
--    supplies: they move forward with the homes, and it keeps up to 64 on
--    board.  Lighting is optional: with no torches it just keeps mining,
--    and --no-lights turns it off (torches are then just valuables).
--  * Never digs chests, barrels, shulker boxes, spawners or ComputerCraft
--    blocks (other turtles, computers).  A spawner, chest, barrel or
--    shulker box in the tunnel is left standing and the tunnel goes round
--    it (a dungeon's spawner and its chests, say).  A spawner gets a torch
--    beside each of its sides that opens into the tunnel and one on top, so
--    no mobs come from it; a torch that would wall the tunnel off is left
--    out, and a 1x1 tunnel, with no way round, stops there.  What it left
--    standing, and those torches, are kept (mine.blocked), so later trips
--    and runs go round them too.  A ComputerCraft block in the way still
--    stops it.  While it runs, the chests of the
--    start and of every home are also protected areas (T.protect, named
--    "mine home K chest" and "mine home K bulk"), so no other program on the
--    turtle digs them either; they are let go of when it ends, however it
--    ends (`sysctl mine.protect=false` protects nothing).
--  * Telling the player: with `sysctl mine.report=true`, mine tells the
--    player named in turtle.player (`sysctl turtle.player=<name>`), or
--    everyone in the chat when none is, through a chat box when it ends
--    or stops and why, with where the
--    turtle is and its fuel (T.report).  A chat box in the start's top chest
--    is taken out for the telling and put back; one on board is put on for
--    the moment, beside a chunk controller.
--  * Position is saved after every move, so `mine reset` can bring it to
--    its last home (`--home N`: home N; `--to-start`: the start) after a Ctrl+T or a server
--    restart, checking the home's chests are there when it arrives.  It runs under T.run, so a
--    Ctrl+T in the middle of a move or turn waits for it to be saved.
--    `mine reset` checks the heading against the tunnel first, and stops
--    if the way back digs through far more rock than it should.

-- What this file defines at the top level goes in a table of its own,
-- not in local variables: CC's Lua counts every local still in scope in
-- the enclosing functions against the 200 a function may have, and a
-- program this size runs out.  Names read as before; anything not
-- defined here comes from the shell's environment and _G.
local _ENV = setmetatable({}, { __index = _ENV })

package.path = (ccnix and ccnix.lib or "") .. package.path    -- (ccnix's turtlelib, the updates' first)
T = require("turtlelib")
scan = require("scan")
text = require("text")
fileio = require("fileio")
tables = require("tables")
convert = require("convert")

PROGRESS_FILE = T.dataPath("mine.seg")
GROWN_FILE = T.dataPath("mine.grown")
GROW_CHEST = "minecraft:chest"   -- (only a chest joins another into a double chest)
CHEST_SLOTS = 27
VEIN_REACH = 4       -- how far a vein is followed out from the tunnel
SCAN_RADIUS = 8      -- Geo Scanner radius (free of fuel up to 8)
SCAN_REACH = 6       -- with a scanner: how far out from the tunnel ore is fetched
ROOM = 2             -- empty slots wanted before each dig
TRIP_ROOM = ROOM + 1 -- and before setting off for a fetch's next deposit (see fetchTargets)
UNLOAD_ROOM = ROOM + 4   -- empty slots an unload leaves: bulk blocks kept aboard give way
FILLER_KEEP = 64     -- bulk blocks kept on board for sealing...
FILLER_KEEP_WET = 192 -- ...once it has run out drying out water
FUEL_KEEP = 32       -- fuel items carried, so it tops up on the way instead of going home
FUEL_STOCK = 8       -- fuel items left in each home when moving on: a stock along the tunnel
STASH_FUEL = 64      -- (ADR-0031) fuel items a stash home keeps instead (every bulkEvery()-th home)
LEAD_FUEL = 9 * 64 * 80  -- (ADR-0031) the most fuel taken forward to the leading home: 9 stacks of coal's worth
FUEL_WORK = 100      -- fuel for some work after a trip back out
MAX_SPACING = 64     -- most blocks between homes

--------------------------------------------------------------------------
-- Arguments
--------------------------------------------------------------------------
-- The compass ways --origin may name the start's facing (T.setOrigin takes these).
FACINGS = { north = true, east = true, south = true, west = true, n = true, e = true, s = true, w = true }

-- --origin x,y,z[,facing]: the world cell of the start and the way it faces.
-- { x, y, z, facing } (facing nil if left out), or nil and why.
function parseOrigin(arg)
    local parts = text.split(arg, ",")
    local x, y, z = convert.toInteger(parts[1] or ""), convert.toInteger(parts[2] or ""), convert.toInteger(parts[3] or "")
    if not (x and y and z and (#parts == 3 or #parts == 4)) then
        return nil, "--origin wants x,y,z or x,y,z,facing (the world cell of the start; whole numbers)"
    end
    local facing = parts[4] and parts[4]:lower()
    if facing and not FACINGS[facing] then
        return nil, "--origin's facing is north, east, south or west"
    end
    return { x = x, y = y, z = z, facing = facing }
end

-- (T.options: a negative size, -3, is a size, not an option)
opts, args = T.options({ ... }, { here = true, resume = true, new = true, ["no-lights"] = true,
    spacing = "=", home = "=", ["to-start"] = true, origin = "=", supplies = true, at = "=" })
if not opts then
    print("mine: " .. args)
    args, badOption = {}, true                  -- (the usage, below)
    opts = {}
end
-- `mine gather --at x,y,z`: a world cell to gather from (ADR-0028)
if opts.at then
    atArg, atWhy = parseOrigin(opts.at)
    if not atArg then
        print("mine: --at: " .. atWhy)
        badOption = true
    end
end
if opts.origin then
    originArg, originWhy = parseOrigin(opts.origin)
    if not originArg then
        print("mine: " .. originWhy)
        badOption = true
    end
end
forceHere, resume, fresh, toStart = opts.here == true, opts.resume == true, opts.new == true, opts["to-start"] == true
lights = not opts["no-lights"]
    and T.setting("mine.lights", true, "Light mined tunnels with torches in wall niches")
reportEnd = T.setting("mine.report", false, "Tell the player (turtle.player, through a chat box) when mine ends or stops")
guardHomes = T.setting("mine.protect", true, "Protect mine's home chests (T.protect) while it runs, so no other program digs them")
keepMap = T.setting("mine.map", true, "Keep mine's Geo Scanner scans in the map (T.map), so later runs know what they saw")
haulWhenFull = false ~= T.setting("mine.haul", true, "A home's valuables chest full: haul them all to the start and carry on (false: stop)")
haulEvery = tonumber(T.setting("mine.haulEvery", 0, "Haul the valuables to the start after every N homes built (0: only when a chest is full)")) or 0
waitSupplies = false ~= T.setting("mine.wait", true, "Out of chests or fuel: wait at the start for more, looking every minute (false: stop)")
useLedger = false ~= T.setting("mine.ledger", true, "Pass a home without reading its chest when mine's ledger says there's nothing there for it (false: read every chest)")
takeBackOn = false ~= T.setting("mine.takeBack", true, "On the walk back, take back the valuables chest of a home left with nothing but its fuel stock (not the last home's)")
gatherOn = false ~= T.setting("mine.gather", true, "Out of chests: gather wood from the places it found some, and craft chests, before waiting at the start")
-- (ADR-0029)
QUOTA_RATIO = tonumber(T.setting("mine.quota", 1, "Of each kind of ore but coal, fetch at most this many times the coal ore found (0: fetch every ore)")) or 1
bulkEveryArg = tonumber(T.setting("mine.bulkEvery", 0, "A bulk chest at every Nth home, for filler (0: about every 128 blocks); the excess bulk is thrown away")) or 0
bottomUp = T.setting("mine.bottomUp", true, "Dig a segment a row at a time, the floor first and the ceiling last (false: a column at a time)") ~= false
-- (ADR-0035 D1)
storeWindow = tonumber(T.setting("mine.storeWindow", 8, "Keep the bulk stores and fuel stashes only this many store spacings (about 128 blocks each) behind the furthest home: walks take the ones further back in, fuel to the tank and on, the chests with them (0: keep them all)")) or 8
bulkHaul = true == T.setting("mine.bulkHaul", false, "Keep a bulk chest at every home, and haul bulk back to the start on the walks back, with the emptied chests")
SHAFT_DEPTH = tonumber(T.setting("mine.shaft", 0, "With a Geo Scanner: a shaft this many blocks down from each segment (to bedrock at most), scanned on the way for the ore that's commoner deep (0: none)")) or 0
dumpOn = false ~= T.setting("mine.dump", true, "Short of room, throw the bulk it carries away where it stands when its home would throw it away too (outside the tunnel: always), rather than go home with it")
-- (ADR-0035 D2)
homeRunOn = false ~= T.setting("mine.homeRun", true, "Before each new segment, the fuel it can reach must cover bringing every standing chest's goods and the chests home to the start; short, it finds more first (false: only the way to the start counts)")
HOME_RUN_ROOM = tonumber(T.setting("mine.homeRunRoom", 12, "Slots a load home is reckoned to fill, for the fuel to bring everything home (a guess: 16 less the scanner, the bucket, the filler and a slot to work in)")) or 12
wellsOn = false ~= T.setting("mine.wells", true, "With a bucket: a shaft whose scans saw more lava than the tank had room for is a well, and a walk that passes it with room in the tank fills up there")
lavaOn = false ~= T.setting("mine.lava", true, "With a bucket, from a shaft: fill the tank from the lava the shaft's scans show round it")
spursOn = false ~= T.setting("mine.spurs", true, "Dig sideways spurs out of the tunnel for bulk blocks (short of them in open water) and, with a Geo Scanner, for fuel")
spurDeep = tonumber(T.setting("mine.spurDeep", 500, "Past this many blocks from the start, a spur for bulk blocks comes before the walk to the start")) or 500
-- Packing: "fuel" packs the spare coal only
packArg = T.setting("mine.pack", true, "Craft valuables and spare coal into blocks of nine at the homes for the haul, and back into items at the start (false: carry them as dug; fuel: only the coal)")
packOn, packValuables = packArg ~= false, packArg == true
packLoad = false ~= T.setting("mine.packLoad", true, "With mine.pack: haul a load to the start as soon as the newest home's chest holds a full one of whole stacks (false: only when the chest is full)")
unpackOn = true == T.setting("mine.unpack", false, "At the start, craft the blocks a haul brings back into items before they go in the top chest (false: the blocks go in as blocks, for a sorting system or smelters to unpack)")
windBack = false ~= T.setting("mine.windBack", true, "Fetching ore, short of room between two finds: step back to the tunnel or the shaft first and make the trip home from there (false: from where it stands, the way out walked back and out again)")
spacingArg, homeArg = opts.spacing and tonumber(opts.spacing), opts.home and tonumber(opts.home)
doReset = args[1] == "reset"
doHaul = args[1] == "haul"
doWhere = args[1] == "where"
doGather = args[1] == "gather"
WIDTH, HEIGHT, LENGTH = tonumber(args[1]), tonumber(args[2]), tonumber(args[3])
SET = {
    width = T.setting("mine.width", 3, "Tunnel width for mine: + right, - left"),
    height = T.setting("mine.height", 3, "Tunnel height for mine: + up, - down"),
    length = T.setting("mine.length", 32, "Tunnel length for mine; 0 = until it can't go on"),
    spacing = T.setting("mine.spacing", 0, "Blocks between mine's homes; 0 = chosen from the size"),
}
if not (doReset or doHaul or doWhere or doGather) and args[1] == nil then
    -- no size given: the settings' tunnel
    WIDTH, HEIGHT = SET.width, SET.height
    LENGTH = SET.length ~= 0 and SET.length or nil
    if not spacingArg and SET.spacing ~= 0 then spacingArg = SET.spacing end
elseif not (doReset or doHaul or doWhere or doGather or resume) and WIDTH and HEIGHT then
    local keep = { ["mine.width"] = WIDTH, ["mine.height"] = HEIGHT, ["mine.length"] = LENGTH or 0 }
    if spacingArg then keep["mine.spacing"] = spacingArg end
    savedSize = keep                   -- saved once the size is checked
end

function usage()
    print("Usage: mine [<width> <height> [length]] [--spacing N] [--no-lights] [--here] [--origin x,y,z[,facing]]")
    print("       mine --resume | mine haul [--supplies] | mine gather [--at x,y,z] | mine where | mine reset [--home N | --to-start | --here]")
    print("width: + right / - left; height: + up / - down;")
    print("no length: dig until out of chests, fuel or room")
end
if badOption or not (doReset or resume or doHaul or doWhere or doGather) and (not (WIDTH and HEIGHT) or WIDTH == 0 or HEIGHT == 0
        or (args[3] and not (LENGTH and LENGTH >= 1))) then
    usage()
    return
end
if savedSize then T.saveSettings(savedSize) end

--------------------------------------------------------------------------
-- Blocks and items
--------------------------------------------------------------------------
LAVA, WATER = "minecraft:lava", "minecraft:water"
FLUID = { [LAVA] = true, [WATER] = true }
ORE_EXTRA = { ["minecraft:ancient_debris"] = true }

function isOre(data)
    if text.endsWith(data.name, "_ore") or ORE_EXTRA[data.name] then return true end
    for tag in pairs(data.tags or {}) do
        if tag == "c:ores" or tag == "forge:ores" or text.endsWith(tag, "_ores") then return true end
    end
    return false
end

-- Blocks never to dig: storage, spawners and ComputerCraft blocks.
function protected(name) return T.neverDig(name) end

-- Bulk items go in a home's bulk chest; everything else is a valuable.
BULK = {}
for _, n in ipairs({ "cobblestone", "cobbled_deepslate", "stone", "deepslate", "dirt",
        "coarse_dirt", "rooted_dirt", "gravel", "sand", "red_sand", "sandstone",
        "red_sandstone", "andesite", "diorite", "granite", "tuff", "calcite",
        "dripstone_block", "pointed_dripstone", "netherrack", "blackstone", "basalt",
        "smooth_basalt", "soul_sand", "soul_soil", "end_stone", "flint", "mud",
        "clay", "clay_ball", "moss_block", "terracotta" }) do                     -- (clay dug gives clay balls)
    BULK["minecraft:" .. n] = true
end
-- Rare enough to bring home, whatever their tags say (the owner): mossy cobblestone is one of the c:cobblestones.
RARE = { ["minecraft:magma_block"] = true, ["minecraft:mossy_cobblestone"] = true }
BULK_TAGS = {
    ["c:stones"] = true, ["forge:stone"] = true, ["c:cobblestones"] = true,
    ["forge:cobblestone"] = true, ["minecraft:stone_tool_materials"] = true,
    ["minecraft:stone_crafting_materials"] = true, ["minecraft:dirt"] = true,
    ["c:gravels"] = true, ["forge:gravel"] = true, ["c:sands"] = true,
    ["forge:sand"] = true, ["minecraft:sand"] = true,
}
function isBulk(it)
    if RARE[it.name] then return false end
    if BULK[it.name] then return true end
    for tag in pairs(it.tags or {}) do
        if BULK_TAGS[tag] then return true end
    end
    return false
end

-- Bulk blocks that can seal lava and water (solid, and they don't fall).
-- What a hole in the floor is filled with that doesn't come out of the
-- ground as it is: a floor block of one of these is a hole filled before.
PATCH = { ["minecraft:cobblestone"] = true, ["minecraft:cobbled_deepslate"] = true }
FILLER = {}
for _, n in ipairs({ "cobblestone", "cobbled_deepslate", "netherrack", "dirt", "andesite",
        "diorite", "granite", "tuff", "calcite", "blackstone", "basalt", "end_stone",
        "stone", "deepslate", "dripstone_block", "smooth_basalt", "sandstone",
        "red_sandstone", "terracotta", "clay", "moss_block", "coarse_dirt", "rooted_dirt" }) do
    FILLER["minecraft:" .. n] = true
end

-- Blocks a player can't stand on (or shouldn't): a floor of these is
-- dug out and filled like a hole.
SOFT = {}
for _, n in ipairs({ "short_grass", "grass", "tall_grass", "fern", "large_fern", "dead_bush",
        "vine", "glow_lichen", "snow", "moss_carpet", "sculk_vein", "cobweb",
        "pointed_dripstone", "hanging_roots", "cave_vines", "cave_vines_plant",
        "spore_blossom", "small_dripleaf", "big_dripleaf", "big_dripleaf_stem", "sea_pickle",
        "seagrass", "tall_seagrass", "kelp", "kelp_plant",
        -- a mineshaft's rails in the walls or floor: taken (they're
        -- valuables) and the block filled
        "rail", "powered_rail", "detector_rail", "activator_rail" }) do
    SOFT["minecraft:" .. n] = true
end
-- Water plants: water blocks with something growing in them.
WATER_PLANTS = {}
for _, n in ipairs({ "seagrass", "tall_seagrass", "kelp", "kelp_plant", "bubble_column" }) do
    WATER_PLANTS["minecraft:" .. n] = true
end

-- Thin or soft things (glow lichen, vines, grass, dripstone...): not solid,
-- so in the tunnel's walls, floor or ceiling they're replaced with bulk.
function soft(data)
    return SOFT[data.name] or (data.tags and data.tags["minecraft:replaceable"]) or false
end

-- Holding water without being water: a waterlogged block (glow lichen,
-- dripstone, roots... with water in it: as good as a water source, but it
-- doesn't look like one) or a water plant.
function waterIn(data)
    return WATER_PLANTS[data.name] or (data.state and data.state.waterlogged == true) or false
end

-- Supplies: what homes are built from, fuel and torches, and the wood and
-- crafting table more chests and torches are crafted with (see Crafting;
-- wood is never burnt).  They travel forward to the newest home.
CHEST_ITEMS = { ["minecraft:chest"] = true, ["minecraft:barrel"] = true }
TORCHES = { ["minecraft:torch"] = true, ["minecraft:soul_torch"] = true }
-- A torch as a block: hung on a wall (as in its niche) the game calls it a
-- wall torch.  One there already is left alone.
TORCH_BLOCKS = { ["minecraft:torch"] = true, ["minecraft:wall_torch"] = true,
                 ["minecraft:soul_torch"] = true, ["minecraft:soul_wall_torch"] = true }
CRAFTING_TABLE, STICK = "minecraft:crafting_table", "minecraft:stick"
COAL = { ["minecraft:coal"] = true, ["minecraft:charcoal"] = true }   -- what torches are lit with
function isLog(name)
    return text.endsWith(name, "_log") or text.endsWith(name, "_wood") or text.endsWith(name, "_stem")
        or text.endsWith(name, "_hyphae")
end
function isPlanks(name) return text.endsWith(name, "_planks") end
function isWood(name) return isLog(name) or isPlanks(name) or name == STICK end
-- The Advanced Peripherals Geo Scanner: kept on board, never unloaded.
function isScanner(name) return text.contains(name, "geo_scanner") end
-- A turtle upgrade or computer part (a wireless modem, a chunk controller, a chat box): the turtle's own, which an
-- unload keeps aboard (T.isEssential's peripherals).  Not the geo scanner: that is the start chest's kit, and goes back.
function isUpgrade(name)
    return not isScanner(name) and (text.startsWith(name, "computercraft:") or text.startsWith(name, "advancedperipherals:"))
end
-- A bucket: kept on board (one), for taking up lava to burn (see scoop).
BUCKET, LAVA_BUCKET = "minecraft:bucket", "minecraft:lava_bucket"
function isSupply(name)
    return CHEST_ITEMS[name] or T.fuel[name] or (lights and TORCHES[name]) or isWood(name)
        or name == CRAFTING_TABLE
end

-- What's worth carrying back first when the turtle can't carry it all.
-- Anything not listed: 40 if it looks like an ore's drop, else 10.
VALUE = {
    ["minecraft:netherite_scrap"] = 100, ["minecraft:ancient_debris"] = 100,
    ["minecraft:diamond"] = 90, ["minecraft:emerald"] = 80, ["minecraft:raw_gold"] = 60,
    ["minecraft:gold_nugget"] = 30, ["minecraft:amethyst_shard"] = 35,
    ["minecraft:lapis_lazuli"] = 45, ["minecraft:raw_iron"] = 50, ["minecraft:raw_copper"] = 25,
    ["minecraft:redstone"] = 30, ["minecraft:quartz"] = 30,
    -- from mineshafts: rails dug out of the tunnel and its walls, and
    -- minecarts it breaks that are in its way
    ["minecraft:rail"] = 20, ["minecraft:powered_rail"] = 30, ["minecraft:detector_rail"] = 20,
    ["minecraft:activator_rail"] = 20, ["minecraft:minecart"] = 25, ["minecraft:chest_minecart"] = 25,
}
-- Packing (mine.pack): what is crafted into a block of nine at a home for the haul, item to block, and UNPACKS, block
-- to item, for the start.  The game's recipes, each way (turtlelib's crafting knows them).  Coal's block is fuel, a
-- supply: it is burnt as it is, and never crafted back.
PACKS = {
    ["minecraft:raw_copper"] = "minecraft:raw_copper_block", ["minecraft:raw_iron"] = "minecraft:raw_iron_block",
    ["minecraft:raw_gold"] = "minecraft:raw_gold_block", ["minecraft:redstone"] = "minecraft:redstone_block",
    ["minecraft:lapis_lazuli"] = "minecraft:lapis_block", ["minecraft:diamond"] = "minecraft:diamond_block",
    ["minecraft:emerald"] = "minecraft:emerald_block", ["minecraft:coal"] = "minecraft:coal_block",
}
UNPACKS = {}
for item, block in pairs(PACKS) do UNPACKS[block] = item end
-- (ADR-0032 D7, the owner) Every ore's drop packs 3 by 3, modded ores' too, and back: an item tagged as a raw
-- material, a gem, redstone or coal (PACK_TAGS) is tried once, nine crafted at the home's chest (T.packNine), and what
-- came of it remembered in PACKS_FILE (a line an item: its block, or "-" for none or one way).  Never amethyst shards:
-- their block is 2 by 2 and never crafts back.
PACK_TAGS = { "c:raw_materials", "c:gems", "c:dusts/redstone", "c:coal", "forge:raw_materials", "forge:gems",
              "forge:dusts/redstone", "forge:coal" }
NEVER_PACK = { ["minecraft:amethyst_shard"] = true }
PACKS_FILE = T.dataPath("mine.packs")
packTried, packWanted = {}, {}         -- item -> its block, or false; item -> true: to be tried

-- What was found before: into PACKS and UNPACKS, and turtlelib's recipes.
function loadPacks()
    local saved = fileio.read(PACKS_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if w[1] and w[2] and not NEVER_PACK[w[1]] then
            if w[2] == "-" then packTried[w[1]] = false
            else
                packTried[w[1]] = w[2]
                if not PACKS[w[1]] then
                    PACKS[w[1]], UNPACKS[w[2]] = w[2], w[1]
                    T.addRecipe({ out = w[2], count = 1, shape = { "AAA", "AAA", "AAA" }, key = { A = w[1] } })
                    T.addRecipe({ out = w[1], count = 9, shape = { "B" }, key = { B = w[2] } })
                end
            end
        end
    end
end

function savePacks()
    local lines = {}
    for _, item in ipairs(tables.sortedKeys(packTried)) do lines[#lines + 1] = item .. " " .. (packTried[item] or "-") end
    fileio.write(PACKS_FILE, table.concat(lines, "\n") .. "\n")
end

-- An item read with its details (`it`): one to try packing?  Not a known one, nor tried, nor never packed.
function notePackable(it)
    if not packOn or not packValuables or PACKS[it.name] or UNPACKS[it.name] or packTried[it.name] ~= nil
            or NEVER_PACK[it.name] or packWanted[it.name] or type(it.tags) ~= "table" then
        return
    end
    for tag in pairs(it.tags) do
        for _, prefix in ipairs(PACK_TAGS) do
            if tag == prefix or text.startsWith(tag, prefix .. "/") then
                packWanted[it.name] = true
                return
            end
        end
    end
end

-- At home h's chest (the inventory up in the work chest, or room for it in this one): the items to be tried that the
-- chest holds nine of, crafted (T.packNine) and remembered.  One that packs both ways joins PACKS.
function tryPacks(h)
    local counts = chestCounts(h.val)
    for _, item in ipairs(tables.sortedKeys(packWanted)) do
        if (counts[item] or 0) >= 9 then
            local block, both = T.packNine(item, { chest = h.val })
            if block then
                packWanted[item], packTried[item] = nil, both and block or false
                if both then
                    PACKS[item], UNPACKS[block] = block, item
                    print(string.format("Packing %s too: nine make %s, and it crafts back.", item, block))
                else
                    print(string.format("Not packing %s: nine make %s, which doesn't craft back.", item, block))
                end
                savePacks()
            elseif type(both) == "string" and text.contains(both, "make nothing") then
                packWanted[item], packTried[item] = nil, false
                savePacks()
            end
        end
    end
end
-- A block a haul unpacks at the start (not coal's: that is fuel).
function isPacked(name) return UNPACKS[name] ~= nil and not T.fuel[name] end
function value(name)
    if UNPACKS[name] then return 9 * value(UNPACKS[name]) end       -- (a slot of blocks is nine of its item's)
    if VALUE[name] then return VALUE[name] end
    if text.contains(name, "raw_") or text.contains(name, "ore") or text.contains(name, "gem") then return 40 end
    return 10
end

T.cfg.maxHeight, T.cfg.maxDrop = 1000, 1000    -- the tunnel sets the limits
T.diggable = { [LAVA] = true, [WATER] = true }  -- move into fluids (digging them does nothing)

--------------------------------------------------------------------------
-- Tunnel geometry: x in X0..X1, y in Y0..Y1, z in 1..LENGTH; homes every
-- SPACING blocks along it.
--------------------------------------------------------------------------
X0, X1, Y0, Y1, SPACING, WALL = nil
segEnd = 0           -- last block of the segment being mined

-- Lighting.  Since 1.18 mobs spawn only at block light 0; a torch is 14
-- and light drops by 1 a block, so a floor block within 13 of a torch is
-- safe.  Torches go in niches dug into the wall at floor level (out of
-- the tunnel's way; relight puts back any that digging reaches anyway),
-- every torchEvery blocks, and on both walls when the tunnel is too wide
-- to light from one.  LIGHT_REACH leaves a margin: every floor block gets
-- light 2.
LIGHT_REACH = 12
TORCH_KEEP = lights and 64 or 0    -- torches carried (--no-lights: none)
torchEvery, torchWalls, torchAlong, TORCH_Y = nil

function setBox()
    X0, X1 = math.min(0, WIDTH - T.sgn(WIDTH)), math.max(0, WIDTH - T.sgn(WIDTH))
    Y0, Y1 = math.min(0, HEIGHT - T.sgn(HEIGHT)), math.max(0, HEIGHT - T.sgn(HEIGHT))
    LENGTH = LENGTH or math.huge
    -- a segment's bulk fits in one chest, with room to spare
    SPACING = SPACING or spacingArg
        or math.max(8, math.min(MAX_SPACING, math.floor(27 * 64 * 0.75 / math.abs(WIDTH * HEIGHT))))
    WALL = WIDTH > 0 and 3 or 1             -- the wall beside the start column
    -- how far along z a torch may be from the darkest floor block: one
    -- wall reaches across the width; two walls meet in the middle
    -- (the owner, 2026-11-30) the torches one row up from the floor where the tunnel is 2 or more high: out of
    -- the way of water on the floor, which washes them off; a block further from the floor, so a little closer
    local w = math.abs(WIDTH)
    TORCH_Y = math.abs(HEIGHT) >= 2 and Y0 + 1 or Y0
    local lift = TORCH_Y - Y0
    local along = LIGHT_REACH - w - lift    -- 1 into the niche, w - 1 across, lift down
    torchWalls = 1
    if along < 3 then
        torchWalls = 2
        along = math.max(0, LIGHT_REACH - 1 - lift - math.floor((w - 1) / 2))
    end
    torchEvery, torchAlong = 2 * along + 1, along
    -- wider than two walls' torches reach: the middle of the floor stays
    -- dimmer than it aims for (light 2), however close the torches
    tooWide = torchWalls == 2 and LIGHT_REACH - 1 - lift - math.floor((w - 1) / 2) < 0
end

-- Is z where a torch goes?  Every torchEvery blocks, the first lighting
-- the tunnel's mouth; one that would land on a home's wall chest moves
-- one block on.  The last block of a tunnel that ends too far past the
-- last of those (or before the first) gets one too.
function torchAt(z)
    local first = torchAlong + 1
    local function due(n) return n >= 1 and (n - first) % torchEvery == 0 end
    if due(z) and (z % SPACING ~= 0 or z == LENGTH) then return true end   -- (no home at the very end)
    if due(z - 1) and (z - 1) % SPACING == 0 then return true end
    if z == LENGTH then
        local last = z >= first and z - (z - first) % torchEvery or nil
        return not last or z - last > torchAlong
    end
    return false
end

function inBox(p)
    return p.x >= X0 and p.x <= X1 and p.y >= Y0 and p.y <= Y1 and p.z >= 1 and p.z <= LENGTH
end

-- How far a block is outside the tunnel dug so far (0: in it).
function outside(p)
    local dx = math.max(X0 - p.x, 0, p.x - X1)
    local dy = math.max(Y0 - p.y, 0, p.y - Y1)
    local dz = math.max(0, p.z - math.min(LENGTH, segEnd))
    return math.max(dx, dy, dz)
end

hasScanner = false   -- a Geo Scanner on board: ore is fetched from further out

-- Within reach of the tunnel dug so far (VEIN_REACH; SCAN_REACH with a
-- scanner), and not back past its start.
-- While ore a scan found is being fetched: the spot in the tunnel the
-- scan was taken from.  The turtle goes no further from it than the
-- scan reached (SCAN_RADIUS, along each axis).
bound = nil

function inScan(p)
    return not bound or math.max(math.abs(p.x - bound.x), math.abs(p.y - bound.y),
        math.abs(p.z - bound.z)) <= SCAN_RADIUS
end

function inReach(p)
    return p.z >= 1 and outside(p) <= (hasScanner and SCAN_REACH or VEIN_REACH) and inScan(p)
end

-- Wood (logs, and planks: mineshafts are built of them) is sought like
-- ore while the turtle can craft (a crafting table on board, equipped, or
-- in its working home) and the wood and chests it has, there and on
-- board, would build fewer than WOOD_HOMES more homes (and their torches'
-- sticks).  woodNeed is how many planks' worth it still wants; homeStock
-- what its working home's valuables chest held when it was last there.
WOOD_HOMES = 8
woodNeed, homeStock, canCraft = 0, {}, false
function isWoodBlock(name) return isLog(name) or isPlanks(name) end

-- What's followed like a vein and fetched when a scan shows it: ore, and
-- wood while it's wanted.
function isTarget(data) return isOre(data) or (woodNeed > 0 and isWoodBlock(data.name)) end

-- Work out woodNeed again: from the home's chest too when `atHome` (it's
-- at its working home), else from what it carries and homeStock.
function updateWoodNeed(atHome)
    if atHome then
        homeStock = chestCounts(home.val)
        if home.k > 0 and containerOn(home.val) then noteChest(home, homeStock) end
        canCraft = (homeStock[CRAFTING_TABLE] or 0) > 0 or T.equipped("left") == CRAFTING_TABLE
            or T.equipped("right") == CRAFTING_TABLE
    end
    local planks, chests, onBoard = 0, 0, false
    local function add(name, n)
        if isLog(name) then planks = planks + 4 * n
        elseif isPlanks(name) then planks = planks + n
        elseif name == STICK then planks = planks + n / 2
        elseif CHEST_ITEMS[name] then chests = chests + n
        elseif name == CRAFTING_TABLE then onBoard = true end
    end
    for name, n in pairs(homeStock) do add(name, n) end
    for sl = 1, 16 do
        local it = turtle.getItemDetail(sl)
        if it then add(it.name, it.count) end
    end
    -- (the SampleWorld sim, with the chests coming back from the tunnel behind: it had chests for more than 8 homes,
    -- so it looked for no wood, and with no wood there are no sticks: out of torches at z=1909, and dark from there)
    -- A chest counts for the homes' chests (16 planks a home), not for the sticks of their torches (2 a home): those
    -- it wants as wood, lighting the tunnel.
    local forChests = math.max(0, WOOD_HOMES * 16 - 8 * chests)
    local forSticks = lights and WOOD_HOMES * 2 or 0
    woodNeed = (canCraft or onBoard) and math.max(0, forChests + forSticks - planks) or 0
end

-- (ADR-0029, the owner) Ore a scan shows is mined however far out, as long
-- as it's in the scan, and its vein followed to the end, while its kind is
-- within the quota (quotaAllows); and wood while it's wanted, for chests
-- and torches.  (Before: only diamonds and coal went past SCAN_REACH.)
function goesFar(name, tags)
    if woodNeed > 0 and isWoodBlock(name) then return true end
    return isOre({ name = name, tags = tags }) and quotaAllows(name)
end

-- (ADR-0029, the owner) The fetch quota.  Of each kind of ore but coal,
-- the blocks dug outside the tunnel stay within QUOTA_RATIO (mine.quota)
-- times the coal ore dug so far (anywhere: coal is coal), plus QUOTA_BASE
-- (D1: so a run's first diamonds aren't passed by for want of coal).  Ore
-- in the tunnel, and in its walls (one out), is dug whatever the quota.
-- Counted from every dig (turtlelib tells its listeners what each one
-- took), and kept in QUOTA_FILE so a resume goes on with the counts.
QUOTA_FILE = T.dataPath("mine.quota")
QUOTA_BASE = 16
quota = { coal = 0, kinds = {} }
quotaDirty = false

-- The kind an ore counts as: a deepslate ore as its stone one.
function oreKind(name) return text.replace(name, ":deepslate_", ":") end

function isCoalOre(name) return text.contains(name, "coal") and isOre({ name = name }) end

function quotaAllows(name)
    if QUOTA_RATIO <= 0 or isCoalOre(name) or not isOre({ name = name }) then return true end
    return (quota.kinds[oreKind(name)] or 0) < QUOTA_RATIO * quota.coal + QUOTA_BASE
end

-- A dig (turtlelib's event): coal ore anywhere, other ore outside the tunnel.
function countDig(e)
    if e.kind ~= "dig" or not e.was or not isOre({ name = e.was }) then return end
    if isCoalOre(e.was) then
        quota.coal = quota.coal + 1
    elseif not inBox(e) then
        local k = oreKind(e.was)
        quota.kinds[k] = (quota.kinds[k] or 0) + 1
    else
        return
    end
    quotaDirty = true
end

function saveQuota()
    if not quotaDirty then return end
    local lines = { "coal " .. quota.coal }
    for _, k in ipairs(tables.sortedKeys(quota.kinds)) do lines[#lines + 1] = k .. " " .. quota.kinds[k] end
    fileio.write(QUOTA_FILE, table.concat(lines, "\n") .. "\n")
    quotaDirty = false
end

function loadQuota()
    local q = { coal = 0, kinds = {} }
    for _, line in ipairs(text.lines(fileio.read(QUOTA_FILE) or "")) do
        local w = text.words(line)
        if w[2] and scan.isUnsigned(w[2]) then
            if w[1] == "coal" then q.coal = tonumber(w[2]) else q.kinds[w[1]] = tonumber(w[2]) end
        end
    end
    return q
end

function clearQuota()
    if fs.exists(QUOTA_FILE) then fs.delete(QUOTA_FILE) end
    quota, quotaDirty = { coal = 0, kinds = {} }, false
end

--------------------------------------------------------------------------
-- Homes.  Home 0 is the start: valuables chest above, bulk below.  Home
-- k sits at z = k * SPACING in the start column, top row 0: valuables and
-- supplies in a chest in the wall, bulk in one under the floor (over the
-- ceiling, for a tunnel going down).
--------------------------------------------------------------------------
function homeAt(k)
    if k == 0 then return { k = 0, x = 0, y = 0, z = 0, face = 0, val = "top", bulk = "bottom" } end
    return { k = k, x = 0, y = 0, z = k * SPACING, face = WALL, val = "front",
             bulk = HEIGHT > 0 and "bottom" or "top" }
end
-- (ADR-0029, the owner) A bulk chest only at every bulkEvery()-th home
-- (mine.bulkEvery; 0: about every 128 blocks, D4), for the filler to seal
-- water and bridge with; elsewhere the excess bulk is thrown away.  The
-- start has one, and every home in the bulk haul mode (mine.bulkHaul).
function bulkEvery() return bulkEveryArg > 0 and bulkEveryArg or math.max(1, math.floor(128 / SPACING + 0.5)) end
function hasBulkStore(k) return k == 0 or bulkHaul or (k % bulkEvery() == 0 and not behindWindow(k)) end

-- (ADR-0031, the owner) Fuel stashes: every bulkEvery()-th home (D1) keeps STASH_FUEL fuel items (D2) in its valuables
-- chest, to refuel from on the way out and back; the other homes keep FUEL_STOCK, the start none (its chest is the
-- store).  stockOf(k): the fuel items home k keeps.  (About every 128 blocks, as the bulk chests are by default,
-- whatever mine.bulkEvery says: a bulk chest at every home doesn't make every home a stash.)
function stashEvery() return math.max(1, math.floor(128 / SPACING + 0.5)) end
function isStash(k) return k > 0 and k % stashEvery() == 0 and not behindWindow(k) end
-- (ADR-0035 D1; F30-far, the bench's 30,000-block run of 0.75.2: it stopped out of chests at z=19,728 with 276 of its
-- 278 chests standing, a bulk store and a stash every 144 blocks back to the start, 700,000 fuel in the stashes
-- thousands of blocks behind the work, where no walk from it would go)  A home this far behind the furthest one
-- keeps no store and no stock: a walk that passes it burns its fuel into the tank up to its limit, takes the rest on
-- (to the start, or out to the work), and the chests go on with the supplies.  The owner: "if the fuel items cannot
-- be used then they are useless".
function behindWindow(k)
    return storeWindow > 0 and k > 0 and k <= lastHome - storeWindow * stashEvery()
end
function stockOf(k)
    if k == 0 or behindWindow(k) then return 0 end
    return isStash(k) and STASH_FUEL or FUEL_STOCK
end
-- Home h's bulk chest is as it should be: there, where the home has one.  (A
-- home built before ADR-0029 has one anyway; it's used while it's there.  In
-- the bulk haul mode only a store's is kept: the others are taken back.)
function bulkOk(h)
    return not hasBulkStore(h.k) or containerOn(h.bulk) or (bulkHaul and h.k > 0 and h.k % bulkEvery() ~= 0)
end

home = nil          -- the home the turtle works from
lastHome = 0         -- the furthest home built (the supplies are there)
-- A home's chests grown into double chests (see grow): grown[k] = { val = z, bulk = z }, the z of
-- the second chest; false: it was tried and didn't join (not again this run).
grown = {}

-- The job, saved so `mine --resume` and `mine reset` know the tunnel
-- (and autostart, whether to resume it): T.saveMineJob's file.
function saveJob(state)
    T.saveMineJob({ width = WIDTH, height = HEIGHT, length = LENGTH ~= math.huge and LENGTH or nil,
                    spacing = SPACING, homes = lastHome, state = state })
end

-- How far the segment being dug has got, so `mine --resume` carries on
-- from there instead of going over it all again: the home it's dug from,
-- the lane it's on, and the last block of that lane it finished.
function saveProgress(lane, z)
    fileio.write(PROGRESS_FILE, string.format("%d %d %d %d %s", home.k, lane, z, laneCount, rowsFirst and "rows" or "cols"))
end

function loadProgress()
    local saved = fileio.read(PROGRESS_FILE)
    if not saved then return nil end
    -- "home lane z lanes order", as saveProgress writes it (files from
    -- before the lane count have the first three; from before mine.bottomUp,
    -- no order: they were dug a column at a time)
    local w = text.words(saved)
    if not (scan.isUnsigned(w[1]) and scan.isUnsigned(w[2]) and scan.isInteger(w[3])) then return nil end
    return { k = tonumber(w[1]), lane = tonumber(w[2]), z = tonumber(w[3]),
             lanes = scan.isUnsigned(w[4]) and tonumber(w[4]) or nil, rows = w[5] == "rows" }
end

function clearProgress()
    if fs.exists(PROGRESS_FILE) then fs.delete(PROGRESS_FILE) end
end

-- The homes' grown chests, a line each ("k val z", "k bulk z"), so `--resume`, `reset` and `haul` know them.
function saveGrown()
    local lines = {}
    for _, k in ipairs(tables.sortedKeys(grown)) do
        for _, kind in ipairs({ "val", "bulk" }) do
            local z = grown[k][kind]
            if type(z) == "number" then lines[#lines + 1] = string.format("%d %s %d", k, kind, z) end
        end
    end
    if #lines == 0 then clearGrown() else fileio.write(GROWN_FILE, table.concat(lines, "\n") .. "\n") end
end

function loadGrown()
    local out, saved = {}, fileio.read(GROWN_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if scan.isUnsigned(w[1] or "") and (w[2] == "val" or w[2] == "bulk") and scan.isInteger(w[3] or "") then
            local k = tonumber(w[1])
            out[k] = out[k] or {}
            out[k][w[2]] = tonumber(w[3])
        end
    end
    return out
end

function clearGrown()
    if fs.exists(GROWN_FILE) then fs.delete(GROWN_FILE) end
end

-- (ADR-0028) The ledger: what each home's valuables chest held when the
-- turtle last read it (counts by name), or "gone" once it took the chest
-- back (see takeBack).  A line a home, "k name count name count ..." or
-- "k gone".  The walks pass a home without turning to its chest when the
-- ledger says there's nothing there for them (mine.ledger off: they read
-- every chest).
LEDGER_FILE = T.dataPath("mine.ledger")
ledger = {}
function saveLedger()
    local lines = {}
    for _, k in ipairs(tables.sortedKeys(ledger)) do
        local e = ledger[k]
        if e == "gone" then lines[#lines + 1] = k .. " gone"
        else
            local parts = { tostring(k) }
            for _, name in ipairs(tables.sortedKeys(e)) do parts[#parts + 1] = name .. " " .. e[name] end
            lines[#lines + 1] = table.concat(parts, " ")
        end
    end
    if #lines == 0 then clearLedger() else fileio.write(LEDGER_FILE, table.concat(lines, "\n") .. "\n") end
end

function loadLedger()
    local out, saved = {}, fileio.read(LEDGER_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if scan.isUnsigned(w[1] or "") then
            local k = tonumber(w[1])
            if w[2] == "gone" then out[k] = "gone"
            else
                local e = {}
                for i = 2, #w - 1, 2 do
                    if scan.isUnsigned(w[i + 1]) then e[w[i]] = tonumber(w[i + 1]) end
                end
                out[k] = e
            end
        end
    end
    return out
end

function clearLedger()
    ledger = {}
    if fs.exists(LEDGER_FILE) then fs.delete(LEDGER_FILE) end
end

-- Home h's valuables chest read (or `counts`, read already): into the ledger.
function noteChest(h, counts)
    if h.k == 0 then return end
    ledger[h.k] = counts or chestCounts(h.val)
    saveLedger()
end

function ledgerGone(k) return ledger[k] == "gone" end

-- (ADR-0028) The finds: wood (logs, planks) and rails it saw outside the
-- tunnel, and openings (an empty cell past a wall it looked at), by
-- segment (s: from home s on), so a gather knows where to go back to.  A
-- line each, "s kind x y z"; "s done" once gathered from.  At most
-- FINDS_KEEP of each kind a segment.
FINDS_FILE = T.dataPath("mine.finds")
FINDS_KEEP = { wood = 8, rail = 4, open = 4 }
finds = {}           -- s -> { cells = { { x, y, z, kind } }, wood = n, rail = n, open = n, done = bool }

function saveFinds()
    local lines = {}
    for _, s in ipairs(tables.sortedKeys(finds)) do
        local e = finds[s]
        for _, c in ipairs(e.cells) do lines[#lines + 1] = string.format("%d %s %d %d %d", s, c.kind, c.x, c.y, c.z) end
        if e.done then lines[#lines + 1] = s .. " done" end
    end
    if #lines == 0 then clearFinds() else fileio.write(FINDS_FILE, table.concat(lines, "\n") .. "\n") end
end

function loadFinds()
    local out, saved = {}, fileio.read(FINDS_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if scan.isUnsigned(w[1] or "") then
            local s = tonumber(w[1])
            local e = out[s] or { cells = {} }
            out[s] = e
            if w[2] == "done" then e.done = true
            elseif FINDS_KEEP[w[2]] and scan.isInteger(w[3] or "") and scan.isInteger(w[4] or "") and scan.isInteger(w[5] or "") then
                e.cells[#e.cells + 1] = { kind = w[2], x = tonumber(w[3]), y = tonumber(w[4]), z = tonumber(w[5]) }
                e[w[2]] = (e[w[2]] or 0) + 1
            end
        end
    end
    return out
end

function clearFinds()
    finds = {}
    if fs.exists(FINDS_FILE) then fs.delete(FINDS_FILE) end
end

-- The kind of find a block is, or nil: "wood", "rail" (nil: an opening).
function findKind(name)
    if name == nil then return "open" end
    if isWoodBlock(name) then return "wood" end
    if text.endsWith(name, "rail") then return "rail" end
end

-- Note a find at p (a block named `name` there, nil for an opening), once.
function noteFind(p, name)
    local kind = findKind(name)
    if not kind or p.z < 1 or p.z > (segEnd or math.huge) then return end
    local s = math.max(0, math.floor((p.z - 1) / SPACING))
    local e = finds[s] or { cells = {} }
    finds[s] = e
    if (e[kind] or 0) >= FINDS_KEEP[kind] then return end
    for _, c in ipairs(e.cells) do
        if c.x == p.x and c.y == p.y and c.z == p.z then return end
    end
    e.cells[#e.cells + 1] = { kind = kind, x = p.x, y = p.y, z = p.z }
    e[kind] = (e[kind] or 0) + 1
    saveFinds()
end

-- Whether the ledger says home k's valuables chest holds no supplies
-- beyond its fuel stock (the walk out passes it), and whether it holds
-- valuables (the walk back stops for them).  Unread: nil (it's read).
function ledgerHas(k)
    local e = ledger[k]
    if not useLedger or e == nil then return nil end
    if e == "gone" then return { gone = true } end
    local fuel, worth, big, has = 0, 0, 0, {}
    for name, n in pairs(e) do
        if T.fuel[name] then
            fuel, worth = fuel + n, worth + n * (T.FUEL_VALUE[name] or 0)
            big = math.max(big, T.FUEL_VALUE[name] or 0)
        elseif isSupply(name) then has.supplies = true
        elseif not isBulk({ name = name }) then has.valuables = true end
    end
    has.fuel, has.fuelWorth, has.fuelItem = fuel, worth, big      -- (items; in fuel, ADR-0031; its biggest item's)
    if fuelOver(worth, big, stockOf(k) * 80) then has.supplies = true end
    return has
end

-- Is `worth` of fuel more than `keep` (both in fuel) by a whole item, the biggest there being worth `big`?  A stock
-- is kept in whole items: nine coal are one over a stock of eight, but one coal block (800) kept for a stock of
-- 640 is the stock, not fuel to spare (mine.pack leaves blocks).
function fuelOver(worth, big, keep) return worth - big >= keep end

loadJob = T.loadMineJob

--------------------------------------------------------------------------
-- Directions: turtlelib's six (0..3 as T.dir, 0 = +z ahead, 1 = +x
-- right, plus "up" and "down"), and its sides for chests ("front",
-- "top", "bottom").
--------------------------------------------------------------------------
DELTA, OPP = T.DELTA, T.OPP
neighbour, key, here, dist = T.neighbour, T.posKey, T.here, T.dist
look, placeDir, moveDir, attackDir, suckDir = T.look, T.placeDir, T.moveDir, T.attackDir, T.suckDir

-- The torches it has placed, by the block each is in and the blocks it
-- may rest on (the one behind it and the one under it); digging any of
-- those can knock it off (a scanner fetch or a vein going through a
-- niche), and `broken` keeps those to put back (see relight).
torchBy, broken = {}, {}
function digDir(d)
    local n = key(neighbour(d))
    if blocked[n] then return false end    -- (left standing: see there)
    local ok = T.digDir(d)
    if ok and torchBy[n] then broken[torchBy[n]] = true end
    return ok
end
turnsTo, eachAround, dirTo, stepToward = T.turnsTo, T.eachAround, T.dirTo, T.stepToward
dropSide, containerOn = T.dropSide, T.containerOn

--------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------
opened = {}          -- key(p) = true: known to be air (dug or visited)
trail = {}           -- directions moved out of the tunnel into a vein
inTrip = false
fuelGoal = 0
filled = {}          -- blocks it has put back where it dug (floors, seals, chests, torches)
fillerDry = false    -- no filler on board, at its home or behind: don't go looking again till it unloads
fillerKeep = FILLER_KEEP  -- FILLER_KEEP_WET once water has used it up
stats = { veins = 0, ore = 0, sealed = 0, filled = 0, torches = 0, relit = 0, homes = 0, fetched = 0, wet = 0,
          wood = 0, lava = 0, grown = 0, pickedUp = 0, shrunk = 0, overChecked = 0, sealedOver = 0, takenBack = 0, bulkBack = 0, wetBack = 0, gathered = 0, thrown = 0, hauls = 0,
          waits = 0,
          standing = 0, spawners = 0, spawnerTorches = 0, shell = 0, fill = 0, cap = 0, bulkhead = 0,
          traced = 0, bowls = 0, bowlBlocks = 0, shafts = 0, shaftDown = 0, shaftOre = 0, packed = 0,
          spurs = 0, spurBulk = 0, spurFuel = 0, drained = 0, homeRunShort = 0 }
-- From the Geo Scanner (see there): the world direction of the tunnel's +z
-- once lined up, this segment's blocks touching the tunnel ("rock",
-- "ore", "fluid" or "air"), and its ore further out.
facing = nil
known, targets = {}, {}
-- And, for following veins without turning to look: where this
-- segment's scans were taken, and the ore and fluid they saw.
scanFrom, scanned = {}, {}
scannedAt = {}             -- key -> the cell, for each entry in scanned
-- And, with a bucket aboard and shafts to dig: the lava this segment's scans showed outside the tunnel (key -> the
-- cell; a source or flowing, a scan can't tell), for the shaft to fill the tank from (see fetchLava).
lavaSeen = {}
-- And, the whole job long: where the scans saw the ground's surface (key -> the cell; see GROUND).
groundSeen = {}
-- What this segment's scans say is at p: "ore" or "fluid", "clear" (a
-- scan covered it and saw neither), or nil (none covered it).
function scanSays(p)
    local k = scanned[key(p)]
    if k then return k end
    for _, o in ipairs(scanFrom) do
        if math.max(math.abs(p.x - o.x), math.abs(p.y - o.y), math.abs(p.z - o.z)) <= SCAN_RADIUS then
            return "clear"
        end
    end
end
pickaxe = nil              -- the pickaxe mined with (found at the start)

-- Stop the job: unwinds to the top, which walks back to the start.
function stop(reason) error({ stop = reason }, 0) end

-- Fuel to get to the current home (back down the vein, then along the
-- tunnel) and from there back to the start: the tank never holds less.
function T.homeCost()
    return math.abs(T.pos.x - home.x) + math.abs(T.pos.y - home.y) + math.abs(T.pos.z - home.z)
        + 2 * #trail + 2 + home.z
end

--------------------------------------------------------------------------
-- Moving and digging
--------------------------------------------------------------------------

-- Make room before a dig: when a slot has filled or emptied since the
-- last look (a new stack started, maybe one that could have joined
-- another, or a gap opened ahead of a part stack), tidy the inventory;
-- then a trip home if fewer than ROOM slots are free.
freeBefore = 0
function room()
    local free = T.freeSlots()
    if free ~= freeBefore or free < ROOM then
        T.tidyInventory()
        free = T.freeSlots()
    end
    -- rubble is thrown where it's dug rather than carried home (see dumpBulk)
    if not inTrip and free < ROOM and dumpBulk() then
        T.tidyInventory()
        free = T.freeSlots()
    end
    freeBefore = free
    if not inTrip and free < ROOM then trip("Inventory nearly full") end
end

-- (the sim of the owner's world, 2026-11-30: 415 of a run's 711 trips for room came up out of a shaft, about 150
-- moves each, with six slots of rubble aboard and four of valuables; and at a home with no bulk chest that rubble
-- was thrown away on arrival)  Short of room, the bulk the turtle carries over what it keeps for sealing is thrown
-- away where it stands, so a trip home is for valuables.  The keep is unload's: fillerKeep filler blocks, here in
-- as few slots as they take (the fullest stacks); bulk that isn't filler (gravel, sand, flint) all goes.
--  * outside the tunnel (a vein, a fetch, a shaft, a gather): always;
--  * in the tunnel: only when its home takes no bulk (no bulk chest there, or it was full at the last unload: it
--    would be thrown away there).  Else the trip takes it to the store, as before.  Not known yet (a new home, a
--    resume): the trip, whose unload finds out.
--  * never in open water, or while it's after filler for a shell: every block counts there;
--  * never with mine.bulkHaul: the bulk is wanted at the start.
-- True if it threw any.
bulkAt = {}          -- the home it last unloaded at (k), and whether its bulk went in a chest there (takes)
function dumpBulk()
    if not dumpOn or bulkHaul or waterMode or fillerWant or not (home and X0) then return false end
    if inBox(T.pos) and (bulkAt.k ~= home.k or bulkAt.takes ~= false) then return false end
    local filler, drops = {}, {}
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        if it and isBulk(it) and not T.isTool(it.name) then
            if FILLER[it.name] then filler[#filler + 1] = { slot = s, count = it.count }
            else drops[#drops + 1] = { slot = s, count = it.count } end
        end
    end
    table.sort(filler, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.slot < b.slot
    end)
    local kept, slots = 0, math.ceil(fillerKeep / 64)
    for i, st in ipairs(filler) do
        local keep = i <= slots and math.min(st.count, fillerKeep - kept) or 0
        kept = kept + keep
        if st.count > keep then drops[#drops + 1] = { slot = st.slot, count = st.count - keep } end
    end
    if #drops == 0 then return false end
    -- no turn for it: ahead, else up or down, wherever no chest is (a drop there would go in it)
    local side
    for _, sd in ipairs({ "front", "top", "bottom" }) do
        if not containerOn(sd) then side = sd; break end
    end
    if not side then return false end
    local threw = 0
    for _, st in ipairs(drops) do
        turtle.select(st.slot)
        if dropSide(side, st.count) then threw = threw + st.count end
    end
    turtle.select(1)
    stats.thrown = stats.thrown + threw
    return threw > 0
end

function isSource(data)
    return (FLUID[data.name] and data.state and tonumber(data.state.level) == 0) or waterIn(data)
end

-- Fluid, or anything that lets it through: what the tunnel's walls, floor
-- and ceiling mustn't have in them.
function leaky(data)
    return FLUID[data.name] or waterIn(data) or soft(data)
end


digLimit = nil             -- `mine reset`: blocks it may dig on the way back (nil: any)
repairing = false    -- going over tunnel dug before: any water in it is getting in from somewhere
sealedZ = {}         -- (going over it) z of each place it sealed water getting in
wetAt, wetLevel = nil      -- the block it last moved into through water or lava, and its level
plugs = {}           -- key -> position: dug tunnel blocks it filled again (see dry)

-- Step one block in direction d, digging what's there (falling gravel
-- and sand included).  In the tunnel, lava or water there (or let in by
-- the dig) is dried out first (see dry), so none is left behind.  False
-- if it can't: a protected or unbreakable block, or something that won't
-- move out of the way.
function go(d)
    local n = neighbour(d)
    if blocked[key(n)] then return false, blocked[key(n)].name end
    local inside = inBox(n) and not digLimit
    local wet = false
    for _ = 1, 30 do
        room()                     -- first: a trip changes what's there
        -- through tunnel dug before (going over it, or on a trip), flowing
        -- water ahead is getting in somewhere: wade in (the turtle pushes
        -- it out of the block) rather than step in and out again to dry
        -- it, and follow it from there.  Where it's digging through wet
        -- ground, it dries each block (sources next to it are filled as
        -- it goes).
        local wade = repairing or inTrip or surveying
        local ok, data = look(d)
        if ok and inside and (isSource(data) or (FLUID[data.name] and not wade)) then
            dry(d)
            ok, data = look(d)
        end
        if ok and inside and wade and FLUID[data.name] and not wet then
            wet = data
            stats.wet = stats.wet + 1
        end
        if ok and not FLUID[data.name] then
            if protected(data.name) then
                standing(n, data.name)
                return false, data.name
            end
            if digLimit then
                if digLimit <= 0 then error({ lost = true }, 0) end
                digLimit = digLimit - 1
            end
            if not digDir(d) then return false, data.name end
            local okw, w = look(d)         -- the dig let water in
            if inside and okw and FLUID[w.name] then
                if isSource(w) then dry(d) else wet = w; stats.wet = stats.wet + 1 end
            end
        end
        local into = wet or (ok and FLUID[data.name] and data)
        if moveDir(d) then
            -- through the bulkhead (see openWater): closed again behind it
            if bulkheadZ and n.z ~= bulkheadZ and n.z - DELTA[d][3] == bulkheadZ and d ~= "up" and d ~= "down"
                    and inBox({ x = n.x, y = n.y, z = bulkheadZ }) then
                putFiller(OPP[d])
            end
            wetAt, wetLevel = nil, nil
            if into then
                wetAt = key(T.pos)
                wetLevel = type(into) == "table" and tonumber(into.state and into.state.level) or 1
            end
            opened[key(T.pos)] = true
            plugs[key(T.pos)] = nil
            -- in it, the turtle keeps fluid out of the block: seal what
            -- let it in before it spreads, from here, or follow it to
            -- where it comes in
            -- (through tunnel dug before, only where that's outside the
            -- tunnel: above, below, and a wall beside it, no turning to
            -- look into the tunnel; where it's digging, all round, for the
            -- sources next to it too)
            if wet then
                local cut = 0
                eachAround(OPP[d], function(e)
                    if (not wade or e == "up" or e == "down" or not inBox(neighbour(e))) and cutOff(e) then
                        cut = cut + 1
                    end
                end)
                local level = tonumber(wet.state and wet.state.level) or 0
                if cut == 0 and level > 0 then stem(level) end
            end
            return true
        end
    end
    return false, "something in the way"
end

-- Step back the way it came in direction d: backwards, facing d (no
-- turning round), unless facing the other way is fewer turns.
function retreat(d)
    if d ~= "up" and d ~= "down" and turnsTo(d) <= turnsTo(OPP[d]) then
        T.face(d)
        if T.back() then return true end
    end
    return go(OPP[d])
end

-- Put a bulk block in direction d (into air or a fluid; with nothing to
-- place it against, a turtle places it against itself).
function putFiller(d)
    if not T.selectItem(function(n) return FILLER[n] end) then return false end
    local ok = placeDir(d)
    turtle.select(1)
    if ok then filledIn(d) end
    return ok
end

-- A block put in direction d: where it was dug isn't open any more (a
-- scan that shows a block there isn't turned, see takeScan).
function filledIn(d)
    local p = neighbour(d)
    opened[key(p)] = nil
    filled[key(p)] = p             -- (where: see mineSegment's last plugs)
end

-- With an empty bucket on board and room in the tank, a lava source in
-- direction d is taken up and burned (1000 fuel): the lava's gone, and
-- the tank fuller.  True if it was.
function scoop(d)
    local ok, data = look(d)
    if not (ok and data.name == LAVA and isSource(data)) then return false end
    local level, limit = turtle.getFuelLevel(), turtle.getFuelLimit()
    if type(level) ~= "number" or type(limit) ~= "number" or limit - level < 1000 then return false end
    if not T.selectItem(BUCKET) then return false end
    placeDir(d)                            -- (an empty bucket takes up the source)
    local it = turtle.getItemDetail()
    local burned = it and it.name == LAVA_BUCKET and turtle.refuel(1)
    turtle.select(1)
    if burned then
        stats.lava = stats.lava + 1
        print(string.format("Burned a lava source at (%s) for fuel (fuel %s).", key(neighbour(d)),
            tostring(turtle.getFuelLevel())))
    end
    return burned
end

-- Seal lava or water in direction d with a bulk block.  Lava a bucket
-- takes up (see scoop) is gone: inside the tunnel that's the end of it;
-- in a wall, floor or ceiling the hole it leaves is filled as before.
-- Out of bulk blocks, it goes for more first (as drying and filling do).
-- Flowing water coming in from outside the tunnel is followed to its
-- source first, or caught in a bowl (see traceIn).
function seal(d)
    if traceIn(d) then return true end
    if scoop(d) and inBox(neighbour(d)) then return true end
    if not fillerDry and not T.selectItem(function(n) return FILLER[n] end) then
        fillerKeep = FILLER_KEEP_WET       -- wet ground: carry more from now on
        trip("Out of blocks to seal water with")
    end
    local okb, b = look(d)
    if okb and not FLUID[b.name] and (soft(b) or waterIn(b)) and not protected(b.name) then digDir(d) end
    local ok = putFiller(d)
    if ok then
        stats.sealed = stats.sealed + 1
        opened[key(neighbour(d))] = nil
        if repairing then sealedZ[#sealedZ + 1] = neighbour(d).z end
    end
    return ok
end

-- After stepping back out of a block in direction d: if water or lava
-- has got into it, seal it, so the way out isn't a channel into the
-- tunnel (only if it can look without turning).
function sealBehind(d)
    if d ~= "up" and d ~= "down" and T.dir ~= d then return end
    local ok, data = look(d)
    if ok and FLUID[data.name] then seal(d) end
end

-- Seal the fluid in direction e if it feeds the tunnel: any outside it,
-- a source inside it (a filling, dug out again later).  True if sealed.
function cutOff(e)
    local m = neighbour(e)
    local ok, data = look(e)
    if not (ok and leaky(data) and (isSource(data) or not inBox(m))) then return false, ok and data end
    local was = opened[key(m)]
    if isSource(data) then noteSource(m) end
    if not seal(e) then return false end
    if inBox(m) and (was or repairing) then plugs[key(m)] = m end
    return true
end

-- Water and lava in the tunnel.  A source can't just be dug out: water
-- flows back into an open block from any water beside or above it, a
-- block with two sources beside it becomes a source itself, and a turtle
-- that moves into a source leaves it behind when it moves on.  So the
-- turtle fills a source with a bulk block and digs it out.  If a fluid
-- comes back, something next to that block feeds it (water from above,
-- an aquifer): it steps in, seals the lava and water touching it outside
-- the tunnel (flowing water there is followed to its source first, see
-- traceIn), and fills the sources touching it inside, steps back, and
-- tries again.  Those fillings in the tunnel are dug out again in their
-- turn (ahead, by the lanes; behind, at the end of the segment), by when
-- what fed them is sealed.  Flowing water nothing feeds drains away.
-- How strong flowing water or lava is: 0 for a source or falling (level 8
-- and up), else its level (1 next to a source, weaker further on).
function strength(data)
    local level = tonumber(data.state and data.state.level) or 0
    return level >= 8 and 0 or level
end

-- The turtle is in flowing water (or lava) of the given level that nothing
-- beside it feeds: it comes from further off, along the tunnel.  Follow it
-- upstream through the tunnel (up, if it's falling; else to stronger
-- water beside it), as far as water spreads and falls, to where it comes
-- in from outside, and come back.  There, flowing water is followed on
-- out of the tunnel to its source, which is filled (see traceIn); where
-- it's still coming after that, or the source is out of reach, water
-- falling in through the ceiling is caught in a bowl over the hole (see
-- bowl), and anything else (a source, lava, water from a wall) is
-- sealed where it comes in.  A source in the tunnel is left for drying
-- out when it's reached.  True if it sealed something.
-- Going over part of the tunnel (repair), it follows water no further
-- than that part's far end: water from the next part (dug) is that
-- part's to see to, when it's gone over in turn (fromOutside notes it
-- was met); water from past the end of what's dug is sealed for good,
-- there.  (Behind it, gone over already, is followed as ever.)
unfed = {}           -- key: true, flowing water found here with nothing beside it feeding it; "traced"
repairRange = nil    -- while going over z1..z2: { z1, z2, aheadDug }
fromOutside = false  -- water met there came from past its ends
function stopFlow(level)
    local path, sealed = {}, false
    unfed[key(T.pos)] = "traced"
    if not T.hasFuel(T.homeCost() + T.cfg.fuelMargin + 40) then return false end
    for _ = 1, 24 do
        local up, upLevel, source = nil, nil, false
        -- look the fewest turns away first (up, down, ahead), and once it
        -- knows the way upstream, don't turn to look any further
        local todo = {}
        for _, e in ipairs({ "up", "down", 0, 1, 2, 3 }) do
            if e ~= (path[#path] and OPP[path[#path]]) then todo[#todo + 1] = e end   -- not back downstream
        end
        while #todo > 0 and not (sealed or source) do
            local best = 1
            for i = 2, #todo do
                if turnsTo(todo[i]) < turnsTo(todo[best]) then best = i end
            end
            if up and turnsTo(todo[best]) > 0 then break end
            local e = table.remove(todo, best)
            local m = neighbour(e)
            local ok, data = look(e)
            local r = repairRange
            local past = r and m.z > r.z2
            if ok and (FLUID[data.name] or waterIn(data)) then
                if past and r.aheadDug then
                    fromOutside = true
                elseif not inBox(m) or past then
                    if seal(e) then sealed = true end
                elseif isSource(data) then
                    -- going over tunnel dug before, it's water getting in: fill it
                    if repairing and cutOff(e) then sealed = true else source = true end
                else
                    local s = (e == "up" and level >= 8) and -1 or strength(data)
                    if s < (level >= 8 and 0 or level) and (not upLevel or s < upLevel) then
                        up, upLevel = e, s
                    end
                end
            end
        end
        if sealed or source or not up then break end
        local ok, data = look(up)
        level = ok and tonumber(data.state and data.state.level) or 0
        if not moveDir(up) then break end
        path[#path + 1] = up
        unfed[key(T.pos)] = "traced"
    end
    for i = #path, 1, -1 do moveDir(OPP[path[i]]) end
    return sealed
end

-- The turtle is in flowing water (level `level`) with nothing beside it
-- to cut off.  Falling water always has something above feeding it, and
-- water in tunnel dug before (repairing) is getting in from somewhere:
-- those are followed to where they come in.  Other water, in tunnel it's
-- digging, is from what it's digging through (left over and draining, or
-- from sources the lanes will reach).  Once it has sealed where water came
-- in, it gives what's left a moment to drain, so it doesn't go chasing
-- that.  True if it sealed it.
function stem(level)
    local k = key(T.pos)
    local sealed = false
    if (level >= 8 or repairing) and unfed[k] == nil and stopFlow(level) then
        sealed = true
        sleep(3)
    end
    unfed[k] = unfed[k] or true
    return sealed
end

-- (with a scanner) The scans saw water spread wide over the cell m above the ceiling: WIDE_WATER or more of the 75
-- cells within 2 across and 2 up of it (an ocean or a lake, where each source filled leaves another; a stream
-- falling from a cave is a column or two, and is traced as below).  This segment's scans, else the map (every scan
-- kept, mine.map).
WIDE_WATER = 24
waterScanAt = {}     -- z of the scans taken for water from above (one covers SCAN_RADIUS either side)
-- (no scan has seen p yet, as in a segment's lanes before its survey: one now, if none was tried near here)
function scanFor(p)
    if scanSays(p) ~= nil then return end
    for z in pairs(waterScanAt) do if math.abs(z - p.z) <= SCAN_RADIUS then return end end
    waterScanAt[T.pos.z] = true
    takeScan(home.z + 1, segEnd or (home.z + SPACING))
end
-- The scans (this segment's, else the map) say water at p.
function seenWater(p)
    local said = scanSays(p)
    if said == "fluid" then return true end
    return said == nil and keepMap and T.map.get(p.x, p.y, p.z) == WATER
end
function waterAbove(m)
    if not hasScanner then return false end
    overheadWet = true
    scanFor(m)
    local n = 0
    for dx = -2, 2 do for dz = -2, 2 do for dy = 0, 2 do
        if seenWater({ x = m.x + dx, y = m.y + dy, z = m.z + dz }) then n = n + 1 end
    end end end
    return n >= WIDE_WATER
end

-- (the owner, 2026-12-01: an ocean right over the ceiling poured in at every block of the top row dug, and the turtle
-- hunted it down a block at a time) n, the top row's block just dug from the lane under it: with water over it, as
-- the scans have it, the turtle steps up into it and seals over it (a block in; see seal), then back down.  With a
-- scanner (without one, a lane runs in the top row and looks up as it goes).
overheadWet = false  -- (this segment has shown water over the ceiling: a scan saw it there, or it came in from above)
function sealOverTop(n)
    if not hasScanner then return end
    local over = { x = n.x, y = n.y + 1, z = n.z }
    if inBox(over) then return end                -- (not the top row)
    if overheadWet then scanFor(over) end         -- (a scan for it only where there's been water overhead)
    if not seenWater(over) then return end
    overheadWet = true
    if not go("up") then return end
    -- (in game the water comes a few ticks after the dig: the turtle could look, see air and move on, and it poured in
    -- behind; here it doesn't wait to see it.  In the sims water flows at the dig, so it's sealed already.)
    stats.overChecked = stats.overChecked + 1
    if cutOff("up") then stats.sealedOver = stats.sealedOver + 1 end
    go("down")
end

-- Water from outside the tunnel (ADR-0022's amendment).  Plugging the
-- block it comes in by isn't the end of water from above: it lands on the
-- plug, spreads along the top of the ceiling and comes in somewhere else.
-- So flowing water coming in from outside is followed out of the tunnel
-- to its source, the way it flows: up a falling column, then along to
-- stronger water, and the source is filled.  The turtle moves only
-- through the water (no digging), never into a protected area, and no
-- more than TRACE_REACH blocks out, and comes back the way it went.  If
-- it's still coming after that (a body of water, more than one source),
-- or the source is out of reach, water falling in through the ceiling is
-- caught in a bowl right above the hole (see bowl), and the rest is
-- sealed where it comes in, as before.
-- Lava is sealed where it comes in, as ever: it's slow (a block every 30
-- ticks), so what's left of a column after its source is filled looks
-- like more coming, and while the turtle is out it flows into the block
-- the turtle left.
-- TRACE_REACH: water runs at most 7 blocks on the flat from a source, so
-- 16 is a 9-block fall and the longest stream there is.  A trace that
-- turns back has cost twice that in moves (about 13 s); a bowl is 5 to 9
-- blocks and a few moves, so further out than that the bowl is cheaper.
TRACE_REACH = 16
TROUGH_MAX = 8       -- falling columns side by side caught in one trough, at most
tracing = false      -- following water out of the tunnel (its looks aren't the tunnel's water)
tracedAt = {}        -- key -> true: water coming in there has been traced once (not again)
function isFiller(n) return FILLER[n] end

-- The turtle is in fluid `name` of `level` outside the tunnel: the way
-- upstream (up, if it's falling; else the neighbour with stronger flow,
-- not back the way it came, the fewest turns first and no more turning
-- once it knows a way), and what's there.  Nil if nothing feeds it.
function upstream(name, level, back)
    if level >= 8 then
        local ok, data = look("up")
        if ok and data.name == name then return "up", data end
        return nil
    end
    local todo, best, bestData = {}, nil, nil
    for e = 0, 3 do if e ~= back then todo[#todo + 1] = e end end
    while #todo > 0 do
        local i = 1
        for j = 2, #todo do if turnsTo(todo[j]) < turnsTo(todo[i]) then i = j end end
        if best and turnsTo(todo[i]) > 0 then break end
        local e = table.remove(todo, i)
        local ok, data = look(e)
        if ok and data.name == name then
            if isSource(data) then return e, data end
            if strength(data) < level and (not bestData or strength(data) < strength(bestData)) then
                best, bestData = e, data
            end
        end
    end
    return best, bestData
end

-- Follow the fluid in direction e (outside the tunnel, `data`) upstream
-- to its source and fill it, then come back the way it went.  Up a
-- falling column the turtle blocks it, so the water above lands on the
-- turtle and spreads round the column a block up while it's there; the
-- game keeps water beside falling water flowing for good.  Going up,
-- the turtle takes that with it (what it left drains: nothing falls
-- under it).  But coming down a column that's still falling (out of
-- reach, a protected area, more than one source), each block it stops
-- in would leave water spread round the one above it, where it's open (a
-- cave).  So where the way it faces is open (air, or water spread there;
-- it turns from falling water, another column), it steps out of the
-- column and climbs down beside it, as far as it's open below, then backs
-- into it again; where it's rock, it goes on down the column.  True if
-- it filled the source; how far up and across that was from the tunnel;
-- else why not.
function traceOut(e, data)
    local name, path, filledIt, reached = data.name, {}, false, nil
    local from = here()
    tracing = true
    local why
    local d, cur = e, data
    while true do
        local n = neighbour(d)
        local area = T.guarded(n.x, n.y, n.z)
        if #path >= TRACE_REACH then why = "its source is more than " .. TRACE_REACH .. " blocks out"; break end
        if area then why = "it comes through the protected area " .. area; break end
        if n.z < 1 or (#path > 0 and inBox(n)) then why = "it comes from the tunnel"; break end
        if not moveDir(d) then why = "something is in its way"; break end
        path[#path + 1] = d
        trail[#trail + 1] = d
        local nd, nData = upstream(name, tonumber(cur.state and cur.state.level) or 0, OPP[d])
        if not nd then why = "nothing feeds it now"; break end
        if isSource(nData) then
            reached = neighbour(nd)
            area = T.guarded(reached.x, reached.y, reached.z)
            if area then why = "its source is in the protected area " .. area; break end
            filledIt = seal(nd)
            if not filledIt then why = "out of bulk blocks" end
            break
        end
        d, cur = nd, nData
    end
    reached = reached or here()
    local up, across = reached.y - from.y, math.abs(reached.x - from.x) + math.abs(reached.z - from.z)
    -- still falling (not filled, or more feeds it than the source it filled)?
    local falling = #path > 0 and (not filledIt or upstream(name, tonumber(cur.state and cur.state.level) or 0, OPP[path[#path]]) ~= nil)
    local i = #path
    while i >= 1 do
        -- still falling: down beside the column where it's open (the way it
        -- faces, or round from falling water there: another column), to
        -- the lowest block it climbed it from (or the floor), and back in
        if falling and path[i] == "up" and i > 1 and path[i - 1] == "up" then
            local out
            for _ = 1, 4 do
                local q = neighbour(T.dir)
                local ok, side = look(T.dir)
                local level = ok and tonumber(side.state and side.state.level) or 0
                if ok and not FLUID[side.name] then break end          -- (rock: shut in here)
                if not ok or (level > 0 and level < 8) then
                    if not inBox(q) and q.z >= 1 and not T.guarded(q.x, q.y, q.z) then out = T.dir end
                    break
                end
                T.face((T.dir + 1) % 4)
            end
            if out and moveDir(out) then
                -- (open below: air, or water spread there)
                local down = 0
                while i - down > 1 and path[i - down - 1] == "up" do
                    local ok, below = look("down")
                    local level = ok and tonumber(below.state and below.state.level) or 0
                    if ok and not (FLUID[below.name] and level > 0 and level < 8) then break end
                    if not moveDir("down") then break end
                    down = down + 1
                end
                if not T.back() then go(OPP[out]) end
                for _ = 1, down do trail[#trail] = nil end
                i = i - down
            end
        end
        local s = path[i]
        if not (s ~= "up" and s ~= "down" and T.dir == s and T.back()) and not moveDir(OPP[s]) then go(OPP[s]) end
        trail[#trail] = nil
        i = i - 1
    end
    tracing = false
    return filledIt, up, across, why
end

-- Before sealing the fluid in direction d: if it's water flowing in from
-- outside the tunnel, follow it to its source and fill that (once for
-- each place it comes in).  Still coming, or out of reach: a bowl for
-- water falling in through the ceiling.  True if it's seen to (no seal
-- needed there); false to seal it as before.
function traceIn(d)
    -- (water under the floor doesn't flow up into the tunnel: it's draining out)
    if d == "down" or waterMode or digLimit or tracing or #trail > 0 or not inBox(T.pos) then return false end
    -- (the owner, 2026-12-01: under an ocean every trace found another source) water from above where the scans saw
    -- it spread wide over the hole gets a block put in over the tunnel where it comes in, no tracing
    if d == "up" and waterAbove(neighbour(d)) then return false end
    local m = neighbour(d)
    if inBox(m) or tracedAt[key(m)] then return false end
    local ok, data = look(d)
    if not (ok and data.name == WATER) or isSource(data) then return false end
    tracedAt[key(m)] = true
    if T.countItem(isFiller) < 1 or not T.hasFuel(T.homeCost() + T.cfg.fuelMargin + 2 * TRACE_REACH + 8) then
        return false
    end
    local at = "(" .. key(m) .. ")"
    local filledIt, up, across, why = traceOut(d, data)
    local okm, now = look(d)
    local coming = okm and now.name == data.name
    if filledIt and not coming then
        stats.traced = stats.traced + 1
        print(string.format("Traced the water at %s to its source %d blocks up%s: filled.", at, up,
            across > 0 and string.format(" and %d across", across) or ""))
        return true
    end
    if filledIt then
        print(string.format("Filled the source of the water at %s, but it's still coming (more than one source).", at))
    elseif coming then
        print(string.format("Couldn't trace the water at %s: %s.", at, why))
    else
        return true                        -- (it stopped meanwhile: nothing to seal)
    end
    if d == "up" and (tonumber(now.state and now.state.level) or 0) >= 8 then return bowl() end
    return false
end

-- Water is falling into the tunnel through the ceiling, above the turtle
-- (in the top row): catch it right above the hole.  The block over the
-- hole gets four solid sides (bulk blocks where there's water, air or a
-- soft block; rock is left), and the hole is filled as its bottom: 5
-- blocks for one falling column.  The water lands in it and stays there:
-- water doesn't overflow, it only runs down.  Where a side is open, it
-- gets a block on top too (a rim: from the side's block, before it's put
-- in), as water landing on the turtle while it stood in the bowl spread
-- round the column there, and the game keeps water beside falling water
-- flowing for good: 9 blocks in a cave.  Falling columns beside it, over
-- the tunnel and falling through the ceiling, are caught with it in one
-- closed trough (TROUGH_MAX): the turtle goes along the trough's blocks,
-- putting in each one's outer sides, and fills each one's hole from
-- above, but the one it came up through, which it fills from the tunnel,
-- last.  True if it did.
function bowl()
    local hole = neighbour("up")
    local c = { x = hole.x, y = hole.y + 1, z = hole.z }
    if T.countItem(isFiller) < 9 or T.guarded(hole.x, hole.y, hole.z) or T.guarded(c.x, c.y, c.z) then return false end
    if not moveDir("up") then return false end
    trail[#trail + 1] = "up"
    if not moveDir("up") then
        moveDir("down")
        trail[#trail] = nil
        return false
    end
    trail[#trail + 1] = "up"
    tracing = true
    local placed, cells, count = 0, { [key(T.pos)] = true }, 1
    -- a block put in direction d, keeping one back for the hole it came up through
    local function add(d)
        if T.countItem(isFiller) > 1 and putFiller(d) then placed = placed + 1 end
    end
    local function visit(entry)
        local sides = {}                   -- (the fewest turns first)
        for e = 0, 3 do sides[#sides + 1] = { e = e, q = neighbour(e) } end
        table.sort(sides, function(a, b)
            if turnsTo(a.e) ~= turnsTo(b.e) then return turnsTo(a.e) < turnsTo(b.e) end
            return a.e < b.e
        end)
        for _, s in ipairs(sides) do
            if not cells[key(s.q)] and not T.guarded(s.q.x, s.q.y, s.q.z) then
                local ok, data = look(s.e)
                local level = ok and tonumber(data.state and data.state.level) or 0
                local column = false
                -- falling water beside it, over the tunnel: another column
                -- falling in, if the ceiling under it is open (else it's
                -- water landing on the ceiling, which a side keeps out)
                if ok and data.name == WATER and level >= 8 and count < TROUGH_MAX and s.q.x >= X0 and s.q.x <= X1
                        and s.q.z >= 1 and s.q.z <= LENGTH and moveDir(s.e) then
                    trail[#trail + 1] = s.e
                    local okd, below = look("down")
                    if not okd or FLUID[below.name] then
                        column, cells[key(s.q)], count = true, true, count + 1
                        visit(false)
                    end
                    if not moveDir(OPP[s.e]) then go(OPP[s.e]) end
                    trail[#trail] = nil
                end
                if not column and (not ok or FLUID[data.name] or waterIn(data) or soft(data)) then
                    if ok and not FLUID[data.name] and not protected(data.name) then digDir(s.e) end
                    -- the rim: water from above landed on the turtle while
                    -- it stood here and spread round the column a block up,
                    -- where the column keeps it flowing for good (as the
                    -- game has it): a block on top of the side keeps it in
                    if moveDir(s.e) then
                        add("up")
                        if not T.back() then go(OPP[s.e]) end
                    end
                    add(s.e)
                end
            end
        end
        if not entry then add("down") end
    end
    visit(true)
    tracing = false
    for _ = 1, 2 do
        if not moveDir("down") then go("down") end
        trail[#trail] = nil
    end
    if putFiller("up") then placed = placed + 1 end
    stats.bowls = stats.bowls + 1
    stats.bowlBlocks = stats.bowlBlocks + placed
    if count > 1 then
        print(string.format("Caught the water falling in at (%s): a trough over %d columns, %d blocks above the ceiling.",
            key(hole), count, placed))
    else
        print(string.format("Caught the water falling in at (%s): a bowl of %d blocks above the ceiling.", key(hole), placed))
    end
    return true
end

warnedWet = false
function dry(d)
    for _ = 1, 4 do
        local ok, data = look(d)
        if not (ok and FLUID[data.name]) then return true end
        stats.wet = stats.wet + 1
        if not T.selectItem(function(n) return FILLER[n] end) then
            fillerKeep = FILLER_KEEP_WET   -- wet ground: carry more from now on
            trip("Out of blocks to seal water with")
            ok, data = look(d)
            if not (ok and FLUID[data.name]) then return true end
        end
        turtle.select(1)
        if isSource(data) then
            noteSource(neighbour(d))
            if not seal(d) then break end
            digDir(d)
            ok, data = look(d)
            if not (ok and FLUID[data.name]) then return true end
        end
        -- something feeds it: step in and cut it off, or, with nothing
        -- beside it to cut off, follow the flow to where it comes in
        local level = tonumber(data.state and data.state.level) or 0
        if not moveDir(d) then break end
        local cut = 0
        eachAround(OPP[d], function(e)
            if cutOff(e) then cut = cut + 1 end
        end)
        if cut == 0 and level > 0 and stem(level) then cut = 1 end
        local backed = false
        if d ~= "up" and d ~= "down" then T.face(d); backed = T.back() end
        if not backed then moveDir(OPP[d]) end
        if cut == 0 then return true end   -- nothing feeds it: it drains away
    end
    if not warnedWet then
        warnedWet = true
        print("Couldn't stop the water at " .. T.posString() .. " (out of bulk blocks?); working through it.")
    end
    return false
end

-- The tunnel's floor: the blocks under its bottom row.
function isFloor(p)
    return p.y == Y0 - 1 and p.x >= X0 and p.x <= X1 and p.z >= 1 and p.z <= LENGTH
end

-- Make the floor block in direction d something a player can walk on:
-- fill a hole (a crevasse, a cave, where floor ore was) or a fluid with a
-- bulk block, digging out grass, cobwebs and the like first.  Out of
-- bulk blocks, it fetches more from its home.
warnedFloor = false
function fill(d)
    local ok, data = look(d)
    if ok and not leaky(data) then return true end
    if ok and not FLUID[data.name] then room(); digDir(d) end
    if not fillerDry and not T.selectItem(function(n) return FILLER[n] end) then
        trip("Out of blocks to fill the floor")
    end
    if putFiller(d) then
        stats.filled = stats.filled + 1
        return true
    end
    local n = neighbour(d)
    if not warnedFloor then
        warnedFloor = true
        print("Couldn't fill a hole in the floor at (" .. key(n) .. "); no bulk blocks left.")
    end
    holesLeft[#holesLeft + 1] = n.z
    return false
end

-- Floor holes left open for want of bulk blocks since the last report:
-- said at the end of each segment (the next time it goes over the
-- tunnel, it fills them).
holesLeft = {}
function reportHoles()
    if #holesLeft == 0 then return end
    table.sort(holesLeft)
    print(string.format("Left %d floor holes open at z=%d..%d (no bulk blocks to fill them): going over the tunnel again fills them.",
        #holesLeft, holesLeft[1], holesLeft[#holesLeft]))
    holesLeft = {}
end


-- Clear the tunnel block in direction d without moving into it: dig it
-- out (again while gravel keeps falling), follow it if it's ore, or fill
-- and dig out a fluid source.
function clearCell(d)
    local n = neighbour(d)
    if blocked[key(n)] then return end
    for _ = 1, 30 do
        room()                     -- first: a trip changes what's there
        local ok, data = look(d)
        if not ok then break end
        noteFind(n, data.name)
        if isTarget(data) then mineVein(d); break end
        if FLUID[data.name] then
            if digLimit then break end
            dry(d)
            ok, data = look(d)
            if not ok or FLUID[data.name] then break end
        end
        if protected(data.name) then
            standing(n, data.name)
            return
        end
        if not digDir(d) then return end
    end
    plugs[key(n)] = nil
    opened[key(n)] = true
end

-- Look at the block in direction d outside the tunnel: follow ore, seal
-- fluids.
function examine(d)
    local n = neighbour(d)
    if opened[key(n)] or not inReach(n) then return end
    local ok, data = look(d)
    noteFind(n, ok and data.name or nil)   -- (ADR-0028: wood, a rail, an opening past the wall)
    if not ok then opened[key(n)] = true
    elseif isTarget(data) then mineVein(d)
    elseif leaky(data) then seal(d)
    end
end

-- The block in direction d is ore: dig into it, look all round, follow
-- any more ore, then come back.  Ore is followed within reach (and
-- within the scan, fetching what one found), and (ADR-0029) further:
-- anywhere a scan saw, and from an ore block on to the next however far
-- out, so the vein comes out whole, while its kind is within the quota.
function mineVein(d)
    local ok0, data0 = look(d)
    local far = ok0 and goesFar(data0.name, data0.tags)
    if #trail == 0 then stats.veins = stats.veins + 1 end
    if not go(d) then return end
    stats.ore = stats.ore + 1
    if ok0 and isWoodBlock(data0.name) then
        stats.wood = stats.wood + 1
        updateWoodNeed(false)              -- (enough now: it stops seeking it)
    end
    trail[#trail + 1] = d
    -- Look round, the fewest turns away first; not where a scan saw
    -- neither ore nor fluid (no turning to look at plain rock).
    local todo = { "up", "down", 0, 1, 2, 3 }
    local wet = false
    while true do
        local best, near
        for i, e in ipairs(todo) do
            local m = neighbour(e)
            local n = inReach(m)
            local fluid = scanSays(m) == "fluid"
            if not opened[key(m)] and (fluid or n or (m.z >= 1 and (far or (bound and inScan(m)))))
                    and scanSays(m) ~= "clear" and (not best or turnsTo(e) < turnsTo(todo[best])) then
                best, near = i, n
            end
        end
        if not best then break end
        local e = table.remove(todo, best)
        local ok, data = look(e)
        if ok then noteFind(neighbour(e), data.name) end
        if not ok then opened[key(neighbour(e))] = true
        elseif isTarget(data) and (near or goesFar(data.name, data.tags))
                and (quotaAllows(data.name) or outside(neighbour(e)) <= 1) then mineVein(e)
        elseif FLUID[data.name] or waterIn(data) then seal(e); wet = true
        end
    end
    local here = { x = T.pos.x, y = T.pos.y, z = T.pos.z }
    retreat(d)
    trail[#trail] = nil
    if wet then sealBehind(d) end
    if isFloor(here) then fill(d) end      -- ore out of the floor: fill the hole
end

--------------------------------------------------------------------------
-- What it leaves standing in the tunnel
--------------------------------------------------------------------------
-- A spawner, chest, barrel or shulker box in the tunnel's way is never
-- dug (see protected): it's left standing, and the tunnel goes round it.
-- A spawner gets a torch beside each of its sides and on its top, where
-- that's in the tunnel (nothing spawns in the rock round it), so no mobs
-- come from it; a torch that would wall the tunnel off is left out.  What
-- it left, and the torches round a spawner, are kept in BLOCKED_FILE
-- ("x y z name" a line; "dark" after a spawner not lit yet), so every
-- walk, trip and later run goes round them (going through a torch would
-- dig it).
BLOCKED_FILE = T.dataPath("mine.blocked")
SPAWNER = "minecraft:spawner"
WAY_PAD = 3          -- how far past the ends of a way round it may look
blocked = {}         -- key -> { x, y, z, name, dark }: what it goes round

-- Is a block called this left standing for the tunnel to go round?  (A
-- ComputerCraft block may be another turtle passing: that still stops it.)
function leftStanding(name)
    return protected(name) and not text.startsWith(name, "computercraft:")
end

function saveBlocked()
    local lines = {}
    for _, k in ipairs(tables.sortedKeys(blocked)) do
        local b = blocked[k]
        lines[#lines + 1] = string.format("%d %d %d %s%s", b.x, b.y, b.z, b.name, b.dark and " dark" or "")
    end
    if #lines == 0 then clearBlocked() else fileio.write(BLOCKED_FILE, table.concat(lines, "\n") .. "\n") end
end

function loadBlocked()
    local out, saved = {}, fileio.read(BLOCKED_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if scan.isInteger(w[1] or "") and scan.isInteger(w[2] or "") and scan.isInteger(w[3] or "") and w[4] then
            local b = { x = tonumber(w[1]), y = tonumber(w[2]), z = tonumber(w[3]), name = w[4] }
            if w[5] == "dark" then b.dark = true end
            out[key(b)] = b
        end
    end
    return out
end

function clearBlocked()
    if fs.exists(BLOCKED_FILE) then fs.delete(BLOCKED_FILE) end
end

-- The block at p, called `name`, is one it leaves standing (if p is in
-- the tunnel): noted, and said.
function standing(p, name)
    local k = key(p)
    if blocked[k] or not (inBox(p) and leftStanding(name)) then return end
    blocked[k] = { x = p.x, y = p.y, z = p.z, name = name }
    if name == SPAWNER then
        blocked[k].dark = true
        stats.spawners = stats.spawners + 1
    end
    opened[k] = nil
    stats.standing = stats.standing + 1
    saveBlocked()
    print(string.format("Leaving the %s at (%s) standing: the tunnel goes round it.", name, k))
end

-- The way from here to p through the tunnel, round what's left standing
-- in it: a list of directions, the cheapest (a block not dug yet costing
-- 3 steps), or nil if there's none.  It keeps to the stretch of tunnel
-- between here and p and WAY_PAD blocks either side.
function wayRound(p)
    local zlo = math.max(1, math.min(T.pos.z, p.z) - WAY_PAD)
    local zhi = math.max(T.pos.z, p.z) + WAY_PAD
    local goal = key(p)
    local function free(c)
        local k = key(c)
        if k == goal then return true end
        return inBox(c) and c.z >= zlo and c.z <= zhi and not blocked[k]
    end
    local start = here()
    local cost, from = { [key(start)] = 0 }, {}
    local queue, top = { [0] = { start } }, 0      -- the cells to look on from, by what it cost to get there
    local c = 0
    while c <= top do
        local list = queue[c] or {}
        local i = 1
        while list[i] do                           -- (one costing as much can join while it's walked)
            local p0 = list[i]
            i = i + 1
            local k0 = key(p0)
            if cost[k0] == c then
                if k0 == goal then
                    local way, k = {}, k0
                    while from[k] do
                        table.insert(way, 1, from[k].d)
                        k = from[k].k
                    end
                    return way
                end
                for _, d in ipairs({ 0, 2, 1, 3, "up", "down" }) do
                    local v = DELTA[d]
                    local n = { x = p0.x + v[1], y = p0.y + v[2], z = p0.z + v[3] }
                    local kn = key(n)
                    if free(n) then
                        local nc = c + (knownAir(n) and 1 or 3)
                        if not cost[kn] or nc < cost[kn] then
                            cost[kn], from[kn] = nc, { k = k0, d = d }
                            queue[nc] = queue[nc] or {}
                            table.insert(queue[nc], n)
                            top = math.max(top, nc)
                        end
                    end
                end
            end
        end
        c = c + 1
    end
    return nil
end

-- Go to p round what's left standing (see wayRound), going round any it
-- finds on the way too.  True once there.
function goRound(p)
    for _ = 1, 4 do
        if T.at(p) then return true end
        local way = wayRound(p)
        if not way then return false end
        for _, d in ipairs(way) do
            if not go(d) then
                if not blocked[key(neighbour(d))] then return false end
                break                              -- (one more found: a new way round)
            end
        end
    end
    return T.at(p)
end

-- Past what's left standing next to it in direction d (along `axis`,
-- toward `target`): round it, to the first block beyond that isn't.
-- False and "end" if all of it up to `target` is left standing; false
-- and "no way round" if there isn't one.
function passBy(d, axis, target)
    local p = here()
    lightSpawners()                        -- (its torches are gone round too)
    local v = DELTA[d]
    local c = { x = p.x + v[1], y = p.y + v[2], z = p.z + v[3] }
    while blocked[key(c)] do
        if c[axis] == target then return false, "end" end
        c = { x = c.x + v[1], y = c.y + v[2], z = c.z + v[3] }
    end
    if goRound(c) then return true end
    return false, "no way round"
end

-- One block on along a lane (direction d, toward z = to), or past what's
-- left standing there, round it, to the first block beyond.  True, short
-- of `to`, if the rest of the lane is all left standing.
function onAlong(d, to)
    local ok, what = go(d)
    if ok or not blocked[key(neighbour(d))] then return ok, what end
    local passed, why = passBy(d, "z", to)
    if passed or why == "end" then return true end
    return false, tostring(what) .. ": no way round it in a tunnel this size"
end

-- Would a torch at c still leave a way through the tunnel round the
-- spawner at s?  (Every block of the tunnel near it, but what it goes
-- round, still joined up.)
function stillThrough(s, c)
    local zlo, zhi = math.max(1, s.z - WAY_PAD), math.min(LENGTH, s.z + WAY_PAD)
    local kc = key(c)
    local function free(p)
        return inBox(p) and p.z >= zlo and p.z <= zhi and not blocked[key(p)] and key(p) ~= kc
    end
    local cells, first = 0, nil
    for z = zlo, zhi do
        for y = Y0, Y1 do
            for x = X0, X1 do
                local p = { x = x, y = y, z = z }
                if free(p) then
                    cells = cells + 1
                    first = first or p
                end
            end
        end
    end
    if not first then return false end
    local seen, queue, head = { [key(first)] = true }, { first }, 1
    while queue[head] do
        local p = queue[head]
        head = head + 1
        for _, d in ipairs({ 0, 1, 2, 3, "up", "down" }) do
            local v = DELTA[d]
            local n = { x = p.x + v[1], y = p.y + v[2], z = p.z + v[3] }
            if free(n) and not seen[key(n)] then
                seen[key(n)] = true
                queue[#queue + 1] = n
            end
        end
    end
    return #queue == cells
end

-- A torch at c, beside the spawner at s on its side f: put from the block
-- beyond c, so it hangs on the spawner (or stands on it, on top), else
-- from beside c (hanging on what's across it, or standing on what's under
-- it).  True once there's one there.
function torchBeside(s, f, c)
    local function isTorch(n) return TORCHES[n] end
    local v = DELTA[f]
    local spots = { { x = c.x + v[1], y = c.y + v[2], z = c.z + v[3] } }
    for _, e in ipairs({ 0, 1, 2, 3 }) do
        if e ~= f and e ~= OPP[f] then
            local u = DELTA[e]
            spots[#spots + 1] = { x = c.x + u[1], y = c.y, z = c.z + u[3] }
        end
    end
    for _, p in ipairs(spots) do
        if inBox(p) and not blocked[key(p)] and goRound(p) then
            local d = dirTo(c)
            clearCell(d)                   -- (dug out if it isn't yet: ore followed, fluid dried)
            local ok, data = look(d)
            if ok and leftStanding(data.name) then
                standing(c, data.name)
                return false
            end
            local there = ok and TORCH_BLOCKS[data.name]
            if not ok and T.selectItem(isTorch) and placeDir(d) then
                there = true
                stats.spawnerTorches = stats.spawnerTorches + 1
            end
            turtle.select(1)
            if there then
                blocked[key(c)] = { x = c.x, y = c.y, z = c.z, name = "minecraft:torch" }
                opened[key(c)] = nil
                return true
            end
        end
    end
    return false
end

-- Light the spawner at s: a torch beside each of its sides and on top,
-- where that's in the tunnel and leaves a way through it.
function lightSpawner(s)
    local lit, left = 0, 0
    for _, f in ipairs({ 2, 3, 1, "up", 0 }) do
        local v = DELTA[f]
        local c = { x = s.x + v[1], y = s.y + v[2], z = s.z + v[3] }
        local b = blocked[key(c)]
        if b and TORCH_BLOCKS[b.name] then lit = lit + 1
        elseif inBox(c) and not b then
            if not stillThrough(s, c) then left = left + 1
            elseif torchBeside(s, f, c) then lit = lit + 1 end
        end
    end
    s.dark = nil
    saveBlocked()
    if lit == 0 and left > 0 then
        print(string.format("No torch can go by the spawner at (%s) without walling the tunnel off.", key(s)))
    else
        print(string.format("Lit the spawner at (%s) with %d torches%s.", key(s), lit,
            left > 0 and string.format(" (%d more would have walled the tunnel off)", left) or ""))
    end
end

-- Light the spawners found and not lit yet (on a trip, or going back,
-- they wait), then back to where it was, unless a torch went there.
warnedSpawner = false
function lightSpawners()
    if inTrip or digLimit then return end
    local list = {}
    for _, b in pairs(blocked) do
        if b.dark then list[#list + 1] = b end
    end
    if #list == 0 then return end
    if T.countItem(function(n) return TORCHES[n] end) == 0 then
        if not warnedSpawner then
            warnedSpawner = true
            print("No torches to light the spawner at (" .. key(list[1]) .. ") with: it's lit once there are.")
        end
        return
    end
    table.sort(list, function(a, b) return key(a) < key(b) end)
    local back, facing = here(), T.dir
    for _, s in ipairs(list) do lightSpawner(s) end
    if not blocked[key(back)] and goRound(back) then T.face(facing) end
end

--------------------------------------------------------------------------
-- Getting around inside the tunnel, through blocks already dug (a trip
-- home is made with a nearly full inventory): over to `via`, a finished
-- lane, if the turtle's own lane isn't dug back to the segment's first
-- slice yet; back to that slice; along its row to the start column
-- (columns are finished in order), up or down it (finished first) to row
-- 0, then back along the start column to the home.  Going back out
-- reverses that.
--------------------------------------------------------------------------
via = nil                  -- the lane before, while the turtle's lane runs back toward the home

function alongAxis(axis, target)
    while T.pos[axis] ~= target do
        local up = T.pos[axis] < target
        local d
        if axis == "x" then d = up and 1 or 3
        elseif axis == "y" then d = up and "up" or "down"
        else d = up and 0 or 2 end
        local ok, what = go(d)
        -- (past what's left standing in the way, round it)
        if not ok and not (blocked[key(neighbour(d))] and passBy(d, axis, target)) then return false, what end
    end
    return true
end

function tunnelHome()
    local first = home.z + 1
    if T.pos.z >= first then
        if via then
            alongAxis("y", via.y)
            alongAxis("x", via.x)
        end
        alongAxis("z", first)
    end
    alongAxis("x", 0)
    alongAxis("y", 0)
    alongAxis("z", home.z)
    if not T.at(home) then goRound(home) end   -- (a block on the way left standing)
    T.face(home.face)
    return T.at(home)
end

function tunnelTo(p)
    if T.pos.z < home.z + 1 then alongAxis("z", home.z + 1) end
    local lane = via or p
    alongAxis("y", lane.y)
    alongAxis("x", lane.x)
    alongAxis("z", p.z)
    alongAxis("x", p.x)
    alongAxis("y", p.y)
    if not T.at(p) then goRound(p) end         -- (a block on the way left standing)
end

--------------------------------------------------------------------------
-- At a home
--------------------------------------------------------------------------
-- How many of each item the chest on `side` holds (none if it can't be read).
function chestCounts(side) return T.containerCounts(side) or {} end

-- Top up what the turtle works with from the home's chests: a stack of
-- filler from the bulk chest (floors and seals), torches from the
-- valuables chest.
function restockKit()
    restockSet(home.bulk, FILLER, fillerKeep, UNLOAD_ROOM)
    restockSet(home.val, TORCHES, TORCH_KEEP)
    restockFuel()
    takeKitHere()
    updateWoodNeed(true)
end

-- FUEL_KEEP coal's worth of fuel on board from the home's valuables chest: the items worth least first (loose coal
-- before its blocks, which pack the spare: see packHome), and never over it.
function restockFuel()
    local counts = chestCounts(home.val)
    local names = {}
    for name in pairs(counts) do
        if T.fuel[name] and name ~= LAVA_BUCKET then names[#names + 1] = name end
    end
    table.sort(names, function(p, q)
        if T.FUEL_VALUE[p] ~= T.FUEL_VALUE[q] then return T.FUEL_VALUE[p] < T.FUEL_VALUE[q] end
        return p < q
    end)
    for _, name in ipairs(names) do
        local short = FUEL_KEEP * 80
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and T.fuel[it.name] then short = short - it.count * (T.FUEL_VALUE[it.name] or 80) end
        end
        if short <= 0 then break end
        local want = math.min(counts[name], math.floor(short / T.FUEL_VALUE[name]))
        if want > 0 then
            T.restockFrom(home.val, name, T.countItem(name) + want, { quiet = true, room = ROOM })
        end
    end
end

-- Up to `keep` of the items in `set` on board, from the chest on `side`,
-- leaving `room` slots free (ROOM).  The kinds the chest has most of
-- first, so they come aboard in whole stacks (bulk blocks of a dozen
-- kinds, a few of each, would fill every slot).
function restockSet(side, set, keep, room)
    local test = function(n) return set[n] end
    local counts = chestCounts(side)
    local names = tables.sortedKeys(counts)
    table.sort(names, function(p, q)
        if counts[p] ~= counts[q] then return counts[p] > counts[q] end
        return p < q
    end)
    for _, name in ipairs(names) do
        local n = counts[name]
        local have = T.countItem(test)
        if have >= keep then break end
        if set[name] then
            T.restockFrom(side, name, T.countItem(name) + math.min(n, keep - have), { quiet = true, room = room or ROOM })
        end
    end
end

-- Put what the turtle carries in the home's chests: bulk in the bulk
-- chest, the rest (supplies included) in the valuables chest, keeping
-- tools, a stack of filler and its torches; then restock those.  `only`
-- limits it to "bulk", or makes it "everything".  Returns true if
-- everything fit.
function unload(only, again)
    saveQuota()
    -- (ADR-0028) a valuables chest it took back, wanted again: one put back from those it carries
    if not containerOn(home.val) and ledgerGone(home.k) and bulkOk(home) and home.val == "front" then
        T.face(home.face)
        local placed
        if guardHomes then         -- (the filled cell is still the home's protected chest area)
            placed = T.withUnprotected(HOME_AREA .. home.k .. " chest", placeChest, home.face)
        else
            placed = placeChest(home.face)
        end
        if placed then
            print(string.format("Put a valuables chest back at home %d.", home.k))
            ledger[home.k] = {}
            saveLedger()
        end
    end
    if not (containerOn(home.val) and bulkOk(home)) then return false, "missing" end
    fillerDry = false                    -- (what it brings may be filler, or the chest may have some now)
    local fits, kept, torches, fuel, buckets = true, 0, 0, 0, 0
    local packFirst = packOn and not again and only == nil and home.k > 0 and home.val == "front"
    local bulkChest = containerOn(home.bulk) or wetStore()
    bulkAt = { k = home.k, takes = bulkChest and true or false }     -- (see dumpBulk)
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        if it and not T.isTool(it.name) then
            notePackable(it)
            local keep = 0
            if FILLER[it.name] and kept < fillerKeep and only ~= "everything" then
                keep = math.min(it.count, fillerKeep - kept)
                kept = kept + keep
            elseif TORCHES[it.name] and torches < TORCH_KEEP and only ~= "everything" then
                keep = math.min(it.count, TORCH_KEEP - torches)
                torches = torches + keep
            elseif T.fuel[it.name] and fuel < FUEL_KEEP * 80 and only ~= "everything" then
                local per = T.FUEL_VALUE[it.name] or 80  -- (in fuel: a coal block is ten coal's worth)
                keep = math.min(it.count, math.ceil((FUEL_KEEP * 80 - fuel) / per))
                fuel = fuel + keep * per
            elseif isScanner(it.name) and only ~= "everything" then
                keep = it.count
            elseif isUpgrade(it.name) then
                keep = it.count                  -- (a modem, a chunk controller: the turtle's own, never left in a chest)
            elseif it.name == BUCKET and buckets < 1 and only ~= "everything" then
                keep, buckets = 1, 1
            end
            local bulk = isBulk(it)
            if it.count > keep and bulk and not bulkChest then
                throwAway(s, it.count - keep)    -- (ADR-0029) no bulk chest at this home: the excess is thrown away
            elseif it.count > keep and (bulk or only == nil or only == "everything") then
                local side = bulk and home.bulk or home.val
                turtle.select(s)
                dropSide(side, it.count - keep)
                -- the chest is full: it grows into a double chest, if it can (not a wet store: it's taken back
                -- once the work has moved on, see takeWetStore, and what doesn't fit in it is thrown away)
                if turtle.getItemCount(s) > keep and not (bulk and isWetStore(home.k)) and (bulk or not packFirst)
                        and grow(home, bulk and "bulk" or "val") then
                    turtle.select(s)
                    dropSide(side, turtle.getItemCount(s) - keep)
                end
                if turtle.getItemCount(s) > keep then
                    -- a full bulk chest never stops the run: what doesn't fit is thrown away
                    if bulk then
                        throwAway(s, turtle.getItemCount(s) - keep)
                        bulkAt.takes = false
                    elseif home.k == 0 and T.fuel[it.name] then
                        -- fuel the start's chest has no room for stays aboard and goes back out: it never stops the run
                        startRoomy = false
                    else
                        fits = false
                    end
                end
            end
        end
    end
    T.tidyInventory()
    if home.val ~= "front" or home.face == T.dir then T.compactContainer(home.val) end
    if bulkChest and home.bulk ~= home.val and (home.bulk ~= "front" or home.face == T.dir) then T.compactContainer(home.bulk) end
    -- (mine.pack) the chest filling: what's in it packed into blocks of nine; and with something that didn't fit,
    -- once more, the chest growing only now, if packing didn't make the room
    if packFirst then
        if home.face == T.dir then packHome(home, false, not fits) end
        if not fits then return unload(only, true) end
    end
    if only == nil then restockKit() else noteChest(home) end
    if only ~= "everything" then keepRoom() end
    if home.k == 0 then startRoomy = roomAtStart(home.val) end     -- (see startRoomy)
    return fits, "full"
end

-- (ADR-0029, the sim of the owner's world: with the stores 128 blocks
-- apart, open water ran the turtle out of filler for its shell, too far
-- from a store to fetch more on the fuel it had) Wet ground (it keeps more
-- filler on board, or it's after some) at a home with no bulk chest: one
-- is put in under it from the spare chests (two kept for the next home),
-- a store where the water is, rather than the bulk thrown away.  The
-- turtle is at the home, facing its valuables chest.  True if it was.
function wetStore()
    if home.k == 0 or (fillerKeep <= FILLER_KEEP and not fillerWant) then return false end
    local function isChest(n) return CHEST_ITEMS[n] end
    local stock = chestCounts(home.val)
    local spare = T.countItem(isChest)
    for name, n in pairs(stock) do if CHEST_ITEMS[name] then spare = spare + n end end
    if spare < 3 then return false end
    if T.countItem(isChest) == 0 then
        for _, name in ipairs(tables.sortedKeys(stock)) do
            if CHEST_ITEMS[name] then
                T.restockFrom(home.val, name, 1, { quiet = true, room = 0 })
                break
            end
        end
    end
    -- (the SampleWorld sim: the cell flooded once dug, and drying it took the turtle down into it, turning to seal it;
    -- back up facing the tunnel, the depot's fuel read 0 and the unload after found "The chests at home 475 (z=17100)
    -- are missing.")  Facing the valuables chest again after, as it was.
    local placed = placeChest(T.sideDir(home.bulk))
    T.face(home.face)
    if not placed then return false end
    if guardHomes then
        local x, y, z = chestCell(home, home.bulk)
        T.protect(HOME_AREA .. home.k .. " bulk", x, y, z, x, y, z)
    end
    print(string.format("Wet ground: a bulk chest at home %d, a store of filler.", home.k))
    wet[home.k] = true
    return true
end

-- (the SampleWorld sim of 0.70.0: once it had met water, every home got a wet store, most grew into double chests,
-- and none came back: 43 of a small kit's 76 chests ended there, and it waited at the start one chest short of the
-- next home)  A wet store is for the water round it, so it is temporary: it stays a single chest, and once the work
-- is a regular store's spacing on (bulkEvery() homes, about 128 blocks: every home of that stretch behind the work
-- has a bulk chest, then), a trip to the start takes it back (takeWetStore).  A bulk chest at a home that keeps none
-- (not a regular store's, and not in the bulk haul mode, whose walks take back the bulk chests they empty) is one.
-- None is taken while it works in open water (or has a bulkhead or an end cap up): a lake uses up the filler of
-- store after store behind it (the same sim, with two homes' kept: 22 blocks into a lake it had none within reach).
-- `sysctl mine.takeBack=false` leaves them where they are, growing as the stores do.
wet = {}             -- home number -> true: a wet store there; false: none (looked, or taken back); nil: not looked
wetFrom = nil        -- on a trip to the start: the home it works from (wet stores are kept by how far behind it they are)
function isWetStore(k) return takeBackOn and k > 0 and not hasBulkStore(k) end
-- Home k's wet store (if it has one) is one the work at home `working` has left behind.
function wetLeftBehind(k, working)
    return isWetStore(k) and k <= working - bulkEvery() and not (waterMode or capZ or bulkheadZ)
        and not (grown[k] and type(grown[k].bulk) == "number")
end

-- The turtle is at home h, a wet store under it (over it, in a tunnel going down) the work has left behind: emptied
-- (up to a stack of filler kept, for the holes on the way; the rest of the bulk thrown behind the home, as at any home
-- with no bulk chest), dug, and its floor cell filled.  The chest goes on with the supplies.  Never a grown one (from
-- before they stopped growing), nor one with anything but bulk in it that won't fit aboard: a dug chest spills what
-- it holds.  It needs a free slot to empty it through (`out`, on the way out from the start; three on the walk back),
-- and a bulk block to fill the cell with.  True if it was taken.
function takeWetStore(h, out)
    local k = h.k
    if wet[k] == false or not wetLeftBehind(k, wetFrom or 0) then return false end
    wet[k] = containerOn(h.bulk)
    if not wet[k] then return false end
    -- (on the walk back the valuables of the homes still to come want the slots: three free, as takeBack asks)
    if T.freeSlots() < (out and 1 or 3) then return false end
    local function isFiller(n) return FILLER[n] end
    -- (ADR-0034) working at the wet front: its filler goes on to the depot there, in the room the way out leaves; so
    -- not on the walk back (its slots are the valuables'), where it would be thrown away
    local front = wetFront(wetFrom)
    if front and not out then
        for name in pairs(chestCounts(h.bulk)) do
            if FILLER[name] then return false end
        end
    end
    local d, facing = T.sideDir(h.bulk), T.dir
    T.face(2)                              -- (thrown back along the tunnel, as throwAway does)
    local emptied = false
    for _ = 1, 2 * CHEST_SLOTS do
        if next(chestCounts(h.bulk)) == nil then emptied = true; break end
        -- a stack out into a free slot (a suck can bring more than a stack of a kind: every slot it changed is seen to)
        local before, free = {}, nil
        for s = 16, 1, -1 do
            before[s] = turtle.getItemCount(s)
            if before[s] == 0 then free = s end
        end
        if not free then break end
        turtle.select(free)
        if not suckDir(d) then break end
        for s = 1, 16 do
            local got = turtle.getItemCount(s) - before[s]
            local it = got > 0 and turtle.getItemDetail(s, true)
            if it and isBulk(it) then
                -- filler it's short of stays aboard, while that leaves a slot to work through
                local keep = FILLER[it.name] and (front and out and T.freeSlots() >= UNLOAD_ROOM
                    or T.countItem(isFiller) - got < FILLER_KEEP and T.freeSlots() >= 2)
                if not keep then
                    turtle.select(s)
                    turtle.drop(got)
                    stats.thrown = stats.thrown + got
                end
            end
        end
    end
    turtle.select(1)
    T.face(facing)
    T.tidyInventory()
    local function holdsChest(n, it) return CHEST_ITEMS[n] and it.count < 64 end
    if not emptied or T.countItem(isFiller) == 0 or (T.freeSlots() == 0 and not T.findSlot(holdsChest)) then return false end
    if not digChestAt(d, HOME_AREA .. k .. " bulk") then return false end
    putFiller(d)
    wet[k] = false
    stats.wetBack = stats.wetBack + 1
    if front and out then
        print(string.format("Took back the wet store at home %d: %d bulk blocks aboard, on to the depot at home %d.", k,
            T.countItem(isFiller), wetFrom))
    end
    return true
end

-- After an unload, UNLOAD_ROOM slots free: else the bulk blocks it keeps
-- aboard (in open water FILLER_KEEP_WATER of them, in part stacks of
-- whatever it dug) leave it about ROOM, and the next block of a new kind
-- it digs sends it home again, a trip a block.  The smallest stacks go to
-- the bulk chest (or the floor, if it's full) till there's room.
function keepRoom()
    while T.freeSlots() < UNLOAD_ROOM do
        local slot, least
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and FILLER[it.name] and (not least or it.count < least) then slot, least = s, it.count end
        end
        if not slot then return end
        turtle.select(slot)
        dropSide(home.bulk, least)
        local left = turtle.getItemCount(slot)
        if left > 0 then
            throwAway(slot, left)
            bulkAt.takes = false               -- (the bulk chest is full: see dumpBulk)
        end
        if turtle.getItemCount(slot) > 0 then return end   -- (nowhere to put it)
    end
end

-- Out of filler at a home whose bulk chest has none: a home's bulk chest
-- holds what the segment after it dug, so a cavern there leaves little.
-- Take a load from the homes behind, the nearest first, and come back.
-- Found none anywhere: fillerDry, so filling the floor doesn't send it
-- looking again for every hole (till it next unloads).
-- `downTo`: no further back than home `downTo` (a spur comes before the homes past it).
fillerWant = nil     -- (open water) how many it needs: fetched from behind if the home is short
function fillerFromBehind(downTo)
    local function isFiller(n) return FILLER[n] end
    local want = fillerWant or 1
    if T.countItem(isFiller) >= want then return end
    local working = home
    -- (ADR-0034) at the wet front, a full load from each home it walks to: the rest waits in the working home's chest
    local load = wetFront(working.k) and math.huge or fillerKeep
    for k = working.k - 1, downTo or 0, -1 do
        if not fuelToGoOn(2 * (working.z - homeAt(k).z)) then break end
        home = homeAt(k)
        if not tunnelHome() then break end
        restockSet(home.bulk, FILLER, load, UNLOAD_ROOM)
        if T.countItem(isFiller) >= want then
            print(string.format("Took %d bulk blocks from home %d.", T.countItem(isFiller), k))
            break
        end
    end
    home = working
    if not tunnelHome() then stop("Couldn't get back to home " .. home.k .. " from " .. T.posString()) end
    fillerDry = T.countItem(isFiller) == 0
end

-- unload, or stop the job if a chest is missing or full.  A home's
-- valuables chest that's full (grown, or with no chest to grow it) sends
-- the turtle hauling to the start and back (mine.haul), and only the
-- start's being full stops it.
function unloadOrStop(only)
    local ok, why = unload(only)
    -- (mine.pack) the valuables are all in this chest, whole stacks: one load makes the room, and the rest is the
    -- next load's (every trip a full one: trips for what is left of a chest go back half empty)
    if not ok and why == "full" and haulWhenFull and home.k > 0 and packLoad and home.k == lastHome
            and goForward(chestCounts(home.val)) then
        viaStart(string.format("The valuables chest at home %d (z=%d) is full", home.k, home.z))
        ok, why = unload(only)
    end
    if not ok and why == "full" and haulWhenFull and home.k > 0 then
        viaStart(string.format("The valuables chest at home %d (z=%d) is full", home.k, home.z), { all = true })
        ok, why = unload(only)
    end
    if not ok then
        local where = home.k == 0 and "the start" or string.format("home %d (z=%d)", home.k, home.z)
        stop(why == "missing" and ("The chests at " .. where .. " are missing.")
            or ("The valuables chest at " .. where .. " is full."))
    end
end

-- Throw n of slot s away, back along the tunnel (bulk with no room for it
-- anywhere: it despawns in five minutes).
function throwAway(s, n)
    local facing = T.dir
    T.face(2)
    turtle.select(s)
    turtle.drop(n)
    T.face(facing)
    stats.thrown = stats.thrown + n
end

-- Whether a chest's counts hold supplies beyond a home's fuel stock (the
-- last home's, still to be fetched or moved forward).
function hasSupplies(counts)
    local fuel, big = 0, 0
    for name, n in pairs(counts) do
        if T.fuel[name] then fuel, big = fuel + n * (T.FUEL_VALUE[name] or 80), math.max(big, T.FUEL_VALUE[name] or 80)
        elseif isSupply(name) then return true end
    end
    return fuelOver(fuel, big, FUEL_STOCK * 80)
end

-- How many slots the container on `side` has (0 if none).
function containerSize(side)
    local ok, n = pcall(peripheral.call, side, "size")
    return ok and tonumber(n) or 0
end

-- Dig the chest in direction d: mine digs no chest otherwise.  `area`,
-- the protected area it's in, is let go of for it.  True if it was dug.
function digChestAt(d, area)
    local before = T.cfg.digContainers
    T.cfg.digContainers = true
    local ok, dug = pcall(function()
        if guardHomes and area then return T.withUnprotected(area, T.digDir, d) end
        return T.digDir(d)
    end)
    T.cfg.digContainers = before
    if not ok then error(dug, 0) end
    if dug and guardHomes and area then T.unprotect(area) end
    return dug
end

-- A home's chest (kind "val" or "bulk") is full: put a second chest beside
-- it, which joins it into a double chest.  Both of a home's chests were
-- placed facing the wall, so they face into the tunnel, and a chest
-- placed the same way one block along the tunnel joins them: the
-- valuables one at z-1 (z+1 when a torch niche is at z-1), the bulk one
-- at z-1.  Only with a chest to spare beyond the two the next home takes,
-- and only at a home (not the start).  One that doesn't join (a barrel
-- there, or one placed some other way) is taken back.  The turtle starts
-- and ends at the home, facing its wall.  True once the chest has grown.
function grow(h, kind)
    if h.k == 0 or (grown[h.k] and grown[h.k][kind] ~= nil) then return false end
    local spare = T.countItem(GROW_CHEST) + (chestCounts(h.val)[GROW_CHEST] or 0) - (h.k == lastHome and 2 or 0)
    if spare < 1 then return false end
    if T.countItem(GROW_CHEST) == 0 then T.restockFrom(h.val, GROW_CHEST, 1, { quiet = true, room = 0 }) end
    if T.countItem(GROW_CHEST) == 0 then return false end
    local wasTrip = inTrip
    inTrip = true                  -- (no trips home from here: it's at home)
    local d = kind == "val" and h.face or T.sideDir(h.bulk)
    local at
    for _, z in ipairs(kind == "val" and { h.z - 1, h.z + 1 } or { h.z - 1 }) do
        if z >= 1 and z <= LENGTH and alongAxis("z", z) then
            T.face(h.face)
            local ok, data = look(d)
            if not (ok and (TORCH_BLOCKS[data.name] or protected(data.name))) and placeChest(d, GROW_CHEST) then
                at = z
                break
            end
        end
    end
    local joined = at and containerSize(sideOf(d)) >= 2 * CHEST_SLOTS
    local name = kind == "val" and "valuables" or "bulk"
    if at and not joined then
        digChestAt(d)
        print(string.format("The chest put beside home %d's %s chest didn't join it; took it back.", h.k, name))
    end
    if joined and kind == "val" then roomAboveChest(h, at) end
    alongAxis("z", h.z)
    T.face(h.face)
    inTrip = wasTrip
    grown[h.k] = grown[h.k] or {}
    if not joined then
        grown[h.k][kind] = false
        return false
    end
    grown[h.k][kind] = at
    saveGrown()
    protectHome(h)
    stats.grown = stats.grown + 1
    print(string.format("Home %d's %s chest is a double chest now (z=%d and %d).", h.k, name, h.z, at))
    return true
end

-- The second chest of home h's valuables chest, once that's empty: dug
-- (the chest goes back with the supplies) and the wall filled.  The
-- turtle starts and ends at the home, facing its wall.
function pickUpGrown(h)
    local z = grown[h.k] and grown[h.k].val
    if type(z) ~= "number" then return end
    -- what's left (a home's fuel stock) comes out first: which half holds
    -- which slots can't be seen, and a dug half spills its own
    local left = chestCounts("front")
    local okList, slots = pcall(peripheral.call, "front", "list")
    local stacks = 0
    for _ in pairs(okList and slots or {}) do stacks = stacks + 1 end
    if stacks + 1 > T.freeSlots() then return end
    local taken = {}
    for _, name in ipairs(tables.sortedKeys(left)) do
        local before = T.countItem(name)
        T.restockFrom("front", name, before + left[name], { quiet = true, room = 0 })
        taken[name] = T.countItem(name) - before
    end
    local dug = false
    if next(chestCounts("front")) == nil then
        dug = digGrown(h, z)
        if dug then stats.pickedUp = stats.pickedUp + 1 end
    end
    for _, name in ipairs(tables.sortedKeys(taken)) do       -- back in, into the chest that's left
        local n = taken[name]
        for s = 16, 1, -1 do
            if n <= 0 then break end
            local it = turtle.getItemDetail(s)
            if it and it.name == name then
                turtle.select(s)
                local was = it.count
                dropSide("front", math.min(n, was))
                n = n - (was - turtle.getItemCount(s))
            end
        end
    end
    turtle.select(1)
    return dug
end

-- Dig the second chest of home h's valuables chest, at z (its half empty: a dug half spills its own stacks), and
-- fill the wall.  The turtle starts and ends at the home, facing its wall.  True if it was dug.
function digGrown(h, z)
    -- a block to fill the wall with, from the bulk chest below
    if T.countItem(function(n) return FILLER[n] end) == 0 and containerOn(h.bulk) then
        restockSet(h.bulk, FILLER, 1)
    end
    alongAxis("z", z)
    T.face(h.face)
    local dug = false
    local ok, data = look(h.face)
    if ok and data.name == GROW_CHEST and digChestAt(h.face, HOME_AREA .. h.k .. " chest2") then
        dug = true
        putFiller(h.face)
        grown[h.k].val = nil
        saveGrown()
    end
    alongAxis("z", h.z)
    T.face(h.face)
    return dug
end

-- (the owner, 2026-11-30: a 6x6's homes kept double chests holding 25 stacks, a single chest's worth, the slots
-- scattered over both halves by the supplies taken out of them) Leaving home h for the next, its valuables chest
-- grown into a double chest: tidied, and if what's in it fits in one chest, it's all moved into the home's own half
-- and the second chest dug and carried on (a supply for the homes ahead), the wall filled.  Which half holds slots
-- 1-27 is in the home chest's block state: the "right" one's (the game puts it first); with no "left" or "right"
-- there (another kind of chest), it stays double.  The turtle starts and ends at the home, facing its valuables chest,
-- with room aboard for the chest.  True if it shrank.
function shrinkGrown(h)
    local z = grown[h.k] and grown[h.k].val
    if type(z) ~= "number" or h.val ~= "front" then return false end
    T.face(h.face)
    local size = containerSize("front")
    if size < 2 * CHEST_SLOTS then return false end
    local ok, data = look(h.face)
    local kind = ok and data.state and data.state.type
    if kind ~= "left" and kind ~= "right" then return false end
    if T.freeSlots() == 0 and not T.selectItem(function(n, it) return n == GROW_CHEST and it.count < 64 end) then
        return false
    end
    T.compactContainer("front")
    local chest = peripheral.wrap("front")
    local self = peripheral.getName(chest)
    local half = math.floor(size / 2)
    local items = chest.list()
    local stacks = 0
    for _ in pairs(items) do stacks = stacks + 1 end
    if stacks > half then return false end
    local lo = kind == "right" and 1 or half + 1           -- the home's own half
    local hi = lo + half - 1
    local free = {}
    for s = lo, hi do if not items[s] then free[#free + 1] = s end end
    for s = 1, size do
        local it = items[s]
        if it and (s < lo or s > hi) then
            local to = table.remove(free, 1)
            if not to or chest.pushItems(self, s, it.count, to) ~= it.count then return false end
        end
    end
    for s in pairs(chest.list()) do
        if s < lo or s > hi then return false end           -- (something left in the other half: it stays double)
    end
    if not digGrown(h, z) then return false end
    T.compactContainer("front")
    stats.shrunk = stats.shrunk + 1
    print(string.format("Home %d's valuables chest is a single chest again (%d stacks); took the other back.", h.k, stacks))
    return true
end

function refuel() T.refuelFrom(home.val, fuelGoal + home.z) end

-- (The tank holds 20,000, and a walk to the start and back out is twice the tunnel's length: past z=9,935 the tank
-- alone never has it, and it waited at the start for ever with fuel in the chest.)  Fuel for `need` moves: in the
-- tank, or with the fuel items it carries, which are burnt as the tank runs down (T.ensureFuel).
function haveFuelFor(need) return T.hasFuel(need) or T.totalFuelAvailable() >= need end

-- The fuel for `need` moves from the container on `side`: burnt into the tank as far as the tank holds, and what's
-- over that taken aboard as fuel items (FUEL_ROOM slots stay free).  True with it.
FUEL_ROOM = 2
function fuelUp(side, need)
    if haveFuelFor(need) then return true end
    T.refuelFrom(side, need)
    local limit = turtle.getFuelLimit()
    if T.hasFuel(need) or type(limit) ~= "number" or turtle.getFuelLevel() < limit then return haveFuelFor(need) end
    local counts = chestCounts(side)
    for _, name in ipairs(tables.sortedKeys(counts)) do
        local short = need - T.totalFuelAvailable()
        if short <= 0 or T.freeSlots() <= FUEL_ROOM then break end
        local per = T.fuel[name] and name ~= LAVA_BUCKET and T.FUEL_VALUE[name]
        if per and per > 0 then
            T.restockFrom(side, name, T.countItem(name) + math.min(counts[name], math.ceil(short / per)),
                { quiet = true, room = FUEL_ROOM })
        end
    end
    turtle.select(1)
    return haveFuelFor(need)
end

-- Enough fuel to do some work and still get back to the start?  The fuel
-- it carries counts: the tank is topped up from it on the way (T.ensureFuel).
-- (ADR-0035 D2) The owner: "we always need to have enough coal to bring the remaining resources in chests back to the
-- start, along with the chests themselves."  By the ledger: every standing chest's goods (its bulk stays) and the
-- chests, in loads of HOME_RUN_ROOM slots from the furthest back, each load a walk out and back from the start (2 x
-- its z; the chests last, from the nearest).  Returns that fuel, the loads, and the fuel it can reach for it: the
-- tank, what it carries, the chests' fuel, and the lava wells' (a tank's worth at most).
function homeRun()
    local list, chests = {}, 0
    for k = 1, lastHome do
        local e = ledger[k]
        if type(e) == "table" then
            local slots = 0
            for name, n in pairs(e) do
                if not isBulk({ name = name }) or isSupply(name) then slots = slots + slotsOf(n) end
            end
            chests = chests + (hasBulkStore(k) and 2 or 1)
            if slots > 0 then list[#list + 1] = { z = homeAt(k).z, slots = slots } end
        end
    end
    table.sort(list, function(a, b) return a.z > b.z end)
    if chests > 0 then list[#list + 1] = { z = homeAt(1).z, slots = slotsOf(chests) } end
    local need, loads, load = 0, 0, 0
    for _, c in ipairs(list) do
        local s = c.slots
        while s > 0 do
            if load == 0 then need, loads = need + 2 * c.z, loads + 1 end
            local take = math.min(s, HOME_RUN_ROOM - load)
            load, s = load + take, s - take
            if load >= HOME_RUN_ROOM then load = 0 end
        end
    end
    local have = T.totalFuelAvailable()
    for k = 1, lastHome do
        local has = ledgerHas(k)
        if has and not has.gone then have = have + (has.fuelWorth or 0) end
    end
    local limit = turtle.getFuelLimit()
    if wellsOn and T.countItem(BUCKET) > 0 and type(limit) == "number" then
        local lava = 0
        for _, n in pairs(wells) do lava = lava + 1000 * n end
        have = have + math.min(lava, limit)
    end
    return need, loads, have
end

function fuelToGoOn(extra)
    local need = home.z + T.cfg.fuelMargin + (extra or FUEL_WORK)
    return T.hasFuel(need) or T.totalFuelAvailable() >= need
end

-- (the field, 2026-11-30) The fuel to carry out from the start for the work past home `at`: a segment's (fuelGoal)
-- for each home the chests on board will build (two each), at least one, fewer where the tunnel ends sooner.  So a
-- walk out the tunnel's length pays for itself: one segment's fuel at a time made a tunnel 2,400 long walk back for
-- fuel after every segment, with the start's top chest full of it.  The tank carries the way out and back.
function fuelToCarry(at)
    local homes = math.max(1, math.floor(T.countItem(function(name) return CHEST_ITEMS[name] end) / 2))
    if LENGTH ~= math.huge then homes = math.min(homes, math.max(1, math.ceil((LENGTH - at.z) / SPACING))) end
    return homes * fuelGoal
end

-- (the SampleWorld sim of 0.70.0: with its working home dry at z=1584, it walked to the start, where there was no
-- fuel either, and back out 15 times, 3,168 moves each, on the 4,000 fuel it took from the homes it passed, and came
-- back out each time with a few hundred to work with, till the homes were dry)  Short of fuel at the working home:
-- the fuel in the homes behind (their stocks and stashes, by the ledger), from the nearest back as far as it takes
-- for `need` (fuel to work with, on top of the way to the start) and BEHIND_FLOAT more, burnt into the tank at each;
-- then back to the working home.  When no reach of homes covers `need` and the walk there and back, it doesn't
-- move: false, and the start is next (viaStart).  What it took is noted (borrowed, and the ledger: stashShort), and
-- put back on the next way out from the start, as a haul's is.  (ADR-0031 keeps the stashes for the walks out and
-- back; the walk to the start for fuel emptied them just the same, for nothing.)
-- True with the fuel to go on, back at the working home.  False where the homes had less than the ledger said, at
-- the home behind it got to (home is that one: the caller goes on to the start from there).
-- (ADR-0033) `paying`: only a reach of homes whose fuel is worth the walk (see paysToFetch); the homes further back
-- come after a hunt for fuel (fuelInTunnel).
BEHIND_FLOAT = 6000  -- fuel fetched beyond the need: a trip back along the tunnel is for more than the next few moves
borrowed = {}        -- homes whose fuel stock it took forward (not kept over a restart: the stashes' are, by the ledger)
-- (ADR-0033) The homes' fuel `sum`, `d` blocks back, is worth the walk while the walk there and back costs at most
-- 1/PAY_SHARE of it.  (The SampleWorld sim of the homes' coal first: in a lake 9,000 blocks out, it walked from home
-- 257 back to home 20 and back for 19,240 fuel, burning 17,000 of it, and dug no spur for fuel, with the homes nearer
-- long dry; the run ended waiting at the start, 16,000 short.)  A spur at hand costs about 100 moves for the 1,600 it
-- is expected to find (SPUR_FUEL_GUESS): a walk that costs more than an eighth of the fuel waits till after them.
-- (The far bench of 0.74.0 at a half: it walked from home 279 back to 196 and on back to 56, 3,000 blocks at a time,
-- for 12,000 to 18,000 fuel each, and never dug a spur for fuel; the owner: no walk of 5,000 blocks back for fuel
-- when spurs closer would give it.  The homes' coal isn't lost: the walks back to the start take it.)
PAY_SHARE = 8
function paysToFetch(sum, d) return 2 * d * PAY_SHARE <= sum end
-- The fuel the homes behind `working` hold that's worth the walk: the most a paying reach of them gives.
function payingBehind(working)
    local sum, best = 0, 0
    for k = working.k - 1, 1, -1 do
        local has = ledgerHas(k)
        local worth = has and not has.gone and has.fuelWorth or 0
        if worth > 0 then
            sum = sum + worth
            if paysToFetch(sum, working.z - homeAt(k).z) then best = sum end
        end
    end
    return best
end
-- The walk a spur for fuel must leave the fuel for, from home `working`: back to where the homes behind (by the
-- ledger, taken on the way) hold the rest of the way to the start, else to the start.  (The SampleWorld sim: with
-- the way to the start kept back, a turtle short of fuel deep in the tunnel never had the fuel for a spur, and none
-- was dug in a run of 10,000 blocks; it walked 5,000 blocks back to homes 140 to 128 instead, for 15,306 fuel.)
function spurReserve(working)
    local sum = 0
    for k = working.k - 1, 1, -1 do
        local has = ledgerHas(k)
        sum = sum + (has and not has.gone and has.fuelWorth or 0)
        local z = homeAt(k).z
        if sum >= z + T.cfg.fuelMargin then return working.z - z end
    end
    return working.z
end
function fuelFromBehind(need, paying)
    local level = turtle.getFuelLevel()
    if level == "unlimited" or not useLedger or home.k < 2 then return false end
    local working = home
    local base = working.z + T.cfg.fuelMargin
    local limit = turtle.getFuelLimit()
    local have = T.totalFuelAvailable()
    local want = math.min(base + need + BEHIND_FLOAT, limit)
    local function worthAt(k)
        local has = ledgerHas(k)
        return has and not has.gone and has.fuelWorth or 0
    end
    -- the plan: the nearest reach of homes that gives it all, else the one that leaves the most
    local sum, reach, most = 0, nil, base + need - 1
    for k = working.k - 1, 1, -1 do
        local worth = worthAt(k)
        if worth > 0 then
            local d = working.z - homeAt(k).z
            sum = sum + worth
            local net = math.min(have + sum - 2 * d, limit - d)
            if not paying or paysToFetch(sum, d) then
                if net > most then reach, most = k, net end
                if net >= want then break end
            end
        end
    end
    if not reach then return false end
    local was = { inTrip = inTrip, lowFuel = T.cfg.lowFuel, fuelTrip = T.fuelTrip }
    inTrip, T.fuelTrip = true, nil
    T.cfg.lowFuel = 1                       -- (the tank holds the way back to the start: it only gets nearer)
    local before, from = turtle.getFuelLevel(), nil
    local function enough(extra) return T.hasFuel(base + extra + working.z - T.pos.z) end
    for k = working.k - 1, 1, -1 do
        -- (past the plan's reach the ledger was wrong: on, a home at a time, while there's any left to try)
        if k < reach and enough(need) then break end
        if worthAt(k) > 0 or ledger[k] == nil then
            local h = homeAt(k)
            alongAxis("z", h.z)
            if not T.at(h) then goRound(h) end
            home = h
            T.face(h.face)
            if containerOn("front") then
                T.refuelFrom("front", want + working.z - h.z)
                noteChest(h)
                if fuelWorthIn("front") < stockOf(k) * 80 then borrowed[k] = true end
                from = from or k
            end
            if enough(need + BEHIND_FLOAT) or T.hasFuel(limit) then break end
        end
    end
    local got = turtle.getFuelLevel() - before + (working.z - T.pos.z)      -- (what it took, the walk here aside)
    local ok = enough(need)
    if ok then
        local back = home.k
        alongAxis("z", working.z)
        if not T.at(working) then goRound(working) end
        T.face(working.face)
        home = working
        print(string.format("Fuel from the homes behind (%d back to %d): %d (fuel %s).", from or back, back, got,
            tostring(turtle.getFuelLevel())))
    else
        print(string.format("The homes behind had less fuel than the ledger said (%d from %d back to %d): on to the start from here.",
            got, working.k - 1, home.k))
    end
    T.cfg.lowFuel, T.fuelTrip, inTrip = was.lowFuel, was.fuelTrip, was.inTrip
    return ok and fuelToGoOn(need)
end

-- (ADR-0033) Short of `need` at home `working`: (ADR-0035 D7, the owner) the nearest well with lava first, then the
-- homes behind worth the walk, then spurs for fuel, then the homes further back.  True with the fuel to go on; false,
-- and the start is next.
function fuelInTunnel(need, working)
    local function short() return not fuelToGoOn(need) end
    if not short() or fuelFromWell(need, working) or fuelFromBehind(need, true) then return true end
    if short() and home == working then fuelSpurs(need, working) end
    if short() and home == working then fuelFromBehind(need) end
    return not short()
end

-- The fuel the homes before home `upTo` hold, by the ledger (their stocks and stashes too), in fuel.  `reach`: only
-- the homes the turtle can walk to from the start and back on that much fuel.
function fuelBehind(upTo, reach)
    local n = 0
    for k = 1, upTo - 1 do
        local has = ledgerHas(k)
        if has and not has.gone and has.fuelWorth and (not reach or 2 * homeAt(k).z + T.cfg.fuelMargin <= reach) then
            n = n + has.fuelWorth
        end
    end
    return n
end

-- Go home, unload and refuel, and come back to this exact spot and
-- facing (up the vein too, if in one).
function trip(why)
    if inTrip then return end
    inTrip = true
    local back, facing = here(), T.dir
    local path = trail
    print(string.format("%s at %s: back to home %d.", why, T.posString(), home.k))
    -- (turtle 40, under an ocean: out of a fetch's path for room, the path stayed open while it was away, and water
    -- that reached its far end ran down it into the tunnel) each step out sealed behind, as stepping back does
    for i = #path, 1, -1 do
        retreat(path[i])
        sealBehind(path[i])
    end
    trail = {}                     -- out of the vein (also if the job stops here)
    local spot = here()
    if not tunnelHome() then stop("Couldn't get back to home " .. home.k .. " from " .. T.posString()) end
    unloadOrStop()
    -- (the sim, 2026-12-04: a lake at z=8,640 stopped the job asking for 36 cobblestone the start's bottom chest held,
    -- 8,640 blocks back, beyond what the tank could walk to and back) short of the bulk blocks for the shell, with none
    -- in the homes behind it could reach: back to the start for them, as for chests (waiting there for some if none)
    -- (ADR-0033) deep in the tunnel (or with no waiting at the start), a spur for them first, from the dry segment
    -- before the lake: the homes behind only as far back as that, then the spur, then the homes past it.  (The
    -- SampleWorld sim: in a lake 2,000 blocks of homes behind had no bulk left, and the walk to look burnt the fuel
    -- a spur needed.)
    local function fillerShort() return fillerWant and T.countItem(isFiller) < math.min(fillerWant, 64) end
    local spurFirst = fillerWant and spursOn and (deepAt(home) or not waitSupplies)
    fillerFromBehind(spurFirst and nearestDrySegment(home) or nil)
    if fillerShort() and spurFirst then
        bulkSpurs(fillerLoad(fillerWant, home.k), home)
        -- (the SampleWorld sim: 6 fuel short of the spur's walk, it walked 18,000 blocks to the start for the blocks,
        -- with fuel in the homes behind) the fuel from the homes behind, and the spur again
        -- (and a lake's run of segments: the nearest with a place left, 750 blocks further back than the nearest dry)
        local seg = fillerShort() and bulkSpurSegment(home)
        if seg then
            local working = home
            local spurFuel = 2 * (home.z - seg.z2) + 2 * SPUR_BULK_MAX + FUEL_WORK
            -- (the SampleWorld sim: each bulk spur by a lake at z=10,116 walked 5,000 blocks back for its fuel, 15,000
            -- for 10,000 of walking) the fuel as a trip for fuel takes it: the homes behind that pay, then spurs
            if not fuelToGoOn(spurFuel) then
                if fuelInTunnel(spurFuel, working) then
                    bulkSpurs(fillerLoad(fillerWant, home.k), home)
                elseif home ~= working then
                    home = working
                    if not tunnelHome() then stop("Couldn't get back to home " .. home.k .. " from " .. T.posString()) end
                end
            end
        end
        if fillerShort() then fillerFromBehind() end
    end
    if fillerShort() and waitSupplies then
        viaStart(string.format("Out of bulk blocks for the shell at z=%d", back.z), { filler = fillerWant })
    end
    if fillerWant then fillerDry = T.countItem(isFiller) == 0 end
    refuel()
    -- (the sim, 2026-11-30) the way back out to the spot and the path from it, and home again, on top of the work:
    -- deep in a shaft's fetch that's hundreds of moves, and without it a trip for fuel came back to the spot short
    -- again at once, round and round, till the homes' fuel stocks were gone and it ran dry on the way to the start
    local outThere = 2 * (math.abs(spot.x - home.x) + math.abs(spot.y - home.y) + math.abs(spot.z - home.z) + #path)
    -- (ADR-0033) the fuel in the homes behind first, then spurs for it, at any depth (the owner: the coal in the
    -- chests first, a hunt for it only once that's gone): fuelInTunnel
    local working = home
    local need = FUEL_WORK + outThere
    local function fuelShort() return not fuelToGoOn(need) end
    if fuelShort() and not fuelInTunnel(need, working) then
        if fuelShort() then
            if not waitSupplies then stop("Not enough fuel left to go on and still get back.") end
            -- (the SampleWorld sim of 0.73.1: in a lake, the bulk blocks it carried for the shell stayed in the start's
            -- bottom chest, and it stopped for them back at work, then ran dry walking back) the shell's along too
            viaStart("Low on fuel", { fuel = need, working = working, filler = fillerWant })
        end
    end
    tunnelTo(spot)
    for _, d in ipairs(path) do go(d) end
    trail = path
    T.face(facing)
    if not T.at(back) then
        print("Couldn't get back to (" .. key(back) .. "); carrying on from " .. T.posString())
    end
    inTrip = false
end

-- Take supplies (chests and fuel) from the home's valuables chest while
-- there's room, leaving a stock of FUEL_STOCK fuel items in every home but
-- the start, so there's fuel along the tunnel for a resume from any home
-- (and the next tunnel's turtle).  `room`: slots to leave free (1).
-- Returns how many it took, and whether any are left to come back for
-- (the stock doesn't count).  (ADR-0031) `fuelCap`: fuelNeed is a cap, not a
-- need: whole items under it, and the fuel over it isn't more to come back for.
function takeSupplies(room, fuelNeed, fuelCap)
    -- (ADR-0031: a stash fills from what the cap leaves, not from this.  The stock is FUEL_STOCK coal's worth, in
    -- fuel: of coal blocks one is left, not eight)
    local took, stock = 0, home.k > 0 and FUEL_STOCK * 80 or 0
    local counts = chestCounts(home.val)
    -- (the owner, 2026-11-30) `fuelNeed`: fuel items only up to that much fuel, less what it carries (going back out
    -- from the start, it takes what it needs, not the start's whole stock).  A function is asked once the rest is
    -- on board (fuelToCarry counts the chests taken)
    local fuelLeft = math.huge
    local function leaveOf(name, n)
        if not T.fuel[name] then return 0 end
        local per = T.FUEL_VALUE[name] or 80
        local leave = math.min(n, math.ceil(stock / per))
        stock = math.max(0, stock - leave * per)
        return leave
    end
    local names = tables.sortedKeys(counts)
    for pass = 1, 2 do                     -- the rest first, then the fuel
        if pass == 2 and fuelNeed then
            fuelLeft = type(fuelNeed) == "function" and fuelNeed() or fuelNeed
            for sl = 1, 16 do
                local it = turtle.getItemDetail(sl)
                if it and T.FUEL_VALUE[it.name] then fuelLeft = fuelLeft - it.count * T.FUEL_VALUE[it.name] end
            end
        end
        for _, name in ipairs(names) do
            local n = counts[name]
            if isSupply(name) and (pass == 2) == (T.fuel[name] and true or false) then
                local want = n - leaveOf(name, n) - benchKept(name)
                local per = T.fuel[name] and T.FUEL_VALUE[name]
                if per and fuelNeed then want = math.min(want, math.max(0, (fuelCap and math.floor or math.ceil)(fuelLeft / per))) end
                if want > 0 then
                    local before = T.countItem(name)
                    T.restockFrom(home.val, name, before + want, { quiet = true, room = room or 1 })
                    took = took + T.countItem(name) - before
                    if per and fuelNeed then fuelLeft = fuelLeft - (T.countItem(name) - before) * per end
                end
            end
        end
    end
    -- (ADR-0031 D3) fuel up to `fuelNeed` taken: what's over it isn't more to come back for.  A cap is reached when
    -- not another coal block's worth fits under it; short of that (a load is only what fits beside the rest), the fuel
    -- left is more to come back for.  (The SampleWorld sim of 0.69.0: capped after one load, the leading homes got a
    -- third of their fuel, the front ran dry at home 52 and it walked to the start and back 46 times.)
    local capped = (fuelCap and fuelLeft < 800) or (fuelNeed and fuelLeft <= 0)
    counts, stock = chestCounts(home.val), home.k > 0 and FUEL_STOCK * 80 or 0
    for _, name in ipairs(tables.sortedKeys(counts)) do
        if isSupply(name) and not (capped and T.fuel[name]) and counts[name] > leaveOf(name, counts[name]) + benchKept(name) then
            return took, true
        end
    end
    return took, false
end

-- Put the supplies the turtle carries in the valuables chest in front.
-- False (keeping them) if there's no chest there: dropped at nothing,
-- they'd land on the ground, and at a minecart, in it.
function leaveSupplies()
    if not containerOn("front") then return false end
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it and isSupply(it.name) then
            turtle.select(s)
            turtle.drop()
        end
    end
    turtle.select(1)
    return true
end

-- The side ("front", "top" or "bottom") that is direction d.
function sideOf(d) return d == "up" and "top" or d == "down" and "bottom" or "front" end

-- Clear what isn't a block out of the space in direction d: a minecart
-- there (mineshafts have them) is hit until it breaks, and the minecart
-- and anything it spills are picked up.
function clearEntities(d)
    for _ = 1, 20 do
        if not attackDir(d) then break end
    end
    for _ = 1, 30 do
        if T.freeSlots() == 0 or not suckDir(d) then break end
    end
    turtle.select(1)
end

-- Dig out the block on side `d` (outside the tunnel) and put a chest there.
-- True once a chest is really there: placing a chest where a minecart
-- stands only right-clicks the minecart, which turtle.place counts as
-- placed.
function placeChest(d, only)
    for _ = 1, 10 do
        local ok, data = look(d)
        if not ok then break end
        if protected(data.name) then return T.isContainer(data.name) end
        if FLUID[data.name] then
            dry(d)
            ok, data = look(d)
            if not ok or FLUID[data.name] then break end
        end
        if not digDir(d) then return false end
    end
    for _ = 1, 3 do
        clearEntities(d)
        if not T.selectItem(function(n) if only then return n == only end return CHEST_ITEMS[n] end) then
            return false
        end
        placeDir(d)
        turtle.select(1)
        if containerOn(sideOf(d)) then filledIn(d); return true end
    end
    return false
end

-- A chest can't be opened with a solid block on top.  The valuables chest
-- is in the wall by the home's bottom row, so clear the block above it,
-- from the tunnel row above the home, drying out any water that lets in.
-- (Not in a tunnel 1 high, or going down: the bulk chest is above the
-- home there.)  The turtle starts and ends at the home, facing the chest.
function roomAboveChest(h, z)
    z = z or h.z                           -- (a grown chest's second half: its own z, the turtle there)
    if h.k == 0 or Y1 < 1 or not inBox({ x = 0, y = 1, z = z }) then return end
    if not go("up") then return end
    T.face(h.face)
    for _ = 1, 10 do                       -- (again while gravel falls into it)
        local ok, data = look(h.face)
        if not ok then break end
        if FLUID[data.name] or waterIn(data) then dry(h.face); break end
        if protected(data.name) or not digDir(h.face) then break end
        local okw, w = look(h.face)        -- the dig let water in
        if okw and FLUID[w.name] then dry(h.face); break end
    end
    go("down")
    T.face(h.face)
end

--------------------------------------------------------------------------
-- Crafting chests and torches
--------------------------------------------------------------------------
-- The wood it mines (mineshafts' planks, trees' logs) travels forward
-- with the supplies.  At the newest home, when chests or torches run low,
-- it crafts the wood into as many chests as it can (two build a home),
-- keeping back the planks for the sticks of the torches that light the
-- segments those chests start, and crafts those torches from coal it can
-- spare.  It needs a crafting table, kept with the supplies; turtlelib's
-- T.craftBatch does the crafting at the home's valuables chest (see
-- craftSupplies).

-- Torches to light one segment.
function torchesPerSegment()
    if not lights then return 0 end
    return torchWalls * math.ceil(SPACING / torchEvery)
end

-- What the home's valuables chest and the turtle hold, by name.
function atHand()
    local n = chestCounts(home.val)
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it then n[it.name] = (n[it.name] or 0) + it.count end
    end
    return n
end

-- What there is to craft with, and what to make: { logs (to cut into
-- planks), sticks, torches, chests } (crafting steps: 4 planks, 4 sticks,
-- 4 torches or 1 chest each).  Coal for torches is what's left over the
-- fuel to build the next home and get back, and the stock left in homes
-- (but for the next two segments' torches, when it's short of those).
function craftPlan(n)
    local have = { logs = 0, planks = 0, sticks = n[STICK] or 0, chests = 0, torches = 0, coal = 0 }
    local blocks = 0
    for name, c in pairs(n) do
        if isLog(name) then have.logs = have.logs + c
        elseif isPlanks(name) then have.planks = have.planks + c
        elseif CHEST_ITEMS[name] then have.chests = have.chests + c
        elseif TORCHES[name] then have.torches = have.torches + c
        elseif COAL[name] then have.coal = have.coal + c
        elseif name == PACKS["minecraft:coal"] then blocks = blocks + c end
    end
    local level = turtle.getFuelLevel()
    local need = 2 * (home.z + SPACING) + T.cfg.fuelMargin + FUEL_WORK
    local reserve = (level == "unlimited" and 0 or math.max(0, math.ceil((need - level) / 80))) + FUEL_STOCK
    -- (coal packed into blocks is fuel for the reserve, ten coal's worth each; torches take loose coal)
    local spare = math.max(0, have.coal - math.max(0, reserve - 10 * blocks))
    local wood = have.planks + 4 * have.logs
    local per = torchesPerSegment()
    -- (the SampleWorld sim, with the chests coming back from the tunnel behind: far out and short of fuel, the reserve
    -- left no coal to spare, every plank went into chests it had enough of, and the tunnel was dark from z=1381 on)
    -- Short of torches for the next two segments, the coal for those is spared whatever the reserve (a coal lights
    -- 40 blocks of a 6-wide tunnel; digging them burns 150); and chests are made for WOOD_HOMES homes at most (what
    -- it seeks wood for): the wood over that stays for the torches' sticks.
    spare = math.max(spare, math.min(have.coal, math.ceil(math.max(0, 2 * per - have.torches) / 4)))
    -- (the same world with no Geo Scanner, where wood is scarce: all 49 planks it came by went into six chests,
    -- sixteen more chests came back from the tunnel behind on the next trip, and with no stick left the tunnel was
    -- dark for its last 500 blocks)  The wood the chests may have is what's over the sticks of the torches it has
    -- yet to make for WOOD_HOMES homes (2 planks a home, as updateWoodNeed seeks it; a torch at hand counts for
    -- an eighth of a plank); but the two chests the next home takes come first, unless a haul would bring them
    -- from the tunnel behind (chestsToCome: advance makes that haul).
    local kept = lights and math.max(0, 2 * WOOD_HOMES - math.ceil(have.sticks / 2) - math.floor(have.torches / 8)) or 0
    local short = have.chests < 2 and chestsToCome(home.k, n) < 2
    local chestWood = math.max(wood - kept, short and math.min(wood, 16) or 0)
    local most = math.min(math.floor(chestWood / 8 / 2), math.max(0, math.floor((2 * WOOD_HOMES - have.chests) / 2))) * 2
    for chests = most, 0, -2 do
        local homes = math.floor((have.chests + chests) / 2)
        local torches = math.ceil(math.min(math.max(0, homes * per - have.torches), 4 * spare) / 4)
        local sticks = math.ceil(math.max(0, torches - have.sticks) / 4)
        local left = wood - 8 * chests
        if 2 * sticks > left then              -- (only with no chests: fewer torches)
            sticks = math.floor(left / 2)
            torches = math.min(torches, have.sticks + 4 * sticks)
        end
        if 8 * chests + 2 * sticks <= wood then
            local planks = 8 * chests + 2 * sticks
            return { logs = math.max(0, math.ceil((planks - have.planks) / 4)), sticks = sticks,
                     torches = torches, chests = chests }, have
        end
    end
    return { logs = 0, sticks = 0, torches = 0, chests = 0 }, have
end

-- Craft what craftPlan says, at the home's valuables chest, with
-- turtlelib's crafting (T.craftPlan, T.craftBatch): it stashes the
-- inventory in the chest once (the bulk goes down into the bulk chest
-- first, for room), puts the crafting table on (from the chest or the
-- inventory; the chunk controller stays put) and each stack back in its
-- slot after; the chests and torches stay in the chest, with the
-- supplies.  The turtle is at the home, facing it.
-- (The SampleWorld sim of 0.70.0: at the end of a segment the home's chest is at its fullest, and four times a small
-- kit's turtle had the wood and no room in the chest to work in.)  A craft the chest had no room for is tried again
-- at the next home, as soon as it's built: its chest holds only the supplies then (craftLater; see advance).  Out of
-- chests, there is no next home: the haul to the start empties this home's chest, and it crafts when it's back.
warnedTable = false
craftLater = false
function craftSupplies()
    if home.val == "front" then T.face(home.face) end
    local n = atHand()
    local plan, have = craftPlan(n)
    if plan.chests + plan.torches == 0 then return end
    local equipped = T.equipped("left") == CRAFTING_TABLE or T.equipped("right") == CRAFTING_TABLE
    if (n[CRAFTING_TABLE] or 0) == 0 and not equipped then
        if not warnedTable then
            warnedTable = true
            print(string.format("There's wood for %d chests, but no crafting table: put one in the start's top chest.",
                plan.chests))
        end
        return
    end
    unload("bulk")                         -- (room in the valuables chest to work in)
    -- A chest that is filling has no room for the inventory too (the SampleWorld sim: "no room in the chest to work
    -- in", with wood for ten chests, and it waited at the start for chests): the inventory goes into a chest of the
    -- turtle's own over the home meanwhile (benchUp), the supplies it carries into the home's first, to craft from.
    -- (mine.pack: with it off there is no work chest, and a craft the chest has no room for waits for the next home.)
    local snap, parked = nil, {}
    if packOn then
        packHome(home, true)
        leaveSupplies()
        snap = benchUp(home)
        -- (planks, sticks, torches and chests each want a slot there as they are made, and a spare)
        if snap then park(home, parked, 7, 8, function(name) return isSupply(name) end) end
    end
    local targets = {}
    if plan.torches > 0 then targets[#targets + 1] = { "minecraft:torch", 4 * plan.torches } end
    if plan.chests > 0 then targets[#targets + 1] = { "minecraft:chest", plan.chests } end
    print(string.format("Crafting %d chests and %d torches at home %d.", plan.chests, 4 * plan.torches, home.k))
    local steps, why = T.craftPlan(targets, { chest = home.val })
    if steps then
        local ok, info
        ok, why, info = T.craftBatch(steps, { chest = home.val, partial = true })
        if ok == nil then print("Not crafting: " .. tostring(why) .. ".") end
        craftLater = ok == nil
    else
        print("Not crafting: " .. tostring(why) .. ".")
    end
    if snap then benchDown(home, snap, parked) end
    restockKit()                           -- filler, torches and fuel back on board
    local _, now = craftPlan(atHand())
    print(string.format("Crafted %d chests and %d torches.", now.chests - have.chests, now.torches - have.torches))
end

--------------------------------------------------------------------------
-- Packing (mine.pack): blocks of nine for the haul
--------------------------------------------------------------------------
-- A walk back to the start costs twice the tunnel's length, and what a home's segment yields is some 17 stacks,
-- more than a load.  Nine raw copper, raw iron, raw gold, redstone, lapis, diamonds or emeralds craft into a block
-- and back (PACKS), so at the home's valuables chest, with the crafting table the supplies bring, the turtle packs
-- them: a home's valuables are then a few stacks, and a load carries several homes'.  The spare coal is packed too
-- (all but a loose stack, for torches and to carry): its block is fuel as it is, 800 against its nine coal's 720.
-- It packs when the chest is filling (fewer than PACK_FREE slots free) and packing frees slots, and all it can on
-- leaving a home; the valuables then go forward with the supplies (see leaveValuables), the loose rest among them.
-- At the start the blocks are crafted back into items (unpackAtStart).  Packing keeps no state: the chests and the
-- ledger say what is there, and a block is a valuable like any other to the walks.
-- (mine.packLoad) With the valuables all in the leading home's chest, a load to the start is made of whole stacks:
-- leaving a home whose chest holds as many as a load has slots (loadRoom), the turtle takes them to the start first
-- (see advance, and collectStacks), one trip with every slot full; what is left of each kind goes forward and waits
-- for the rest of its stack.  (The sim of the owner's world: hauling only when the chest was full made four trips
-- at once, the later ones with part stacks; over 1,950 blocks that was 26 walks back, and this way 19.)
PACK_FREE = 14       -- free slots in a home's valuables chest under which it packs
PACK_LOOSE_COAL = 64  -- coal left loose at a home: torches are crafted from it, and FUEL_KEEP carried
warnedPack = false

-- A crafting table to hand: worn, carried, or in the chest whose counts these are.
function tableAtHand(counts)
    return (counts[CRAFTING_TABLE] or 0) > 0 or T.countItem(CRAFTING_TABLE) > 0
        or T.equipped("left") == CRAFTING_TABLE or T.equipped("right") == CRAFTING_TABLE
end

-- Do the valuables go forward with the supplies (see leaveValuables)?  When they are packed, and there is a crafting
-- table to pack them with (`counts`: what the working home's chest holds; left out, what the ledger says it did).
function goForward(counts)
    if not (packOn and packValuables) then return false end
    if not counts then counts = type(ledger[home.k]) == "table" and ledger[home.k] or {} end
    return tableAtHand(counts)
end

-- The whole stacks of valuables in the chest on `side`: what a load to the start is made of (mine.packLoad).
function wholeStacks(side)
    local n = 0
    for name, c in pairs(chestCounts(side)) do
        if not isSupply(name) and not isBulk({ name = name }) then n = n + math.floor(c / 64) end
    end
    return n
end

-- What a haul leaves in the last home's chest, to come back to (see leaveCarried): the torches and the fuel items,
-- and the empty bucket.  (ADR-0035 D5, the owner: the Geo Scanner rides, as the pickaxe and the chunk loader do; D7:
-- and the bucket while there's a lava well for the walks to fill the tank at.)
function staysHere(name)
    return (lights and TORCHES[name]) or (T.fuel[name] and name ~= LAVA_BUCKET)
        or (name == BUCKET and not (wellsOn and next(wells)))
end

-- The slots a load to the start has, from the last home: those free now, those leaveCarried frees, less one for the
-- crafting table and one for a chest to unpack at, where the walk back takes them along (see walkBackCollecting).
function loadRoom()
    local room = T.freeSlots()
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it and staysHere(it.name) then room = room + 1 end
    end
    if unpackOn and T.countItem(CRAFTING_TABLE) == 0 then room = room - 1 end
    if unpackOn and not benchAtStart and T.countItem(GROW_CHEST) == 0 then room = room - 1 end
    return math.max(1, room)
end

-- The slots n of an item take.
function slotsOf(n) return math.ceil(n / 64) end

-- What packing a chest of these counts crafts: { name = the block, n = how many, saved = slots it frees }, the most
-- freed first.  Only what frees a slot; with `all` (leaving the home: the loose rest goes forward) every nine.
function packList(counts, all)
    local list = {}
    for _, item in ipairs(tables.sortedKeys(PACKS)) do
        local block, coal = PACKS[item], T.fuel[item] and true or false
        if coal or packValuables then
            local have, blocks = counts[item] or 0, counts[block] or 0
            local n = math.floor(math.max(0, have - (coal and PACK_LOOSE_COAL or 0)) / 9)
            local saved = slotsOf(have) + slotsOf(blocks) - slotsOf(have - 9 * n) - slotsOf(blocks + n)
            if n > 0 and (saved > 0 or (all and not coal)) then
                list[#list + 1] = { name = block, n = n, saved = saved }
            end
        end
    end
    table.sort(list, function(p, q)
        if p.saved ~= q.saved then return p.saved > q.saved end
        return p.name < q.name
    end)
    return list
end

-- A chest of the turtle's own to work at, put down over the home (the tunnel's second row) and taken back after:
-- T.craftBatch stashes the whole inventory in the chest it crafts from, and a home's valuables chest that is filling
-- has no room for it.  The inventory goes up into it, all but a crafting table.  Returns what went up, { slot, name,
-- count } each (and borrowed: the chest came out of the home's), for benchDown; nil if it can't be (no chest to spare, no room over the home).  The turtle is at the
-- home, facing its valuables chest.
function benchUp(h)
    if Y1 < 1 or h.bulk == "top" or turtle.detectUp() then return nil end
    local borrowed = false
    if T.countItem(GROW_CHEST) == 0 then
        if (chestCounts(h.val)[GROW_CHEST] or 0) == 0 or T.freeSlots() == 0 then return nil end
        T.restockFrom(h.val, GROW_CHEST, 1, { quiet = true, room = 0 })
        borrowed = true
    end
    if not T.selectItem(GROW_CHEST) then return nil end
    turtle.placeUp()
    turtle.select(1)
    if not containerOn("top") then return nil end
    local snap = { borrowed = borrowed }
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it and it.name ~= CRAFTING_TABLE then
            turtle.select(s)
            turtle.dropUp()
            snap[#snap + 1] = { slot = s, name = it.name, count = it.count }
        end
    end
    turtle.select(1)
    return snap
end

-- The work chest over the home emptied and taken back: the stacks `parked` in it from the home's chest go back in
-- that, the inventory (`snap`) into the slots it came from.
function benchDown(h, snap, parked)
    for _, e in ipairs(parked) do
        local slot = 16
        for s = 16, 1, -1 do
            if turtle.getItemCount(s) == 0 then slot = s; break end
        end
        T.takeInto("top", e.name, e.count, slot)
        turtle.select(slot)
        turtle.drop()
    end
    for _, e in ipairs(snap) do T.takeInto("top", e.name, e.count, e.slot) end
    for _ = 1, 54 do                       -- (anything still up there, whatever went wrong: aboard, never left)
        if next(chestCounts("top")) == nil or T.freeSlots() == 0 or not turtle.suckUp() then break end
    end
    turtle.select(1)
    if next(chestCounts("top")) == nil then
        -- (one borrowed from the home's chest goes back in it, with the supplies)
        if digChestAt("up") and snap.borrowed and T.selectItem(GROW_CHEST) then turtle.drop(1) end
        turtle.select(1)
    else
        print(string.format("The chest it packed at over home %d is still there, with what it couldn't take back.", h.k))
    end
end

-- Room in home h's valuables chest to craft in, with the work chest up (benchUp): single stacks of what the craft
-- doesn't use (`busy(name)`: what it does) go up into the work chest meanwhile, the smallest first, till the home's
-- chest has `want` slots free or `most` stacks are parked (`parked`: the list benchDown puts back).
function park(h, parked, want, most, busy)
    local counts = chestCounts(h.val)
    local names = {}
    for name, n in pairs(counts) do
        if not busy(name) and n <= 64 then names[#names + 1] = name end
    end
    table.sort(names, function(p, q)
        if counts[p] ~= counts[q] then return counts[p] < counts[q] end
        return p < q
    end)
    for _, name in ipairs(names) do
        if #parked >= most or freeIn(h.val) >= want or T.freeSlots() < 2 then break end
        local slot = 16
        for sl = 16, 1, -1 do
            if turtle.getItemCount(sl) == 0 then slot = sl; break end
        end
        local got = T.takeInto(h.val, name, counts[name], slot)
        if got > 0 then
            turtle.select(slot)
            turtle.dropUp()
            parked[#parked + 1] = { name = name, count = got }
        end
    end
    turtle.select(1)
end

-- Pack home h's valuables chest (see above).  The turtle is at the home, facing the chest.  It works at a chest of
-- its own put down over the home (benchUp), which takes the inventory; without one, the home's chest must have room
-- for the inventory too, and one too full is left as it is.  `all`: every nine (leaving the home); `full`: something
-- didn't fit in the chest, so whatever frees a slot, and with the work chest a few stacks are parked in it to make
-- the room to craft.  True if it packed anything.
function packHome(h, all, full)
    if not packOn or h.k == 0 or h.val ~= "front" or not containerOn(h.val) then return false end
    if all and packValuables then           -- (leaving: what it carries of them is packed with the chest's)
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and (PACKS[it.name] or packWanted[it.name]) and not isSupply(it.name) then
                turtle.select(s)
                turtle.drop()
            end
        end
        turtle.select(1)
    end
    local counts = chestCounts(h.val)
    local list = packList(counts, all)
    local trying = false                    -- (an item to try packing, nine of it here: see tryPacks)
    for item in pairs(packWanted) do
        if (counts[item] or 0) >= 9 then trying = true end
    end
    if #list == 0 and not trying then return false end
    if not (all or full or trying) then
        local saved, free = 0, freeIn(h.val)
        for _, e in ipairs(list) do saved = saved + e.saved end
        if free >= PACK_FREE or saved < (free < 6 and 1 or 2) then return false end
    end
    if not tableAtHand(counts) then
        if not warnedPack then
            warnedPack = true
            print("Not packing the valuables into blocks: no crafting table (put one in the start's top chest).")
        end
        return false
    end
    local snap = benchUp(h)
    local parked, did = {}, false
    local ok, err = pcall(function()
        if trying then tryPacks(h) end
        for _ = 1, 6 do
            counts = chestCounts(h.val)
            list = packList(counts, all)
            if #list == 0 then break end
            local used = 16 - T.freeSlots()
            -- no room to craft in (a product's slot and a spare): stacks of what isn't being packed are parked
            if snap and freeIn(h.val) - used - 1 < 1 then
                local busy = { [CRAFTING_TABLE] = true }
                for _, e in ipairs(list) do busy[e.name], busy[UNPACKS[e.name]] = true, true end
                park(h, parked, 2 + used + 1, 4, function(name) return busy[name] end)
            end
            local room = freeIn(h.val) - used - 1
            local batch = {}
            for _, e in ipairs(list) do
                local n = math.min(e.n, 64 * room)
                if n >= 1 then
                    batch[#batch + 1] = { e.name, n }
                    room = room - slotsOf(n)
                end
            end
            if #batch == 0 then break end
            local done, why, info = T.craftBatch(batch, { chest = h.val, partial = true })
            if done == true then info = why end
            local made = 0
            for _, n in pairs(type(info) == "table" and info.crafted or {}) do made = made + n end
            if made == 0 then break end
            did = true
            stats.packed = stats.packed + made
        end
    end)
    if snap then benchDown(h, snap, parked) end
    if not ok then error(err, 0) end
    if did then T.compactContainer(h.val) end
    return did
end

-- (mine.pack) The valuables go forward with the supplies: building a new home, what the old one's chest holds is
-- carried on to the new one's, in as many loads as it takes (see advance).  So they are all in one chest, the
-- leading home's, where every nine of a kind is packed whichever segment it came from, and what a haul carries is
-- whole stacks; a home left behind holds its fuel stock and nothing else, and its chest is taken back on the next
-- walk.  Kept apart, each home held a part stack of every kind, and a load was full of part stacks after a home and
-- a half.  When the leading home's chest is full (grown, or with no chest to grow it), it hauls, as before.
-- leaveValuables: what the turtle carries of them into the new home's chest in front; one too full grows.
function leaveValuables(h)
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        if it then notePackable(it) end
        if it and not T.isTool(it.name) and not isSupply(it.name) and not isScanner(it.name) and not isUpgrade(it.name)
                and it.name ~= BUCKET and not isBulk(it) then
            turtle.select(s)
            turtle.drop()
            if turtle.getItemCount(s) > 0 and grow(h, "val") then
                turtle.select(s)
                turtle.drop()
            end
        end
    end
    turtle.select(1)
end

-- Do the homes up to k hold blocks to unpack at the start (by the ledger; a home it hasn't read may)?
function blocksBehind(k)
    for i = 1, k do
        local e = ledger[i]
        if e == nil then return true end
        if e ~= "gone" then
            for name in pairs(e) do
                if isPacked(name) then return true end
            end
        end
    end
    return false
end

-- Running low: fewer chests than two more homes take, or torches than
-- two segments do (none needed with --no-lights).
-- (ADR-0035 D3; F30-far, the bench's 30,000-block run of 0.75.2: 67 stops out of chests, the wood for them often
-- held at the home it stopped at)  Wood at hand over what the torches' sticks want (craftPlan) is made into chests
-- whenever there are fewer than WOOD_HOMES homes' worth, not only once they're nearly gone.
function suppliesLow()
    local plan, have = craftPlan(atHand())
    return have.chests < 4 or have.torches < 2 * torchesPerSegment()
        or (have.chests < 2 * WOOD_HOMES and plan.chests > 0)
end

-- The cell of the chest on a home's `side` ("top", "bottom" or "front").
function chestCell(h, side)
    if side == "top" then return h.x, h.y + 1, h.z end
    if side == "bottom" then return h.x, h.y - 1, h.z end
    local v = DELTA[h.face]
    return h.x + v[1], h.y + v[2], h.z + v[3]
end

-- While mine runs, the start's chests and each home's two are protected
-- areas (T.protect), so no other program on the turtle digs them (the
-- wrapped dig refuses).  mine itself never digs a chest.  They are named
-- "mine home K chest" and "mine home K bulk" (the start is home 0), and
-- let go of when it ends, or are replaced when a run that was cut off
-- starts again.
HOME_AREA = "mine home "
function protectHome(h)
    if not guardHomes then return end
    for _, kind in ipairs(hasBulkStore(h.k) and { "chest", "bulk" } or { "chest" }) do
        local x, y, z = chestCell(h, kind == "chest" and h.val or h.bulk)
        local ok, why = T.protect(HOME_AREA .. h.k .. " " .. kind, x, y, z, x, y, z)
        if not ok and not warnedGuard then
            warnedGuard = true
            print("Not protecting the home chests (" .. tostring(why) .. ").")
        end
    end
    for _, kind in ipairs({ "val", "bulk" }) do        -- a grown chest's second half (see grow)
        local z2 = grown[h.k] and grown[h.k][kind]
        if type(z2) == "number" then
            local x, y = chestCell(h, kind == "val" and h.val or h.bulk)
            T.protect(HOME_AREA .. h.k .. " " .. (kind == "val" and "chest2" or "bulk2"), x, y, z2, x, y, z2)
        end
    end
end

-- Tell the player how the run ended (T.report: where the turtle is, its
-- fuel), if mine.report is on.  A chat box in the start's top chest is
-- taken out for the telling and put back (T.report puts one on for the
-- moment, beside a chunk controller).  Never stops the end of the run.
CHAT_BOX = "advancedperipherals:chat_box"
function tellPlayer(said)
    if not reportEnd then return end
    local atStart = T.pos.x == 0 and T.pos.y == 0 and T.pos.z == 0
    local done, why = T.report.try(said, { from = atStart and "top" or nil })
    if not done then print("Couldn't tell the player (" .. tostring(why) .. ").") end
end

-- Let go of every area of this program's (the ones of an earlier run
-- that was cut off too).
function releaseHomes()
    -- (the field, 2026-11-30: one write of the areas' file, not one per area; 300 of them at 153 homes ran
    -- the computer past CC's limit without yielding)
    T.batchAreas(function()
        for _, a in ipairs(T.protections()) do
            if text.startsWith(a.name, HOME_AREA) then T.unprotect(a.name) end
        end
    end)
end

-- The segment is done: build the next home at its end and move the
-- supplies there from this one.  The turtle starts and ends at a home.
function advance(tries)
    tries = tries or 0
    local next = homeAt(home.k + 1)
    local exists = next.k <= lastHome  -- going over the tunnel again (resumed from an earlier home)
    -- (mine.pack) what this home holds packed for the haul; and with a load of whole stacks in it, that load hauled
    -- now, from here: one trip, full, before the valuables are carried a home further from the start
    if tries == 0 and not exists and packOn and home.k > 0 and home.val == "front" then
        T.face(home.face)
        if containerOn("front") then
            packHome(home, true)
            if haulWhenFull and packLoad and goForward(chestCounts("front")) and wholeStacks("front") >= loadRoom() then
                viaStart(string.format("A load of valuables is packed at home %d", home.k), { whole = true })
            end
        end
    end
    if not exists and suppliesLow() then craftSupplies() end
    local plan, have = craftPlan(atHand())
    -- (ADR-0028) out of chests: wood from where it found some, crafted into chests, first
    -- (not when a haul would bring chests from the tunnel behind: the wood is for the torches then, see craftPlan;
    -- but once a haul has been and they came to too few, the wood: the lean bench of 0.74.0 waited at the start one
    -- chest short, the tunnel behind said to have two to take back, with wood seen 20 blocks ahead of it)
    if have.chests < 2 and not exists and gatherOn and (tries > 0 or chestsToCome(home.k) < 2)
            and gather("Out of chests to build the next home") then
        craftSupplies()
        plan, have = craftPlan(atHand())
    end
    -- out of chests or fuel: back to the start to wait for more (mine.wait),
    -- then on (again, if what it brought out wasn't enough, up to 3 times)
    if have.chests < 2 and not exists then
        local why = "Out of chests to build the next home (needs 2)."
            .. (plan.chests > 0 and " There's wood for more: put a crafting table in the start's top chest." or "")
        if not waitSupplies or tries >= 3 then stop(why) end
        -- (the SampleWorld sim of 0.70.0: it waited at the start one chest short, with 51 chests standing in the tunnel
        -- behind it and wood for two at the home, which had no room to craft in)  Every home is emptied on the way
        -- (as far as the start's fuel goes: none is waited for), so the way out brings their chests and this home's
        -- has room to craft in; it waits at the start only when that still won't make two.  A second time round, only
        -- the chests at the start count.
        local n = atHand()
        local hasTable = (n[CRAFTING_TABLE] or 0) > 0 or T.equipped("left") == CRAFTING_TABLE
            or T.equipped("right") == CRAFTING_TABLE
        -- (and the fuel for a gather on top of the work's, for when the way out brings too few: the lean bench of
        -- 0.74.0 came back out on the way there and back and 100, and was "Not enough fuel to gather" 21 blocks away)
        viaStart("Out of chests to build the next home", { chests = 2 - have.chests, all = true, spare = true,
            craft = tries == 0 and (hasTable and plan.chests or 0) or nil,
            fuel = gatherOn and FUEL_WORK + GATHER_FUEL or nil })
        return advance(tries + 1)
    end
    -- onto a home that's there already, the supplies (fuel among them) are
    -- there: only the fuel to get there is needed
    local fuelNeed = next.z - home.z + (exists and 0 or 4 * SPACING)
    local working = home
    -- (ADR-0035 D2) and the fuel to bring everything home: short of it, more found in the tunnel first (spurs, the
    -- homes' stocks), then at the start; said once a home
    if homeRunOn and not exists and home.k > 0 and turtle.getFuelLevel() ~= "unlimited" then
        local need, loads, have = homeRun()
        if have < need + fuelNeed then
            stats.homeRunShort = stats.homeRunShort + 1
            print(string.format("The fuel to bring everything home is short: %d for %d loads, %d within reach.", need,
                loads, have))
            fuelNeed = fuelNeed + need - have
        end
    end
    if not fuelToGoOn(fuelNeed) and not fuelInTunnel(fuelNeed, working) then
        if not waitSupplies or tries >= 3 then stop("Not enough fuel to build the next home and still get back.") end
        viaStart("Not enough fuel to build the next home", { fuel = fuelNeed, working = working })
        return advance(tries + 1)
    end
    inTrip = true                  -- no unloading trips while carrying supplies
    if home.k > 0 and containerOn(home.val) then        -- (mine.pack) what this home holds, packed for the haul
        T.face(home.face)
        packHome(home, true)
    end
    -- (only with the crafting table to pack them with: carried as dug, they go to the start from where they are)
    local forward = not exists and home.k > 0 and goForward(chestCounts(home.val))
    local built = false
    local moved = 0                -- (ADR-0031) fuel taken forward to the new home so far, over the loads
    while true do
        -- (ADR-0031 D3) no more than LEAD_FUEL forward, in as many loads as it takes: the rest stays here for the next
        -- walk back
        local took, more = takeSupplies(nil, function() return LEAD_FUEL - moved end, true)
        -- (mine.pack) then the valuables, for the one chest they are packed and hauled from
        local left, carried = 0, T.freeSlots()
        if not more and forward then
            left = collect(home.val)
            carried = carried - T.freeSlots()
        end
        -- leaving this home for good: its valuables chest back to a single chest, if what's in it fits
        if not more and left == 0 and home.k > 0 then shrinkGrown(home) end
        if home.k > 0 and containerOn(home.val) then noteChest(home) end

        alongAxis("z", next.z)
        if not built then
            if not (placeChest(next.face) and (not hasBulkStore(next.k) or placeChest(T.sideDir(next.bulk)))) then
                stop(string.format("Couldn't build home %d at z=%d.", next.k, next.z))
            end
            built = true
        end
        roomAboveChest(next)               -- (homes built before this get it too)
        T.face(next.face)
        for sl = 1, 16 do                  -- (what this load brings: it all goes in the chest)
            local it = turtle.getItemDetail(sl)
            if it and T.fuel[it.name] then moved = moved + it.count * (T.FUEL_VALUE[it.name] or 0) end
        end
        if not leaveSupplies() then
            stop(string.format("Home %d's valuables chest isn't there (z=%d).", next.k, next.z))
        end
        if forward then leaveValuables(next) end
        noteChest(next)
        if not more and left == 0 then break end
        if took == 0 and not (forward and carried > 0) then
            print("Can't carry the rest of the supplies (no room); leaving them in home " .. home.k .. ".")
            break
        end
        -- back for the rest and here again, and still able to get to the start from here: fuelToGoOn counts the way
        -- to the start from home (the old one), so the extra is the trip back and forth and the segment between.
        -- (The field, 2026-11-30: it counted the way to the start twice, and at z=2400 left the rest in the old
        -- home.)  The fuel it just put in this home's chest is burned for it first.
        local again = 3 * (next.z - home.z)
        if not fuelToGoOn(again) then T.refuelFrom("front", next.z + T.cfg.fuelMargin + again) end
        if not fuelToGoOn(again) then
            print("Not enough fuel to fetch the rest of the supplies; leaving them in home " .. home.k .. ".")
            break
        end
        alongAxis("z", home.z)     -- back for the rest
        T.face(home.face)
    end
    home = next
    protectHome(home)
    keepWellReserve()
    if exists then
        print(string.format("On to home %d at z=%d.", home.k, home.z))
    else
        lastHome = home.k
        stats.homes = stats.homes + 1
        saveJob("active")
        clearProgress()
        print(string.format("Built home %d at z=%d.", home.k, home.z))
    end
    refuel()
    restockKit()                   -- the torches went in with the supplies
    inTrip = false
    -- what the last home's chest had no room to craft: here, with the new chest all but empty
    if craftLater and not exists then
        craftLater = false
        if suppliesLow() then craftSupplies() end
    end
    if not exists and haulEvery > 0 and home.k % haulEvery == 0 then
        viaStart(string.format("Home %d built (hauling every %d homes)", home.k, haulEvery))
    end
end

--------------------------------------------------------------------------
-- Lanes
--------------------------------------------------------------------------
-- Rows a middle column runs lanes in: every third, plus the last, so each
-- row is a lane or next to one and the top and bottom rows are lanes.
function coverRows(n)
    local rows = {}
    for r = 0, n - 2, 3 do rows[#rows + 1] = r end
    if rows[#rows] ~= n - 1 then rows[#rows + 1] = n - 1 end
    return rows
end

-- (the owner, 2026-11-30: a 6x6 went over each column in 3 lanes, rows 0, 3 and 5, when 2 cover it) With a Geo
-- Scanner, as few lanes as cover every row, each clearing the row above and below it: rows 1, 4, 7..., and the top
-- row if the last of those leaves it.  The floor and ceiling, which no lane may run beside, are left to the
-- survey's scans as the walls are.
function tightRows(n)
    if n <= 2 then return { n - 1 } end
    local rows = {}
    for r = 1, n - 1, 3 do rows[#rows + 1] = r end
    if rows[#rows] + 1 < n - 1 then rows[#rows + 1] = n - 1 end
    return rows
end

-- The side columns: a lane in every row, to look at each wall block from
-- beside it; with a Geo Scanner as few as cover the rows (tightRows: the
-- walls, floor and ceiling are seen by the survey's scans once the segment
-- is dug); `cover` (open water: the walls are shelled already) every third.
function planLanes(cover)
    local xs, xn = T.sgn(WIDTH)
    local ys, yn = T.sgn(HEIGHT)
    local lanes = {}
    for c = 0, xn - 1 do
        local rows
        if (c == 0 or c == xn - 1) and not hasScanner and not cover then
            rows = {}
            for r = 0, yn - 1 do rows[#rows + 1] = r end
        elseif hasScanner and not cover then
            rows = tightRows(yn)
        else
            rows = coverRows(yn)
        end
        if c % 2 == 1 then                          -- serpentine through the rows
            local rev = {}
            for i = #rows, 1, -1 do rev[#rev + 1] = rows[i] end
            rows = rev
        end
        for _, r in ipairs(rows) do lanes[#lanes + 1] = { x = c * xs, y = r * ys } end
    end
    if rowsFirst then
        -- a row at a time, lowest first, across the columns and back
        local rowsAt, ysSeen = {}, {}
        for _, l in ipairs(lanes) do
            if not rowsAt[l.y] then rowsAt[l.y] = {}; ysSeen[#ysSeen + 1] = l.y end
            table.insert(rowsAt[l.y], l)
        end
        table.sort(ysSeen)
        lanes = {}
        for i, y in ipairs(ysSeen) do
            local row = rowsAt[y]
            table.sort(row, function(a, b) if i % 2 == 1 then return a.x * xs < b.x * xs end return a.x * xs > b.x * xs end)
            for _, l in ipairs(row) do lanes[#lanes + 1] = l end
        end
    end
    return lanes
end

-- At a lane block: clear the tunnel blocks above and below, look at every
-- block outside the tunnel that this one touches, and make sure the floor
-- under it is solid.
laneAt = {}          -- "x,y" of this segment's lanes
function scanHere()
    for _, d in ipairs({ "up", "down" }) do
        local n = neighbour(d)
        if not opened[key(n)] then
            -- a lane block (every block touching the walls, floor or
            -- ceiling is one) is left for when the turtle is in it, so it
            -- can seal what's beyond before fluid gets in
            if inBox(n) then
                if not laneAt[n.x .. "," .. n.y] then
                    clearCell(d)
                    if d == "up" then sealOverTop(n) end
                end
            else examine(d) end
        end
        if isFloor(n) then fill(d) end    -- something to walk on
    end
    -- the walls (and the tunnel's end): with a scanner, left to the
    -- survey once the segment is dug; without, turned to and looked at
    if hasScanner then return end
    for _, d in ipairs({ 1, 3, 0 }) do
        local n = neighbour(d)
        if not inBox(n) and not (waterMode and filled[key(n)]) then examine(d) end
    end
end

-- The niche in direction d has nothing to hang a torch on or stand it on
-- (it opens into a cave): step into it, put a bulk block under it, and
-- step back.
function supportNiche(d)
    if not go(d) then return false end
    trail[#trail + 1] = d                  -- out of the tunnel, as in a vein
    local ok, data = look("down")
    local put = false
    if not ok or FLUID[data.name] or SOFT[data.name] then
        if ok and SOFT[data.name] then digDir("down") end
        put = putFiller("down")
    end
    retreat(d)
    trail[#trail] = nil
    return put
end

-- Light the tunnel from here, if this is a floor-level block by a wall
-- and z is where a torch goes: dig a niche in the wall and put a torch
-- in it, against the block behind or on the one below (one put there if
-- there's neither).  No torches, or --no-lights: it just keeps mining.
-- A torch into the niche in direction d (a block put under it first if
-- it has nothing to rest on); filed in torchBy.
function placeTorch(d)
    local function isTorch(n) return TORCHES[n] end
    local placed = T.selectItem(isTorch) and placeDir(d)
    if not placed and supportNiche(d) then placed = T.selectItem(isTorch) and placeDir(d) end
    turtle.select(1)
    if not placed then return false end
    local niche, v = neighbour(d), DELTA[d]
    local t = { at = here(), d = d }
    torchBy[key(niche)] = t
    torchBy[key({ x = niche.x + v[1], y = niche.y, z = niche.z + v[3] })] = t
    torchBy[key({ x = niche.x, y = niche.y - 1, z = niche.z })] = t
    broken[t] = nil
    filledIn(d)
    return true
end

-- Light from here, or, a row off the torch row (TORCH_Y) in a torch wall's column, from it: a step up or down into
-- it (dug) and back.  Not where a lane runs along the torch row in this column (it lights from there), unless
-- `always` (the repair walk, along the floor).
function lightNear(always)
    if not lights then return end
    if T.pos.y == TORCH_Y then return lightHere() end
    if math.abs(T.pos.y - TORCH_Y) ~= 1 or not torchAt(T.pos.z) then return end
    if not (T.pos.x == 0 or (torchWalls == 2 and T.pos.x == (WIDTH > 0 and X1 or X0))) then return end
    if not always and laneAt[T.pos.x .. "," .. TORCH_Y] then return end
    local d = TORCH_Y > T.pos.y and "up" or "down"
    if not go(d) then return end
    lightHere()
    go(d == "up" and "down" or "up")
end

warnedTorch = false
function lightHere()
    if not lights or T.pos.y ~= TORCH_Y or not torchAt(T.pos.z) then return end
    local d
    if T.pos.x == 0 then d = WALL
    elseif torchWalls == 2 and T.pos.x == (WIDTH > 0 and X1 or X0) then d = (WALL + 2) % 4
    else return end
    local wetFront = wetAhead()            -- (before it turns to the niche)
    local function isTorch(n) return TORCHES[n] end
    if T.countItem(isTorch) == 0 then
        if not warnedTorch then
            warnedTorch = true
            if stats.torches == 0 then
                print("No torches: the tunnel isn't being lit (put some in the start's top chest).")
            else
                print(string.format("Out of torches at z=%d: the tunnel is dark from here.", T.pos.z))
            end
        end
        return
    end
    for _ = 1, 10 do                       -- the niche (again while gravel falls into it)
        room()
        local ok, data = look(d)
        if not ok then break end
        if TORCH_BLOCKS[data.name] or protected(data.name) then return end
        if FLUID[data.name] then
            dry(d)
            ok, data = look(d)
            if not ok or FLUID[data.name] then break end
        end
        if not digDir(d) then return end
    end
    -- it came into this block through water: that would wash the torch
    -- away, so stop it first (and leave the torch out if it can't)
    if wetAt == key(T.pos) then
        if not stopFlow(math.max(1, wetLevel or 1)) then
            print("Water's flowing at " .. T.posString() .. "; no torch there for now.")
            unlit[key(T.pos)] = here()     -- (relight comes back once the water's seen to)
            return
        end
        wetAt = nil
        sleep(2)                           -- what's left drains away
    end
    -- lava or water a scan saw next to the niche would get in and put the
    -- torch out: step in and seal it first
    local niche, wet = neighbour(d), false
    for _, v in pairs(DELTA) do
        local m = { x = niche.x + v[1], y = niche.y + v[2], z = niche.z + v[3] }
        if not (m.x == T.pos.x and m.y == T.pos.y and m.z == T.pos.z) and scanSays(m) == "fluid" then wet = true end
    end
    if wet and go(d) then
        eachAround(OPP[d], cutOff)
        retreat(d)
    end
    if wetFront and wetBeside(d) then
        print("Water next to " .. T.posString() .. "; no torch there for now.")
        unlit[key(T.pos)] = here()
        return
    end
    if placeTorch(d) then
        stats.torches = stats.torches + 1
    else
        print("Couldn't place a torch at " .. T.posString() .. "; carrying on.")
    end
end

-- Water beside the turtle's block (above it, or along or across the
-- tunnel; d is the niche): standing there it keeps the water out of its
-- own block, but once it moves on the water flows in, and on into the
-- niche, washing the torch away.  (Fewest turns first: up, the two
-- along the tunnel, then across.)  It's looked for only when there's
-- water in front of the turtle (wetAhead, no turning): turning to look
-- all round at every torch costs more than it's worth in a dry tunnel.
function wetAhead()
    local ok, data = look(T.dir)
    return ok and (FLUID[data.name] or waterIn(data)) or false
end
function wetBeside(d)
    for _, e in ipairs({ "up", (d + 1) % 4, (d + 3) % 4, (d + 2) % 4 }) do
        local ok, data = look(e)
        if ok and (FLUID[data.name] or waterIn(data)) then return true end
    end
    return false
end

-- Put back the torches digging has knocked off or dug up since they were
-- placed, going back along the tunnel to each (in order along it).  A
-- scan's fetch can go through a niche lit before the scan, and a vein
-- through the block a torch rests on.
unlit = {}           -- key -> where lightHere left a torch out for flowing water
function relight()
    local list = {}
    for t in pairs(broken) do list[#list + 1] = t end
    table.sort(list, function(a, b)
        if a.at.z ~= b.at.z then return a.at.z < b.at.z end
        return key(a.at) < key(b.at)
    end)
    for _, t in ipairs(list) do
        broken[t] = nil
        alongAxis("y", t.at.y); alongAxis("x", t.at.x); alongAxis("z", t.at.z)
        if not (T.at(t.at) or blocked[key(t.at)]) then goRound(t.at) end
        local wetFront = wetAhead()
        local ok, data = look(t.d)
        if T.at(t.at) and not (ok and TORCH_BLOCKS[data.name]) then
            if ok and not FLUID[data.name] and not protected(data.name) then digDir(t.d) end
            if wetFront and wetBeside(t.d) then
                unlit[key(T.pos)] = here()     -- (back once the water's seen to)
            elseif placeTorch(t.d) then
                stats.relit = stats.relit + 1
            else
                print("Couldn't put the torch back at " .. T.posString() .. "; carrying on.")
            end
        end
    end
    -- and the torches left out while water flowed there, now it's sealed
    -- off: tried here, and once more at the next relight (the water may
    -- come from the next segment, seen to by then); still wet after that,
    -- it's left for the next run rather than walked back to every time
    local spots = {}
    for _, p in pairs(unlit) do spots[#spots + 1] = p end
    table.sort(spots, function(a, b) return a.z ~= b.z and a.z < b.z or key(a) < key(b) end)
    unlit = {}
    for _, p in ipairs(spots) do
        alongAxis("y", p.y); alongAxis("x", p.x); alongAxis("z", p.z)
        if not (T.at(p) or blocked[key(p)]) then goRound(p) end
        if T.at(p) then lightHere() end
        local again = unlit[key(p)]
        if again then
            if (p.tries or 0) >= 1 then unlit[key(p)] = nil else again.tries = (p.tries or 0) + 1 end
        end
    end
end

--------------------------------------------------------------------------
-- Geo Scanner (Advanced Peripherals), when there's one on board.  A scan
-- lists every block that isn't air within SCAN_RADIUS, at offsets along
-- the world's axes, which the turtle doesn't know: it lines them up with
-- the tunnel by finding the one way round that puts none of them where it
-- knows there's air (what it has dug).  The scans are taken once a
-- segment is dug (see survey): then it knows what's in the walls without
-- turning to look at them, and where ore lies further out, and tunnels
-- out to it, up to SCAN_REACH from the tunnel (diamonds and coal however
-- far, as long as a scan saw them); it goes no further than the scan
-- reached from where it was taken, except to follow a diamond or coal
-- vein to its end.  Low on fuel, it scans as it digs, fetches the coal
-- first, and burns it.
--------------------------------------------------------------------------
warnedScan = false

-- The item name of a Geo Scanner, equipped or in the inventory: nil if there is none.
function scannerItem()
    for _, sd in ipairs({ "left", "right" }) do
        local name = T.equipped(sd)
        if name and isScanner(name) then return name end
    end
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it and isScanner(it.name) then return it.name end
    end
end

-- Scan with the Geo Scanner, putting it on for the scan if it is in the
-- inventory (T.withPeripheral: it goes on a side without a chunk
-- controller, waits until it shows up as a peripheral, and puts back
-- what was there, even if the scan fails).  Returns the blocks, or nil
-- and why.
function scanBlocks()
    local name = scannerItem()
    if not name then return nil, "no scanner on board" end
    local blocks, err
    local ok, why = T.withPeripheral(name, function(p)
        -- The method is scan in Advanced Peripherals' docs, scanBlocks in
        -- some versions: whichever this one has.
        local method = (p.scanBlocks and "scanBlocks") or (p.scan and "scan")
        if not method then
            local methods = tables.sortedKeys(p, function(a, b) return tostring(a) < tostring(b) end)
            err = string.format("the %s has no scan method (its methods: %s)", name,
                #methods > 0 and text.join(methods, ", ") or "none")
            return
        end
        for _ = 1, 3 do
            local good, a, b = pcall(p[method], SCAN_RADIUS)
            if good then blocks, err = a, b else err = a end
            if blocks then break end
            if err == "Terminated" then error(err, 0) end
            sleep(1)                       -- the scanner's cooldown
        end
    end)
    if not ok then return nil, why end
    turtle.select(1)
    return blocks, err
end

-- A scan's blocks at offsets from the turtle: as they come, or, if they
-- come as world coordinates (any further off than the scan reaches),
-- less the turtle's own (the one turtle in the scan).  nil and why if
-- they can't be made sense of.
function relative(blocks)
    local first = blocks[1]
    if first and not (type(first.x) == "number" and type(first.y) == "number"
            and type(first.z) == "number" and type(first.name) == "string") then
        local keys = tables.sortedKeys(first, function(a, b) return tostring(a) < tostring(b) end)
        return nil, "scan entries aren't {x, y, z, name, tags} (they have: " .. text.join(keys, ", ") .. ")"
    end
    -- whole numbers (they come as 3.0, which "3.0" .. keys wouldn't match),
    -- with the turtle-relative r, u, f (right, up, forward) when given
    local function round(v) return v and math.floor(v + 0.5) end
    local whole = {}
    for _, e in ipairs(blocks) do
        whole[#whole + 1] = { x = round(e.x), y = round(e.y), z = round(e.z), name = e.name, tags = e.tags,
                              r = round(e.r), u = round(e.u), f = round(e.f) }
    end
    blocks = whole
    local far = false
    for _, e in ipairs(blocks) do
        if math.abs(e.x) > SCAN_RADIUS or math.abs(e.y) > SCAN_RADIUS or math.abs(e.z) > SCAN_RADIUS then
            far = true
            break
        end
    end
    if not far then return blocks end
    local me
    for _, e in ipairs(blocks) do
        if text.startsWith(e.name, "computercraft:turtle") then
            if me then return nil, "scan gives world coordinates, and there's more than one turtle in range" end
            me = e
        end
    end
    if not me then return nil, "scan gives world coordinates, and the turtle can't find itself in them" end
    local out = {}
    for _, e in ipairs(blocks) do
        out[#out + 1] = { x = e.x - me.x, y = e.y - me.y, z = e.z - me.z, name = e.name, tags = e.tags,
                          r = e.r, u = e.u, f = e.f }
    end
    return out
end

-- Tags as a set, whichever way round they come.
function tagSet(list)
    local t = {}
    for k, v in pairs(list or {}) do
        if type(k) == "number" then t[v] = true else t[k] = true end
    end
    return t
end

-- Where a scanned block is in the tunnel's coordinates, if the tunnel's
-- +z points along world direction f (its +x is f turned right).
function toTunnel(f, e)
    local rx, rz = -f.z, f.x
    return { x = T.pos.x + e.x * rx + e.z * rz, y = T.pos.y + e.y, z = T.pos.z + e.x * f.x + e.z * f.z }
end

function knownAir(p)
    if filled[key(p)] or blocked[key(p)] then return false end
    return opened[key(p)] or (inBox(p) and p.z <= home.z)
end

-- The one way round the scan fits what's been dug, or nil if it can't
-- tell yet (too little dug, or caves everywhere).
WORLD_DIRS = { { x = 0, z = 1 }, { x = 1, z = 0 }, { x = 0, z = -1 }, { x = -1, z = 0 } }
function lineUp(blocks)
    local best, bestHits, nextHits = nil, math.huge, math.huge
    for _, f in ipairs(WORLD_DIRS) do
        local hits = 0
        for _, e in ipairs(blocks) do
            if (e.x ~= 0 or e.y ~= 0 or e.z ~= 0) and not FLUID[e.name] and knownAir(toTunnel(f, e)) then
                hits = hits + 1
            end
        end
        if hits < bestHits then best, nextHits, bestHits = f, bestHits, hits
        elseif hits < nextHits then nextHits = hits end
    end
    if bestHits <= 1 and nextHits >= bestHits + 4 then return best end
end

-- File a scan: the blocks touching the tunnel's walls, floor and ceiling
-- (absent ones are air), and ore further out for this segment.
scans = 0
function record(blocks, z1, z2, toCell)
    local seen = {}
    scans = scans + 1
    local from = { x = T.pos.x, y = T.pos.y, z = T.pos.z }
    scanFrom[#scanFrom + 1] = from
    -- (the newest scan wins: water or ore an older one saw, where this one
    -- sees rock or nothing, has been sealed, dried or dug since)
    for k, p in pairs(scannedAt) do
        breathe()
        if math.max(math.abs(p.x - from.x), math.abs(p.y - from.y), math.abs(p.z - from.z)) <= SCAN_RADIUS then
            scanned[k], scannedAt[k] = nil, nil
        end
    end
    for k, p in pairs(lavaSeen) do
        breathe()
        if math.max(math.abs(p.x - from.x), math.abs(p.y - from.y), math.abs(p.z - from.z)) <= SCAN_RADIUS then
            lavaSeen[k] = nil
        end
    end
    local noteLava = lavaOn and SHAFT_DEPTH > 0 and T.countItem(BUCKET) > 0
    for _, e in ipairs(blocks) do
        breathe(16)
        local p = toCell(e)
        local k = key(p)
        seen[k] = true
        if noteLava and e.name == LAVA and not inBox(p) then lavaSeen[k] = { x = p.x, y = p.y, z = p.z, from = from } end
        if groundSign(e.name) then groundSeen[k] = { x = p.x, y = p.y, z = p.z } end
        local data = { name = e.name, tags = tagSet(e.tags), state = e.state }
        local kind = isTarget(data) and "ore" or (leaky(data) and "fluid") or "rock"
        if kind ~= "rock" then scanned[k], scannedAt[k] = kind, p end
        local out = outside(p)
        if out == 1 then known[k] = kind end
        if out >= 1 and findKind(e.name) then noteFind(p, e.name) end
        local zTop = z2 == LENGTH and z2 + SCAN_REACH or z2
        if kind == "ore" and out >= 1 and p.z >= z1 and p.z <= zTop and not opened[k]
                and (inReach(p) or goesFar(e.name, data.tags)) then
            targets[k] = { x = p.x, y = p.y, z = p.z, coal = text.contains(e.name, "coal"),
                           from = from, scan = scans, name = e.name }
        end
    end
    -- the blocks touching the tunnel that the scan saw no block in: air
    local function air(x, y, z)
        if math.abs(x - T.pos.x) > SCAN_RADIUS or math.abs(y - T.pos.y) > SCAN_RADIUS then return end
        local k = key({ x = x, y = y, z = z })
        if not seen[k] then
            known[k] = "air"
            noteFind({ x = x, y = y, z = z }, nil)
        end
    end
    for z = math.max(z1, T.pos.z - SCAN_RADIUS), math.min(z2, T.pos.z + SCAN_RADIUS) do
        for y = Y0, Y1 do air(X0 - 1, y, z); air(X1 + 1, y, z) end
        for x = X0, X1 do air(x, Y0 - 1, z); air(x, Y1 + 1, z) end
    end
end

function fuelLow() return not T.hasFuel(home.z + fuelGoal / 2) end

-- CC stops a program that runs about 7 s without yielding.  A long reckoning (choosing among hundreds of deposits)
-- calls breathe(work) as it goes, and yields once every BREATHE_WORK of it: a queued event of its own, so no time
-- passes and no other wait is disturbed.  (Turtle 40 stopped "Too long without yielding" in a shaft's fetch.)
BREATHE_WORK = 8000
breathWork = 0
function breathe(work)
    breathWork = breathWork + (work or 1)
    if breathWork < BREATHE_WORK then return end
    breathWork = 0
    os.queueEvent("mine_breathe")
    os.pullEvent("mine_breathe")
end

-- (the sim of the owner's world, 2026-11-30: lava is 1000 fuel a source, and the turtle burned only what its way
-- happened to touch, 62 sources in 44 shafts, while 4 of the first 22 shafts had a lake of 41 to 338 within a scan
-- of them and the tank at a quarter)  Is there room in the tank for a lava source, and a bucket to take it up with?
LAVA_DRY = 6         -- lava cells gone to in a row that gave nothing, and it stops looking
-- (ADR-0035 D7; F30-far, the bench's 30,000-block run of 0.75.2: every one of the 364 shafts that took lava left the
-- tank at 99,000 or more of its 100,000, with lava still in its scans, while past z=12,500 the tank stood at a median
-- 21,000 to 32,000 at the homes: the walks between drained it)  Lava wells: a shaft whose scans saw WELL_MIN or more
-- lava cells it had no room for (wells: its z -> how many) is gone down again by a walk that passes it with
-- WELL_ROOM free in the tank (at most half of it), and the tank filled there.
-- (The defaults are guesses, to be measured: a visit is worth about 2 x 100 moves down and up and the lake's few
-- dozen, against the room it fills.)
WELL_ROOM = tonumber(T.setting("mine.wellRoom", 20000, "Room in the tank (fuel; at most half the tank) for a walk to go down a lava well it passes and fill up")) or 20000
WELL_MIN = tonumber(T.setting("mine.wellMin", 4, "Lava cells a shaft's scans saw and it had no room for, to keep it as a well")) or 4
MARGIN0 = T.cfg.fuelMargin                 -- (the margin without the reserve for the nearest well: keepWellReserve)
wells = {}
function lavaRoom()
    local level, limit = turtle.getFuelLevel(), turtle.getFuelLimit()
    return type(level) == "number" and type(limit) == "number" and limit - level >= 1000 and T.countItem(BUCKET) > 0
end

-- Next to lava a scan showed: take up the sources round the turtle, every way but `skip` (the way it came): above
-- and below, and where the scans showed lava (no turning to look at rock).  What it empties isn't filled: the way
-- on to the rest of the lake.  Water there is sealed, as a fetch does.  True if it saw lava.
function scoopAround(skip)
    local saw = false
    eachAround(skip, function(e)
        local m = neighbour(e)
        local k = key(m)
        if e ~= "up" and e ~= "down" and not lavaSeen[k] then return end
        local ok, data = look(e)
        if ok and data.name == LAVA then
            saw = true
            lavaSeen[k] = nil
            scoop(e)
        elseif ok and leaky(data) then
            cutOff(e)
        end
    end)
    return saw
end

-- From a shaft, with a bucket aboard and room in the tank: fill it from the lava the shaft's scans showed round it
-- (`near`: the shaft's cell to set off from for a cell, as for its ore), and come back to where it was.
function fetchLava(near, which)
    if not next(lavaSeen) or not lavaRoom() then return end
    local before = stats.lava
    fetchTargets(which, near, true)
    if stats.lava > before then
        print(string.format("Filled the tank from the lava by the shaft: %d sources (fuel %s).", stats.lava - before,
            tostring(turtle.getFuelLevel())))
    end
end

-- Fetch ore found by the scanner, `which` picking it (nil: all, which
-- mops up any a stop for room or fuel left).  It goes from each deposit
-- to the nearest one left (coal first when fuel is low), by whichever is
-- shorter: back part of the way it came and digging on from there, or
-- back to the tunnel and along it (through what's dug, or dug now: it's
-- tunnel) to the block nearest it.  Ore met on the way is mined too;
-- lava and water are sealed; floor it dug through is filled on the way
-- back.  It gives up on what it can't dig to, and ends where it started.
-- `lava`: the lava the scans showed is what it goes to (see fetchLava), each source taken up and burned, and what
-- it empties gone through to the next, till the tank is full or LAVA_DRY cells in a row gave nothing.
function fetchTargets(which, near, lava)
    local list = {}
    for _, t in pairs(lava and lavaSeen or targets) do
        if not opened[key(t)] and (not which or which(t)) then list[#list + 1] = t end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b) return key(a) < key(b) end)   -- ties the same every run
    local start, base = here(), #trail
    -- where it has been since leaving the tunnel: way[i] after trail[base + i]
    local way = { [0] = start }
    local hot = {}                 -- (lava) i -> true: way[i] had lava beside it, or was lava
    local function out() return #trail - base end
    local function stepBack()
        local d, from = trail[#trail], here()
        retreat(d)
        trail[#trail] = nil
        way[out() + 1] = nil
        sealBehind(d)
        -- (lava) out of the cells with lava beside them: the way to them is plugged, flowed in yet or not (lava is
        -- slow), so none follows the turtle to the shaft
        local i = out() + 1
        if hot[i] and not hot[i - 1] then
            local ok, data = look(d)
            if (not ok or FLUID[data.name]) and putFiller(d) then stats.sealed = stats.sealed + 1 end
        end
        hot[i] = nil
        if isFloor(from) then fill(d) end
    end
    -- (`near`: the open cell nearest t to set off from, when that isn't the tunnel: a shaft's)
    local function nearest(t)
        if near then return near(t) end
        return { x = math.max(X0, math.min(X1, t.x)), y = math.max(Y0, math.min(Y1, t.y)),
                 z = math.max(1, math.min(segEnd, t.z)) }
    end
    -- the cheapest way to t, as how far back along the way to go first (0:
    -- to the tunnel, and along it); digging costs twice a step through
    -- what's dug
    local function plan(t)
        breathe(out() + 1)
        local q = nearest(t)
        local cost, at = out() + dist(way[0], q) + 2 * dist(q, t), 0
        for i = 1, out() do
            local c = out() - i + 2 * dist(way[i], t)
            if c < cost then cost, at = c, i end
        end
        return cost, at
    end
    local left = {}
    for _, t in ipairs(list) do left[#left + 1] = t end
    local dry = 0                  -- (lava) cells gone to in a row that gave nothing: flowing lava, a fall
    while true do
        if lava and (dry >= LAVA_DRY or not lavaRoom()) then break end
        -- (the sim of the owner's world, 2026-12-01: a trip for room from out at a deposit walked the whole way
        -- back to the shaft and, after the trip, out along it again, about 590 moves against 160 from the shaft:
        -- two moves in five of a run)  Nearly full between two deposits: the way is wound back first, sealed as
        -- ever, and the trip made from its foot; the next deposit is gone to from the shaft or the tunnel.
        if windBack and not inTrip and not lava and out() > 0 and T.freeSlots() < TRIP_ROOM then
            T.tidyInventory()
            if T.freeSlots() < TRIP_ROOM and dumpBulk() then T.tidyInventory() end
            if T.freeSlots() < TRIP_ROOM then
                while out() > 0 do stepBack() end
                trip("Inventory nearly full")
            end
        end
        local coal = fuelLow()
        local pick, pickCost, pickAt
        for i, t in ipairs(left) do
            -- (ADR-0029: a kind at its quota waits for more coal; one in the wall itself is dug anyway)
            if not opened[key(t)] and (not lava or lavaSeen[key(t)])
                    and (not t.name or quotaAllows(t.name) or outside(t) <= 1) then
                local c, at = plan(t)
                if coal and t.coal then c = c - 1000 end
                if not pick or c < pickCost then pick, pickCost, pickAt = i, c, at end
            end
        end
        if not pick then break end
        local t = table.remove(left, pick)
        while out() > pickAt do stepBack() end
        if pickAt == 0 then
            local q = nearest(t)
            alongAxis("z", q.z); alongAxis("x", q.x); alongAxis("y", q.y)
            way = { [0] = here() }
        end
        bound = t.from
        local ore, burned = stats.ore, stats.lava
        for _ = 1, 3 * SCAN_RADIUS do
            if opened[key(t)] or (lava and not (lavaSeen[key(t)] and lavaRoom())) then break end
            if dist(T.pos, t) <= 1 then
                local ok, data = look(dirTo(t))
                if ok and isTarget(data) then mineVein(dirTo(t))
                elseif lava then
                    if ok and data.name == LAVA then
                        scoop(dirTo(t))
                        if out() > 0 then hot[out()] = true end
                    end
                    lavaSeen[key(t)] = nil
                end
                break
            end
            local d = stepToward(t)
            local ok, data = look(d)
            local wasLava = lava and ok and data.name == LAVA
            if ok and isTarget(data) then mineVein(d)
            elseif wasLava then
                -- (a source is burned; what's flowing, or flows in after it, is gone through: see the plug)
                scoop(d)
                lavaSeen[key(neighbour(d))] = nil
                if out() > 0 then hot[out()] = true end
            elseif ok and FLUID[data.name] and not seal(d) then break end
            if not go(d) then break end
            trail[#trail + 1] = d
            way[out()] = here()
            if lava then
                if scoopAround(OPP[d]) or wasLava then hot[out()] = true end
            else
                -- (above and below looked at, no turning needed: water that came since the scan, as under an ocean)
                eachAround(OPP[d], function(e)
                    if e == "up" or e == "down" or scanSays(neighbour(e)) == "fluid" then cutOff(e) end
                end)
            end
        end
        bound = nil
        if stats.ore > ore then stats.fetched = stats.fetched + 1 end
        if t.coal and fuelLow() then T.refuelTo(home.z + fuelGoal) end
        dry = stats.lava > burned and 0 or dry + 1
    end
    while out() > 0 do stepBack() end
    if not lava then
        for _, t in ipairs(list) do targets[key(t)] = nil end
    end
    relight()
    alongAxis("y", start.y); alongAxis("x", start.x); alongAxis("z", start.z)
    if not T.at(start) then goRound(start) end
end

-- Put a scan in the map (T.mergeScan), so a later run, `--resume` and
-- other programs know what it saw.  The map is a convenience: if it
-- won't take the scan, say so once and carry on mining.
warnedMap = false
function mapScan(blocks)
    if not keepMap then return end
    local ok, done, why = pcall(T.mergeScan, blocks, SCAN_RADIUS)
    if not ok and done == "Terminated" then error(done, 0) end
    if ok and done then return end
    if not warnedMap then
        warnedMap = true
        print("Map: not keeping the scans (" .. tostring(ok and why or done) .. ").")
    end
end

-- Scan from here (a block of the segment) and file what it finds: true
-- if it did.
function takeScan(z1, z2)
    local blocks, err = scanBlocks()
    if blocks then blocks, err = relative(blocks) end
    if not blocks then
        if not warnedScan then
            warnedScan = true
            print("Geo scanner: " .. tostring(err) .. "; checking the walls by hand until it works.")
        end
        return false
    end
    if warnedScan then
        warnedScan = false
        print("Geo scanner working again.")
    end
    local toCell
    if blocks[1] and blocks[1].f and blocks[1].r and blocks[1].u then
        -- right, up, forward from the turtle (Advanced Peripherals 0.8):
        -- straight into tunnel coordinates by its heading.  If that puts
        -- blocks where it knows it has dug, and some other heading would
        -- fit far better, its heading is off: skip it.  (A few blocks
        -- where it dug are no sign: gravel falls, and water and lava,
        -- which don't count, flow in.)
        local function cellsFor(dir)
            local ahead, right = DELTA[dir], DELTA[(dir + 1) % 4]
            return function(e)
                return { x = T.pos.x + e.f * ahead[1] + e.r * right[1], y = T.pos.y + e.u,
                         z = T.pos.z + e.f * ahead[3] + e.r * right[3] }
            end
        end
        local function hitsFor(cell)
            local hits = 0
            for _, e in ipairs(blocks) do
                breathe()
                if (e.r ~= 0 or e.u ~= 0 or e.f ~= 0) and not FLUID[e.name] and knownAir(cell(e)) then
                    hits = hits + 1
                end
            end
            return hits
        end
        toCell = cellsFor(T.dir)
        local hits, other = hitsFor(toCell), math.huge
        if hits >= 4 then
            for k = 1, 3 do other = math.min(other, hitsFor(cellsFor((T.dir + k) % 4))) end
        end
        if hits >= 4 and other * 2 < hits then
            if not warnedScan then
                warnedScan = true
                print("Geo scanner: the scan puts blocks where it has dug, so its heading looks off; skipping scans.")
            end
            return false
        end
        if not facing then
            facing = true
            print("Geo scanner lined up with the tunnel.")
        end
        mapScan(blocks)
    else
        -- world axes only: line them up with the tunnel from what's dug
        if not facing then
            facing = lineUp(blocks)
            if not facing then return false end   -- try again from the next spot
            print("Geo scanner lined up with the tunnel.")
        end
        toCell = function(e) return toTunnel(facing, e) end
    end
    record(blocks, z1, z2, toCell)
    return true
end

-- Tunnel blocks filled to cut water off behind the lanes: dig them out,
-- now what fed them is sealed (nearest first, a few rounds, as digging one
-- out can mean filling another).
function unplug()
    for _ = 1, 4 do
        local list = {}
        for _, q in pairs(plugs) do list[#list + 1] = q end
        if #list == 0 then break end
        table.sort(list, function(a, b)
            local da, db = dist(a, T.pos), dist(b, T.pos)
            if da ~= db then return da < db end
            return key(a) < key(b)             -- ties the same every run
        end)
        for _, q in ipairs(list) do
            if plugs[key(q)] then
                alongAxis("z", q.z); alongAxis("x", q.x); alongAxis("y", q.y)
                plugs[key(q)] = nil
            end
        end
    end
    plugs = {}
end

-- Go over part of the tunnel dug before, from the home, for water getting
-- in: in one straight walk along the middle of the floor (one walk for
-- every SPREAD_COLS columns, in a tunnel wider than that), checking the
-- floor under it too.  Water getting in from anywhere (walls, ceiling,
-- floor) ends up on the floor and spreads across it, up to 7 blocks on the
-- flat and on down any slope, so it reaches the middle (if the middle
-- column's floor isn't dug yet, the nearest one that is).  Water it
-- finds is getting in, so it follows it to where it comes in and seals
-- that (see dry).  Then it goes over the stretch round where it found
-- water (as far as water spreads either side) more closely: along the
-- floor of the middle of every three columns, tracing it afresh, till
-- that's dry (twice at most), rather than the whole length again.  Only if it's
-- still wet there (it couldn't follow the water to where it gets in:
-- coming in high up, or by many ways) does it look at every side of the
-- tunnel there (sweep).  Where it met water and the floor lane's floor
-- had a hole or a patch (a hole filled before, a bridge), it goes along
-- the other columns' floor there too.  With
-- lights, the closer walk goes along the floor by the lit wall (both, in
-- a tunnel lit from both) instead of that group's middle, and every torch
-- missing there (the water washes them off) is put back (or put in, where
-- there never was one).  Nothing else is looked at again.  `done` picks the lanes dug before
-- (nil: all); `aheadDug`: the tunnel past z2 is dug, and gone over after
-- (water from there is left to that).  It ends at `home`.
WET_REACH = 8        -- how far either side of where it found water it looks again
SPREAD_COLS = 13     -- columns one floor walk covers: water getting in through a wall
                     -- spreads 7 blocks, to 6 columns either side of the walk's
function repair(z1, z2, done, aheadDug)
    -- (tightRows: a column with no lane on its floor row has it dug from the lane over it: the walks go along the
    -- floor row there, done when that lane is)
    local planned, lanes, index, onFloor = planLanes(), {}, {}, {}
    for _, lane in ipairs(planned) do if lane.y == Y0 then onFloor[lane.x] = true end end
    for i, lane in ipairs(planned) do
        lanes[#lanes + 1] = (lane.y == Y0 + 1 and not onFloor[lane.x]) and { x = lane.x, y = Y0 } or lane
        index[#lanes] = i
    end
    local function isDone(i) return not done or done(index[i]) end
    repairing = true
    repairRange, fromOutside = { z1 = z1, z2 = z2, aheadDug = aheadDug }, false
    sealedZ = {}
    local marks = {}                       -- z where the floor lane found a hole, or a patch
    local wetZ = {}                        -- z where it waded into water
    local wetAll = {}                      -- (all of them, every walk)
    -- the stretches round the given z (pad either side; near ones joined)
    local function spansOf(zs, pad)
        table.sort(zs)
        local spans = {}
        for _, z in ipairs(zs) do
            local lo, hi = math.max(z1, z - pad), math.min(z2, z + pad)
            local sp = spans[#spans]
            if lo > hi then                -- (out of this part's reach)
            elseif sp and lo <= sp.hi + 1 then sp.hi = math.max(sp.hi, hi) else spans[#spans + 1] = { lo = lo, hi = hi } end
        end
        return spans
    end
    -- along the picked lanes, over the given stretches (nil: z1..z2)
    local function walk(pick, spans)
        for _, sp in ipairs(spans or { { lo = z1, hi = z2 } }) do
            -- (starting from the end it's nearer)
            local n = math.abs(T.pos.z - sp.hi) < math.abs(T.pos.z - sp.lo) and 1 or 0
            for i, lane in ipairs(lanes) do
                if isDone(i) and pick(lane) then
                    local from, to = sp.lo, sp.hi
                    if n % 2 == 1 then from, to = sp.hi, sp.lo end
                    n = n + 1
                    alongAxis("z", from); alongAxis("x", lane.x); alongAxis("y", lane.y)
                    local dz = to >= from and 1 or -1
                    for z = from, to, dz do
                      if T.at({ x = lane.x, y = lane.y, z = z }) then   -- (what it went round skipped)
                        if isFloor(neighbour("down")) then         -- the floor too (no turning)
                            local filled0 = stats.filled
                            local ok, b = look("down")
                            fill("down")
                            -- (a patch it put there itself this time isn't one from before)
                            local patch = ok and PATCH[b.name] and not filled[key(neighbour("down"))]
                            if stats.filled > filled0 or patch then marks[#marks + 1] = z end
                        end
                        lightNear(true)
                        if z ~= to then
                            local wet0 = stats.wet
                            onAlong(dz > 0 and 0 or 2, to)
                            if stats.wet > wet0 then
                                wetZ[#wetZ + 1] = T.pos.z
                                wetAll[#wetAll + 1] = T.pos.z
                            end
                        end
                      end
                    end
                end
            end
        end
    end
    local xs, xn = T.sgn(WIDTH)
    local floorDug = {}                    -- x of the columns whose bottom lane is dug
    for i, lane in ipairs(lanes) do
        if lane.y == Y0 and isDone(i) then floorDug[lane.x] = true end
    end
    local middle = {}
    for g = 0, xn - 1, 3 do                -- each three columns: the middle, else a side
        local order = { g + 1, g, g + 2 }
        if lights and g == 0 then order = { 0, 1, 2 }                -- the wall torches are on
        elseif lights and torchWalls == 2 and g + 2 >= xn - 1 then  -- and the far wall's
            order = { xn - 1, g + 1, g }
        end
        for _, c in ipairs(order) do
            if c <= xn - 1 and floorDug[c * xs] then middle[c * xs] = true; break end
        end
    end
    local function first(lane) return lane.y == Y0 and middle[lane.x] end
    -- the straight walk: the dug floor column nearest the middle of each
    -- SPREAD_COLS (the nearer the home's side, of two)
    local centre, same = {}, true
    for g = 0, xn - 1, SPREAD_COLS do
        local hi = math.min(g + SPREAD_COLS, xn) - 1
        local mid, best = math.floor((g + hi) / 2), nil
        for c = g, hi do
            if floorDug[c * xs] and (not best or math.abs(c - mid) < math.abs(best - mid)) then best = c end
        end
        if best then centre[best * xs] = true end
    end
    for x in pairs(centre) do if not middle[x] then same = false end end
    for x in pairs(middle) do if not centre[x] then same = false end end
    local before, sealed = stats.wet, stats.sealed
    walk(function(lane) return lane.y == Y0 and centre[lane.x] end)
    -- it met water: the stretch round it more closely, and round where
    -- it got in, as far as it spreads (the torches it washed off)
    if stats.wet > before and not same then
        local zs = {}
        for _, z in ipairs(wetZ) do zs[#zs + 1] = z end
        for _, z in ipairs(sealedZ) do zs[#zs + 1] = z end
        walk(first, spansOf(zs, WET_REACH))
    end
    -- found water and sealed where some got in: back over just where it
    -- was, till it's dry, tracing it afresh (what it sealed changes where
    -- the rest comes from).  Sealed nothing: going over it again would
    -- find the same.
    for _ = 1, 2 do
        if stats.wet == before or stats.sealed == sealed then break end
        before, sealed = stats.wet, stats.sealed
        local where = spansOf(wetZ, WET_REACH)
        -- traced afresh from each end of each wet stretch (every block
        -- again would follow the same water to the same place)
        local ends = {}
        for _, sp in ipairs(spansOf(wetZ, 0)) do ends[sp.lo], ends[sp.hi] = true, true end
        for k in pairs(unfed) do
            local _, _, z = T.keyPos(k)
            if ends[z] then unfed[k] = nil end
        end
        wetZ = {}
        walk(first, where)
    end
    -- still wet there: it couldn't follow all the water to where it gets
    -- in: chase it down by looking at every side of the tunnel there
    -- (see sweep); not for water from past the ends, out of its reach
    if stats.wet > before and not fromOutside then
        for _, sp in ipairs(spansOf(wetZ, WET_REACH)) do sweep(sp.lo, sp.hi) end
    end
    -- a hole under the floor lane, or a patch (a hole filled before, a
    -- bridge), where it met water: the floor under the other columns may
    -- be open there too (a crevasse, a cave, water getting in from under
    -- it), so along their bottom lanes there.  Patches where it's dry are
    -- left be: an older run filled where ore was dug out of the floor all
    -- along, and going across for each would cost more than it's worth.
    local near = {}
    for _, z in ipairs(marks) do
        for _, w in ipairs(wetAll) do
            if math.abs(z - w) <= WET_REACH then near[#near + 1] = z; break end
        end
    end
    if #near > 0 then
        walk(function(lane) return lane.y == Y0 and not first(lane) end, spansOf(near, 1))
    end
    unplug()
    repairing, repairRange = false, nil
    relight()                              -- torches left out while water flowed
    tunnelHome()
end

-- Every side of the tunnel from z=lo to hi that's outside it (walls,
-- floor, ceiling), looked at from the tunnel block beside it, and what
-- lets water in sealed (a fluid, a waterlogged or thin block; a hole in
-- the floor filled): along every row of the side columns, and the floor
-- and ceiling rows of the ones between, back and forth.  For water it
-- couldn't follow to where it gets in.
function sweep(lo, hi)
    local xs, xn = T.sgn(WIDTH)
    local cols = {}
    for c = 0, xn - 1 do cols[#cols + 1] = c * xs end
    if math.abs(T.pos.x - cols[#cols]) < math.abs(T.pos.x - cols[1]) then   -- (the nearer side first)
        local rev = {}
        for i = #cols, 1, -1 do rev[#rev + 1] = cols[i] end
        cols = rev
    end
    local back = math.abs(T.pos.z - hi) < math.abs(T.pos.z - lo)
    for _, x in ipairs(cols) do
        local rows = {}
        if x == X0 or x == X1 then
            for y = Y0, Y1 do rows[#rows + 1] = y end
        else
            rows = Y0 == Y1 and { Y0 } or { Y0, Y1 }
        end
        if math.abs(T.pos.y - rows[#rows]) < math.abs(T.pos.y - rows[1]) then
            local rev = {}
            for i = #rows, 1, -1 do rev[#rev + 1] = rows[i] end
            rows = rev
        end
        for _, y in ipairs(rows) do
            local from, to = lo, hi
            if back then from, to = hi, lo end
            back = not back
            alongAxis("z", from); alongAxis("x", x); alongAxis("y", y)
            local dz = to >= from and 1 or -1
            for z = from, to, dz do
              if T.at({ x = x, y = y, z = z }) then           -- (what it went round skipped)
                for _, e in ipairs({ "up", "down", 0, 1, 2, 3 }) do
                    local m = neighbour(e)
                    if not inBox(m) then
                        local ok, data = look(e)
                        if isFloor(m) then
                            if not (ok and not leaky(data)) then fill(e) end
                        elseif ok and leaky(data) and not TORCH_BLOCKS[data.name] then
                            seal(e)
                        end
                    end
                end
                if z ~= to then onAlong(dz > 0 and 0 or 2, to) end
              end
            end
        end
    end
end

-- Go over a segment dug already (resumed from an earlier home than the
-- last), fixing where water gets in.
function repairSegment(z1, z2, aheadDug)
    print(string.format("Going over z=%d..%d (dug already) for water getting in.", z1, z2))
    repair(z1, z2, nil, aheadDug)
    reportHoles()
end

--------------------------------------------------------------------------
-- Open water (ADR-0022)
--------------------------------------------------------------------------
-- Dug a block at a time (dry, stopFlow), wet ground lets water in only in
-- small packets, but in a body of it (an ocean, a lake, an aquifer, a
-- segment that flooded) nearly every block is wet, and the turtle spends
-- its time turning to look round each one.  There it works another way,
-- from the open side of the stretch (the home, or the part it has dug
-- dry), a chunk of it at a time (as long as the bulk blocks it carries
-- will fill):
--  1. the shell: up and down each wall's column, facing the wall, a bulk
--     block put into every row of the wall that water may touch (two
--     turns a block along the tunnel, whatever its height);
--  2. the fill: lanes along the tunnel, one row in three, from the open
--     side to the chunk's end and back.  Going, it puts a block under the
--     bottom row (the floor) and over the top one (the ceiling); coming
--     back (backing up, so no turning), a block above, below and ahead of
--     it, so the chunk ends up solid, and the slice past it too: the cap
--     that keeps the water off what it digs.  At the end of the segment,
--     the cap goes past it, where there's water there: the end cap,
--     which the next segment starts from (in this mode);
--  3. the dig: the chunk's lanes dug out as ever, dry, the blocks it put
--     coming back to it.
-- Nothing is looked at first: a block put against rock just isn't put.
-- Only the rows and sides that may have water are shelled and filled: a
-- scan says, or a look; what neither has seen counts as wet.  It starts
-- where the segment before left an end cap, and:
--  - with a Geo Scanner: where a scan from the home shows a third of the
--    segment's sides in fluid, or WATER_SOURCES water or lava sources
--    turn up in the tunnel within WATER_SPAN blocks;
--  - without one: where the water it has been next to, counted by
--    column of the tunnel's cross-section (see noteWater), reaches
--    WATER_COLUMNS within WATER_SPAN blocks.  It probes first (see
--    probeWater): PROBE_LEN blocks of the top row and the side columns
--    from the water's edge on, dug as ever, counting the water it meets
--    there.  More than half water (BULKHEAD_SHARE), and it's open water;
--    else it tunnels on as ever, sealing as it goes.
-- While a segment is worked so, and the tunnel ahead is more than half
-- water (BULKHEAD_SHARE: a scan or the probe says, see waterAhead), a
-- bulkhead (a wall across the tunnel just behind the home) keeps what
-- water gets past off the tunnel behind: what goes through it closes it
-- again behind itself (see go), and it comes down once the segment is
-- dry.  Where less of it is water (a lake bed along one side), the shell
-- and the fill keep it out, and a bulkhead would be time spent for
-- nothing.
WATER_SOURCES = 6    -- (with a scanner) sources met within...
WATER_SPAN = 4       -- ...this many blocks of each other: open water
-- (without one) the water it has been next to, by column: a source 1,
-- flowing water a quarter; within WATER_SPAN blocks, this much and it
-- probes.  A lone source it fills is one column, and a lane along a wet
-- floor or wall meets one or two; a source with water beside it (a body
-- of water) has the turtle step in and seal round it, which shows it
-- the source's own column and the four round it: 5 at its first wet
-- block.  4 takes a body of water, or four sources in four columns close
-- together.
WATER_COLUMNS = 4
FLOWING_WEIGHT = 1 / 4
PROBE_LEN = 4        -- blocks of each probe lane, from the water's edge on
WATER_SHARE = 1 / 3  -- (a scan from the home) share of the segment's sides in fluid: open water
BULKHEAD_SHARE = 1 / 2   -- more than this share of the tunnel ahead water: a bulkhead behind the home
POCKET_SHARE = 1 / 5     -- (a scan where it met water, mid-segment) this much of the tunnel ahead and
                         -- its sides water: open water; less, a pocket (sealed as it's met)
FILLER_KEEP_WATER = 6 * 64   -- bulk blocks carried while it works in open water
WATER_FILE = T.dataPath("mine.water")
sourcesMet = {}      -- z of the sources it has met in the tunnel this segment
waterCols = {}       -- "x,y" -> { [z] = weight }: the water it has been next to this segment, by column
probing = nil        -- while it probes: { a, b (the stretch), cells = { key -> weight } }
probed = nil         -- the last probe this segment: { a, b (the stretch), share, met (blocks) }
probedZ = {}         -- { a, b } of each stretch probed this segment (the water there is counted)
seenOut = {}         -- key -> true (wet) or false: blocks outside the tunnel looked at this segment
waterMode = false    -- working a stretch in open water
wetTo = nil          -- (a chunk's fill) the furthest z it went into water
bulkheadZ = nil      -- z of the bulkhead across the tunnel, while there is one
capZ = nil           -- z of the end cap the last segment left, while it's there

-- "bulkhead z" and "cap z", a line each, so --resume knows them.
function saveWater()
    local lines = {}
    if bulkheadZ then lines[#lines + 1] = "bulkhead " .. bulkheadZ end
    if capZ then lines[#lines + 1] = "cap " .. capZ end
    if #lines == 0 then
        if fs.exists(WATER_FILE) then fs.delete(WATER_FILE) end
    else
        fileio.write(WATER_FILE, table.concat(lines, "\n") .. "\n")
    end
end

function loadWater()
    bulkheadZ, capZ = nil, nil
    local saved = fileio.read(WATER_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if scan.isInteger(w[2] or "") then
            if w[1] == "bulkhead" then bulkheadZ = tonumber(w[2])
            elseif w[1] == "cap" then capZ = tonumber(w[2]) end
        end
    end
end

-- Every look is noted: is water there?  (Outside the tunnel, in seenOut;
-- and how wet, by column, see noteWater.)
rawLook = look
function look(d)
    local ok, data = rawLook(d)
    local n = neighbour(d)
    local wet = ok and (FLUID[data.name] or waterIn(data)) and true or false
    if not inBox(n) then seenOut[key(n)] = wet end
    noteWater(n, wet and (isSource(data) and 1 or FLOWING_WEIGHT) or 0)
    return ok, data
end

-- A look at p found water or lava of weight w there (1 a source, a
-- quarter flowing, 0 none).  Probing, every block it looks at in the
-- stretch counts (see probeWater).  Else, digging the segment (not on a
-- trip, nor going over tunnel dug before), water goes in waterCols under
-- its column: one column counts its most, however often it's met there.
-- What it meets in a stretch it has probed is counted already.
function noteWater(p, w)
    if tracing then return end             -- (water outside, followed to its source: not the tunnel's)
    if probing and p.z >= probing.a and p.z <= probing.b then
        probing.cells[key(p)] = math.max(probing.cells[key(p)] or 0, w)
    end
    if w == 0 or probing or waterMode or inTrip or repairing then return end
    for _, s in ipairs(probedZ) do
        if p.z >= s[1] and p.z <= s[2] then return end
    end
    local c = p.x .. "," .. p.y
    waterCols[c] = waterCols[c] or {}
    waterCols[c][p.z] = math.max(waterCols[c][p.z] or 0, w)
end

-- The water by column within WATER_SPAN blocks of z (see noteWater), and
-- where it starts: the first z of a source there (what flows out of it
-- may come back a block or two), else of any of it.
function columnsAt(z)
    local sum, edge, flows = 0, nil, nil
    for _, c in pairs(waterCols) do
        local most = 0
        for wz, w in pairs(c) do
            if math.abs(wz - z) <= WATER_SPAN then
                most = math.max(most, w)
                if w >= 1 then edge = math.min(edge or wz, wz) else flows = math.min(flows or wz, wz) end
            end
        end
        sum = sum + most
    end
    return sum, edge or flows
end

-- A source of water or lava met at p (filled, or cut off).
function noteSource(p)
    if inBox(p) then sourcesMet[#sourcesMet + 1] = p.z end
end

-- Has it met enough water round z to call it open water (or, without a
-- scanner, to probe)?
function openWaterAt(z)
    if waterMode then return false end
    if not hasScanner then return columnsAt(z) >= WATER_COLUMNS end
    local n = 0
    for _, s in ipairs(sourcesMet) do
        if math.abs(s - z) <= WATER_SPAN then n = n + 1 end
    end
    return n >= WATER_SOURCES
end

-- The probe (no scanner), once water's met round z: how much of the
-- tunnel there is water?  From the water's edge, PROBE_LEN blocks along
-- the tunnel's top row (its middle and corners) and its side columns
-- (half way up), dug as the lanes dig them (water dried, filled or
-- sealed as it's met, the walls looked at), so the blocks it digs are
-- the tunnel's own, and the lanes go through them later.  It counts the
-- blocks it looks at there, in the tunnel and round it, by noteWater's
-- weights: the share is their water over how many there are.  It goes
-- and comes back the way it went (in trail, as in a vein: a trip home
-- meanwhile goes that way too), so the only way from the water to the
-- tunnel behind is the one it has sealed as it went; and back in lane i
-- (of lanes), where it met the water, it prints what it found and
-- whether it's open water: true if it is (more than half).  A stop
-- meanwhile is safe: the lane's progress is as saved before, and a
-- --resume counts and probes again from there.
function probeWater(z, za, z2, lanes, i)
    local _, edge = columnsAt(z)
    local a = math.max(za, math.min(edge or z, z2))
    local b = math.min(a + PROBE_LEN - 1, z2)
    local ymid = Y0 + math.floor((Y1 - Y0) / 2)
    local xmid = X0 + math.floor((X1 - X0) / 2)
    local want, seen = {}, {}
    for _, p in ipairs({ { X0, ymid }, { X0, Y1 }, { xmid, Y1 }, { X1, Y1 }, { X1, ymid } }) do
        local c = p[1] .. "," .. p[2]
        if laneAt[c] and not seen[c] then
            seen[c] = true
            want[#want + 1] = { x = p[1], y = p[2] }
        end
    end
    via = i % 2 == 0 and lanes[i - 1] or nil   -- (the way home from lane i, as digLanes has it)
    -- the bulk blocks to seal round every block of it first (wet ground:
    -- it carries more from now on, as dry does), so it isn't short half
    -- way, with water it can't seal behind it
    local function isFiller(n) return FILLER[n] end
    local need = 5 * PROBE_LEN * #want
    fillerKeep = math.max(fillerKeep, FILLER_KEEP_WET, need)
    if T.countItem(isFiller) < need then
        fillerWant = need
        trip("Short of bulk blocks to probe the water")
        fillerWant = nil
    end
    probing = { a = a, b = b, cells = {} }
    local base = #trail
    local function step(d)
        if not go(d) then return false end
        trail[#trail + 1] = d
        return true
    end
    local function to(axis, v)                 -- (as alongAxis, a step at a time)
        while T.pos[axis] ~= v do
            local up = T.pos[axis] < v
            local d = axis == "y" and (up and "up" or "down") or axis == "x" and (up and 1 or 3) or (up and 0 or 2)
            if not step(d) then return false end
        end
        return true
    end
    for j, lane in ipairs(want) do
        local ahead = j % 2 == 1
        local first, last = ahead and a or b, ahead and b or a
        if to("y", lane.y) and to("x", lane.x) and to("z", first) then
            scanHere()
            while T.pos.z ~= last and to("z", T.pos.z + (ahead and 1 or -1)) do scanHere() end
        end
    end
    for k = #trail, base + 1, -1 do            -- back the way it came, to lane i
        retreat(trail[k])
        trail[k] = nil
    end
    local wet, met = 0, 0
    for _, w in pairs(probing.cells) do
        wet, met = wet + w, met + 1
    end
    probing = nil
    probedZ[#probedZ + 1] = { a, b }
    waterCols = {}                         -- (counted afresh from here)
    local share = met > 0 and wet / met or 0
    probed = { a = a, b = b, share = share, met = met }
    local pct = math.floor(share * 100 + 0.5)
    if share > BULKHEAD_SHARE then
        print(string.format("Water at z=%d: the probe met %d%% (over half): working it as open water.", a, pct))
        return true
    end
    print(string.format("Water at z=%d: the probe met %d%% (under half): tunnelling on, sealing as it goes.", a, pct))
    return false
end

-- How much of the tunnel ahead, from z = a on, is water: a share (0 to 1)
-- and how it knows, or nil and why.  With scans covering at least half of
-- its first SCAN_RADIUS slices: the share of the cells they cover that
-- hold fluid.  Without them, the probe's share (see probeWater).  A
-- segment that starts at an end cap is taken as under water (the one
-- before ended so).
function waterAhead(a, b)
    local fluid, seen, cells = 0, 0, 0
    for z = a, math.min(b, a + SCAN_RADIUS - 1) do
        for x = X0, X1 do
            for y = Y0, Y1 do
                cells = cells + 1
                local said = scanSays({ x = x, y = y, z = z })
                if said then
                    seen = seen + 1
                    if said == "fluid" then fluid = fluid + 1 end
                end
            end
        end
    end
    if seen > 0 and seen * 2 >= cells then
        return fluid / seen, string.format("%d of the %d cells ahead a scan saw are water or lava", fluid, seen)
    end
    if capZ == a then return 1, "the segment before ended under water (its end cap)" end
    if probed then
        return probed.share, string.format("the probe met %d%% water (in the %d blocks it looked at, z=%d..%d)",
            math.floor(probed.share * 100 + 0.5), probed.met, probed.a, probed.b)
    end
    return nil, "nothing says how much of it is water"
end

-- May there be water or lava at p, as far as it knows?  (A scan or a
-- look says; a block of the tunnel it has dug, no; one neither has seen,
-- yes.)
function mayBeWet(p)
    local s = scanSays(p)
    if s then return s == "fluid" end
    if inBox(p) then return not opened[key(p)] end
    local seen = seenOut[key(p)]
    if seen ~= nil then return seen end
    return true
end

-- The direction from column x (X0 or X1) out through the wall beside it.
function wallDir(x)
    local want = x == X0 and -1 or 1
    for _, d in ipairs({ 1, 3 }) do
        if DELTA[d][1] == want then return d end
    end
end

-- What of a..b may have water: { floor, ceiling, lo, hi (the tunnel's
-- rows to fill), walls = { { x, d, lo, hi } } (the rows of each wall to
-- shell) }, a row either side of what's wet; nil if none of it.  allWet:
-- all of it (a flooded stretch dug before).
function waterPlan(a, b, allWet)
    local function wet(p) return allWet or mayBeWet(p) end
    local plan, walls = { floor = false, ceiling = false, walls = {} }, {}
    local function row(y) plan.lo, plan.hi = math.min(plan.lo or y, y), math.max(plan.hi or y, y) end
    for z = a, b do
        for x = X0, X1 do
            if wet({ x = x, y = Y0 - 1, z = z }) then plan.floor = true; row(Y0) end
            if wet({ x = x, y = Y1 + 1, z = z }) then plan.ceiling = true; row(Y1) end
            for y = Y0, Y1 do
                if wet({ x = x, y = y, z = z }) then row(y) end
            end
        end
        for _, x in ipairs(X0 == X1 and { X0 } or { X0, X1 }) do
            for _, d in ipairs(X0 == X1 and { 1, 3 } or { wallDir(x) }) do
                for y = Y0, Y1 do
                    if wet({ x = x + DELTA[d][1], y = y, z = z }) then
                        local k = x .. "," .. d
                        walls[k] = walls[k] or { x = x, d = d }
                        walls[k].lo, walls[k].hi = math.min(walls[k].lo or y, y), math.max(walls[k].hi or y, y)
                        row(y)
                    end
                end
            end
        end
    end
    if not plan.lo then return nil end
    plan.lo, plan.hi = math.max(Y0, plan.lo - 1), math.min(Y1, plan.hi + 1)
    for _, k in ipairs(tables.sortedKeys(walls)) do
        local w = walls[k]
        w.lo, w.hi = math.max(Y0, w.lo - 1), math.min(Y1, w.hi + 1)
        plan.walls[#plan.walls + 1] = w
    end
    return plan
end

-- The rows the fill's lanes go along: one in three over lo..hi, the
-- bottom row if the floor's wet, the top if the ceiling is (it shells
-- them from there).
function fillRows(plan)
    local b = plan.floor and Y0 or math.min(plan.lo + 1, plan.hi)
    local t = plan.ceiling and Y1 or math.max(plan.hi - 1, b)
    local rows = { b }
    while t - rows[#rows] > 3 do rows[#rows + 1] = rows[#rows] + 3 end
    if t ~= rows[#rows] then rows[#rows + 1] = t end
    return rows
end

-- One block on in direction d, digging what's there first (not what it
-- leaves standing); water and lava it just goes into.  False if it can't;
-- true and whether it dug its way (rock) or went into fluid (or open
-- tunnel) if it did.
function push(d)
    local n = neighbour(d)
    if blocked[key(n)] then return false end
    local dug = false
    for _ = 1, 10 do
        if moveDir(d) then
            opened[key(T.pos)] = true
            return true, dug
        end
        local ok, data = look(d)
        if ok and not FLUID[data.name] then
            if protected(data.name) then
                standing(n, data.name)
                return false
            end
            digDir(d)
            dug = true
        elseif not ok then
            T.attackDir(d)                 -- (something in the way: a mob)
        end
    end
    return false
end

-- To p, along z first (out of a lane), then y, then x.
function pushTo(p)
    for _, axis in ipairs({ "z", "y", "x" }) do
        while T.pos[axis] ~= p[axis] do
            local d
            if axis == "y" then d = p.y > T.pos.y and "up" or "down"
            else
                for _, e in ipairs({ 0, 1, 2, 3 }) do
                    local v = DELTA[e][axis == "x" and 1 or 3]
                    if v ~= 0 and (v > 0) == (p[axis] > T.pos[axis]) then d = e end
                end
            end
            if not push(d) then return false end
        end
    end
    return true
end

-- A bulk block put in direction d without looking: true if it went in
-- (into water, lava or air), counted.
function put(d, what)
    if putFiller(d) then
        stats[what] = stats[what] + 1
        return true
    end
    return false
end

-- Before a stretch of work: the fuel, room and bulk blocks for it, a trip
-- home first if they're short.  The bulk blocks no more than it can carry
-- with UNLOAD_ROOM slots free (each wall and lane asks again for its own,
-- so a chunk can start short).  Next to none anywhere: it stops.
function readyFor(moves, blocks)
    local function isFiller(n) return FILLER[n] end
    if not T.hasFuel(T.homeCost() + T.cfg.fuelMargin + moves + 10) then trip("Low on fuel")
    elseif T.freeSlots() < 2 then trip("Inventory nearly full") end
    local slots = 0                        -- (empty, or holding bulk blocks)
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if not it or FILLER[it.name] then slots = slots + 1 end
    end
    local want = math.min(blocks, math.max(64, (slots - UNLOAD_ROOM) * 64))
    if T.countItem(isFiller) < want then
        fillerWant = want
        trip("Out of blocks for the shell")
        fillerWant = nil
        if T.countItem(isFiller) < math.min(want, 64) then
            stop(string.format("Out of bulk blocks for the shell at z=%d (needs %d): put cobblestone (or any bulk"
                .. " block) in the start's bottom chest, then `mine --resume`.", T.pos.z, want))
        end
    end
end

-- The bulkhead: a wall across the tunnel just behind the home, from the
-- home's slice, column by column.
function bulkheadUp()
    local z = home.z - 1
    readyFor(4 * math.abs(WIDTH * HEIGHT), math.abs(WIDTH * HEIGHT))
    local up = true
    for x = X0, X1 do
        if not pushTo({ x = x, y = up and Y0 or Y1, z = home.z }) then return end
        T.face(2)
        for y = up and Y0 or Y1, up and Y1 or Y0, up and 1 or -1 do
            if y ~= (up and Y0 or Y1) and not push(up and "up" or "down") then return end
            put(2, "bulkhead")
        end
        up = not up
    end
    bulkheadZ = z
    saveWater()
    print(string.format("Bulkhead across the tunnel at z=%d: the tunnel behind home %d stays dry.", z, home.k))
end

function bulkheadDown()
    if not bulkheadZ then return end
    local up = true
    for x = X0, X1 do
        if not pushTo({ x = x, y = up and Y0 or Y1, z = bulkheadZ + 1 }) then return end
        for y = up and Y0 or Y1, up and Y1 or Y0, up and 1 or -1 do
            if y ~= (up and Y0 or Y1) and not push(up and "up" or "down") then return end
            local ok, data = look(2)
            if ok and FILLER[data.name] then digDir(2) end
        end
        up = not up
    end
    print(string.format("Bulkhead at z=%d taken down: the segment is dry.", bulkheadZ))
    bulkheadZ = nil
    saveWater()
    pushTo({ x = 0, y = 0, z = home.z })
end

-- 1. The walls' shell from a to b: each wall's column, up and down.
function shellWalls(a, b, plan)
    for _, w in ipairs(plan.walls) do
        local rows = w.hi - w.lo + 1
        readyFor(2 * (b - a + 2) * rows, (b - a + 1) * rows)
        if not pushTo({ x = w.x, y = w.lo, z = a - 1 }) then return false end
        local up, dry = true, nil     -- (slices running with rock behind the wall, once it's met water)
        for z = a, b do
            T.face(0)
            if not push(0) then return false end
            T.face(w.d)
            local shelled = false
            for y = up and w.lo or w.hi, up and w.hi or w.lo, up and 1 or -1 do
                if y ~= (up and w.lo or w.hi) and not push(up and "up" or "down") then return false end
                if put(w.d, "shell") then shelled = true end
            end
            up = not up
            -- (rock behind the wall two slices running: the water's ended)
            if shelled then dry = 0; wetTo = math.max(wetTo or a - 1, z) elseif dry then dry = dry + 1 end
            if dry and dry >= 2 then break end
        end
        if not pushTo({ x = w.x, y = T.pos.y, z = a - 1 }) then return false end
    end
    return true
end

-- 2. The fill of a..b (and the slice past it: the cap), lane by lane from
-- the outside in.  last: b is the segment's end, and the end cap goes
-- past it, where there's water.
function fillChunk(a, b, last, plan)
    local rows = fillRows(plan)
    local isRow = {}
    for _, r in ipairs(rows) do isRow[r] = true end
    local lanes = {}
    for x = X0, X1 do
        for _, r in ipairs(rows) do lanes[#lanes + 1] = { x = x, y = r } end
    end
    local function ring(p) return math.min(p.x - X0, X1 - p.x, p.y - Y0, Y1 - p.y) end
    table.sort(lanes, function(p, q)
        if ring(p) ~= ring(q) then return ring(p) < ring(q) end
        if p.x ~= q.x then return p.x < q.x end
        return p.y < q.y
    end)
    local far = last and b or b + 1
    local function capAhead()                  -- (facing along: no turn to look)
        local ok, data = look(0)
        if ok and (FLUID[data.name] or waterIn(data)) then put(0, "cap") end
    end
    for _, l in ipairs(lanes) do
        local up = l.y < Y1 and not isRow[l.y + 1]
        local down = l.y > Y0 and not isRow[l.y - 1]
        readyFor(2 * (far - a + 4), 3 * (far - a + 2))
        if not pushTo({ x = l.x, y = l.y, z = a - 1 }) then return false end
        wetTo = wetTo or a - 1
        T.face(0)
        -- going: along the lane, the floor or ceiling shelled, as far as
        -- there's water (two blocks of rock running: the water's ended,
        -- and the rock past is as good as a fill)
        -- (a block it dug itself this chunk, the shell's column, it goes
        -- into without digging too: that isn't water met)
        local rock, stop = nil, far      -- (blocks of rock running, once it's met water)
        for z = a, far do
            local ours = opened[key(neighbour(0))]
            local ok, dug = push(0)
            if not ok then return false end
            if l.y == Y0 and plan.floor then put("down", "shell") end
            if l.y == Y1 and plan.ceiling then put("up", "shell") end
            if not dug and not ours then rock = 0; wetTo = math.max(wetTo, z) elseif dug and rock then rock = rock + 1 end
            if rock and rock >= 2 then stop = z; break end
        end
        if last and stop == far then               -- the end cap, past the end
            capAhead()
            if up and l.y + 1 <= plan.hi and push("up") then capAhead(); push("down") end
            if down and l.y - 1 >= plan.lo and push("down") then capAhead(); push("up") end
        end
        -- coming back, backing up: above, below and ahead filled
        for _ = stop, a, -1 do
            if up then put("up", "fill") end
            if down then put("down", "fill") end
            if not T.back() then
                if not push(2) then return false end
                T.face(0)
            end
            put(0, "fill")
        end
    end
    return true
end

-- A stretch z1..z2 in open water (see above): from its open side (z1 - 1,
-- the home's slice or dug tunnel), chunk by chunk.  opts.allWet: it's all
-- water (a flooded stretch dug before); opts.bulkhead: a bulkhead behind
-- the home meanwhile; opts.seg: the segment's ends (for scans).  Returns
-- the last z it has dug (short of z2 where the water ended: the rest is
-- dug the usual way), or nil if it couldn't (something in the way it
-- leaves standing).
function openWater(z1, z2, opts)
    opts = opts or {}
    local keep, wasMode = fillerKeep, waterMode
    waterMode = true
    noteWetSegment(home.k)                 -- (ADR-0033: no spur for bulk blocks in this segment)
    fillerKeep = math.max(fillerKeep, FILLER_KEEP_WATER)
    local seg = opts.seg or { z1, z2 }
    if opts.bulkhead and home.k > 0 and not bulkheadZ then
        local share, how = waterAhead(z1, z2)
        if share and share > BULKHEAD_SHARE then
            bulkheadUp()
        else
            print(string.format("No bulkhead: %s%s.", how,
                share and string.format(" (%d%%: it takes more than half)", math.floor(share * 100 + 0.5)) or ""))
        end
    end
    if capZ and capZ >= z1 and capZ <= z2 then capZ = nil; saveWater() end
    local a, done = z1, true
    local upTo = z1 - 1
    while a <= z2 and done do
        -- (the scan from the middle of the tunnel: from a corner, a tunnel
        -- over SCAN_RADIUS wide or tall has its far side unseen, and what
        -- no scan saw counts as water, so dry rock was worked as open water)
        local mid = { x = X0 + math.floor((X1 - X0) / 2), y = Y0 + math.floor((Y1 - Y0) / 2), z = a - 1 }
        if not pushTo(hasScanner and mid or { x = 0, y = 0, z = a - 1 }) then done = false; break end
        if hasScanner then takeScan(seg[1], seg[2]) end
        local reach = hasScanner and math.min(z2, a + SCAN_RADIUS - 1) or z2
        -- (with a scanner, as far as the scan from here sees: past it, all
        -- would count as wet)
        local plan = waterPlan(a, hasScanner and reach or math.min(z2 + 1, LENGTH), opts.allWet)
        if not plan then break end                 -- (dry from here: dug as ever)
        -- as long a chunk as the blocks it can carry fill: a slice takes
        -- its wet rows, the walls' and the floor and ceiling
        local slice = (plan.hi - plan.lo + 1) * math.abs(WIDTH)
            + (plan.floor and math.abs(WIDTH) or 0) + (plan.ceiling and math.abs(WIDTH) or 0)
        for _, w in ipairs(plan.walls) do slice = slice + w.hi - w.lo + 1 end
        readyFor(0, math.min(math.floor(fillerKeep / 2), slice * (z2 - a + 2)))
        local function isFiller(n) return FILLER[n] end
        local k = math.max(1, math.floor(T.countItem(isFiller) / slice) - 1)
        local b = math.min(a + k - 1, reach)
        local last = b == z2
        print(string.format("Open water at z=%d..%d: rows %d to %d%s%s.", a, b, plan.lo - Y0, plan.hi - Y0,
            plan.floor and ", the floor" or "", plan.ceiling and ", the ceiling" or ""))
        local cap0 = stats.cap
        wetTo = nil
        done = shellWalls(a, b, plan) and fillChunk(a, b, last and b == seg[2], plan)
        if stats.cap > cap0 then capZ = b + 1; saveWater() end
        -- 3. the dig: as ever, dry
        if done then
            local lanes, was = planLanes(true), laneAt
            laneAt = {}
            for _, lane in ipairs(lanes) do laneAt[lane.x .. "," .. lane.y] = true end
            pushTo({ x = lanes[1].x, y = lanes[1].y, z = a - 1 })
            digLanes(lanes, a, b, { seg = seg })
            laneAt = was
            upTo = b
        end
        a = b + 1
        -- (no water met in the chunk's last slice: it's ended.  With a
        -- scanner, the scan for the next chunk says: a chunk cut short by
        -- the blocks it carries may end before the water starts.)
        if done and not hasScanner and (wetTo or 0) < b then break end
    end
    waterMode, fillerKeep = wasMode, keep
    return done and upTo or nil
end

-- The lanes from z1 to z2 (dug, from the open side behind z1).
-- opts.from: how far it got before (resuming); opts.save: progress saved
-- as it goes; opts.watch: open water met (see openWaterAt) stops it, with
-- "water" and the lane and z it got to; opts.seg: the segment's ends (z1,
-- z2 if not given).
function digLanes(lanes, z1, z2, opts)
    local from, seg = opts.from, opts.seg or { z1, z2 }
    local startLane, startZ = from and from.lane or 1, from and from.z
    for i, lane in ipairs(lanes) do
        if i >= startLane then
            local ahead = i % 2 == 1
            local first, to, dz = z1, z2, 1
            if not ahead then first, to, dz = z2, z1, -1 end
            local ok, what = true, nil
            if i == startLane and from and startZ then first = startZ end
            -- (a lane that starts at what's left standing starts past it)
            local function standsAt(z) return blocked[key({ x = lane.x, y = lane.y, z = z })] end
            local wanted = first
            while standsAt(first) and first ~= to do first = first + dz end
            if standsAt(first) then
                -- all of it is left standing: nothing to dig
            elseif first ~= wanted then
                via = i > 1 and lanes[i - 1] or nil
                ok = goRound({ x = lane.x, y = lane.y, z = first })
                what = "no way round what's left standing"
            elseif i == startLane and from then
                -- back out to where it stopped, through what's dug
                via = i > 1 and lanes[i - 1] or nil
                tunnelTo({ x = lane.x, y = lane.y, z = first })
            elseif i == 1 then
                -- (along first: from the start, the block over the turtle is its chest; then into the lane's row)
                ok, what = alongAxis("z", z1)
                if ok then ok, what = alongAxis("y", lane.y) end
                if ok then ok, what = alongAxis("x", lane.x) end
            else
                via = lanes[i - 1]         -- finished: the way home meanwhile
                ok, what = alongAxis("y", lane.y)
                if ok then ok, what = alongAxis("x", lane.x) end
            end
            if ahead then via = nil end    -- this lane is dug back to the segment's start
            for z = first, to, dz do
                if not ok then break end
                -- (past what's left standing in the lane, the blocks it went round are skipped)
                if T.at({ x = lane.x, y = lane.y, z = z }) then
                    if hasScanner and fuelLow() then coalScan(seg[1], seg[2]) end
                    scanHere()
                    if opts.watch and openWaterAt(z) then
                        via = nil
                        return "water", i, z
                    end
                    lightSpawners()        -- (one found above or below)
                    lightNear()
                    if opts.save then saveProgress(i, z) end
                    if z ~= to then ok, what = onAlong(ahead and 0 or 2, to) end
                end
            end
            if not ok then stop(string.format("Can't get through at %s (%s).", T.posString(), tostring(what))) end
        end
    end
    via = nil
    return true
end

-- Do the scans show a share of z1..z2's sides in fluid (WATER_SHARE)?
-- (Only the sides a scan saw count.)
function scansSayWater(z1, z2)
    local seen, wet = 0, 0
    local function side(p)
        local s = scanSays(p)
        if s then
            seen = seen + 1
            if s == "fluid" then wet = wet + 1 end
        end
    end
    for z = z1, z2 do
        for x = X0, X1 do side({ x = x, y = Y0 - 1, z = z }); side({ x = x, y = Y1 + 1, z = z }) end
        for y = Y0, Y1 do side({ x = X0 - 1, y = y, z = z }); side({ x = X1 + 1, y = y, z = z }) end
    end
    return seen >= 8 and wet / seen >= WATER_SHARE
end

-- (with a scanner) Water met at z while digging the lanes (see
-- openWaterAt), now it has sealed and dried what it met: a scan from here
-- says whether there's more of it round the rest of the segment.  Of the
-- blocks the scan saw from z - WATER_SPAN to z + SCAN_RADIUS, in the
-- tunnel not dug yet and round its sides, POCKET_SHARE or more water: open
-- water (true).  Less: false, and it carries on with the lane, sealing as
-- it goes, rather than going home to work the segment as open water and
-- dig its lanes again.  nil if the scan failed.
function scanSaysOpen(z, z1, z2)
    if not takeScan(z1, z2) then return nil end
    local seen, wet = 0, 0
    for zz = math.max(z1, z - WATER_SPAN), math.min(z2, z + SCAN_RADIUS) do
        for x = X0 - 1, X1 + 1 do
            for y = Y0 - 1, Y1 + 1 do
                local p = { x = x, y = y, z = zz }
                local sideX, sideY = x < X0 or x > X1, y < Y0 or y > Y1
                if not (sideX and sideY) and (sideX or sideY or not opened[key(p)]) then
                    local said = scanSays(p)
                    if said then
                        seen = seen + 1
                        if said == "fluid" then wet = wet + 1 end
                    end
                end
            end
        end
    end
    sourcesMet = {}                        -- (counted afresh from here)
    local share = seen > 0 and wet / seen or 0
    local open = share >= POCKET_SHARE
    print(string.format("Water at z=%d: a scan from here sees %d%% of the tunnel ahead and its sides wet (%d of %d): %s.",
        z, math.floor(share * 100 + 0.5), wet, seen,
        open and "working it as open water" or "tunnelling on, sealing as it goes"))
    return open
end

-- Where the lanes carry on in za..z2 after open water took over: they had
-- got to lane `left.lane` at left.z (the lanes before it dug end to end).
-- From where that lane got to, or (an outward lane short of za) from the
-- end of the lane before; nil to start over (the first lane).
function carryOn(left, za, z2)
    if not left then return nil end
    if left.lane % 2 == 0 then return { lane = left.lane, z = math.max(left.z, za) } end
    if left.z >= za then return { lane = left.lane, z = math.min(left.z, z2) } end
    if left.lane > 1 then return { lane = left.lane - 1, z = za } end
    return nil
end

-- Mine the segment from z1 to z2, starting and ending at the home.
-- `from`: how far it got before (resuming): its finished lanes are gone
-- over only for water getting in, and it carries on from there.  In open
-- water (see openWater), from the home, a chunk at a time.
laneCount = 0        -- lanes in this segment's plan (saved with the progress)
-- The order of this segment's lanes: mine.bottomUp's, but a segment resumed
-- keeps the order it was begun in ("lane N" of the other order is another lane).
rowsFirst = bottomUp
function mineSegment(z1, z2, from)
    rowsFirst, overheadWet = bottomUp, false
    if from then rowsFirst = from.rows end
    local lanes = planLanes()
    laneCount = #lanes
    laneAt = {}
    for _, lane in ipairs(lanes) do laneAt[lane.x .. "," .. lane.y] = true end
    print(string.format("Segment z=%d..%d from home %d: %d lanes, fuel %s.", z1, z2, home.k, #lanes,
        tostring(turtle.getFuelLevel())))
    known, targets, scanFrom, scanned, scannedAt, lavaSeen = {}, {}, {}, {}, {}, {}
    sourcesMet, waterCols, probed, probedZ, seenOut = {}, {}, nil, {}, {}
    local wet0 = stats.wet
    local startLane, startZ = 1, nil
    if from then
        startLane, startZ = from.lane, from.z
        -- what it finished: dug (open), and gone over only for water
        for i, lane in ipairs(lanes) do
            local ahead = i % 2 == 1
            for z = z1, z2 do
                if i < startLane or (i == startLane and (ahead and z <= startZ or not ahead and z >= startZ)) then
                    opened[key({ x = lane.x, y = lane.y, z = z })] = true
                end
            end
        end
        print(string.format("Carrying on with lane %d of %d at z=%d.", math.min(startLane, #lanes), #lanes, startZ))
        repair(z1, z2, function(i) return i < startLane end)
    end
    -- open water from the start (the segment before left an end cap, or
    -- the scans from the home say so), or met on the way: worked from the
    -- home, the other way.  (Not from the start: no open side to work from.)
    -- The scan comes first, end cap or not: it's what says whether the
    -- tunnel ahead is water enough for a bulkhead (see waterAhead), where
    -- the cap only says the segment before ended in some.
    local water = false
    if home.k > 0 and not from then
        local scanned = hasScanner and takeScan(z1, z2)
        water = capZ == z1 or (scanned and scansSayWater(z1, z1 + SCAN_RADIUS - 1))
    end
    local za = z1
    local left, carry = nil, nil   -- (where the lanes got to when open water took over, and where they carry on)
    local calm = nil               -- (z..z of the last scan that said tunnel on)
    while true do
        if not water then
            if za > z1 then tunnelTo({ x = lanes[1].x, y = lanes[1].y, z = za - 1 }) end
            -- (without a scanner, water met is probed first: under half
            -- water, it carries on from where it was)
            local at = za == z1 and from or carry
            repeat
                local how, i, z = digLanes(lanes, za, z2, { from = at, save = true, watch = home.k > 0 })
                water, at = how == "water", nil
                if water then
                    -- (with a scanner, a scan from here; without one, or if
                    -- the scan fails, the probe)
                    -- (water met where the last scan said tunnel on: that
                    -- scan saw it already)
                    local open
                    if hasScanner and calm and z >= calm[1] and z <= calm[2] then open, sourcesMet = false, {}
                    elseif hasScanner then
                        open = scanSaysOpen(z, z1, z2)
                        if open == false then calm = { z - WATER_SPAN, z + SCAN_RADIUS } end
                    end
                    if open == nil and not probeWater(z, za, z2, lanes, i) then open = false end
                    if open == false then water, at = false, { lane = i, z = z } end
                    left = { lane = i, z = z }
                end
            until not at
        end
        if not water then break end
        -- open water: from the home (or the end of what it has dug dry)
        saveProgress(1, za)
        if za == z1 then tunnelHome() end
        via = nil
        local startedAt = za
        local upTo = openWater(za, z2, { bulkhead = true, seg = { z1, z2 } })
        -- nothing there to work as open water: water met in startedAt..z2 again is sealed as the lanes go (no loop)
        if upTo and upTo < startedAt then calm = { startedAt, z2 } end
        if not upTo then                       -- (something in the way: the rest as ever)
            tunnelHome()
            digLanes(lanes, za, z2, { from = carryOn(left, za, z2) })
            break
        end
        if upTo >= z2 then break end
        za, water, sourcesMet, waterCols = upTo + 1, false, {}, {}
        carry = carryOn(left, za, z2)
        if carry then
            print(string.format("Out of the water at z=%d: the lanes carry on from lane %d of %d, where they had got to.",
                za, carry.lane, #lanes))
        end
    end
    via = nil
    saveProgress(#lanes + 1, z2)
    -- filler it put in this segment's own box and no lane came by again to dig (a row at a time, the low rows are dug
    -- before an upper lane meets water, and the shell's cap can land in one): dug out with the plugs.  Not a bulkhead
    -- or an end cap, which have their own time.
    for k, p in pairs(filled) do
        if type(p) == "table" and p.z >= z1 and p.z <= z2 and inBox(p) and not opened[k] and p.z ~= bulkheadZ
                and p.z ~= capZ then
            plugs[k] = p
        end
    end
    unplug()
    if hasScanner then survey(z1, z2) end
    fetchTargets()                         -- the scanner's ore further out
    if hasScanner and SHAFT_DEPTH > 0 then digShaft(z1, z2) end
    -- (ADR-0033) deep in the tunnel with less than SPUR_FUEL_AHEAD segments' fuel at hand, and the homes behind holding
    -- less than that worth the walk (payingBehind): spurs for it while there's fuel to dig them (the owner: the coal in
    -- the homes' chests first; the SampleWorld sim dug spurs here with 180,000 fuel in the homes behind)
    local ahead = SPUR_FUEL_AHEAD * fuelGoal
    if hasScanner and spursOn and deepAt(home) and fuelAtHand(home) < home.z + T.cfg.fuelMargin + ahead
            and payingBehind(home) < ahead then
        fuelSpurs(ahead, home, { k = home.k, z1 = z1, z2 = z2 })
    end
    relight()                              -- what veins knocked off
    -- water got in while it dug (walls aren't looked at till the survey):
    -- go over the floor for any still getting in
    if hasScanner and stats.wet > wet0 then repair(z1, z2) end
    reportHoles()
    tunnelHome()
    bulkheadDown()                         -- (dry now: the tunnel's open again)
end

--------------------------------------------------------------------------
-- The survey (with a Geo Scanner), once a segment is dug
--------------------------------------------------------------------------
-- Spots along one axis to scan from: as few as cover lo..hi with
-- SCAN_RADIUS either side of each (one: in the middle), each within a..b
-- (dug).  `outward`: what reach they have to spare goes beyond lo and hi,
-- half each side, so they see as far past the walls as they can (side
-- to side, up and down); else it stays inside (along the tunnel: past a
-- segment's ends is the next segment's, or the last one's, to scan).
-- Outward across a tunnel wider (or taller) than SCAN_RADIUS + 1, at
-- least two, at its edges: one in the middle would see the whole width
-- of dug-out air, where one at an edge leaves some out and sees that
-- much more rock past its own wall.
function scanSpots(lo, hi, a, b, outward)
    local R, w = SCAN_RADIUS, 2 * SCAN_RADIUS + 1
    local n = math.max(1, math.ceil((hi - lo + 1) / w))
    if outward and b - a + 1 > R + 1 then n = math.max(n, 2) end
    local spare = n * w - (hi - lo + 1)
    local out = {}
    for i = 0, n - 1 do
        local c
        if n == 1 then c = math.floor((lo + hi) / 2)
        elseif outward then c = lo + R - math.floor(spare / 2) + i * w
        else c = lo + R + math.floor(i * (hi - lo - 2 * R) / (n - 1) + 0.5) end
        out[#out + 1] = math.max(a, math.min(b, c))
    end
    return out
end

-- The walls aren't looked at while a segment is dug with a scanner.
-- Once it's dug, scans that cover its walls, floor and ceiling (and the
-- tunnel's end): from the middle of the tunnel while it's no more than
-- SCAN_RADIUS + 1 across and up (anywhere, a scan would hold all of its
-- dug air), from spots round its sides when it's wider or taller (at
-- its corners: a 10x10 scans from all four; none in the middle, that
-- would reach no wall), gone round in a serpentine.  What they show as lava or water,
-- or a waterlogged or thin block, in a wall is sealed or replaced from
-- beside it; a wall block no scan covered (one that failed) is looked at
-- by hand; ore they found is fetched after (fetchTargets).  The floor and
-- ceiling were looked at while digging (from the bottom and top lanes).
surveying = false    -- in survey: through the dug segment, wading water
function survey(z1, z2)
    surveying = true
    local R, last = SCAN_RADIUS, z2 == LENGTH
    local zEnd = last and z2 + 1 or z2
    local xs, ys = scanSpots(X0 - 1, X1 + 1, X0, X1, true), scanSpots(Y0 - 1, Y1 + 1, Y0, Y1, true)
    local spots, rows = {}, 0
    for _, z in ipairs(scanSpots(z1, zEnd, z1, z2)) do
        for _, y in ipairs(ys) do
            -- (back and forth across: each row the way the last one ended)
            local row = {}
            rows = rows + 1
            for i = 1, #xs do row[i] = xs[rows % 2 == 0 and #xs + 1 - i or i] end
            for _, x in ipairs(row) do
                if x - R <= X0 - 1 or x + R >= X1 + 1 or y - R <= Y0 - 1 or y + R >= Y1 + 1
                        or (last and z + R >= zEnd) then
                    spots[#spots + 1] = { x = x, y = y, z = z }
                end
            end
        end
    end
    local cornered = false
    for _, p in ipairs(spots) do
        alongAxis("z", p.z); alongAxis("x", p.x); alongAxis("y", p.y)
        if not takeScan(z1, z2) and not facing and not cornered then
            -- not lined up: a scanner that gives only world coordinates is
            -- lined up from what's dug, and from the middle of a dug tunnel
            -- that looks the same turned round.  From a corner it can't.
            cornered = true
            alongAxis("x", X0); alongAxis("y", Y0)
            if takeScan(z1, z2) then
                alongAxis("x", p.x); alongAxis("y", p.y)
                takeScan(z1, z2)
            end
        end
    end
    if fuelLow() then
        for _, t in pairs(targets) do
            if t.coal then
                print(string.format("Low on fuel (%s): going for the coal the scanner found first.",
                    tostring(turtle.getFuelLevel())))
                break
            end
        end
    end
    -- the wall blocks to see to, from the tunnel block beside each: a
    -- row at a time, back and forth along it
    local rows = {}
    -- (`hole`: the floor, where air the scans saw is a hole to fill, not an opening past a wall)
    local function want(p, at, hole)
        local k = known[key(p)]
        if opened[key(p)] or (k ~= nil and k ~= "fluid" and not (hole and k == "air")) then return end
        local r = at.x .. "," .. at.y
        if not rows[r] then rows[r] = { x = at.x, y = at.y, list = {} }; rows[#rows + 1] = rows[r] end
        local list = rows[r].list
        list[#list + 1] = { p = p, at = at }
    end
    for _, side in ipairs({ { X0 - 1, X0 }, { X1 + 1, X1 } }) do
        for y = Y0, Y1 do
            for z = z1, z2 do want({ x = side[1], y = y, z = z }, { x = side[2], y = y, z = z }) end
        end
    end
    if last then
        for x = X0, X1 do for y = Y0, Y1 do want({ x = x, y = y, z = zEnd }, { x = x, y = y, z = z2 }) end end
    end
    -- (tightRows) the floor and ceiling where no lane ran beside them: as the walls, from the tunnel block over or
    -- under each; the floor's holes filled
    for x = X0, X1 do
        for z = z1, z2 do
            if not laneAt[x .. "," .. Y0] then want({ x = x, y = Y0 - 1, z = z }, { x = x, y = Y0, z = z }, true) end
            if not laneAt[x .. "," .. Y1] then want({ x = x, y = Y1 + 1, z = z }, { x = x, y = Y1, z = z }) end
        end
    end
    local back = false
    for _, row in ipairs(rows) do
        table.sort(row.list, function(a, b)
            if a.at.z ~= b.at.z then return (a.at.z < b.at.z) ~= back end
            return key(a.p) < key(b.p)
        end)
        for _, w in ipairs(row.list) do
            alongAxis("z", w.at.z); alongAxis("x", w.at.x); alongAxis("y", w.at.y)
            examine(dirTo(w.p))
            if isFloor(w.p) then fill(dirTo(w.p)) end
        end
        back = not back
    end
    surveying = false
end

-- Low on fuel while digging: scan here (if no scan this segment reached
-- this far along) and go for the coal it shows.
function coalScan(z1, z2)
    for _, o in ipairs(scanFrom) do
        if math.abs(T.pos.z - o.z) <= SCAN_RADIUS then return end
    end
    if not takeScan(z1, z2) then return end
    local this = scans
    for _, t in pairs(targets) do
        if t.coal and t.scan == this then
            print(string.format("Low on fuel (%s): going for the coal the scanner found first.",
                tostring(turtle.getFuelLevel())))
            fetchTargets(function(c) return c.coal and c.scan == this end)
            return
        end
    end
end

--------------------------------------------------------------------------
-- The shaft (mine.shaft, with a Geo Scanner): the ore that's commoner deep
--------------------------------------------------------------------------
-- (ADR-0035 D7, see WELL_ROOM) The lava cells `lake` picks that the scans saw and nothing has taken: the shaft at z
-- a well if there are WELL_MIN or more, else none.
function noteWell(z, lake)
    if not (wellsOn and lavaOn and T.countItem(BUCKET) > 0) then return end
    local left = 0
    for k, t in pairs(lavaSeen) do
        if lake(t) and not opened[k] then left = left + 1 end
    end
    wells[z] = left >= WELL_MIN and left or nil
    keepWellReserve()
end

-- (the owner, 2026-12-09) The well with lava nearest z (the work), below `under` if given, and none in `skip`: its z.
-- That's the one the work draws: a trip for fuel goes to it (fuelFromWell), and the way out tops up only there.  The
-- wells nearer the start are drawn only on walks back that happen for something else, so they're kept for the way home.
function nearestWell(z, under, skip)
    local best
    for wz in pairs(wells) do
        if shaftsDug[wz] and (not under or wz < under) and not (skip and skip[wz])
                and (not best or math.abs(wz - z) < math.abs(best - z)) then best = wz end
    end
    return best
end

-- Short of `need` at home `working` (the turtle there): the nearest well with lava, while the lava it expects there
-- is more than the walk down to it and back, and it can make that walk; then back at the working home.  True with
-- the fuel to go on.
function fuelFromWell(need, working)
    if not (wellsOn and lavaOn and SHAFT_DEPTH > 0 and T.countItem(BUCKET) > 0) then return false end
    local tried = {}
    while not fuelToGoOn(need) do
        local wz = nearestWell(working.z, nil, tried)
        if not wz then break end
        tried[wz] = true
        local level, limit = turtle.getFuelLevel(), turtle.getFuelLimit()
        if type(level) ~= "number" or type(limit) ~= "number" then break end
        local walk = 2 * (math.abs(wz - T.pos.z) + X1 + (Y0 - shaftsDug[wz]))
        local expect = math.min(limit - level, wells[wz] * T.FUEL_VALUE[LAVA_BUCKET])
        if expect > walk and T.hasFuel(walk + working.z + MARGIN0) then
            print(string.format("Low on fuel (%d): to the lava well at z=%d, %d blocks %s.", level, wz,
                math.abs(wz - working.z), wz < working.z and "back" or "on"))
            drawWells(wz - 1, wz + 1, wz < T.pos.z)
            alongAxis("y", 0); alongAxis("x", 0)
            alongAxis("z", working.z)
            if not T.at(working) then goRound(working) end
            T.face(working.face)
        end
    end
    return fuelToGoOn(need)
end

-- The fuel kept for a walk from the furthest home's segment to the nearest well with lava and back, on top of the way
-- to the start (T.cfg.fuelMargin over MARGIN0, what every trip for fuel is measured with): so a trip for fuel can go
-- to the well (fuelFromWell), and still get to the start if the well has run dry.
function keepWellReserve()
    local at = homeAt(math.max(lastHome or 0, home.k)).z
    local wz = wellsOn and lavaOn and SHAFT_DEPTH > 0 and T.countItem(BUCKET) > 0 and nearestWell(at)
    T.cfg.fuelMargin = MARGIN0 + (wz and 2 * (math.abs(wz - at) + SPACING + X1 + Y0 - shaftsDug[wz]) or 0)
end

-- Room in the tank for a well's visit: WELL_ROOM, or half the tank if that's less; and a bucket.
function wellRoom()
    local level, limit = turtle.getFuelLevel(), turtle.getFuelLimit()
    if type(level) ~= "number" or type(limit) ~= "number" then return false end
    return limit - level >= math.min(WELL_ROOM, limit / 2) and T.countItem(BUCKET) > 0
end

-- (ADR-0035 D7) On a walk: the wells with z1 < z < z2, in the order the walk passes them (`back`: down from z2), each
-- gone down while the tank has room, scanned at the bottom, its lava taken up (fetchLava) and the top filled.  The
-- ore that scan shows is left: the walk isn't for that.  Each visit ends back on the tunnel's floor at x=0, where the
-- walks go on from and the homes' chests are faced and built from (the 0.77.0 bench: left on the shaft's column, the
-- way out built home 143 from there, its chest in the tunnel, and the next segment dug it out).  It gets there along
-- that floor, not by tunnelTo, which goes past the working home first: on a walk back that's the front (the 0.77.1
-- bench: a well near the start reached by way of the front, 30,000 moves, and the tank ran dry).
function drawWells(z1, z2, back)
    if not (wellsOn and lavaOn and SHAFT_DEPTH > 0 and next(wells)) then return end
    local zs = {}
    for z in pairs(wells) do if z > z1 and z < z2 then zs[#zs + 1] = z end end
    table.sort(zs, function(a, b) if back then return a > b end return a < b end)
    for _, sz in ipairs(zs) do
        if not wellRoom() then return end
        local bottom = shaftsDug[sz]
        local sx = X1
        -- (the sim of the nearest well: a walk back on 300 fuel went down a well 50 deep and ran dry in it) only with
        -- the fuel for the visit and the way to the start after it, should the well be dry
        local visit = bottom and math.abs(sz - T.pos.z) + 2 * (sx + Y0 - bottom) + sz + MARGIN0
        if not bottom then wells[sz] = nil
        elseif not T.hasFuel(visit) then
            print(string.format("Passing the lava well at z=%d: the fuel (%s) is short of the visit and the way back (%d).",
                sz, tostring(turtle.getFuelLevel()), visit))
        else
            local top = { x = sx, y = Y0, z = sz }
            alongAxis("y", 0); alongAxis("x", 0)
            alongAxis("z", sz)
            alongAxis("x", sx); alongAxis("y", Y0)
            if not T.at(top) then goRound(top) end
            if not T.at(top) then alongAxis("y", 0); alongAxis("x", 0); return end
            local viaBefore, kept, before = via, targets, stats.lava
            via, targets = { x = sx, y = Y0 }, {}
            while T.pos.y > bottom and go("down") do end
            local R = SCAN_RADIUS
            local function near(t) return { x = sx, y = math.max(T.pos.y, math.min(Y0 - 1, t.y)), z = sz } end
            local function lake(t) return t.y <= Y0 - 3 and math.abs(t.x - sx) <= R and math.abs(t.z - sz) <= R end
            if T.pos.y <= bottom and takeScan(sz - R, sz + R) then fetchLava(near, lake) end
            noteWell(sz, lake)
            alongAxis("y", Y0)
            fill("down")
            alongAxis("y", 0)
            alongAxis("x", 0)
            via, targets = viaBefore, kept
            saveSpurs()
            print(string.format("Lava well at z=%d: %d sources (fuel %s)%s.", sz, stats.lava - before,
                tostring(turtle.getFuelLevel()), wells[sz] and string.format(", %d left", wells[sz]) or ", none left"))
        end
    end
end
-- Once a segment is dug: a shaft SHAFT_DEPTH blocks down (bedrock ends it sooner), from the far wall's bottom lane
-- half way along the segment (clear of the homes' chests).  A scan every 2 * SCAN_RADIUS + 1 blocks on the way down,
-- the first where the segment's own scans stop seeing, and one at the bottom; then the ore they found is fetched
-- from the shaft (under the quota, as from the tunnel), and the top is filled again.  While it's in the shaft, a
-- trip goes up the shaft first (`via`), never across at depth.  It stops going down when the fuel to come back up
-- and get home runs short.
function digShaft(z1, z2)
    local R = SCAN_RADIUS
    local sx, sz = X1, math.floor((z1 + z2) / 2)
    tunnelTo({ x = sx, y = Y0, z = sz })
    if not T.at({ x = sx, y = Y0, z = sz }) then return end
    local viaBefore = via
    via = { x = sx, y = Y0 }
    local ore0 = stats.ore
    local depth, scannedAt = 0, 0
    local function scanHere()
        if takeScan(sz - R, sz + R) then scannedAt = depth end
    end
    while depth < SHAFT_DEPTH do
        -- (the tank from the fuel on board first: it's kept low, the fuel carried as items)
        local need = home.z + 2 * (depth + 1) + fuelGoal / 2
        if fuelLow() or not T.hasFuel(need) then T.refuelTo(need + fuelGoal / 2) end
        if fuelLow() or not T.hasFuel(need) then break end
        if not go("down") then break end           -- (bedrock, or what won't be dug)
        depth = depth + 1
        if depth % (2 * R + 1) == 0 then scanHere() end
    end
    if depth - scannedAt > R then scanHere() end
    local bottom = Y0 - depth
    local function near(t) return { x = sx, y = math.max(bottom, math.min(Y0 - 1, t.y)), z = sz } end
    -- the lava round the shaft (not right under the tunnel's floor): the tank filled before the fetch, which then
    -- burns no coal, and topped up after it
    local function lake(t)
        return t.y <= Y0 - 3 and math.abs(t.x - sx) <= R and math.abs(t.z - sz) <= R
    end
    fetchLava(near, lake)
    fetchTargets(nil, near)
    fetchLava(near, lake)
    alongAxis("y", Y0)
    fill("down")                                  -- (the floor whole again)
    via = viaBefore
    if depth > 0 then
        shaftsDug[sz] = bottom
        noteWell(sz, lake)
        saveSpurs()
    end    -- (ADR-0033: no fuel spur's scan where its scans saw)
    stats.shafts, stats.shaftDown = stats.shafts + 1, stats.shaftDown + depth
    stats.shaftOre = stats.shaftOre + stats.ore - ore0
    print(string.format("Shaft at z=%d: %d blocks down, %d ore blocks.", sz, depth, stats.ore - ore0))
end

--------------------------------------------------------------------------
-- Spurs (ADR-0033, the owner): bulk blocks and fuel from the rock beside the tunnel
--------------------------------------------------------------------------
-- (the SampleWorld sim of 0.73.1: in a lake at z=9,212 the homes behind had no bulk blocks left and the start, with
-- 2,732, was out of fuel's reach; three trips there and back, and then a wait at the start for fuel at z=9,252)
-- A spur is a tunnel one block wide dug sideways out of a finished segment, from the right wall (+x) or the left (-x),
-- half way along the segment (clear of the homes' chests):
--  * for bulk blocks, short of them for a shell in open water: in the nearest dry segment behind (one no open water
--    was worked in: the one before the lake), three high, so each step out digs three blocks of rock; out
--    SPUR_BULK_MAX steps, or as far as the room allows (more than the wall at hand wants: the next ones want more);
--  * for fuel, with a Geo Scanner, short of fuel: out 2 * SCAN_RADIUS + 1 past the tunnel, from any of its four sides
--    (the walls, the ceiling, the floor) and as many places along a segment as their scans don't overlap (the owner),
--    so a scan from its end sees a cube no scan saw (the tunnel's, a shaft's or another spur's: spurUnseen); the coal
--    (and lava, with a bucket) it shows fetched first, then the other ore while the fuel found pays for the moves (the
--    owner: a hunt for fuel never spends more than it finds).  A spur taken again goes on another 2 * SCAN_RADIUS + 1
--    to the next unseen cube.
-- Water met on the way out (ahead, or above or below, or by what the scans showed beside the next block) is sealed
-- and the spur given up: that place is never used again, and the next is tried (the owner).
-- Deep in the tunnel (past mine.spurDeep) a spur for bulk blocks comes before the start; nearer the start, the start
-- gives them.  A spur for fuel comes once the homes behind worth the walk have none to give (the owner: the coal in
-- the chests first), then the homes further back, then the start.
SPUR_BULK_MAX = 64   -- steps out for bulk blocks at most
SPUR_FUEL_GUESS = 1600   -- fuel a hunt expects from a spur till one has been measured (20 coal)
SPUR_FUEL_AHEAD = 4      -- deep in the tunnel, segments' fuel (fuelGoal) kept at hand by spurs
SPUR_RETRY = 8           -- segments on from a spur that found less than it spent, before the rock is tried afresh
-- (the owner: ground level is usually 60 to 70, so spurs up have a range that depends on the depth; no holes in the
-- surface, and a surface isn't a cave) The blocks that say the ground's surface is there: grass and its like, snow,
-- sand, a tree.  A spur from the ceiling stops short of one; where the cell it dug has one beside it and open air
-- above, it opened the ground from below, and the cell is filled again, with dirt where it has some.  No ore is
-- fetched near the ground a scan shows.  With the world's y known (GPS or --origin), no spur from the ceiling ends at
-- GROUND_Y or above.
GROUND_Y = 60
GROUND = {}
for _, n in ipairs({ "grass_block", "podzol", "mycelium", "snow", "snow_block", "powder_snow", "short_grass", "grass",
        "tall_grass", "fern", "large_fern", "moss_carpet", "sand", "red_sand" }) do
    GROUND["minecraft:" .. n] = true
end
function groundSign(name)
    return name ~= nil and (GROUND[name] or text.contains(name, "_leaves") or text.contains(name, "_log")) and true or false
end
DIRT = { ["minecraft:dirt"] = true, ["minecraft:coarse_dirt"] = true, ["minecraft:rooted_dirt"] = true }
SPURS_FILE = T.dataPath("mine.spurs")
spurs, spurBad, wetSeg = {}, {}, {}     -- "z side" -> { len, kind }; "z side" -> true; home k -> true (open water)
shaftsDug = {}                           -- a shaft's z -> its bottom's y: what its scans saw (see spurUnseen)
SPUR_UP, SPUR_DOWN = 4, 5                -- a spur's side: 1 the right wall, 3 the left, these the ceiling and floor
spurHunt = { n = 0, found = 0 }          -- the fuel hunts' spurs: how many, the fuel they found (net of the walk),
                                         -- and dudZ: where the last that found less than it spent was dug from
spurring = false

function saveSpurs()
    local lines = {}
    for _, id in ipairs(tables.sortedKeys(spurs)) do lines[#lines + 1] = "spur " .. id .. " " .. spurs[id].len .. " " .. spurs[id].kind end
    for _, id in ipairs(tables.sortedKeys(spurBad)) do lines[#lines + 1] = "bad " .. id end
    for _, k in ipairs(tables.sortedKeys(wetSeg)) do lines[#lines + 1] = "wet " .. k end
    for _, z in ipairs(tables.sortedKeys(shaftsDug)) do lines[#lines + 1] = "shaft " .. z .. " " .. shaftsDug[z] end
    for _, z in ipairs(tables.sortedKeys(wells)) do lines[#lines + 1] = "well " .. z .. " " .. wells[z] end
    if #lines == 0 then clearSpurs() else fileio.write(SPURS_FILE, table.concat(lines, "\n") .. "\n") end
end

function loadSpurs()
    spurs, spurBad, wetSeg, shaftsDug, wells = {}, {}, {}, {}, {}
    local saved = fileio.read(SPURS_FILE)
    for _, line in ipairs(saved and text.lines(saved) or {}) do
        local w = text.words(line)
        if w[1] == "spur" and scan.isInteger(w[2] or "") and scan.isInteger(w[3] or "") and scan.isUnsigned(w[4] or "") then
            spurs[w[2] .. " " .. w[3]] = { len = tonumber(w[4]), kind = w[5] or "fuel" }
        elseif w[1] == "bad" and scan.isInteger(w[2] or "") and scan.isInteger(w[3] or "") then
            spurBad[w[2] .. " " .. w[3]] = true
        elseif w[1] == "wet" and scan.isUnsigned(w[2] or "") then
            wetSeg[tonumber(w[2])] = true
        elseif w[1] == "shaft" and scan.isInteger(w[2] or "") and scan.isInteger(w[3] or "") then
            shaftsDug[tonumber(w[2])] = tonumber(w[3])
        elseif w[1] == "well" and scan.isInteger(w[2] or "") and scan.isUnsigned(w[3] or "") then
            wells[tonumber(w[2])] = tonumber(w[3])
        end
    end
end

function clearSpurs()
    spurs, spurBad, wetSeg, shaftsDug, wells = {}, {}, {}, {}, {}
    if fs.exists(SPURS_FILE) then fs.delete(SPURS_FILE) end
end

-- Open water worked in home k's segment: no spur for bulk blocks there.
function noteWetSegment(k)
    if not wetSeg[k] then wetSeg[k] = true; saveSpurs() end
end

-- (ADR-0034, the owner: extra bulk and fuel always brought into chests and stored near the waterlogged sections being
-- worked)  The wet front: open water worked in home k's segment or in one of the bulkEvery() - 1 before it (about 128
-- blocks).  There the working home is a depot: its bulk chest (a wet store, see wetStore) holds the shell's blocks,
-- fetched a full load at a time (fillerLoad), and its valuables chest the fuel of a leading home (LEAD_FUEL), topped
-- up on every walk out from the start (depotShort).  (The traced far bench of 0.74.0, 7,500 to 10,200: 873 trips for
-- the shell's blocks, most to homes behind that had none, while the wet stores behind were taken back and their bulk
-- thrown away; and walks of 3,000 to 9,000 blocks back for 12,000 to 17,000 fuel, half of it burnt on the way.)
function wetFront(k)
    if not k or k < 1 then return false end
    for i = k, math.max(1, k - bulkEvery() + 1), -1 do
        if wetSeg[i] then return true end
    end
    return false
end
-- The filler a fetch for the shell takes, working from home k: at the wet front a full load (every slot but
-- UNLOAD_ROOM), what's over the wall's need going in the working home's bulk chest at the next unload; else `want`.
function fillerLoad(want, k)
    if not wetFront(k) then return want end
    return math.max(want or 0, T.countItem(isFiller) + math.max(0, T.freeSlots() - UNLOAD_ROOM) * 64)
end
-- The fuel the depot at home `working` is short of (in fuel), by the ledger: carried out from the start for it.
function depotShort(working)
    if not (useLedger and wetFront(working.k)) then return 0 end
    local has = ledgerHas(working.k)
    local worth = has and not has.gone and has.fuelWorth or 0
    return math.max(0, LEAD_FUEL - worth)
end

-- Is the start more than mine.spurDeep blocks back from home h?
function deepAt(h) return h.z >= spurDeep end

-- The nearest segment behind home `working` no open water was worked in (its home's number), or 0.
function nearestDrySegment(working)
    for k = working.k - 1, 0, -1 do
        if not wetSeg[k] then return k end
    end
    return 0
end

-- The segments behind home `working` (finished: dug from wall to wall), the nearest first: { k, z1, z2 } each.
function segmentsBehind(working)
    local list = {}
    for k = working.k - 1, 0, -1 do
        list[#list + 1] = { k = k, z1 = homeAt(k).z + 1, z2 = homeAt(k + 1).z - 1 }
    end
    return list
end

-- The nearest segment behind home `working` with a place left for a spur for bulk blocks, or nil.
function bulkSpurSegment(working)
    for _, seg in ipairs(segmentsBehind(working)) do
        if not wetSeg[seg.k] and #spurPlaces(seg, "bulk") > 0 then return seg end
    end
    return nil
end

-- The places for a spur in segment `seg`, as { z, side, id }.  For bulk: half way along it, the right wall first, and
-- a few blocks either side of that (a new spur each time: rock, not a walk out along an old one).  For fuel (the
-- owner): as many places along it as fit with their scans' cubes apart (2 * SCAN_RADIUS + 1), clear of the homes'
-- chests, each from the right wall, the left, the ceiling and the floor.
function spurPlaces(seg, kind)
    local mid = math.floor((seg.z1 + seg.z2) / 2)
    local zs, sides = { mid }, { 1, 3 }
    if kind == "bulk" then
        for _, dz in ipairs({ -4, 4, -8, 8 }) do
            if mid + dz > seg.z1 + 1 and mid + dz < seg.z2 - 1 then zs[#zs + 1] = mid + dz end
        end
    else
        local step, lo, hi = 2 * SCAN_RADIUS + 1, seg.z1 + 2, seg.z2 - 2
        local n = math.max(1, math.floor((hi - lo) / step) + 1)
        local first = math.floor((lo + hi - (n - 1) * step) / 2)
        zs, sides = {}, { 1, 3, SPUR_UP, SPUR_DOWN }
        for i = 0, n - 1 do zs[#zs + 1] = first + i * step end
    end
    local out = {}
    for _, z in ipairs(zs) do
        for _, side in ipairs(sides) do
            local id = z .. " " .. side
            if not spurBad[id] and (kind == "fuel" or not spurs[id]) then out[#out + 1] = { z = z, side = side, id = id } end
        end
    end
    return out
end

-- Which way a spur from `side` goes (1, 3, "up" or "down").
function spurDir(side)
    if side == SPUR_UP then return "up" end
    if side == SPUR_DOWN then return "down" end
    return side
end

-- The tunnel's cell a spur at `place` leaves from: on its wall at row y, or (up, down) the middle column's top or
-- bottom row.
function spurMouth(place, y)
    local mx = math.floor((X0 + X1) / 2)
    if place.side == SPUR_UP then return { x = mx, y = Y1, z = place.z } end
    if place.side == SPUR_DOWN then return { x = mx, y = Y0, z = place.z } end
    return { x = place.side == 1 and X1 or X0, y = y, z = place.z }
end

-- The spur's cell `len` out from its mouth.
function spurEnd(place, len, y)
    local m, d = spurMouth(place, y or Y0), DELTA[spurDir(place.side)]
    return { x = m.x + d[1] * len, y = m.y + d[2] * len, z = m.z }
end

-- Into the tunnel's cell at the foot of the spur at `place`, row y: across the finished slice at its z.
function toSpur(place, y)
    local m = spurMouth(place, y)
    alongAxis("y", m.y)
    alongAxis("x", m.x)
    alongAxis("z", m.z)
    alongAxis("x", m.x)
    return T.at(m)
end

-- Back from a spur's foot to home h: along the tunnel's first row, as tunnelHome goes.
function fromSpur(h)
    alongAxis("x", 0)
    alongAxis("y", 0)
    alongAxis("z", h.z)
    if not T.at(h) then goRound(h) end
    T.face(h.face)
end

-- Water (or lava a bucket can't take) in direction d: sealed.  True if there was any.
function spurWater(d)
    local ok, data = look(d)
    if not (ok and FLUID[data.name]) then return false end
    if data.name == LAVA and scoop(d) then return false end        -- (a source burned: the cell is open rock now)
    if putFiller(d) then stats.sealed = stats.sealed + 1 end
    return true
end

-- Is the ground's surface beside the turtle (a look round, no move)?  With open air over it, the cell the turtle is in
-- was the ground's top layer: a surface, not a cave (the owner: look for the grass beside it).
function besideGround()
    local was, found = T.dir, false
    for d = 0, 3 do
        local ok, data = look(d)
        if ok and groundSign(data.name) then found = true; break end
    end
    T.face(was)
    return found
end

-- The dirt (else a bulk block) put in direction d: the ground made whole again.
function putDirt(d)
    if T.selectItem(function(n) return DIRT[n] end) then
        local ok = placeDir(d)
        turtle.select(1)
        if ok then filledIn(d); return true end
    end
    return putFiller(d)
end

-- One step out along a spur, direction d (1 or 3, or "up" or "down"), digging `up`/`down` too.  Nil, or why it
-- stopped: "water" (met and sealed), "blocked" (what it won't dig), "room" (no room for what it digs), and up:
-- "ground" (the ground's surface next: not dug) or "opened" (the cell it's in has the surface beside it and open air
-- over it: see GROUND).
function spurStep(d, up, down)
    local n = neighbour(d)
    if hasScanner then             -- (what this segment's scans showed beside the block ahead: no closer than that)
        local around = (d == "up" or d == "down") and { { 0, 0, 0 }, { 1, 0, 0 }, { -1, 0, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
            or { { 0, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
        around[#around + 1] = DELTA[d]
        for _, e in ipairs(around) do
            if scanSays({ x = n.x + e[1], y = n.y + e[2], z = n.z + e[3] }) == "fluid" then return "water" end
        end
    end
    if spurWater(d) then return "water" end
    local ok, data = look(d)
    if d == "up" then
        if ok and groundSign(data.name) then return "ground" end           -- (the ground over it: left whole)
        if not ok and besideGround() then return "opened" end              -- (open air over the ground's top layer)
    end
    if ok and not FLUID[data.name] then
        if protected(data.name) then return "blocked" end
        if not digDir(d) then return "blocked" end
        if spurWater(d) then return "water" end                     -- (the dig let it in)
    end
    local moved = moveDir(d)
    for _ = 1, 16 do               -- (up: gravel or sand fallen into the cell dug)
        if moved then break end
        local okf, df = look(d)
        if not okf or FLUID[df.name] or protected(df.name) or not digDir(d) then break end
        moved = moveDir(d)
    end
    if not moved then return "blocked" end
    opened[key(T.pos)] = true
    for _, v in ipairs({ "up", "down" }) do
        local dig = (v == "up" and up) or (v == "down" and down)
        if spurWater(v) then return "water" end
        if dig then
            local okv, dv = look(v)
            if okv and not protected(dv.name) then digDir(v) end
            if spurWater(v) then return "water" end
        end
    end
    return nil
end

-- Out along the spur at `place` from its foot (row y), `len` steps in all, the first `from` of them dug before (a spur
-- taken again: through its filled foot and along it).  The turtle ends at the spur's last cell.  Returns how far out
-- it got and why it stopped short (see spurStep), or nil.  `enough()`, if given, ends it early when true; `room()`
-- before each step, false when there's none.
function digSpur(place, y, len, from, up, down, enough, roomFor)
    local d = spurDir(place.side)
    if type(d) == "number" then T.face(d) end
    local out = 0
    while out < len do
        if enough and enough() then return out end
        if roomFor and not roomFor() then return out, "room" end
        local why
        if out < from then
            local ok = go(d)
            if not ok then why = "blocked" end
        else
            why = spurStep(d, up, down)
        end
        if why then return out, why end
        out = out + 1
    end
    return out
end

-- Back to the spur's foot and its first block filled (every row it dug): the tunnel's wall whole again (or its
-- ceiling, or floor).
function closeSpur(place, y, up, down)
    local d = spurDir(place.side)
    if type(d) ~= "number" then
        local m = spurMouth(place, y)
        alongAxis("y", m.y)
        alongAxis("x", m.x)
        local ok, data = look(d)
        if not ok or FLUID[data.name] then putFiller(d) end
        return
    end
    alongAxis("y", y)
    alongAxis("x", place.side == 1 and X1 or X0)
    local rows = { y }
    if up then rows[#rows + 1] = y + 1 end
    if down then rows[#rows + 1] = y - 1 end
    for _, r in ipairs(rows) do
        alongAxis("y", r)
        T.face(place.side)
        local ok, data = look(place.side)
        if not ok or FLUID[data.name] then putFiller(place.side) end
    end
    alongAxis("y", y)
end

SIDE_NAMES = { [1] = "right wall", [3] = "left wall", [SPUR_UP] = "ceiling", [SPUR_DOWN] = "floor" }
function sideName(side) return SIDE_NAMES[side] end

-- Bulk blocks for a shell from a spur (see above): `want` of them aboard, from the nearest dry segment behind home
-- `working` where the walk there and the spur cost less than the walk to the start and back (`always`: the start is
-- no option).  The turtle is at the working home, and ends there.  True if it has the blocks.
function bulkSpurs(want, working)
    if not spursOn or spurring then return false end
    local enough = math.min(want, 64)
    if T.countItem(isFiller) >= enough then return true end
    local y = HEIGHT >= 3 and Y0 + 1 or (HEIGHT <= -3 and Y1 - 1 or (HEIGHT > 0 and Y0 or Y1))
    local up, down = y + 1 <= Y1, y - 1 >= Y0
    local was = { inTrip = inTrip, fillerWant = fillerWant }
    inTrip, spurring = true, true                    -- (no trips from a spur: it ends when it's full)
    local tries = 0
    for _, seg in ipairs(segmentsBehind(working)) do
        if T.countItem(isFiller) >= enough or tries >= 4 then break end
        local walk = 2 * (working.z - seg.z2)
        if walk + 2 * SPUR_BULK_MAX >= 2 * working.z then break end          -- (the start is nearer)
        if not fuelToGoOn(walk + 2 * SPUR_BULK_MAX) then break end
        if not wetSeg[seg.k] then
            for _, place in ipairs(spurPlaces(seg, "bulk")) do
                if T.countItem(isFiller) >= enough or tries >= 4 then break end
                tries = tries + 1
                if toSpur(place, y) then
                    local before = T.countItem(isFiller)
                    -- (the SampleWorld sim: a spur begun a few blocks short dug one step, then spent what it dug
                    -- filling its foot again, 0 net, and the place was used up) the foot's blocks on top
                    local foot = 1 + (up and 1 or 0) + (down and 1 or 0)
                    -- (the SampleWorld sim: in a lake each wall asks for a few blocks; a spur dug just those, 2 out
                    -- for 3 blocks, and the next wall walked 900 blocks to the next spur and back) the whole spur,
                    -- as far as the room allows: what's left over waits in the homes for the next wall
                    local fill = math.max(want, 3 * SPUR_BULK_MAX) + foot
                    local function full() return T.countItem(isFiller) >= fill end
                    local function roomFor()
                        if T.freeSlots() >= ROOM + 1 then return true end
                        for s = 1, 16 do       -- (bulk that isn't filler, gravel and the like, makes the room)
                            local it = turtle.getItemDetail(s, true)
                            if it and isBulk(it) and not FILLER[it.name] then
                                turtle.select(s)
                                turtle.dropDown()
                            end
                        end
                        turtle.select(1)
                        T.tidyInventory()
                        return T.freeSlots() >= ROOM
                    end
                    local len, why = digSpur(place, y, SPUR_BULK_MAX, 0, up, down, full, roomFor)
                    closeSpur(place, y, up, down)
                    local got = math.max(0, T.countItem(isFiller) - before)
                    if why == "water" then
                        spurBad[place.id] = true
                        print(string.format("Spur at z=%d (%s) met water %d out: sealed, and given up (%d bulk blocks);"
                            .. " another place.", place.z, sideName(place.side), len + 1, got))
                    else
                        print(string.format("Spur for bulk blocks at z=%d (%s): %d out, %d bulk blocks%s.", place.z,
                            sideName(place.side), len, got, why == "room" and " (no room for more)"
                            or (why == "blocked" and " (something it won't dig)" or "")))
                    end
                    if len > 0 then spurs[place.id] = { len = len, kind = "bulk" } end
                    if why == "blocked" and len == 0 then spurBad[place.id] = true end
                    saveSpurs()
                    stats.spurs = stats.spurs + 1
                    stats.spurBulk = stats.spurBulk + got
                end
            end
        end
    end
    fromSpur(working)
    inTrip, spurring = was.inTrip, false
    fillerWant = was.fillerWant
    return T.countItem(isFiller) >= enough
end

-- The fuel aboard: the tank and the fuel items.
function fuelAboard() return T.totalFuelAvailable() end

-- The fuel at hand at home h: aboard, and in the home's own stock by the ledger.
function fuelAtHand(h)
    local has = useLedger and ledgerHas(h.k)
    return fuelAboard() + (has and not has.gone and has.fuelWorth or 0)
end

-- Is the cube a scan from p would see clear of every other scan's (the owner: no fuel spur's scan overlaps another)?
-- The tunnel's (taken from inside it: its box and SCAN_RADIUS round it), the shafts' (shaftsDug: down the far wall's
-- bottom lane from the floor), and the fuel spurs' (from their ends).
function spurUnseen(p)
    local R = SCAN_RADIUS
    if p.x - R <= X1 + R and p.x + R >= X0 - R and p.y - R <= Y1 + R and p.y + R >= Y0 - R then return false end
    for z, bottom in pairs(shaftsDug) do
        if math.abs(p.x - X1) <= 2 * R and math.abs(p.z - z) <= 2 * R and p.y <= Y0 - 1 and p.y >= bottom - 2 * R then
            return false
        end
    end
    for id, s in pairs(spurs) do
        if s.kind == "fuel" and s.len > 0 then
            local z, side = id:match("^(%-?%d+) (%d)$")
            local e = spurEnd({ z = tonumber(z), side = tonumber(side) }, s.len)
            if math.max(math.abs(p.x - e.x), math.abs(p.y - e.y), math.abs(p.z - e.z)) <= 2 * R then return false end
        end
    end
    return true
end

-- Is ore at t clear of the ground's surface the scans saw (see GROUND): below the lowest of it within a scan's reach,
-- by more than a block, so the way to it and back leaves the ground whole?
function underGround(t)
    for _, g in pairs(groundSeen) do
        if math.abs(g.x - t.x) <= SCAN_RADIUS and math.abs(g.z - t.z) <= SCAN_RADIUS and t.y >= g.y - 2 then
            return false
        end
    end
    return true
end

-- May a spur at `place`, `len` out, be dug for the ground (see GROUND)?  One from the ceiling: its end below GROUND_Y,
-- where the world's y is known, and no ground the scans saw within a scan's reach over it.
function clearOfGround(place, len)
    if place.side ~= SPUR_UP then return true end
    local e = spurEnd(place, len)
    local w = T.toWorld(e.x, e.y, e.z)
    if w and w.y >= GROUND_Y then return false end
    for _, g in pairs(groundSeen) do
        if math.abs(g.x - e.x) <= SCAN_RADIUS and math.abs(g.z - e.z) <= SCAN_RADIUS and g.y <= e.y + SCAN_RADIUS then
            return false
        end
    end
    return true
end

-- One spur for fuel at `place` (see above), from its foot at row Y0: out to a cube no scan has seen, the scan there,
-- its coal and lava fetched, then its other ore while the fuel found pays for the moves; back to the foot, its first
-- block filled.  Returns the fuel it gained, net of what it spent (negative: it found less than it spent), and
-- "water" if it met some and gave up.
function fuelSpur(place)
    local R = SCAN_RADIUS
    local s = spurs[place.id]
    local from = s and s.len or 0
    local len = from + 2 * R + 1
    local before = fuelAboard()
    local viaBefore = via
    local m = spurMouth(place, Y0)
    via = { x = m.x, y = m.y }
    local out, why = digSpur(place, Y0, len, from, false, false)
    if why == "water" then
        spurBad[place.id] = true
        print(string.format("Spur at z=%d (%s) met water %d out: sealed, and given up; another place.", place.z,
            sideName(place.side), out + 1))
    elseif why == "ground" or why == "opened" then
        -- (the owner: no holes in the surface; dirt back where one was made)
        spurBad[place.id] = true
        local filled = false
        if why == "opened" and out > 0 and moveDir("down") then filled = putDirt("up") end
        print(string.format("Spur at z=%d (%s) met the ground's surface %d up: given up%s; another place.", place.z,
            sideName(place.side), out + 1, filled and " (the hole filled with dirt)" or ""))
    elseif why then                  -- (something it won't dig, or couldn't move past: no measure of the rock either)
        spurBad[place.id] = true
        print(string.format("Spur at z=%d (%s) blocked %d out: given up; another place.", place.z,
            sideName(place.side), out + 1))
    elseif takeScan(place.z - R, place.z + R) then
        local this = scans
        local a, b = spurEnd(place, 1), spurEnd(place, out)          -- (its first cell and its last)
        local function clamp(v, p, q) return math.max(math.min(p, q), math.min(math.max(p, q), v)) end
        local function near(t) return { x = clamp(t.x, a.x, b.x), y = clamp(t.y, a.y, b.y), z = place.z } end
        local function lake(t)
            return math.abs(t.z - place.z) <= R and math.abs(t.x - b.x) <= R and math.abs(t.y - b.y) <= R
        end
        fetchLava(near, lake)
        fetchTargets(function(t) return t.coal and t.scan == this and underGround(t) end, near)
        -- (the owner) the other ore only while the fuel found pays for the moves: the nearest first, each costing
        -- the way there and back
        local spare = fuelAboard() - before + 2 * out
        local pay = {}
        for _, t in pairs(targets) do
            if t.scan == this and not t.coal and not opened[key(t)] and underGround(t) then pay[#pay + 1] = t end
        end
        table.sort(pay, function(a, b)
            local da, db = dist(T.pos, a), dist(T.pos, b)
            if da ~= db then return da < db end
            return key(a) < key(b)
        end)
        local paid = {}
        for _, t in ipairs(pay) do
            local cost = 2 * dist(near(t), t) + 2 * dist(near(t), T.pos)
            if cost > spare then break end
            spare = spare - cost
            paid[key(t)] = true
        end
        if next(paid) then fetchTargets(function(t) return paid[key(t)] end, near) end
    end
    if out > 0 then spurs[place.id] = { len = math.max(from, out), kind = "fuel" } end
    saveSpurs()
    closeSpur(place, Y0, false, false)
    via = viaBefore
    local net = fuelAboard() - before
    stats.spurs = stats.spurs + 1
    stats.spurFuel = stats.spurFuel + net
    if not why then
        print(string.format("Spur for fuel at z=%d (%s): %d out, fuel %+d net (%s now).", place.z,
            sideName(place.side), out, net, tostring(fuelAboard())))
    end
    return net, why
end

-- Fuel from spurs (see above), till there's `need` more than the way to the start, or the hunt's spurs together
-- found less than they spent.  From the segments behind home `working` (and, `just` = { k, z1, z2 }, the one just finished), the nearest
-- first, each where a spur's expected fuel pays for the walk to it and the spur.  The turtle ends at `working` (or
-- where it was, with `just`).  True with the fuel to go on.
function fuelSpurs(need, working, just)
    if not (spursOn and hasScanner) or spurring then return false end
    local R = SCAN_RADIUS
    local was = { inTrip = inTrip, pos = here(), dir = T.dir }
    spurring, inTrip = true, false                -- (trips for room from a spur's fetch, as from a shaft's)
    local segs = segmentsBehind(working)
    if just then table.insert(segs, 1, just) end
    local tries = 0
    for _, seg in ipairs(segs) do
        if fuelToGoOn(need) or tries >= 4 then break end
        -- (the SampleWorld sim: spurs out of a lake's segments met its water a block out, every one)
        for _, place in ipairs(wetSeg[seg.k] and {} or spurPlaces(seg, "fuel")) do
            if fuelToGoOn(need) or tries >= 4 then break end
            local s = spurs[place.id]
            local len = (s and s.len or 0) + 2 * R + 1
            if spurUnseen(spurEnd(place, len)) and clearOfGround(place, len) then
                local expect = spurHunt.n > 0 and spurHunt.found / spurHunt.n or SPUR_FUEL_GUESS
                local cost = 2 * math.abs(T.pos.z - place.z) + 2 * len + 2 * math.abs(X1 - X0) + 2 * math.abs(Y1 - Y0)
                if expect <= cost then
                    -- (the SampleWorld sim: one spur that found less than it spent, early on, ended the hunting for
                    -- the rest of a 9,000-block run) the rock SPUR_RETRY segments on is measured afresh
                    if not (spurHunt.dudZ and working.z - spurHunt.dudZ >= SPUR_RETRY * SPACING) then break end
                    spurHunt.n, spurHunt.found, spurHunt.dudZ = 0, 0, nil
                end
                if fuelAboard() < spurReserve(working) + T.cfg.fuelMargin + cost + 2 * R then break end
                tries = tries + 1
                if toSpur(place, Y0) then
                    local net, why = fuelSpur(place)
                    -- (water, or blocked: no measure of the rock out there; the next place is tried)
                    if not why then
                        net = net - 2 * math.abs(T.pos.z - working.z)
                        spurHunt.n, spurHunt.found = spurHunt.n + 1, spurHunt.found + net
                        -- (it found less than it spent) the rock here is tried afresh SPUR_RETRY segments on; the
                        -- hunt ends here only once all its spurs together found less than they spent (the owner: a
                        -- spur near at hand before a walk of 5,000 blocks back, which one spur's loss used to bring)
                        if net <= 0 then
                            spurHunt.dudZ = working.z
                            if spurHunt.found <= 0 then tries = 4 end
                        end
                    end
                end
            end
        end
    end
    if just then
        alongAxis("y", was.pos.y); alongAxis("x", was.pos.x); alongAxis("z", was.pos.z)
        T.face(was.dir)
    else
        fromSpur(working)
    end
    spurring, inTrip = false, was.inTrip
    return fuelToGoOn(need)
end

--------------------------------------------------------------------------
-- The way back: collect the valuables from every home, most valuable
-- first when there's no room for them all, and leave them at the start.
--------------------------------------------------------------------------
leftBehind = {}      -- home number -> items left in it

-- The lowest-valued valuable carried that's worth less than `than` (bulk
-- never goes in a valuables chest).  `byStack`: by what the stack is worth,
-- its value times its count (see collect).
function cheapestSlot(than, byStack)
    local slot, low
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        local v
        if it and T.fuel[it.name] and it.count <= excessAboard then
            v = -1                       -- (ADR-0031) excess fuel taken on this walk gives way to any valuable
        elseif it and not T.isTool(it.name) and not isSupply(it.name) and not isScanner(it.name)
            and it.name ~= BUCKET and not isBulk(it) then
            v = value(it.name) * (byStack and it.count or 1)
        end
        if v and v < than and (not low or v < low) then slot, low = s, v end
    end
    return slot
end

-- (ADR-0031) Fuel items taken from the homes on this walk back, over what they keep: on the way to the start's chest.
excessAboard = 0
-- (the sim of the owner's world, 2026-11-30: with the tank filled from lava the coal to spare came to 50 stacks, the
-- start's top chest filled with it, and the run stopped there, "the chests at the start are full")  The fuel to
-- spare goes back to the start only while its top chest has room: START_FREE slots free when it last unloaded there
-- (a whole load, and some; of a single chest, three slots in eight: 10), so what a sorting system doesn't take
-- never fills it.  Else it stays in the homes.  Not looked at yet (resumed from a home): not till it has been.
START_FREE = 20
startRoomy = nil

-- Free slots in the container on `side` (0 if it can't be read), and its size.
function freeIn(side)
    local chest = peripheral.wrap(side)
    if not (chest and chest.list and chest.size) then return 0, 0 end
    local used = 0
    for _ in pairs(chest.list()) do used = used + 1 end
    return chest.size() - used, chest.size()
end

-- The start's top chest has room for the fuel to spare (see START_FREE).
function roomAtStart(side)
    local free, size = freeIn(side)
    return free >= math.min(START_FREE, math.floor(size * 3 / 8))
end

-- The fuel in the chest in front over `keep` (fuel, not items) comes aboard, in what room there is: the turtle is at
-- home k, its valuables collected.  How many items it took.
function takeExcessFuel(keep)
    local counts, have = chestCounts("front"), 0
    for name, n in pairs(counts) do
        if T.fuel[name] then have = have + n * (T.FUEL_VALUE[name] or 0) end
    end
    local over, took = have - keep, 0
    local names = tables.sortedKeys(counts)
    -- (mine.pack) the items worth most first: the blocks go, in the fewest slots, and the loose coal is the stock
    if packOn then
        table.sort(names, function(p, q)
            local vp, vq = T.FUEL_VALUE[p] or 0, T.FUEL_VALUE[q] or 0
            if vp ~= vq then return vp > vq end
            return p < q
        end)
    end
    for _, name in ipairs(names) do
        local per = T.fuel[name] and T.FUEL_VALUE[name]
        -- (mine.pack: with no slot free, a part stack of it aboard still takes more, the coal blocks of home after
        -- home in the one slot a load leaves for them)
        if over <= 0 or (T.freeSlots() == 0 and not packOn) then break end
        if per and per > 0 then
            local want = math.min(counts[name], math.floor(over / per))
            if want > 0 then
                local got
                if packOn then
                    got = takeMore("front", name, want, 0)
                else
                    local before = T.countItem(name)
                    T.restockFrom("front", name, before + want, { quiet = true, room = 0 })
                    got = T.countItem(name) - before
                end
                took, over = took + got, over - got * per
            end
        end
    end
    turtle.select(1)
    excessAboard = excessAboard + took
    return took
end

-- (ADR-0031) The fuel home k keeps, in fuel: the leading home its cap, the others their stock or stash.
function fuelKeptAt(k)
    if k == lastHome then return LEAD_FUEL end
    return stockOf(k) * 80
end

-- (mine.pack; the sim of the owner's world with a kit of 640 chests: fuelToCarry is a segment's fuel for each home
-- the chests on board will build, so every trip out took all the coal the start had, the walks back brought the
-- tunnel's spare coal to the start a slot at a time, the next trip out took it again, and the tunnel ended with
-- 10,000 coal in its homes and none at the start)  The fuel the tunnel holds for the work past home k, by the
-- ledger: what its chest holds, and what the homes behind hold over what they keep.
function fuelAhead(k)
    local n = 0
    for i = 1, k do
        local has = ledgerHas(i)
        if has and has.fuelWorth then n = n + math.max(0, has.fuelWorth - (i < k and fuelKeptAt(i) or 0)) end
    end
    return n
end

-- Does the ledger say a home up to `upTo` holds fuel over what it keeps (see fuelKeptAt)?
function fuelToSpare(upTo)
    for k = 1, upTo do
        local has = ledgerHas(k)
        if has and has.fuelWorth and fuelOver(has.fuelWorth, has.fuelItem, fuelKeptAt(k)) then return true end
    end
    return false
end

-- Leave the bulk the turtle carries in home h's bulk chest: all of it, or
-- all but a stack of filler (for drying out water on the way) when
-- `keepFiller`.  Bulk stays at the home it was mined near; it's never
-- carried back to the start.
function leaveBulk(h, keepFiller)
    if not containerOn(h.bulk) then return end
    local kept = 0
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        if it and isBulk(it) then
            local keep = 0
            if keepFiller and FILLER[it.name] then
                keep = math.min(it.count, FILLER_KEEP - kept)
                kept = kept + keep
            end
            if it.count > keep then
                turtle.select(s)
                dropSide(h.bulk, it.count - keep)
            end
        end
    end
    turtle.select(1)
end

-- Bulk in home h's valuables chest (put there before bulk was kept out of
-- them) goes down into its bulk chest, while there's room.
function bulkOutOfValuables(h)
    if not (containerOn(h.val) and containerOn(h.bulk)) then return end
    for name, n in pairs(chestCounts(h.val)) do
        if isBulk({ name = name }) and not isSupply(name) then
            for _ = 1, math.ceil(n / 64) do
                if T.freeSlots() == 0 then break end
                local before = T.countItem(name)
                T.restockFrom(h.val, name, before + math.min(64, chestCounts(h.val)[name] or 0), { quiet = true, room = 0 })
                if T.countItem(name) == before then break end
                -- down it goes, what it took and no more (a stack of the
                -- same kept as filler stays on board)
                local function move(to)
                    local left = T.countItem(name) - before
                    for s = 16, 1, -1 do
                        if left <= 0 then break end
                        local it = turtle.getItemDetail(s)
                        if it and it.name == name then
                            turtle.select(s)
                            dropSide(to, math.min(left, it.count))
                            left = left - (it.count - turtle.getItemCount(s))
                        end
                    end
                end
                move(h.bulk)
                if T.countItem(name) > before then           -- the bulk chest is full: back it goes
                    move(h.val)
                    turtle.select(1)
                    return
                end
            end
        end
    end
    turtle.select(1)
end

-- Take the valuables from the valuables chest on `side` (not supplies, not
-- bulk), the most valuable first, swapping cheaper ones carried for them
-- when it's full.  Returns how many valuables are left in it.
-- (mine.pack: by the stack, see collectStacks; `whole`: whole stacks only, a slot left free when `spare`.)
function collect(side, whole, spare)
    if packOn then return collectStacks(side, whole, spare) end
    local counts = chestCounts(side)
    local names = {}
    for name in pairs(counts) do
        if not isSupply(name) and not isBulk({ name = name }) then names[#names + 1] = name end
    end
    table.sort(names, function(a, b)
        if value(a) ~= value(b) then return value(a) > value(b) end
        return a < b
    end)
    for _, name in ipairs(names) do
        while (chestCounts(side)[name] or 0) > 0 do
            if T.freeSlots() == 0 then
                local s = cheapestSlot(value(name))
                if not s then break end
                turtle.select(s)
                local was = turtle.getItemDetail(s)
                if not dropSide(side) then break end   -- swap it for something better
                if was and T.fuel[was.name] then excessAboard = math.max(0, excessAboard - was.count) end
            end
            local before = T.countItem(name)
            T.restockFrom(side, name, before + chestCounts(side)[name], { quiet = true, room = 0 })
            if T.countItem(name) == before then break end
        end
    end
    turtle.select(1)
    local left = 0
    for name, n in pairs(chestCounts(side)) do
        if not isSupply(name) and not isBulk({ name = name }) then left = left + n end
    end
    return left
end

-- Up to n more of `name` aboard from the chest on `side`: into the part stacks of it the turtle carries first (they
-- need no free slot, and T.restockFrom takes nothing without one), then into free slots, leaving `room` of them.
-- How many it got.
function takeMore(side, name, n, room)
    local before = T.countItem(name)
    for s = 1, 16 do
        local left = n - (T.countItem(name) - before)
        if left <= 0 then break end
        local it = turtle.getItemDetail(s)
        if it and it.name == name and turtle.getItemSpace(s) > 0 then
            T.takeInto(side, name, it.count + math.min(left, turtle.getItemSpace(s)), s)
        end
    end
    local left = n - (T.countItem(name) - before)
    if left > 0 then T.restockFrom(side, name, T.countItem(name) + left, { quiet = true, room = room or 0 }) end
    turtle.select(1)
    return T.countItem(name) - before
end

-- (mine.pack) collect, by the stack: a slot is what a load is short of, so the whole stacks come first, the most
-- valuable first, then what is left of each kind, by what that part stack is worth (the few loose items packing
-- leaves of a kind, worth more apiece than a stack of ore blocks is, come last).  A stack aboard gives way only to
-- one worth more.  `whole`: the whole stacks and no more (a load from the home the valuables are packed at: what is
-- left of each kind waits there for the rest of its stack, and every slot of every trip is a full one).  `spare`:
-- a slot is left free (the tank is still short for the trip: fuel from the homes on the way comes through it).
function collectStacks(side, whole, spare)
    local keepFree = spare and 1 or 0
    local counts = chestCounts(side)
    local list = {}
    local function mine(name) return isScanner(name) or name == BUCKET end   -- (left here by leaveCarried: not a load's)
    for name, n in pairs(counts) do
        if not isSupply(name) and not isBulk({ name = name }) and not mine(name) then
            local full = n - n % 64
            if full > 0 then list[#list + 1] = { name = name, n = full, whole = true, worth = 64 * value(name) } end
            if n > full and not whole then list[#list + 1] = { name = name, n = n - full, worth = (n - full) * value(name) } end
        end
    end
    table.sort(list, function(a, b)
        if a.whole ~= b.whole then return a.whole == true end
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.name < b.name
    end)
    for _, e in ipairs(list) do
        local left = e.n
        while left > 0 do
            local space = 0                -- (in the part stacks of it aboard: filled before a slot is asked for)
            for s = 1, 16 do
                local it = turtle.getItemDetail(s)
                if it and it.name == e.name then space = space + turtle.getItemSpace(s) end
            end
            if space == 0 and T.freeSlots() <= keepFree then
                local s = keepFree == 0 and cheapestSlot(math.min(left, 64) * value(e.name), true)
                if not s then break end
                turtle.select(s)
                local was = turtle.getItemDetail(s)
                if not dropSide(side) then break end
                if was and T.fuel[was.name] then excessAboard = math.max(0, excessAboard - was.count) end
            end
            local got = takeMore(side, e.name, left, keepFree)
            if got <= 0 then break end
            left = left - got
        end
    end
    turtle.select(1)
    local left = 0
    for name, n in pairs(chestCounts(side)) do
        if not isSupply(name) and not isBulk({ name = name }) and not mine(name) then left = left + n end
    end
    return left
end

-- (ADR-0035 D1) The fuel in the chest in front burned into the tank, up to its limit.
function drainToTank()
    local limit = turtle.getFuelLimit()
    if type(limit) ~= "number" or turtle.getFuelLevel() >= limit or fuelWorthIn("front") == 0 then return end
    local before = turtle.getFuelLevel()
    T.refuelFrom("front", limit)
    stats.drained = stats.drained + turtle.getFuelLevel() - before
end

-- (ADR-0028) Home h's valuables chest, its valuables collected, taken
-- back: what's left in it (fuel, no more than the home's stock) comes
-- aboard, the chest is dug and its wall cell filled.  The turtle is at
-- the home, facing the chest.  Not a grown chest (pickUpGrown first), and
-- only with room for the chest and the fuel: three free slots on the walk
-- back (the valuables of the homes still to come want the rest); on the
-- way out (`out`, see refillStocks), a slot for each that joins no
-- stack aboard, and a bulk block on board to fill the wall with.  True if
-- it was.
function takeBack(h, out)
    if grown[h.k] and type(grown[h.k].val) == "number" then return false end
    if isStash(h.k) then return false end             -- (ADR-0031) a fuel stash stays
    -- (ADR-0035 D1) behind the window: the tank filled from it, then all its fuel and supplies (wood, chests, torches)
    -- come on, not only a stock's worth
    local far = behindWindow(h.k)
    if far then drainToTank() end
    local counts, worth, big = chestCounts("front"), 0, 0
    -- (the lean bench of 0.74.0: a cobblestone or two in the valuables chests of homes with no bulk chest to put them
    -- in (bulkOutOfValuables), which the ledger counts as nothing, so the way out was promised chests it refused, a
    -- hundred times, and the run waited at the start one chest short)  Bulk comes aboard with the fuel: filler.
    for name, n in pairs(counts) do
        if T.fuel[name] then
            worth, big = worth + n * (T.FUEL_VALUE[name] or 80), math.max(big, T.FUEL_VALUE[name] or 80)
        elseif not (far and isSupply(name)) and (not isBulk({ name = name }) or isSupply(name)) then
            return false
        end
    end
    local slots = 3
    if far and not out then
        for _, n in pairs(counts) do slots = slots + math.ceil(n / 64) end
    end
    if out then
        local function joins(name, n)
            return T.findSlot(function(held, it) return held == name and it.count + n <= 64 end) ~= nil
        end
        slots = joins(GROW_CHEST, 1) and 0 or 1
        for name, n in pairs(counts) do
            if not joins(name, n) then slots = slots + 1 end
        end
        slots = math.max(slots, worth > 0 and 1 or 0)   -- (a slot to take the fuel through)
        if T.countItem(function(n) return FILLER[n] end) == 0 then return false end
    end
    if (not far and fuelOver(worth, big, FUEL_STOCK * 80)) or T.freeSlots() < slots then return false end
    for name, n in pairs(counts) do
        T.restockFrom("front", name, T.countItem(name) + n, { quiet = true, room = out and 0 or 1 })
    end
    if next(chestCounts("front")) ~= nil then return false end
    if T.countItem(function(n) return FILLER[n] end) == 0 and containerOn(h.bulk) then restockSet(h.bulk, FILLER, 1) end
    if not digChestAt(h.face, HOME_AREA .. h.k .. " chest") then return false end
    putFiller(h.face)
    ledger[h.k] = "gone"
    saveLedger()
    stats.takenBack = stats.takenBack + 1
    return true
end

-- (ADR-0029, the owner) The bulk haul mode, on the walk back: the bulk in
-- home h's bulk chest comes along in the room the valuables left (D5:
-- valuables first), for the start's bulk chest; a bulk chest it empties is
-- taken back with them (its floor cell filled), but not a bulk store (every
-- bulkEvery()-th home), the last home's or a grown one.
function haulBulkFrom(h)
    local side = h.bulk
    if not containerOn(side) then return end
    local counts = chestCounts(side)
    for _, name in ipairs(tables.sortedKeys(counts)) do
        if T.freeSlots() <= 1 then break end
        T.restockFrom(side, name, T.countItem(name) + counts[name], { quiet = true, room = 1 })
    end
    if next(chestCounts(side)) ~= nil or h.k % bulkEvery() == 0 or h.k == lastHome
            or (grown[h.k] and type(grown[h.k].bulk) == "number") then
        return
    end
    if digChestAt(T.sideDir(side), HOME_AREA .. h.k .. " bulk") then
        putFiller(T.sideDir(side))
        stats.bulkBack = stats.bulkBack + 1
    end
end

-- A slot free for fuel from the chest in front (T.refuelFrom takes it into
-- one): with the inventory full of valuables, the cheapest stack goes into
-- that chest (the next haul brings it).
function roomForFuel()
    if T.freeSlots() > 0 then return end
    local s = cheapestSlot(math.huge)
    if not s then return end
    turtle.select(s)
    dropSide("front")
    turtle.select(1)
end

-- From the home the turtle is at, walk back to the start collecting the
-- valuables from every home on the way, and leave them at the start.
-- `keep`: fuel to have in the tank at the start (for the trip back out):
-- short of it, it tops up from each home's chest as it passes, the one it
-- works from first, the fuel stock a home keeps too (noted in `drained`,
-- to put back on the way out: see refillStocks).  The start's top chest
-- is the last resort.  True if it got there and the start's chests took
-- everything.
function walkBackCollecting(keep, whole)
    leftBehind = {}
    excessAboard = 0
    print("Walking back to the start, collecting valuables.")
    local was, took = turtle.getFuelLevel(), 0
    local working = home.k
    local from = wetFrom
    wetFrom = from or working                  -- (not on a trip from the working home: the walk's first home is it)
    -- (mine.pack) the home it leaves from packed too, and the crafting table along, to unpack the blocks at the start
    -- (it comes back out with the supplies)
    if packOn and home.k > 0 and T.at(home) and home.val == "front" then T.face(home.face) end
    if packOn and home.k > 0 and T.at(home) and home.val == "front" and containerOn("front") then
        -- (a trip out for the rest of a haul has left the table at the start: nothing to pack with, or to pack)
        if tableAtHand(chestCounts("front")) then packHome(home, true) end
        noteChest(home)
        if unpackOn and packValuables and blocksBehind(home.k) then
            if not tableAtHand({}) and T.freeSlots() > 1 then
                T.restockFrom("front", CRAFTING_TABLE, 1, { quiet = true, room = 1 })
            end
            -- (and a chest to unpack at, unless the start's top chest keeps one: see benchAtStart)
            if not benchAtStart and T.countItem(GROW_CHEST) == 0 and T.freeSlots() > 1 then
                T.restockFrom("front", GROW_CHEST, 1, { quiet = true, room = 1 })
            end
            noteChest(home)
        end
    end
    drawWells(homeAt(home.k).z, T.pos.z + 1, true)   -- (ADR-0035 D7: the wells past its home first)
    for k = home.k, 1, -1 do
        local h = homeAt(k)
        alongAxis("x", 0); alongAxis("y", 0)
        alongAxis("z", h.z)
        if not T.at(h) then goRound(h) end
        takeWetStore(h)                    -- (one the work has left behind, when there's room aboard; else on the way out)
        local needFuel = keep and was ~= "unlimited" and not haveFuelFor(h.z + T.cfg.fuelMargin + keep)
        -- (ADR-0028) the ledger says there's nothing there for it (no chest; or no valuables, no fuel it needs, and
        -- not a chest it takes back): passed without turning to the chest
        local has = ledgerHas(k)
        local takeable = takeBackOn and k ~= working and k ~= lastHome
        -- (ADR-0031) fuel over what it keeps, while the start has room for it
        local excess = startRoomy and has and has.fuelWorth and fuelOver(has.fuelWorth, has.fuelItem, fuelKeptAt(k))
        local far = takeable and behindWindow(k)       -- (ADR-0035 D1) its fuel and supplies come on, and its chest
        if has and (has.gone or not (has.valuables or (needFuel and has.fuel > 0) or (takeable and not has.supplies)
                or far or excess or (grown[k] and type(grown[k].val) == "number"))) then
            if not bulkHaul then leaveBulk(h, k > 1) end
        else
            T.face(h.face)
            if not bulkHaul then leaveBulk(h, k > 1) end   -- (home 1: the last of it; none goes to the start)
            if containerOn("front") then
                if far then drainToTank() end      -- (ADR-0035 D1: into the tank first, before it comes aboard)
                bulkOutOfValuables(h)
                if needFuel then
                    -- (before the valuables fill the inventory; what the tank has no room for comes aboard as
                    -- items, so the homes after this one aren't each asked for the few moves the tank has room for)
                    local before = T.totalFuelAvailable()
                    roomForFuel()
                    fuelUp("front", h.z + T.cfg.fuelMargin + keep)
                    took = took + T.totalFuelAvailable() - before
                    if drained and fuelWorthIn("front") < FUEL_STOCK * 80 then drained[k] = true end
                end
                -- (mine.pack) from the home it leaves: a load of whole stacks (`whole`), and a slot left free where
                -- it has a use.  With the tank still short for the trip: at a full inventory, the fuel of a home on
                -- the way costs it a stack, left there.  And (ADR-0031) with fuel to spare here or in the homes
                -- behind, by the ledger: the coal blocks over what each keeps come to the start in that one slot
                -- (takeExcessFuel), and the homes they leave give their chests back on the way out.
                local load = whole and k == working
                local spare = k == working and ((load and keep and was ~= "unlimited"
                    and not haveFuelFor(h.z + T.cfg.fuelMargin + keep)) or (startRoomy and fuelToSpare(working)))
                local left = collect("front", load, spare)
                if left > 0 then leftBehind[k] = left end
                if startRoomy then takeExcessFuel(fuelKeptAt(k)) end   -- (ADR-0031) in the room the valuables left
                if left == 0 and not hasSupplies(chestCounts("front")) then pickUpGrown(h) else shrinkGrown(h) end
                noteChest(h)
                if left == 0 and takeable then takeBack(h) end
            end
        end
        if bulkHaul and k ~= working then haulBulkFrom(h) end
        drawWells(homeAt(k - 1).z, h.z, true)        -- (ADR-0035 D7)
    end
    wetFrom = from
    if took > 0 then
        print(string.format("Fuel from the homes on the way: %d (fuel %s).", took, tostring(T.totalFuelAvailable())))
    end
    alongAxis("x", 0); alongAxis("y", 0)
    alongAxis("z", 0)
    if not T.at(homeAt(0)) then goRound(homeAt(0)) end
    T.face(0)
    home = homeAt(0)
    unpackAtStart()
    local ok = unload("everything")
    if not ok then print("The chests at the start are full or missing: the rest is still in the turtle.") end
    return ok and T.pos.x == 0 and T.pos.y == 0 and T.pos.z == 0
end

-- Every stack of `name` aboard up into the start's top chest.  A chest that is full is waited for (a sorting system
-- empties it at a hopper's pace), five minutes at most.  True once none is left aboard.
function handUp(name)
    for try = 1, 60 do
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and it.name == name then
                turtle.select(s)
                turtle.dropUp()
            end
        end
        turtle.select(1)
        if T.countItem(name) == 0 then return true end
        if try == 1 then print("The start's top chest is full: giving it time to empty, to unpack into.") end
        sleep(5)
    end
    return false
end

-- (mine.pack) At the start with a haul aboard, facing along the tunnel: the blocks packed at the homes are crafted
-- back into items, which go up into the top chest as they are made.  The crafting table came along from the home
-- (or is in the top chest).  The work is done at a chest of the turtle's own, put down in the tunnel's first block
-- for it and taken back after: a craft stashes the whole inventory in its chest, the pickaxe too, and the start's top
-- chest is the owner's (a sorting system empties it).  With no table or no chest for it, or a craft that fails, the
-- blocks go in the top chest as blocks, said once.  mine.unpack=false leaves them as blocks always.
warnedUnpack = false
-- Once it has unpacked at the start, a chest stays in the start's top chest to unpack the next haul at (takeSupplies
-- leaves it, chestsAtStart doesn't count it): out of chests in the tunnel, there would be none to work at, and the
-- blocks would go in as blocks.  Till then a walk back brings one from the home it leaves.  (Kept in memory only:
-- after a restart the chest goes out with the others, and the next haul brings one again.)
benchAtStart = false
function benchKept(name) return benchAtStart and home.k == 0 and name == GROW_CHEST and 1 or 0 end
function unpackAtStart()
    if not (packOn and unpackOn) or T.countItem(isPacked) == 0 then return end
    local function asBlocks(why)
        if not warnedUnpack then
            warnedUnpack = true
            print("Not unpacking the blocks at the start (" .. why .. "): they go in the top chest as blocks.")
        end
    end
    -- room aboard to work in: all but the blocks, the table and the chests goes up now
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        if it and not (T.isTool(it.name) or isUpgrade(it.name) or isPacked(it.name) or it.name == CRAFTING_TABLE
                or it.name == GROW_CHEST) then
            turtle.select(s)
            dropSide(isBulk(it) and home.bulk or home.val)
        end
    end
    turtle.select(1)
    local top = chestCounts("top")
    if not tableAtHand({}) and (top[CRAFTING_TABLE] or 0) > 0 and T.freeSlots() > 0 then
        T.restockFrom("top", CRAFTING_TABLE, 1, { quiet = true, room = 0 })
    end
    if not tableAtHand({}) then return asBlocks("no crafting table") end
    if T.countItem(GROW_CHEST) == 0 and (top[GROW_CHEST] or 0) > 0 and T.freeSlots() > 0 then
        T.restockFrom("top", GROW_CHEST, 1, { quiet = true, room = 0 })
    end
    if T.countItem(GROW_CHEST) == 0 then return asBlocks("no chest to work in") end
    if turtle.detect() then return asBlocks("the tunnel's first block isn't clear") end
    T.selectItem(GROW_CHEST)
    turtle.place()
    turtle.select(1)
    if not containerOn("front") then return asBlocks("couldn't put a chest down to work in") end
    benchAtStart = true
    local unpacked = 0
    local ok, err = pcall(function()
        -- the blocks into the work chest: the turtle's slots are for what comes out of them
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and isPacked(it.name) then
                turtle.select(s)
                turtle.drop()
            end
        end
        turtle.select(1)
        local waits = 0
        for _, block in ipairs(tables.sortedKeys(UNPACKS)) do
            while isPacked(block) and (chestCounts("front")[block] or 0) > 0 do
                -- as many at once as there is room for what they make: aboard, in the chest (the stash), and in the
                -- top chest, which keeps a slot free for every stack of blocks still to unpack and one more: nothing
                -- is made that it can't hand up, and what it gives up on still fits as blocks (unpacking never
                -- fills the start's chest so that the haul stops there)
                local free, size = freeIn("front")
                local room = math.min(T.freeSlots(), free - (16 - T.freeSlots()) - 1)
                local up = freeIn("top") - (size - free) - 1
                if room >= 1 and up < 1 then
                    -- (a sorting system empties it at a hopper's pace: five minutes in all, then the rest as blocks)
                    if waits >= 60 then return asBlocks("the top chest is full") end
                    if waits == 0 then print("The start's top chest is filling: giving it time to empty, to unpack into.") end
                    waits = waits + 1
                    sleep(5)
                else
                    local n = math.min(chestCounts("front")[block], math.floor(math.min(room, up) * 64 / 9))
                    if n < 1 then return asBlocks("no room to work in") end
                    local made, why, some = T.craft(UNPACKS[block], 9 * n, { chest = "front" })
                    unpacked = unpacked + math.floor((made == true and why or some or 0) / 9)
                    if not handUp(UNPACKS[block]) then return asBlocks("the top chest is full") end
                    if made ~= true then return asBlocks(tostring(why)) end
                end
            end
        end
    end)
    -- the work chest comes back, whatever happened: what is left in it first (blocks it didn't unpack)
    for _ = 1, 64 do
        if next(chestCounts("front")) == nil then break end
        if T.freeSlots() == 0 or not turtle.suck() then break end
    end
    turtle.select(1)
    if next(chestCounts("front")) == nil and (T.freeSlots() > 0 or turtle.getItemSpace(T.findSlot(GROW_CHEST) or 1) > 0) then
        digChestAt(0)
    end
    if containerOn("front") then
        print("The chest it unpacked in is still in the tunnel's first block, with what it couldn't take back.")
    end
    if unpacked > 0 then print(string.format("Unpacked %d blocks at the start.", unpacked)) end
    if not ok then error(err, 0) end
end

-- At the start: the tank filled from the top chest to `need` (over the
-- tank's limit, the rest as fuel items aboard: see fuelUp); with too
-- little there, wait for more (mine.wait), looking every minute, or stop.
-- `upTo`: the way out to that home takes fuel from the homes it passes
-- (see refillStocks), so theirs counts, by the ledger, as far as the fuel
-- it has reaches.
function fuelAtStart(need, why, upTo)
    local told = false
    while true do
        if fuelUp("top", need) then return end
        -- (the SampleWorld sim: at z=10,044 the way out and back was over the tank's 20,000, a full load of valuables
        -- had left no slot for coal on the walk back, and it waited at the start 218 fuel short, with 180,000 in the
        -- homes' chests)
        if upTo and T.totalFuelAvailable() + fuelBehind(upTo, T.totalFuelAvailable()) >= need then
            print(string.format("%s: it needs %d fuel and has %d; the rest from the homes on the way out.", why, need,
                T.totalFuelAvailable()))
            return
        end
        -- (ADR-0034) the depot at the wet front pays for the way back from it, once the turtle is there
        local has = upTo and wetFront(upTo) and ledgerHas(upTo)
        local depot = has and not has.gone and has.fuelWorth or 0
        local out = upTo and T.totalFuelAvailable() + fuelBehind(upTo, T.totalFuelAvailable())
        if depot > 0 and out >= homeAt(upTo).z + T.cfg.fuelMargin + FUEL_WORK and out + depot >= need then
            print(string.format("%s: it needs %d fuel and has %d; the rest from the homes on the way out and the depot at"
                .. " home %d.", why, need, T.totalFuelAvailable(), upTo))
            return
        end
        waitOrStop(string.format("%s: it needs %d fuel and has %d; put fuel in the start's top chest.", why, need,
            T.totalFuelAvailable()), told)
        told = true
    end
end

-- Waiting at the start for supplies: said once (and told to the player,
-- with mine.report), then a minute's wait.  mine.wait off: it stops.
function waitOrStop(msg, told)
    if not waitSupplies then stop(msg) end
    if not told then
        stats.waits = stats.waits + 1
        print(msg .. " Waiting at the start (it looks every minute).")
        tellPlayer("mine is waiting at the start. " .. msg)
    end
    sleep(60)
end

-- The chests at the start's top chest and on board.
function chestsAtStart()
    local n = T.countItem(function(name) return CHEST_ITEMS[name] end)
    for name, c in pairs(chestCounts("top")) do
        if CHEST_ITEMS[name] then n = n + math.max(0, c - (benchAtStart and name == GROW_CHEST and 1 or 0)) end
    end
    return n
end

-- The Geo Scanner and the bucket from the start's top chest, if it has
-- them and none is on board.
function takeKit()
    for name in pairs(chestCounts("top")) do
        if isScanner(name) and T.countItem(isScanner) == 0 then
            T.restockFrom("top", name, 1, { quiet = true, room = 1 })
        end
    end
    if chestCounts("top")[BUCKET] and T.countItem(BUCKET) == 0 then
        T.restockFrom("top", BUCKET, 1, { quiet = true, room = 1 })
    end
end

-- (ADR-0031) The fuel the fuel items in the container on `side` are worth.
function fuelWorthIn(side)
    local n = 0
    for name, c in pairs(chestCounts(side)) do
        if T.fuel[name] then n = n + c * (T.FUEL_VALUE[name] or 0) end
    end
    return n
end

-- Homes whose fuel stock a walk back took (see walkBackCollecting); nil
-- outside a trip to the start.
drained = nil

-- (the SampleWorld sim of 0.70.0: a walk back takes an emptied chest only with three slots free, which a full load
-- never has; 51 chests stood in the tunnel when it waited at the start for one)  Home k's valuables chest is one the
-- way out takes back (takeBack, mine.takeBack): the ledger says it holds nothing but fuel, no more than its stock.
-- Not the working home's (`upTo`) or one past it, the last home's, a stash's or a grown one.
function emptiedChest(k, upTo)
    if not takeBackOn or k >= upTo or k == lastHome or isStash(k) then return false end
    if grown[k] and type(grown[k].val) == "number" then return false end
    local has = ledgerHas(k)
    return has ~= nil and not has.gone and not has.valuables and (not has.supplies or behindWindow(k))
end

-- The valuables chests a haul of every home would free for the way out to home `upTo` to bring (see emptiedChest):
-- those of the homes behind it that are no stash's, not grown, and still there.  None with mine.haul or
-- mine.takeBack off.  (mine.pack) With the valuables carried forward, the homes behind are emptied as it leaves
-- them and a haul changes nothing there, so they count as the ledger has them: not one that holds supplies it
-- couldn't carry on, or fuel over its stock (that stays where it is unless the start has room for it).
function chestsToCome(upTo, counts)
    if not (takeBackOn and haulWhenFull and waitSupplies) then return 0 end
    local asTheyAre = goForward(counts)
    local n = 0
    for k = 1, upTo - 1 do
        local has = ledgerHas(k)
        if k ~= lastHome and not isStash(k) and not (grown[k] and type(grown[k].val) == "number")
                and not (has and has.gone) and not (asTheyAre and has and has.supplies) then
            n = n + 1
        end
    end
    return n
end

-- A wet store the way out to home `upTo` takes back, or looks for (see takeWetStore): `known`, only one it has seen.
function wetBehind(k, upTo, known)
    if not wetLeftBehind(k, upTo) then return false end
    if known then return wet[k] == true end
    return wet[k] ~= false
end

-- The chests the way out to home `upTo` will bring it: the emptied valuables chests and the wet stores behind it.
-- Then how many more homes it will look at for a wet store it hasn't seen.
function chestsBehind(upTo)
    local n, maybe = 0, 0
    for k = 1, upTo - 1 do
        if emptiedChest(k, upTo) then n = n + 1 end
        if wetBehind(k, upTo, true) then n = n + 1 elseif wetBehind(k, upTo) then maybe = maybe + 1 end
    end
    return n, maybe
end

-- On the way back out (from the start, facing along the tunnel), the
-- fuel stock taken from the homes before `upTo` put back, from the fuel
-- it brings from the start's top chest, as far as that goes.  And the
-- chests the tunnel behind can spare taken along, to build homes with:
-- the wet stores the work has left behind, and the valuables chests the
-- hauls have emptied (their fuel stock comes along, not put back).
function refillStocks(upTo, filler, fuelNeed)
    local short = 0
    -- (ADR-0034) out to the wet front: the bulk the stores on the way can spare, to the depot there, in the room the
    -- supplies leave
    local front = not bulkHaul and wetFront(upTo)
    -- (ADR-0035 D7, the owner) the tank topped up at the well with lava nearest the work (nearestWell); the ones nearer
    -- the start are kept for the walks back, drawn on the way out only when it must: the fuel it has (the tank and
    -- aboard) short of the way to the nearest and down it
    local nearest = upTo > 0 and nearestWell(homeAt(upTo).z, homeAt(upTo).z)
    local function drawNearest(z1, z2)
        if not nearest then return end
        if nearest > z1 and nearest < z2 then drawWells(nearest - 1, nearest + 1); return end
        local toIt = (nearest - T.pos.z) + 2 * (X1 + Y0 - shaftsDug[nearest]) + MARGIN0
        if nearest > z2 and T.totalFuelAvailable() < toIt then drawWells(z1, z2) end
    end
    for k = 1, upTo - 1 do
        local h = homeAt(k)
        drawNearest(homeAt(k - 1).z, h.z)
        local tookFuel = fuelOnTheWay(k, fuelNeed)
        -- (filler: bulk blocks wanted for a shell) from each bulk chest it passes, till it has them
        if filler and hasBulkStore(k) and T.countItem(isFiller) < filler then
            alongAxis("z", h.z)
            T.face(h.face)
            if containerOn(h.bulk) then restockSet(h.bulk, FILLER, front and math.huge or filler, front and UNLOAD_ROOM or ROOM) end
        elseif front and hasBulkStore(k) and T.freeSlots() > UNLOAD_ROOM then
            alongAxis("z", h.z)
            if containerOn(h.bulk) then restockSet(h.bulk, FILLER, math.huge, UNLOAD_ROOM) end
        end
        local back, wetOne = emptiedChest(k, upTo), wetBehind(k, upTo)
        if wetOne then
            alongAxis("z", h.z)
            takeWetStore(h, true)                        -- (first: its filler fills the wall behind the other)
        end
        if back then
            alongAxis("z", h.z)
            T.face(h.face)
            back = containerOn("front") and takeBack(h, true)
            if back then borrowed[k] = nil end
        end
        -- (ADR-0031) and every stash, topped up to its STASH_FUEL; and what fuelFromBehind took forward
        if not back and not tookFuel and ((drained and drained[k]) or borrowed[k] or isStash(k)) then
            alongAxis("z", h.z)
            T.face(h.face)
            local stock = stockOf(k) * 80                -- (in fuel: 8 or 64 coal's worth)
            local have = containerOn("front") and fuelWorthIn("front") or stock
            for s = 1, 16 do
                if have >= stock then break end
                local it = turtle.getItemDetail(s)
                local per = it and T.fuel[it.name] and T.FUEL_VALUE[it.name]
                -- (never what the rest of the way out and back needs)
                local spare = fuelNeed and math.floor((T.totalFuelAvailable() - (fuelNeed - h.z)) / (per or 1)) or math.huge
                if per and per > 0 and spare > 0 then
                    turtle.select(s)
                    turtle.drop(math.min(it.count, spare, math.ceil((stock - have) / per)))
                    have = have + (it.count - turtle.getItemCount(s)) * per
                end
            end
            turtle.select(1)
            if containerOn("front") then noteChest(h) end
            if have < stock then short = short + 1 else borrowed[k] = nil end
        end
    end
    if upTo > 0 then drawNearest(homeAt(math.max(0, upTo - 1)).z, homeAt(upTo).z) end
    if short > 0 then
        print(string.format("%d homes are short of their fuel stock (%d each, %d a stash): none left to put back.", short,
            FUEL_STOCK, STASH_FUEL))
    end
    drained = nil
end

-- On the way out from the start: fuel from home k's chest when what the turtle has is short of `need` (the way out and
-- back, from the start) less the way it has come (see fuelAtStart).  A stock it takes from is noted (borrowed), to be
-- put back from the start as fuelFromBehind's are.  True if it took some.
function fuelOnTheWay(k, need)
    local h = homeAt(k)
    if not need or haveFuelFor(need - h.z) then return false end
    local has = ledgerHas(k)
    if has and (has.gone or (has.fuelWorth or 0) == 0) then return false end
    alongAxis("z", h.z)
    T.face(h.face)
    if not containerOn("front") then return false end
    local before = T.totalFuelAvailable()
    fuelUp("front", need - h.z)
    noteChest(h)
    if fuelWorthIn("front") < stockOf(k) * 80 then borrowed[k] = true end
    local took = T.totalFuelAvailable() - before
    if took > 0 then print(string.format("Fuel from home %d on the way out: %d (fuel %d).", k, took, T.totalFuelAvailable())) end
    return took > 0
end

-- (ADR-0031) The fuel the stashes before home `upTo` are short of (by the ledger), in fuel: carried out from the start.
-- And the stocks fuelFromBehind took forward.
function stashShort(upTo)
    local short = 0
    for k = 1, upTo - 1 do
        local has = ledgerHas(k)
        if isStash(k) or (borrowed[k] and not (has and has.gone)) then
            local worth = has and not has.gone and has.fuelWorth or 0
            short = short + math.max(0, stockOf(k) * 80 - worth)
        end
    end
    return short
end

-- None of the bulk blocks a shell wants at the start or in the bulk chests
-- on the way out: back to the start, and waited for in its bottom chest
-- (mine.wait; or the job stops), `want` taken from there, at least a stack.
function fillerAtStart(why, want)
    alongAxis("z", 0)
    T.face(0)
    local enough, told = math.min(want, 64), false
    while true do
        restockSet("bottom", FILLER, want, ROOM)
        if T.countItem(isFiller) >= enough then return end
        waitOrStop(string.format("%s: it needs %d more bulk blocks; put cobblestone (or any bulk block) in the start's"
            .. " bottom chest.", why, enough - T.countItem(isFiller)), told)
        told = true
    end
end

-- At the start, before a finish's trip out to collect: a few bulk blocks from the bottom chest, when it carries none,
-- to fill the wall where the walk back takes a chest out of it (most homes have no bulk chest to take one from:
-- ADR-0029).  (A haul's trips for the rest, from viaStart, go without, as they did: a chest they take out of the wall
-- at a home with no bulk chest leaves its cell open.)
function fillerFromStart()
    if T.countItem(function(n) return FILLER[n] end) > 0 or not containerOn("bottom") then return end
    local counts, best = chestCounts("bottom"), nil
    for _, name in ipairs(tables.sortedKeys(counts)) do
        if FILLER[name] and (not best or counts[name] > counts[best]) then best = name end
    end
    if best then T.restockFrom("bottom", best, math.min(counts[best], 16), { quiet = true, room = 1 }) end
end
-- ...and at the home the walk back starts from, when the start had none: from the home's bulk chest, if it has one.
function fillerFromHome(h)
    if T.countItem(function(n) return FILLER[n] end) > 0 or not containerOn(h.bulk) then return end
    restockSet(h.bulk, FILLER, 16, 1)
end

-- At the start, what the walk back couldn't carry (leftBehind) fetched: out to the furthest home with some and back
-- collecting, the furthest first, at most `trips` (20) of them, and no more once one brings nothing.  `keep`: the fuel
-- each walk back has in the tank at the start (see walkBackCollecting), or a function of the home it goes out to,
-- giving it.  `wait`: without the fuel at the start for a trip it waits there for it (see fuelAtStart); else it says
-- so and fetches no more (what stays is in leftBehind).  "spare" (a haul before a wait for chests, see viaStart): no
-- wait either, the rest is left for the next haul, and no filler taken along as a finish's trips do.  False if the
-- start's chests didn't take a load.
function fetchLeftBehind(keep, wait, trips)
    local left = math.huge
    for _ = 1, trips or 20 do
        local far, now = 0, 0
        for k, n in pairs(leftBehind) do far, now = math.max(far, k), now + n end
        if far == 0 or now >= left then break end
        left = now
        local h = homeAt(far)
        local need = 2 * h.z + T.cfg.fuelMargin + FUEL_WORK
        if wait == true then
            fuelAtStart(need, "To fetch the rest from home " .. far)
        else
            local ok = fuelUp("top", need)
            if not ok and wait == "spare" then
                print(string.format("Not the fuel at the start to fetch the rest from home %d: it stays for the next haul.", far))
                leftBehind = {}
                break
            elseif not ok then
                print(string.format("A trip out to home %d and back takes %d fuel; it has %d: the rest stays in the homes (`mine haul` brings it).",
                    far, need, T.totalFuelAvailable()))
                break
            end
        end
        if not wait then fillerFromStart() end
        print(string.format("Out to home %d (z=%d) for the rest.", far, h.z))
        alongAxis("z", h.z)
        T.face(h.face)
        home = h
        if not wait then fillerFromHome(h) end
        local fuel = keep
        if type(keep) == "function" then fuel = keep(h) end
        if not walkBackCollecting(fuel) then return false end
    end
    return true
end

-- (mine.pack) Before a haul's walk back from the last home, where it comes back to: the torches and the fuel items
-- it carries stay in the home's chest with the supplies, and the Geo Scanner and the bucket, four more slots for
-- the load (they went to the start and came back out; the walk back fills the tank from the chest: see
-- walkBackCollecting).  takeKitHere takes the scanner and the bucket again when it is back.  A haul's rule only: at
-- a finish lightenLoad has the say over what stays, and haulSupplies brings it all home.
function leaveCarried()
    if not (packOn and home.k > 0 and home.k == lastHome and T.at(home) and home.val == "front") then return end
    T.face(home.face)
    if not containerOn("front") then return end
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it and staysHere(it.name) then
            turtle.select(s)
            turtle.drop()
        end
    end
    turtle.select(1)
    noteChest(home)
end

-- (mine.pack) The Geo Scanner and the bucket from the home's chest, when none is on board: a haul left them there
-- (leaveCarried), and it is back; or a run ended at the start meanwhile, and this one has walked out again.
function takeKitHere()
    if not packOn or home.k == 0 or home.val ~= "front" then return end
    local counts = chestCounts(home.val)
    for _, name in ipairs(tables.sortedKeys(counts)) do
        if isScanner(name) and T.countItem(isScanner) == 0 and not isScanner(T.equipped("left") or "")
                and not isScanner(T.equipped("right") or "") then
            T.restockFrom(home.val, name, 1, { quiet = true, room = 1 })
            hasScanner = hasScanner or T.countItem(isScanner) > 0
        end
    end
    if counts[BUCKET] and T.countItem(BUCKET) == 0 and T.countItem(LAVA_BUCKET) == 0 then
        T.restockFrom(home.val, BUCKET, 1, { quiet = true, room = 1 })
    end
end

-- From the home it works from, back to the start hauling every home's
-- valuables there (as many trips as it takes, the emptied grown chests
-- picked up on the way), then, once the start has what it needs
-- (need.chests more chests, need.fuel fuel to work with on top of the
-- way there and back; it waits for them, see waitOrStop), straight back
-- out to that home with what the start's top chest holds for it (chests,
-- fuel, torches, wood), and on.  On the way out it takes along the chests
-- the tunnel behind can spare (see refillStocks), so for chests it waits
-- only when those, the start's and what the wood at the home will make
-- (need.craft) are still too few.  Starts and ends at the home.
function viaStart(why, need)
    need = need or {}
    -- (need.all: every home emptied, as many trips as it takes; else one
    -- load, the rest left for the next haul.  need.spare: those further
    -- trips only on the fuel there is: none is waited for.  need.working:
    -- the home it works from, when it's at one behind it already: see
    -- fuelFromBehind)
    local working = need.working or home
    local was = { inTrip = inTrip, lowFuel = T.cfg.lowFuel, fuelTrip = T.fuelTrip }
    inTrip, T.fuelTrip = true, nil
    T.cfg.lowFuel = 1                       -- (the tank keeps enough to get back; each trip out is checked first)
    print(why .. ": back to the start with the valuables.")
    local full = "The chests at the start are full: no room for what it brings back."
    local outAndBack = 2 * working.z + T.cfg.fuelMargin + (need.fuel or FUEL_WORK)
    drained = {}
    wetFrom = working.k
    leaveCarried()
    if not walkBackCollecting(outAndBack, need.whole) then stop(full) end
    if need.whole then leftBehind = {} end      -- (what is left of each kind waits for the rest of its stack)
    if not need.all and next(leftBehind) then
        local n = 0
        for _ in pairs(leftBehind) do n = n + 1 end
        print(string.format("No room on board for all of it: %d homes' valuables stay in their homes for the next haul.", n))
        leftBehind = {}
    end
    -- (what didn't fit on board: more trips)
    if not fetchLeftBehind(outAndBack, not need.spare or "spare") then stop(full) end
    stats.hauls = stats.hauls + 1
    local told = false
    -- (the chests the way out brings and the wood at the home makes count; a second time round they haven't come to
    -- enough, and only the start's do)
    local behind, maybe = chestsBehind(working.k)
    local coming = need.chests and need.craft and (behind + need.craft) or 0
    -- (the sim of the owner's world: it waited for the owner one chest short, with the chest it keeps at the start
    -- to unpack at in the top chest)  Short of chests, that one builds the home; the next load brings another.
    if need.chests and benchAtStart and chestsAtStart() + coming < need.chests then benchAtStart = false end
    while need.chests and chestsAtStart() + coming < need.chests do
        waitOrStop(string.format("%s: it needs %d more chests; put them in the start's top chest.", why,
            need.chests - chestsAtStart() - coming), told)
        told = true
    end
    if need.chests and need.craft and chestsAtStart() < need.chests then
        print(string.format("Chests for the next home from the tunnel behind (%d to take back) and the wood at home %d (for %d).",
            behind, working.k, need.craft))
    end
    fuelAtStart(outAndBack, why, working.k)
    home = homeAt(0)
    -- (mine.pack) less what the tunnel holds for that work already, by the ledger (see fuelAhead); and what the tank
    -- couldn't hold of the way out and back
    -- (ADR-0034) and what the depot at the wet front is short of: left there with the rest (leaveSupplies)
    takeSupplies(ROOM + 2, function()
        return math.max(0, fuelToCarry(working) - (packOn and fuelAhead(working.k) or 0)) + stashShort(working.k)
            + math.max(0, outAndBack - turtle.getFuelLevel()) + depotShort(working)
    end)
    takeKit()
    -- a few bulk blocks along, to fill the wall where a chest comes out (the walk back left its own at the homes)
    if behind + maybe > 0 and T.countItem(function(n) return FILLER[n] end) == 0 then
        restockSet(home.bulk, FILLER, 16, 1)
    end
    if need.filler then restockSet("bottom", FILLER, fillerLoad(need.filler, working.k), ROOM) end
    print(string.format("Back out to home %d (z=%d).", working.k, working.z))
    local chestsWere = T.countItem(function(n) return CHEST_ITEMS[n] end)
    refillStocks(working.k, need.filler, outAndBack)
    local brought = T.countItem(function(n) return CHEST_ITEMS[n] end) - chestsWere
    if brought > 0 then print(string.format("Took %d chests back from the homes behind on the way out.", brought)) end
    if need.filler and T.countItem(isFiller) < math.min(need.filler, 64) then
        fillerAtStart(why, need.filler)
        fuelAtStart(outAndBack, why, working.k)
        for k = 1, working.k - 1 do fuelOnTheWay(k, outAndBack) end
    end
    wetFrom = nil
    alongAxis("z", working.z)
    T.face(working.face)
    home = working
    leaveSupplies()
    T.cfg.lowFuel, T.fuelTrip, inTrip = was.lowFuel, was.fuelTrip, was.inTrip
    refuel()
    restockKit()
    stockDepot()
end

-- (ADR-0034) Back out at the wet front from the start: the filler brought out over the turtle's keep in the depot's
-- bulk chest (what doesn't fit stays aboard), and what the depot holds said.  The turtle is at its home, facing the
-- valuables chest.
function stockDepot()
    if not wetFront(home.k) then return end
    T.face(home.face)
    if containerOn(home.bulk) or wetStore() then
        local kept = 0
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and FILLER[it.name] then
                local keep = math.min(it.count, math.max(0, fillerKeep - kept))
                kept = kept + keep
                if it.count > keep then
                    turtle.select(s)
                    dropSide(home.bulk, it.count - keep)
                end
            end
        end
        turtle.select(1)
    end
    local bulk = 0
    for name, n in pairs(chestCounts(home.bulk)) do
        if FILLER[name] then bulk = bulk + n end
    end
    print(string.format("The depot at home %d (the wet front): %d fuel, %d bulk blocks in its chests.", home.k,
        fuelWorthIn("front"), bulk))
end

-- The supplies in the last home (chests, fuel, torches, wood, the crafting
-- table) back to the start, as many trips as it takes: at the end of a
-- tunnel that's finished, and `mine haul --supplies`.  The fuel stock
-- each home keeps stays.  Starts and ends at the start.  `collecting` (the
-- end of a finished tunnel): each walk back collects valuables in the room
-- the supplies leave (see walkBackCollecting; leftBehind is what stays).
-- False if the start's chests didn't take a load.
function haulSupplies(collecting)
    if lastHome == 0 then return end
    local last = homeAt(lastHome)
    for _ = 1, 10 do
        local need = 2 * last.z + T.cfg.fuelMargin + FUEL_WORK
        if not fuelUp("top", need) then
            print(string.format("Not enough fuel to fetch the supplies from home %d; they stay there.", last.k))
            return
        end
        if collecting then fillerFromStart() end
        print(string.format("Out to home %d (z=%d) for the supplies.", last.k, last.z))
        alongAxis("z", last.z)
        T.face(last.face)
        home = last
        local took, more = 0, false
        if collecting then fillerFromHome(last) end
        -- (mine.pack; the sim of the owner's world with a kit of 640 chests: the supplies filled every slot, so on
        -- the walk back no fuel could come out of a chest (a slot is what it comes through), the start had none, and
        -- the rest of the supplies, 79 torches and 1,900 valuables stayed in a tunnel that held 10,000 coal)  The
        -- tank filled here first, for this walk back and the trip out again that the rest may take.
        if packOn and collecting and containerOn("front") then
            T.refuelFrom("front", last.z + T.cfg.fuelMargin + need)
        end
        if containerOn("front") then
            took, more = takeSupplies(0)
            if not more then pickUpGrown(last) end
        end
        if collecting then
            if not walkBackCollecting((more and took > 0) and need or finishKeep(last)) then return false end
        else
            alongAxis("z", 0)
            T.face(0)
            home = homeAt(0)
            unload("everything")
        end
        if not more then
            print("The supplies are at the start.")
            return
        end
        if took == 0 then
            print(string.format("No room to carry the rest of the supplies; they stay in home %d.", last.k))
            return
        end
    end
end

-- (By the ledger) the stacks of valuables in the homes' chests; unknown (the ledger off, a home unread): a great many.
function stacksInHomes()
    if not useLedger then return math.huge end
    local total = {}
    for k = 1, lastHome do
        local e = ledger[k]
        if e == nil then return math.huge end
        if e ~= "gone" then
            for name, n in pairs(e) do
                if not isSupply(name) and not isBulk({ name = name }) then total[name] = (total[name] or 0) + n end
            end
        end
    end
    local stacks = 0
    for _, n in pairs(total) do stacks = stacks + math.ceil(n / 64) end
    return stacks
end

-- The fuel a walk back from home h has in the tank at the start, when the homes hold more than this load (for a trip
-- out for the rest and back: taken from the homes' chests on the way, as a haul's is); nil when this load is the last.
LOAD_SLOTS = 12      -- (about what a load has room for, beside the scanner, the bucket and a stack of filler)
function finishKeep(h)
    if stacksInHomes() <= LOAD_SLOTS then return nil end
    return 2 * h.z + T.cfg.fuelMargin + FUEL_WORK
end

-- (the SampleWorld sim of 0.70.0: a finished 400-block tunnel brought one load home, with 6 slots free for it, and
-- left 11,177 of its 12,658 valuables in the homes)  At the last home, before the walk back of a finished tunnel:
-- the supplies it carries (torches, fuel: haulSupplies comes for them) go in the home's chest, the tank filled for
-- the walk and the trip out for the supplies first, and the bulk over a stack of filler in the bulk chest (thrown
-- away where there's none), so the load has the room.  The turtle is at the home.  The fuel to have at the start.
function lightenLoad()
    local keep = 2 * home.z + T.cfg.fuelMargin + FUEL_WORK
    if home.k == 0 then return keep end
    T.face(home.face)
    if not containerOn("front") then return keep end
    leaveSupplies()
    fuelUp("front", home.z + T.cfg.fuelMargin + keep)
    local kept = 0
    for s = 1, 16 do
        local it = turtle.getItemDetail(s, true)
        if it and isBulk(it) then
            local stay = 0
            if FILLER[it.name] then
                stay = math.min(it.count, FILLER_KEEP - kept)
                kept = kept + stay
            end
            if it.count > stay and containerOn(home.bulk) then
                turtle.select(s)
                dropSide(home.bulk, it.count - stay)
            end
            if turtle.getItemCount(s) > stay then throwAway(s, turtle.getItemCount(s) - stay) end
        end
    end
    turtle.select(1)
    T.tidyInventory()
    noteChest(home)
    return keep
end

-- The job is over (`finished`: the tunnel is dug to its end; else it stopped, and `why`): back to the start with the
-- valuables, the most valuable first.  With mine.haul, in as many loads as it takes: a finished tunnel's supplies
-- come home next (stopped, they stay for --resume), with valuables in the room they leave, so the start's top chest
-- has their fuel; then trips out again for what's still in the homes (fetchLeftBehind), while there's fuel for them
-- (the homes', then the start's top chest: it doesn't wait for more).  A stop over a missing chest walks back once,
-- and so does one an error made (`crashed`): the homes' fuel isn't spent on trips after something went wrong.
function returnToStart(finished, why, crashed)
    inTrip, T.fuelTrip, bound = true, nil, nil
    T.cfg.lowFuel = 1                       -- the tank was kept for this
    for i = #trail, 1, -1 do retreat(trail[i]) end
    trail = {}
    tunnelHome()
    local function atStart() return T.pos.x == 0 and T.pos.y == 0 and T.pos.z == 0 end
    local allLoads = haulWhenFull and not crashed
        and not (why and (text.contains(why, "missing") or text.contains(why, "isn't there")))
    if not allLoads then
        walkBackCollecting()
        if finished and atStart() then haulSupplies() end
        return
    end
    local keep = finishKeep(home)
    if finished and T.at(home) then keep = lightenLoad() end
    local ok = walkBackCollecting(keep)
    if finished and atStart() then ok = haulSupplies(true) ~= false and ok end
    if ok and atStart() then fetchLeftBehind(finishKeep, false, 200) end
end

-- `mine haul`: shuttle the valuables in the homes back to the start,
-- walking out to the last home and back collecting, as many trips as it
-- takes (the most valuable come first), refuelling at the start.
-- Supplies stay where they are, for `mine --resume`.
function haul()
    inTrip, T.fuelTrip = true, nil
    T.cfg.lowFuel = 1                       -- each trip's fuel is checked first
    local last = homeAt(lastHome)
    for _ = 1, 20 do
        if home.k == 0 then
            local need = 2 * last.z + T.cfg.fuelMargin + FUEL_WORK
            if not fuelUp("top", need) then
                print(string.format("A trip out to home %d and back takes %d fuel; it has %d. Put fuel in the top chest.",
                    last.k, need, T.totalFuelAvailable()))
                return
            end
            print(string.format("Out to home %d (z=%d).", last.k, last.z))
            alongAxis("z", 1); alongAxis("z", last.z)
            T.face(last.face)
            home = last
        end
        if not walkBackCollecting() then return end
        if next(leftBehind) == nil then
            print("All the valuables are at the start.")
            return
        end
    end
end

--------------------------------------------------------------------------
-- Gathering (ADR-0028, ADR-0029): back to the mineshafts it passed (wood
-- or rails seen), for wood for chests: it walks their corridors along the
-- tops, digging the wood it sees; with a Geo Scanner, a scan or two after
-- that, for wood the walk couldn't see.
--------------------------------------------------------------------------
GATHER_SPOTS = 3     -- finds one gather goes to at most
GATHER_FUEL = 400    -- fuel it spends at one find, from the tunnel and back to it
GATHER_RADIUS = 24   -- how far from the find it goes
GATHER_SCANS = 2     -- scans at one find, with a Geo Scanner, after the walk (ADR-0029 D3)

-- Wood blocks on board (logs and planks), to count what a gather got.
function woodOnBoard() return T.countItem(isWoodBlock) end

-- The segments to gather from, the nearest the working home first: wood
-- or a rail found there, the signs of a mineshaft (ADR-0029 D2: an
-- opening alone is a cave as often as not), not done.
function gatherSpots()
    local list = {}
    for s, e in pairs(finds) do
        if not e.done and ((e.wood or 0) + (e.rail or 0)) > 0 then
            list[#list + 1] = s
        end
    end
    local function far(s) return math.abs((s + 0.5) * SPACING - home.z) end
    table.sort(list, function(a, b)
        if far(a) ~= far(b) then return far(a) < far(b) end
        return a < b
    end)
    return list
end

-- The find in a segment to go out to: wood, then a rail; the nearest the
-- tunnel first.
function gatherCell(e)
    local best, bestRank
    for _, c in ipairs(e.cells) do
        local rank = ({ wood = 0, rail = 1 })[c.kind]
        if rank and (not best or rank < bestRank or (rank == bestRank and outside(c) < outside(best))) then
            best, bestRank = c, rank
        end
    end
    return best
end

-- The walk: from where it is, through open cells (and the wood it digs,
-- and a rail or cobweb in the way), looking round each, digging the wood
-- it sees, within GATHER_RADIUS of `origin`, till over() says stop; then
-- back to where it began.  (ADR-0029, the owner) Up first and down last,
-- so it goes along the tops of a mineshaft's corridors, where the planks
-- are.
function gatherWalking(origin, over)
    local seen, base = { [key(origin)] = true, [key(T.pos)] = true }, #trail
    while not over() do
        local step
        local order = { "up", "down", 0, 1, 2, 3 }
        local function rank(d)
            if d == "up" then return -1 end
            if d == "down" then return 9 end
            return turnsTo(d)
        end
        table.sort(order, function(a, b)
            local ta, tb = rank(a), rank(b)
            if ta ~= tb then return ta < tb end
            return tostring(a) < tostring(b)
        end)
        -- wood first: a wood block beside it is dug before an open cell is walked into
        local open
        for _, e in ipairs(order) do
            local m = neighbour(e)
            local km = key(m)
            if not seen[km] then
                seen[km] = true
                if not (inBox(m) or m.z < 1 or dist(m, origin) > GATHER_RADIUS or T.guarded(m.x, m.y, m.z)) then
                    local ok, data = look(e)
                    if ok then noteFind(m, data.name) end
                    if ok and isWoodBlock(data.name) then step = e; break end
                    if not open and (not ok or (soft(data) and not FLUID[data.name] and not waterIn(data))) then
                        open = e
                    end
                end
            end
        end
        step = step or open
        if step and go(step) then
            trail[#trail + 1] = step
        elseif not step then
            if #trail <= base then break end
            local d = trail[#trail]
            retreat(d)
            trail[#trail] = nil
        end
    end
    while #trail > base do
        local d = trail[#trail]
        retreat(d)
        trail[#trail] = nil
    end
end

-- A scan from here, as cells of the tunnel's frame with name and tags;
-- nil if there's none (no scanner, or it can't be lined up).
function scanCells()
    local blocks = scanBlocks()
    if blocks then blocks = relative(blocks) end
    if not blocks then return nil end
    local toCell
    if blocks[1] and blocks[1].f and blocks[1].r and blocks[1].u then
        local ahead, right = DELTA[T.dir], DELTA[(T.dir + 1) % 4]
        toCell = function(e)
            return { x = T.pos.x + e.f * ahead[1] + e.r * right[1], y = T.pos.y + e.u,
                     z = T.pos.z + e.f * ahead[3] + e.r * right[3] }
        end
    elseif facing then
        toCell = function(e) return toTunnel(facing, e) end
    else
        return nil
    end
    mapScan(blocks)
    local out = {}
    for _, e in ipairs(blocks) do
        local p = toCell(e)
        if not T.at(p) then
            p.name, p.tags = e.name, tagSet(e.tags)
            out[#out + 1] = p
        end
    end
    return out
end

-- (ADR-0029, the owner) With a Geo Scanner, once the walk has taken all
-- the wood it could find: a scan, out to the nearest wood it shows within
-- GATHER_RADIUS of `origin` (tunnelling if it must), and the walk again
-- from there; GATHER_SCANS scans at most (D3).  Then back to where it
-- began.  (ADR-0028's gather scanned first, and took rails, coal and ore
-- too; the walk is cheaper, and the scans only map what it can't see.)
function gatherScanned(origin, over)
    local base = #trail
    for _ = 1, GATHER_SCANS do
        if over() then break end
        local cells = scanCells()
        if not cells then break end
        local best
        for _, c in ipairs(cells) do
            if isWoodBlock(c.name) and not inBox(c) and c.z >= 1 and dist(c, origin) <= GATHER_RADIUS
                    and not T.guarded(c.x, c.y, c.z) then
                local dc, db = dist(T.pos, c), best and dist(T.pos, best)
                if not best or dc < db or (dc == db and key(c) < key(best)) then best = c end
            end
        end
        if not best then break end
        for _ = 1, 3 * GATHER_RADIUS do
            if over() or dist(T.pos, best) <= 1 then break end
            local d = stepToward(best)
            local ok, data = look(d)
            if ok and (FLUID[data.name] or waterIn(data) or protected(data.name)) then break end
            if not go(d) then break end
            trail[#trail + 1] = d
        end
        if dist(T.pos, best) > 1 then break end
        gatherWalking(origin, over)                -- (it digs the wood beside it, and walks on from there)
    end
    while #trail > base do
        local d = trail[#trail]
        retreat(d)
        trail[#trail] = nil
    end
end

-- From the working home out to the find at c, gathering round it, and back
-- to the home.  The turtle starts and ends at the home.
function gatherAt(c)
    local entry = { x = math.max(X0, math.min(X1, c.x)), y = math.max(Y0, math.min(Y1, c.y)), z = math.max(1, c.z) }
    alongAxis("x", 0); alongAxis("y", 0)
    alongAxis("z", entry.z)
    alongAxis("x", entry.x); alongAxis("y", entry.y)
    local base, startFuel = #trail, turtle.getFuelLevel()
    -- (the SampleWorld bench, 2026-12-04: the shafts to bedrock note wood in mineshafts 90 blocks below the tunnel;
    -- out 3 * GATHER_RADIUS at most, the gathers stopped at y -72 with none, three in a row, and the lean run waited at
    -- the start out of chests)  Out as far as the find is, and GATHER_FUEL to spend there on top of the way; a near
    -- find keeps the old 3 * GATHER_RADIUS steps to get round what's in the way.
    local reach = dist(T.pos, c)
    local function over()
        if T.freeSlots() <= ROOM then return true end
        if startFuel ~= "unlimited" and startFuel - turtle.getFuelLevel() + (#trail - base) >= GATHER_FUEL + 2 * reach then
            return true
        end
        updateWoodNeed(false)
        return woodNeed <= 0
    end
    -- out to the find, through what's in the way (not a fluid, nor what it never digs)
    for _ = 1, math.max(3 * GATHER_RADIUS, reach + GATHER_RADIUS) do
        if T.at(c) or over() then break end
        local d = stepToward(c)
        local ok, data = look(d)
        if ok and (FLUID[data.name] or waterIn(data) or protected(data.name)) then break end
        if not go(d) then break end
        trail[#trail + 1] = d
    end
    if T.at(c) and not over() then
        gatherWalking(c, over)
        if hasScanner and not over() then gatherScanned(c, over) end
    end
    while #trail > base do
        local d = trail[#trail]
        retreat(d)
        trail[#trail] = nil
    end
    if not tunnelHome() then stop("Couldn't get back to home " .. home.k .. " from " .. T.posString()) end
end

-- Gather from the finds, from the working home (it starts and ends there):
-- the wood (and what else it took) goes in the home's chest.  Only with a
-- crafting table at hand and wood wanted.  True if it brought any wood.
function gather(why)
    if home.val == "front" then T.face(home.face) end
    updateWoodNeed(true)
    if woodNeed <= 0 then return false end
    local spots = gatherSpots()
    if #spots == 0 then return false end
    print(why .. ": gathering wood from where it found some.")
    local wasTrip = inTrip
    inTrip = true
    local got = 0
    for i = 1, math.min(GATHER_SPOTS, #spots) do
        local e = finds[spots[i]]
        local c = gatherCell(e)
        if c then
            -- (the dive bench, 2026-12-04: "Not enough fuel to gather" at the wet front's depot, 17,108 aboard and 44,800
            -- in the chest beside it; it went to the start and waited there a chest short)  The home's fuel first.
            local want = 2 * math.abs(c.z - home.z) + GATHER_FUEL
            if home.val == "front" then T.face(home.face) end
            if containerOn(home.val) then fuelUp(home.val, home.z + T.cfg.fuelMargin + want) end
            if not fuelToGoOn(want) then
                print("Not enough fuel to gather any further.")
                break
            end
            print(string.format("Gathering round z=%d (%d wood, %d rails, %d openings seen there).", c.z, e.wood or 0,
                e.rail or 0, e.open or 0))
            local before = woodOnBoard()
            gatherAt(c)
            got = got + math.max(0, woodOnBoard() - before)
            e.done = true
            saveFinds()
            unload()
            updateWoodNeed(true)
            if woodNeed <= 0 then break end
        end
    end
    inTrip = wasTrip
    stats.gathered = stats.gathered + got
    print(string.format("Gathered %d blocks of wood.", got))
    return got > 0
end

--------------------------------------------------------------------------
-- Main
--------------------------------------------------------------------------
function useJob(job)
    WIDTH, HEIGHT, LENGTH, SPACING = job.width, job.height, job.length, job.spacing
    setBox()
    blocked = loadBlocked()
    loadWater()
    ledger = loadLedger()
    loadSpurs()
    finds = loadFinds()
end

-- `mine reset` trusts the saved position but checks the heading first:
-- it looks all round (turning on the spot is safe whichever way it
-- really faces) and keeps the way round that fits what it knows of the
-- tunnel here: the finished segments are dug (air), the walls solid.
-- Returns the heading, or nil if it can't tell (it then keeps the saved
-- one; the dig limit catches it if that's wrong).
function checkHeading(dugTo)
    local solid = {}
    for a, seen in pairs(T.lookAround()) do      -- a quarter turns right of the way it faces
        solid[a] = seen and not FLUID[seen.name]
    end
    local function expect(t)
        local v = DELTA[t]
        local n = { x = T.pos.x + v[1], y = T.pos.y, z = T.pos.z + v[3] }
        if n.z < 1 then return nil end
        if inBox(n) then return n.z <= dugTo and "air" or nil end
        return "solid"
    end
    local score, best = {}, nil
    for h = 0, 3 do                        -- if it really faces tunnel direction h
        local strong, weak = 0, 0
        for a = 0, 3 do
            local e = expect((h + a) % 4)
            if e == "air" and solid[a] then strong = strong + 1 end
            if e == "solid" and not solid[a] then weak = weak + 1 end   -- a cave, a vein
        end
        score[h] = strong * 10 + weak
        if not best or score[h] < score[best] then best = h end
    end
    for h = 0, 3 do
        if h ~= best and score[h] == score[best] then return nil end
    end
    if score[best] >= 10 then return nil end
    return best
end

-- `mine where`: where the turtle is along the tunnel, from the saved job
-- and position (nothing moves: safe while mine runs): the last home it
-- passed (behind it, or the one it's at), and the next.
function where()
    local job, p = loadJob(), T.loadPos()
    if not job then print("No saved job: there's no tunnel to be in."); return end
    useJob(job)
    local built = job.homes
    local away = false          -- (between homes: --resume wants it at one, `mine reset` first)
    if not p then
        print("No saved position: it hasn't moved since its last job.")
    elseif p.z <= 0 then
        away = not (p.z == 0 and p.x == 0 and p.y == 0)
        print(not away and "At the start (home 0)." or
            string.format("At the start end, x=%d y=%d z=%d.", p.x, p.y, p.z))
    else
        local k = math.min(math.floor(p.z / SPACING), built)
        local at = p.z == k * SPACING and p.x == 0 and p.y == 0
        away = not at
        if at then
            print(string.format("At home %d (z=%d).", k, p.z))
        else
            print(string.format("At z=%d (x=%d, y=%d).", p.z, p.x, p.y))
            print(string.format("Last home: %d (z=%d), %d blocks back%s.", k, k * SPACING, p.z - k * SPACING,
                k == built and ", the furthest built" or ""))
        end
        if k < built then
            print(string.format("Next home: %d (z=%d), %d blocks on.", k + 1, (k + 1) * SPACING, (k + 1) * SPACING - p.z))
        end
        if k > 0 and not at then
            print(string.format("`mine reset --home %d` takes it back to home %d.", k, k))
        end
    end
    local carryOn = away and "`mine reset`, then `mine --resume`, carries on" or "`mine --resume` carries on"
    local state = job.state == "done" and "finished" or job.state == "stopped" and ("stopped itself (" .. carryOn .. ")")
        or ("under way, or stopped part way (" .. carryOn .. ")")
    print(string.format("The tunnel: %dx%d, %s, homes every %d blocks, %d built (the furthest at z=%d; `mine reset` goes there); %s.",
        math.abs(WIDTH), math.abs(HEIGHT), job.length and (job.length .. " long") or "no end", SPACING, built,
        built * SPACING, state))
    print("Fuel: " .. tostring(turtle.getFuelLevel()) .. ".")
    -- (ADR-0028) what each home's valuables chest held when it was last read
    local lines = {}
    for k = 1, built do
        local e = ledger[k]
        if e == "gone" then lines[#lines + 1] = string.format("  home %d: chest taken back", k)
        elseif e then
            local parts = {}
            for _, name in ipairs(tables.sortedKeys(e)) do
                parts[#parts + 1] = e[name] .. " " .. text.replace(name, "minecraft:", "")
            end
            lines[#lines + 1] = string.format("  home %d: %s", k, #parts > 0 and table.concat(parts, ", ") or "empty")
        end
    end
    if #lines > 0 then
        print("The homes' valuables chests, as last read:")
        for _, line in ipairs(lines) do print(line) end
    end
    local f = 0
    for _, s in pairs(finds) do if not s.done and (s.wood or 0) > 0 then f = f + 1 end end
    if f > 0 then print(string.format("Wood found and not gathered yet in %d segments (`mine gather`).", f)) end
end

-- Home h's chests where the turtle is (it faces the home's way first).
function chestsAt(h)
    T.face(h.face)
    if h.k == 0 then return containerOn("top") and containerOn("bottom") end
    return (containerOn("front") or ledgerGone(h.k)) and bulkOk(h)
end

-- Not at home h's chests where it thinks it is: a block off each way
-- (through open cells only, nothing dug), looking for them.  Found, the
-- position is put right (and saved): true.  Not found, it's back where it
-- began: false.
function homeNearby(h)
    for _, d in ipairs({ 2, 0, 1, 3, "up", "down" }) do
        local ok = look(d)
        if not ok and T.moveDir(d) then
            if chestsAt(h) then
                print(string.format("The chests are a block off from where it thought: its position is put right"
                    .. " (it went down before saving a move)."))
                T.pos.x, T.pos.y, T.pos.z = h.x, h.y, h.z
                T.savePos()
                return true
            end
            T.moveDir(OPP[d])
            T.face(h.face)
        end
    end
    return false
end

-- (mine.pack) The computer going down in the middle of a craft (a chunk unloading, the server stopping: nothing is
-- tidied up, as a Ctrl+T's is) leaves the chest it worked at standing, with the inventory in it: over the home
-- (benchUp), or in the tunnel's first block at the start (unpackAtStart).  In the craft itself, the crafting table
-- is on and the pickaxe in the chest it crafted from: the home's, or that chest at the start.  `mine reset` and
-- `mine --resume` put it right first.  The turtle hasn't moved since: it is at the home facing its chest, or at the
-- start facing along the tunnel.  The pickaxe comes back and goes on in the table's place; what the work chest
-- holds comes back aboard (what there's no room for goes into the home's chest, or the start's top chest); and the
-- work chest is dug and kept.
function recoverBench()
    local job, saved = loadJob(), T.loadPos()
    if not (job and saved and not job.stale and job.homes > 0 and saved.x == 0 and saved.y == 0) then return end
    local k = saved.z / job.spacing
    local bench, other                     -- the sides of the work chest, and of the chest that is there always
    if saved.z == 0 and saved.dir == 0 then
        bench, other = "front", "top"
    elseif job.height > 1 and saved.z > 0 and k == math.floor(k) and k <= job.homes
            and saved.dir == (job.width > 0 and 3 or 1) then
        bench, other = "top", "front"
    end
    if not bench then return end
    T.pos.x, T.pos.y, T.pos.z, T.dir = saved.x, saved.y, saved.z, saved.dir
    local function pickaxeIn(side)
        for _, name in ipairs(tables.sortedKeys(chestCounts(side))) do
            if text.endsWith(name, "_pickaxe") then return name end
        end
    end
    -- room aboard for one more stack: what isn't the turtle's own into the chest that is there always
    local function makeRoom()
        if T.freeSlots() > 0 or not containerOn(other) then return end
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and not (T.isTool(it.name) or isUpgrade(it.name) or isScanner(it.name) or it.name == BUCKET
                    or it.name == CRAFTING_TABLE) then
                turtle.select(s)
                dropSide(other)
            end
        end
        turtle.select(1)
    end
    local did = false
    -- the pickaxe: in the chest the craft worked from (the home's; at the start, the work chest)
    if not T.findTool("_pickaxe") then
        for _, side in ipairs(bench == "top" and { "front", "top" } or { "front" }) do
            local name = containerOn(side) and pickaxeIn(side)
            if name then
                makeRoom()
                T.restockFrom(side, name, 1, { quiet = true, room = 0 })
                break
            end
        end
    end
    local pick = T.findTool("_pickaxe")
    if not pick then return end            -- (main says what it needs)
    for _, side in ipairs({ "left", "right" }) do
        local slot = T.findSlot(pick)
        if slot and T.equipped(side) == CRAFTING_TABLE then
            turtle.select(slot)
            if side == "left" then turtle.equipLeft() else turtle.equipRight() end
            did = true
        end
    end
    turtle.select(1)
    if containerOn(bench) then
        did = true
        T.withTool(pick, function()
            local suck = bench == "top" and turtle.suckUp or turtle.suck
            for _ = 1, 100 do
                if next(chestCounts(bench)) == nil then break end
                makeRoom()
                if T.freeSlots() == 0 or not suck() then break end
            end
            turtle.select(1)
            if next(chestCounts(bench)) == nil then
                makeRoom()
                digChestAt(bench == "top" and "up" or 0)
            end
        end)
    end
    if not did then return end
    if containerOn(bench) then
        print("It went down in the middle of a craft: the chest it worked at is still there, with what it couldn't take back (no room).")
    else
        print("It went down in the middle of a craft: the pickaxe is back on, and what the chest it worked at held is back aboard.")
    end
end

function main()
loadPacks()            -- (what packs is the world's, not the job's: kept from tunnel to tunnel, and for `mine haul`)
if doWhere then where(); return end
if doReset and forceHere then T.setHomeHere(); return end
if doReset or resume then recoverBench() end
pickaxe = T.findTool("_pickaxe")      -- one equipped, else one in the inventory
if not pickaxe then print("Needs a pickaxe, equipped or in the inventory."); return end
job = loadJob()

-- a tunnel saved before a re-zero is in the old frame: going back along it or digging on would be in the wrong
-- place, so it is marked stale and left (a fresh tunnel replaces it)
if job and job.stale and (doReset or doHaul or doGather or resume) then
    print("The saved tunnel can't be carried on: " .. job.stale .. ".")
    if job.state ~= "stale" then
        job.state = "stale"
        T.saveMineJob(job)
        print("It is marked stale; `mine --new` starts a fresh tunnel.")
    end
    return
end

if doReset then
    if not job then print("No saved job; nothing to go back along."); return end
    useJob(job)
    home = homeAt(0)
    segEnd = LENGTH
    local saved, note, far = T.checkedPos()        -- (checked against GPS where there is GPS: ADR-0018)
    if note then print(note) end
    if far then print("Not heading back from there."); return end
    if not saved then print("No saved position; the turtle hasn't moved since its last job."); return end
    T.pos.x, T.pos.y, T.pos.z, T.dir = saved.x, saved.y, saved.z, saved.dir
    -- where to: the last home it built, the one asked for (--home N), or
    -- the start (asked for, no homes yet, it's at the start already, or the
    -- tunnel is finished: there's nothing to resume from a home)
    local target = homeAt(job.homes)
    if homeArg then
        if homeArg ~= math.floor(homeArg) or homeArg < 0 or homeArg > job.homes then
            print(string.format("There's no home %s: they go from 0 (the start) to %d.", tostring(homeArg), job.homes))
            return
        end
        target = homeAt(homeArg)
    elseif toStart or saved.z <= 0 or job.state == "done" then target = homeAt(0) end
    if T.at(target) then
        T.face(target.face)
        print(target.k == 0 and "At the start already." or ("At home " .. target.k .. " already."))
        return
    end
    print(string.format("Last position %s facing %d. Heading back to %s.", T.posString(), T.dir,
        target.k == 0 and "the start" or string.format("home %d (z=%d)", target.k, target.z)))
    inTrip = true                       -- no trips: just get back
    local h = checkHeading(job.homes * SPACING)
    if h and h ~= T.dir then
        print(string.format("It really faces %d, not %d (the tunnel says so): going by that.", h, T.dir))
        T.setDir(h)
    end
    -- the way back digs at most out of a vein and across the segment it
    -- was in; much more than that and its position or heading is wrong
    digLimit = outside(T.pos) + (X1 - X0) + (Y1 - Y0) + 8
    local ok, err = pcall(T.withTool, pickaxe, function()
        -- out of a vein first: straight back to the nearest tunnel block
        if not inBox(T.pos) and T.pos.z >= 1 then
            alongAxis("y", math.max(Y0, math.min(Y1, T.pos.y)))
            alongAxis("x", math.max(X0, math.min(X1, T.pos.x)))
            alongAxis("z", math.max(1, math.min(LENGTH, T.pos.z)))
        end
        alongAxis("x", 0); alongAxis("y", 0); alongAxis("z", target.z)
        if not T.at(target) then goRound(target) end
        T.face(target.face)
    end)
    digLimit = nil
    -- there means its chests are there
    local there = ok and T.pos.x == 0 and T.pos.y == 0 and T.pos.z == target.z and chestsAt(target)
    -- the computer going down right after a move, before it was saved (a
    -- chunk unloading), leaves the saved position a block behind: the
    -- chests are then a block off, the way of that move
    if ok and not there and T.pos.x == 0 and T.pos.y == 0 and T.pos.z == target.z then
        there = homeNearby(target)
    end
    if not ok or not there then
        if not ok and (type(err) ~= "table" or not err.lost) then error(err, 0) end
        print(not ok and "It's digging through far more rock than the way back should take, so its saved"
            or "There are no home chests where it ended up, so its saved")
        print("position or heading must be wrong (it thinks it's at " .. T.posString() .. "). Stopped.")
        print("Pick it up, put it back at the start facing down the tunnel, and run `mine reset --here`.")
        return
    end
    if T.pos.x == 0 and T.pos.y == 0 and T.pos.z == target.z then
        if target.k == 0 then print("At the start.")
        else
            print(string.format("At home %d (z=%d). `mine --resume` carries on from here%s;", target.k, target.z,
                target.k < job.homes and " (going over the tunnel to the last home again, drying out any water)" or ""))
            print("`mine haul` brings the valuables back to the start.")
        end
    else
        print("Couldn't get there; stopped at " .. T.posString())
    end
    return
end

-- Where a run starts: at the start, or (resuming or hauling) at the home
-- `mine reset` left it at (the last, or one asked for with --home).  nil
-- (having said why) if neither.
function startingHome(fromLast)
    local saved, note, far = T.checkedPos()        -- (checked against GPS where there is GPS: ADR-0018)
    if note then print(note) end
    if far then return nil end
    local last
    if fromLast and saved and saved.x == 0 and saved.y == 0 and saved.z > 0 and saved.z % SPACING == 0
            and saved.z / SPACING <= lastHome then
        last = homeAt(math.floor(saved.z / SPACING))
    end
    if last then
        T.pos.x, T.pos.y, T.pos.z, T.dir = 0, 0, last.z, saved.dir
        T.face(last.face)
        if not ((containerOn("front") or ledgerGone(last.k)) and bulkOk(last)) then
            print("Home " .. last.k .. "'s chests are missing.")
            return nil
        end
        return last
    end
    if not T.requireHome(forceHere, "mine") then return nil end
    if not (containerOn("top") and containerOn("bottom")) then
        print("Needs a chest above the turtle (valuables) and one below it (bulk).")
        return nil
    end
    return homeAt(0)
end

if doHaul then
    if not (job and job.homes > 0) then print("No homes yet: everything is at the start already."); return end
    useJob(job)
    lastHome = job.homes
    segEnd = LENGTH
    home = startingHome(true)
    if not home then return end
    grown = loadGrown()
    T.withTool(pickaxe, function()
        haul()
        if opts.supplies and T.pos.x == 0 and T.pos.y == 0 and T.pos.z == 0 then haulSupplies() end
    end)
    for _, k in ipairs(tables.sortedKeys(leftBehind)) do
        print(string.format("Still %d items in home %d (z=%d).", leftBehind[k], k, homeAt(k).z))
    end
    return
end

-- `mine gather` (ADR-0028): from the start or a home, out to the last home
-- (its supplies and crafting table), gather from the finds there, craft
-- chests, and back to where it started.
if doGather then
    if not (job and job.homes > 0) then print("No homes yet: nothing to gather for."); return end
    useJob(job)
    lastHome = job.homes
    segEnd = math.min(LENGTH or math.huge, (lastHome + 1) * SPACING)
    home = startingHome(true)
    if not home then return end
    grown = loadGrown()
    hasScanner = T.countItem(isScanner) > 0 or isScanner(T.equipped("left") or "") or isScanner(T.equipped("right") or "")
    if atArg then
        local p, why = T.toLocal(atArg.x, atArg.y, atArg.z)
        if not p then print("Can't place " .. opts.at .. " in the tunnel: " .. tostring(why) .. "."); return end
        if p.z < 1 or p.z > segEnd or outside(p) > GATHER_RADIUS then
            print(string.format("%s is at z=%d, %d out from the tunnel: not beside the tunnel dug so far.", opts.at, p.z, outside(p)))
            return
        end
        -- (a find of wood there, not done yet: the gather goes there first, as the nearest)
        local s = math.max(0, math.floor((p.z - 1) / SPACING))
        finds[s] = finds[s] or { cells = {} }
        table.insert(finds[s].cells, 1, { kind = "wood", x = p.x, y = p.y, z = p.z })
        finds[s].wood, finds[s].done = (finds[s].wood or 0) + 1, nil
        saveFinds()
        print(string.format("Gathering from %s first: z=%d, %d out from the tunnel.", opts.at, p.z, outside(p)))
    end
    local from, last = home, homeAt(lastHome)
    T.withTool(pickaxe, function()
        if from.k == 0 then
            T.refuelFrom("top", 2 * last.z + T.cfg.fuelMargin + GATHER_FUEL * GATHER_SPOTS)
            -- (a crafting table in the start's top chest goes out with it, to the last home's supplies; and the scanner)
            if T.countItem(CRAFTING_TABLE) == 0 and (chestCounts("top")[CRAFTING_TABLE] or 0) > 0 then
                T.restockFrom("top", CRAFTING_TABLE, 1, { quiet = true, room = 1 })
            end
            takeKit()
            hasScanner = T.countItem(isScanner) > 0 or isScanner(T.equipped("left") or "") or isScanner(T.equipped("right") or "")
        end
        local want = 2 * (last.z - from.z) + GATHER_FUEL
        if from.k > 0 then       -- (from a home: its chest's fuel, as the gather's own check now takes)
            T.face(from.face)
            if containerOn("front") then fuelUp("front", from.z + T.cfg.fuelMargin + want) end
        end
        if not fuelToGoOn(want) then
            print(from.k == 0 and "Not enough fuel to go out and gather: put fuel in the top chest."
                or ("Not enough fuel to go out and gather: put fuel in home " .. from.k .. "'s chest or the start's top chest."))
            return
        end
        inTrip = true
        alongAxis("x", 0); alongAxis("y", 0); alongAxis("z", last.z)
        home = last
        T.face(home.face)
        if not (containerOn("front") and bulkOk(home)) then
            print("Home " .. home.k .. "'s chests are missing.")
        elseif gather("Asked to gather") then
            craftSupplies()
        else
            print("Nothing to gather: no wood found and not gathered yet, or no crafting table, or wood enough already.")
        end
        alongAxis("x", 0); alongAxis("y", 0); alongAxis("z", from.z)
        home = from
        T.face(from.face)
        inTrip = false
    end)
    return
end

-- The tunnel asked for again (its width and height, from the same start):
-- carried on as `--resume` does, rather than dug again; and a finished
-- tunnel is carried on when the length asked for now is longer.
asked = LENGTH or math.huge
sameTunnel = job and not job.stale and job.homes > 0 and not resume and not forceHere
    and WIDTH == job.width and HEIGHT == job.height
if sameTunnel then
    if job.state == "done" and asked <= (job.length or math.huge) then
        print(string.format("The %dx%d tunnel here is dug to its length (%d) already: give a longer one, or none.",
            math.abs(job.width), math.abs(job.height), job.length or 0))
        return
    end
    print(string.format("The %dx%d tunnel saved here is the same one: carrying it on from home %d (homes every %d, as built).",
        math.abs(job.width), math.abs(job.height), job.homes, job.spacing))
    resume = true
    if job.state == "done" then         -- (dug to its old length: gone over, not dug again)
        finishedTo, job.state = job.length, "stopped"
    end
    job.length = asked ~= math.huge and asked or nil
elseif resume and job and job.state == "done" and not job.stale and job.homes > 0 and asked > (job.length or math.huge) then
    finishedTo = job.length                 -- (dug to there: gone over, not dug again)
    job.length = asked ~= math.huge and asked or nil
    job.state = "stopped"
    print("Carrying the finished tunnel on: " .. (job.length and ("to " .. job.length) or "with no end") .. ".")
end
if resume then
    if not (job and (job.state == "active" or job.state == "stopped")) then
        print("No stopped tunnel to resume.")
        return
    end
    useJob(job)
    lastHome = job.homes
elseif job and job.state ~= "done" and not job.stale and job.homes > 0 and not fresh then
    print(string.format("A %dx%d tunnel with %d homes was stopped here.", job.width, job.height, job.homes))
    print("Run `mine --resume` to keep digging it, or add --new to start a fresh tunnel.")
    return
else
    setBox()
end
if resume then grown = loadGrown() else clearGrown(); clearBlocked(); clearLedger(); clearFinds(); clearSpurs(); bulkheadZ, capZ = nil, nil; saveWater() end
if resume then quota = loadQuota() else clearQuota() end

home = startingHome(resume)
if not home then return end
stopCounting = T.onChange(countDig)
lanes = #planLanes()
fuelGoal = lanes * SPACING + 4 * SPACING + 300
saveJob("active")
if originArg then
    if T.pos.x == 0 and T.pos.y == 0 and T.pos.z == 0 then
        local ok, why = T.setOrigin(originArg.x, originArg.y, originArg.z, originArg.facing)
        if ok then
            print(string.format("World origin: the start is at %d,%d,%d%s.", originArg.x, originArg.y, originArg.z,
                originArg.facing and (", facing " .. originArg.facing) or ""))
        else
            print("Not setting the origin (" .. tostring(why) .. ").")
        end
    else
        print("Not setting the origin: --origin is for a run from the start.")
    end
end
releaseHomes()
T.batchAreas(function() for k = 0, lastHome do protectHome(homeAt(k)) end end)

stopped = nil
T.withTool(pickaxe, function()
    local ok, err = pcall(function()
        -- resuming behind the last home: out to it first (see below)
        local walkOut = resume and job and job.homes > 0 and home.k < job.homes
        unloadOrStop(walkOut and home.k > 0 and "bulk" or nil)   -- (valuables stay on board till then)
        refuel()
        -- (resumed at an earlier home: the walk out goes to the start for fuel when it's short, below)
        if not fuelToGoOn() and not (walkOut and home.k > 0 and waitSupplies) then
            stop("Not enough fuel to start: put fuel in the start's top chest.")
        end
        roomAboveChest(home)               -- a home built before chests got room above them
        -- a Geo Scanner in the top chest (or on board): use it
        -- and a bucket (see scoop)
        takeKit()
        hasScanner = T.countItem(isScanner) > 0 or isScanner(T.equipped("left") or "")
            or isScanner(T.equipped("right") or "")
        if hasScanner then
            print("Geo scanner on board: scanning instead of checking every wall block.")
        end
        T.fuelTrip = function() trip("Low on fuel") end
        print(string.format("Mining a %dx%d tunnel, %s, homes every %d blocks.", math.abs(WIDTH),
            math.abs(HEIGHT), LENGTH == math.huge and "as long as it can" or (LENGTH .. " long"), SPACING))
        if lights and tooWide then
            print(string.format("A tunnel %d wide is too wide to light from its walls: the middle of the floor stays dimmer"
                .. " than light 2 (mobs may spawn there from about 27 wide).", math.abs(WIDTH)))
        end
        -- resuming from the start or an earlier home: out to the last home
        -- in one go, the valuables it carries kept on board, taking what's
        -- useful (fuel, torches, chests, wood, the crafting table; bulk
        -- blocks to patch with) from each home it passes, straight along
        -- the middle of the floor, stopping to work only where water gets in
        if walkOut then
            local here, last = home, homeAt(job.homes)
            -- the walk out (and back to the start, should it have to) is
            -- longer than a segment's work: fill the tank for it first
            fuelUp(home.val, 2 * last.z - home.z + T.cfg.fuelMargin + FUEL_WORK)
            -- (the field, 2026-11-30) resumed at an earlier home (a restart caught it on the walk out) without the fuel
            -- to get out to the last and back: the fuel is at the start, so it goes there for it first, collecting on
            -- the way, and walks out from there (it used to stop, asking for fuel in that home, and walk back anyway)
            local outAndBack = 2 * last.z + T.cfg.fuelMargin + FUEL_WORK
            if not fuelToGoOn(2 * (last.z - home.z)) and home.k > 0 and waitSupplies then
                print(string.format("Not enough fuel to get out to home %d from home %d and back: to the start for fuel first.",
                    last.k, home.k))
                inTrip = true
                local lowFuel = T.cfg.lowFuel
                T.cfg.lowFuel = 1                  -- (the tank keeps enough to get back, as for a haul)
                if not walkBackCollecting(outAndBack) then stop("The chests at the start are full: no room for what it brings back.") end
                T.cfg.lowFuel = lowFuel
                home = homeAt(0)
                here = home
                fuelAtStart(outAndBack, "To get back out to home " .. last.k)
                takeKit()
                inTrip = false
            end
            if not fuelToGoOn(2 * (last.z - home.z)) then
                stop(string.format("Not enough fuel to get back out to home %d: it needs %d and has %s. Put fuel in the start's top chest.",
                    last.k, home.z + T.cfg.fuelMargin + 2 * (last.z - home.z), tostring(turtle.getFuelLevel())))
            end
            -- on the way, each segment is gone over: water in it is
            -- followed to where it gets in and sealed, and torches it
            -- washed off put back (room left for what that digs)
            inTrip = true
            takeSupplies(ROOM + 2, home.k == 0 and function() return fuelToCarry(last) end or nil)
            print(string.format("Out to home %d along the middle of the floor, stopping only where water gets in.", last.k))
            for k = here.k, last.k - 1 do
                local from = homeAt(k)
                if k > here.k then
                    -- a home it passes: bulk down into its bulk chest, and
                    -- what's useful in it along (ADR-0028: unless the ledger
                    -- says there's nothing useful in it, or no chest)
                    home = from
                    local has = ledgerHas(k)
                    if has and (has.gone or not has.supplies) then
                        leaveBulk(from, true)
                    else
                        T.face(from.face)
                        if containerOn("front") and bulkOk(from) then
                            unload("bulk")
                            takeSupplies(ROOM + 2)
                            noteChest(from)
                        end
                    end
                end
                -- bulk blocks for sealing water and filling holes on the way
                restockSet(from.bulk, FILLER, fillerKeep)
                home = homeAt(k + 1)               -- (repair ends at home)
                -- going over it, trips for bulk blocks or fuel (water to
                -- seal) go to this segment's far home, on the way: what
                -- it leaves there it takes again passing it
                inTrip = false
                repair(from.z + 1, home.z, nil, k + 1 < last.k)
                inTrip = true
                bulkOutOfValuables(home)           -- (at each home anyway: bulk down where it belongs)
            end
            T.face(last.face)
            if not (containerOn("front") and bulkOk(last)) then
                stop("Home " .. last.k .. "'s chests are missing.")
            end
            home = last
            lastHome = last.k
            roomAboveChest(last)               -- (a home built before chests got room above them)
            leaveSupplies()
            refuel()
            restockKit()
            inTrip = false
            reportHoles()
            print(string.format("Back at home %d (z=%d).", home.k, home.z))
        end
        if not resume then clearProgress() end
        local progress = resume and loadProgress()
        if not (progress and progress.k == lastHome) then progress = nil end
        -- lanes planned another way since (an update, a scanner added or
        -- taken away): "lane N" means something else now, so the segment
        -- starts again from its first lane (what's dug is just walked through)
        if progress and progress.lanes ~= #planLanes() then
            if home.k == lastHome then
                print("The lanes are planned differently from when it stopped: going over this segment from its first lane.")
            end
            progress = nil
        end
        while home.z < LENGTH do
            segEnd = math.min(home.z + SPACING, LENGTH)
            if home.k < lastHome or (finishedTo and segEnd <= finishedTo) then
                repairSegment(home.z + 1, segEnd, home.k + 1 < lastHome)
            else
                mineSegment(home.z + 1, segEnd, progress)
                progress = nil
            end
            unloadOrStop()
            refuel()
            if segEnd >= LENGTH then break end
            advance()
        end
    end)
    T.fuelTrip = nil
    inTrip = false
    if not ok then
        if err == "Terminated" then releaseHomes(); stopCounting(); saveQuota(); error(err, 0) end
        stopped = type(err) == "table" and err.stop or tostring(err)
        print("Stopping: " .. stopped)
    end
    -- (a finished tunnel: its supplies come home too; stopped, they stay for --resume)
    returnToStart(not stopped, stopped, not ok and not (type(err) == "table" and err.stop))
    releaseHomes()
end)
-- "stopped": it stopped itself and came back, so the autostart leaves it;
-- "active" left behind means it went down mid-job, and the autostart resumes
stopCounting()
saveQuota()
saveJob(stopped and "stopped" or "done")
if not stopped then clearProgress() end
final = string.format("%s: %d homes built, %d veins (%d ore blocks), %d fluid blocks sealed, %d floor holes filled%s%s.",
    stopped and "Stopped" or "Done", stats.homes, stats.veins, stats.ore, stats.sealed, stats.filled,
    lights and (", " .. stats.torches .. " torches placed"
        .. (stats.relit > 0 and (" (" .. stats.relit .. " put back after digging knocked them off)") or "")) or "",
    hasScanner and (", " .. stats.fetched .. " deposits fetched from further out") or "")
    .. (stats.wood > 0 and string.format(" Dug %d blocks of wood for chests and torches.", stats.wood) or "")
    .. (stats.lava > 0 and string.format(" Burned %d lava sources for fuel.", stats.lava) or "")
    .. (stats.spurs > 0 and string.format(" Dug %d spurs (%d bulk blocks, fuel %+d net).", stats.spurs, stats.spurBulk,
        stats.spurFuel) or "")
    .. (stats.grown > 0 and string.format(" Grew %d home chests into double chests.", stats.grown) or "")
    .. (stats.pickedUp > 0 and string.format(" Picked up %d emptied ones.", stats.pickedUp) or "")
    .. (stats.shrunk > 0 and string.format(" Made %d double valuables chests single again on leaving their homes.",
        stats.shrunk) or "")
    .. (stats.takenBack > 0 and string.format(" Took back %d emptied valuables chests.", stats.takenBack) or "")
    .. (stats.drained > 0 and string.format(" Burned %d fuel from the homes behind the window.", stats.drained) or "")
    .. (stats.homeRunShort > 0 and string.format(" Was short of the fuel to bring everything home %d times.",
        stats.homeRunShort) or "")
    .. (stats.overChecked > 0 and string.format(" Went up to seal the water over %d blocks of the top row as it dug them (%d needed it then).",
        stats.overChecked, stats.sealedOver) or "")
    .. (stats.bulkBack > 0 and string.format(" Hauled bulk back and took back %d emptied bulk chests.", stats.bulkBack) or "")
    .. (stats.wetBack > 0 and string.format(" Took back %d wet-ground bulk chests once the work had moved on.", stats.wetBack) or "")
    .. (stats.gathered > 0 and string.format(" Gathered %d blocks of wood from places it had passed.", stats.gathered) or "")
    .. (stats.hauls > 0 and string.format(" Hauled to the start %d times.", stats.hauls) or "")
    .. (stats.packed > 0 and string.format(" Packed %d blocks of nine at the homes for the haul.", stats.packed) or "")
    .. (stats.shafts > 0 and string.format(" Dug %d shafts (%d blocks down in all), with %d ore blocks from them.",
        stats.shafts, stats.shaftDown, stats.shaftOre) or "")
    .. (stats.waits > 0 and string.format(" Waited for supplies %d times.", stats.waits) or "")
    .. (stats.thrown > 0 and string.format(" Threw away %d bulk blocks (no bulk chest at the home, or no room in it).",
        stats.thrown) or "")
    .. (stats.shell + stats.fill > 0 and string.format(" Through open water: %d blocks of shell, %d filled in and dug"
        .. " out again%s.", stats.shell, stats.fill, stats.cap > 0 and string.format(", an end cap of %d", stats.cap) or "") or "")
    .. (stats.traced > 0 and string.format(" Traced water coming in to its source and filled it %d times.", stats.traced) or "")
    .. (stats.bowls > 0 and string.format(" Caught water falling in through the ceiling in %d bowls (%d blocks).", stats.bowls,
        stats.bowlBlocks) or "")
    .. (stats.standing > 0 and string.format(" Went round %d blocks it doesn't dig%s.", stats.standing,
        stats.spawners > 0 and string.format(" (%d spawners, lit with %d torches)", stats.spawners, stats.spawnerTorches) or "") or "")
print(final)
for _, k in ipairs(tables.sortedKeys(leftBehind)) do
    print(string.format("No room to bring back %d items from home %d (z=%d).", leftBehind[k], k, homeAt(k).z))
end
if stopped then print("Stopped because: " .. stopped .. " `mine --resume` carries on.") end
tellPlayer("mine " .. final .. (stopped and (" Stopped because: " .. stopped) or ""))
end

-- Under T.run, Ctrl+T never leaves the saved position or heading wrong.
T.run(main)
