-- turtlelib.lua -- shared helpers for the turtle programs
--
-- Usage in a program (same directory):
--     local T = require("turtlelib")
--
-- Provides:
--   * dead-reckoned position/heading (T.pos, T.dir, T.face), kept right
--     by the turtle API itself: loading this wraps the moves and turns
--     (forward, back, up, down, turnLeft, turnRight), the digs, places
--     and attacks, once however many programs load it, so a move made
--     straight through turtle.* is counted too; T.raw holds the originals
--   * protected areas (T.protect, T.unprotect, T.protected, T.inside) that
--     no dig through the turtle API goes into, and a refusal to dig
--     chests, barrels, shulker boxes, spawners and ComputerCraft blocks
--     (T.cfg.digContainers lifts it)
--   * change hooks: T.onChange(fn) hears every successful dig, placement
--     and move
--   * T.moveTo: a move to a cell in three dimensions that says why it
--     stopped (blocked, protected, lava), T.withPeripheral and
--     T.equipPeripheral: use an item as a peripheral without taking off a
--     chunk controller, T.pull: a count of one item out of a chest, and
--     a junk chest (T.setJunkChest, T.isJunk, T.dumpJunk) that nothing is
--     ever dropped on the ground for
--   * the map and the frames (tl.world, loaded when first used): T.scan, the
--     geo scanner's blocks in the turtle's own frame, kept in a map on disk
--     (T.map.get/find/heights/slice, ...) that digs, placements and moves update,
--     T.setOrigin/T.toWorld/T.toLocal for world coordinates, and T.inspectAt
--     for block states; a re-zeroed frame (--here) keeps the map right
--   * routes (tl.path, loaded when first used): T.path, A* over the map round
--     lava, fire, doors and the player's furnishings (ladders, signs, torches,
--     ...) and through protected areas only where the map
--     knows they are empty (nothing in one is dug), and T.travel, which walks one
--     along a clear layer (or the search), planning again at a block it did
--     not expect; T.moveTo's opts.path asks for it
--   * placing (tl.place, loaded when first used): T.placeAt puts a stair, slab,
--     log, torch, door or the like down with the state wanted (facing, half,
--     axis), choosing how to place it from a table of what each approach
--     gives, checking and trying another way if the game differed, and
--     remembering what it learnt; T.ignite lights a fire from above
--   * building (tl.blueprint, loaded when first used): a plan is layers of
--     text with a legend (T.blueprint.parse/fill/box/walls/fromMap); T.build
--     puts one up layer by layer, materials checked first, progress kept so a
--     stop or reboot carries on; T.verify says which cells differ, states
--     included; T.replace swaps the blocks matching a glob in a box
--   * the player's view (tl.lint, loaded when first used): T.lint warns of
--     what stops a two-tall player in a build: headroom over stairs, a
--     flight's approach and exit, railings meeting only on a diagonal,
--     unrailed drops, a lantern at head height; T.walkable finds a way a
--     player walks from one cell to another
--   * light (tl.light, loaded when first used): T.light floods block light
--     over the map; T.darkCells lists the cells where a mob could spawn
--   * what a block holds (tl.attach, loaded when first used): T.attachedTo
--     names the torches, ladders, signs and the like a dig there would drop;
--     T.digCell's opts.attached refuses or warns
--   * crafting (tl.craft, loaded when first used): T.craft makes stairs, slabs, walls, doors, chests and the
--     rest of vanilla's building basics from a chest, through the crafting table equipped as a peripheral
--     (a chunk controller stays on); recipes are data (T.addRecipe adds more), T.canCraft says what is short;
--     T.smelt runs a furnace; T.fuelTicks and T.smeltsTo are what burns and what smelts
--   * the chests at home (tl.store, loaded when first used): T.addChest tells it where they are, T.catalogue
--     goes round them and writes down what each holds, T.where says which have an item, T.fetch goes and takes
--     some, T.stow puts what it carries away (a chest for it, one holding it, the bulk chest), T.sortChests tidies, and
--     T.cfg.autoDump = true does that on its own when the inventory nearly fills
--   * taking blocks by name and fuel (tl.harvest, loaded when first used): T.harvest digs the blocks matching a glob in a
--     place, nearest first and top down, leaving lava-touched, protected and falling-supported ones; T.refuelFromLava
--     takes up the nearest lava source and burns it; T.fuelFor says what a route or build will cost
--   * jobs, undo and reports (tl.journal, loaded when first used): T.job keeps a job's goal, steps and progress in a file
--     so a restart carries on at the step; T.cfg.undo = true writes down each dig and placement and T.undo(n) puts them
--     back; T.report tells the player (the setting turtle.player; everyone when it isn't set) through a chat box, with
--     position, fuel and progress
--   * modules loaded when first used: a function T lacks that is in
--     T.registry is looked up there, its module (turtle/tl/<name>.lua,
--     required as "tl.<name>") fills T in, and the call goes on
--   * fuel management that refuels from inventory mid-task (T.ensureFuel)
--   * low-level moves that only dig blocks listed in T.diggable
--   * six directions (0..3 and "up"/"down"): look, dig, place or move in
--     one, the fewest-turns ordering, 3D positions and keys
--   * a learned 2D obstacle map with BFS routing (T.goTo)
--   * two column-stepping strategies: flat (fixed height) and terrain
--     (climb steps, follow the ground, refuse crevasses)
--   * inventory helpers (items by name or by a test), tool hot-swapping,
--     serpentine plan generation
--   * chest-below helpers: dump with a keep policy, count, restock,
--     merge part stacks
--   * reading item names and saved files with lib/scan and lib/text,
--     not Lua patterns; the files with lib/fileio
--   * the programs' options (T.options, on lib/getopt) and mine's job
--     file (T.loadMineJob, T.saveMineJob: mine and autostart read it)
--
-- Programs configure it by setting fields on T.cfg and T.diggable before
-- moving.  Everything is relative to where the turtle starts: (0,0,0)
-- facing +z, with +x to its right.
--
-- A turtle can't open doors or trapdoors, press buttons, set a repeater's
-- delay or pass a nether portal (it gets "Movement obstructed"): the
-- player tests those.  Put a block back with T.placeAt, which stands
-- outside the cell, not by placing up from the hole.

local T = {}

-- Reading names and the saved files: lib/scan, lib/text and the rest
-- (ccnix's boot puts lib/ on the path beside turtle/)
local scan = require("scan")
local text = require("text")
local convert = require("convert")
local fileio = require("fileio")
local tables = require("tables")
local getopt = require("getopt")
local glob = require("glob")
local realtime = require("realtime")   -- (waits a person counts, at any server tick rate)

--------------------------------------------------------------------------
-- Configuration (override from the program)
--------------------------------------------------------------------------
T.cfg = {
    width      = 16,    -- tiles to the RIGHT of the start (negative = LEFT)
    length     = 16,    -- tiles AHEAD of the start (negative = BEHIND)
                        -- the start tile itself is outside the grid: x in 1..w, z in 1..l
    margin     = 1,     -- columns outside the grid usable for detours
    maxReplans = 10,    -- BFS re-plans per target before giving up
    lowFuel    = 50,    -- top up from inventory below this
    waitBeforeHit = 3,  -- real seconds a move waits for what stands in its way before hitting it (only on a server with turtle.can_push = false: otherwise the game pushes it aside)
    topupFuel  = 1000,  -- ...to about this level
    fuelMargin = 30,    -- spare fuel kept beyond the trip home (detours)
    maxClimb   = 3,     -- terrain stepping: max climb per column
    maxDrop    = 12,    -- max blocks below start level
    maxHeight  = 16,    -- max blocks above start level
    -- digNeedsRoom: true, a dig with no slot for what it drops (none free, no stack of it with room) is refused
    -- with a why, rather than the drop spilling on the ground.  Off for programs (mine, farm and mow make room
    -- their own way); claude's sessions turn it on.
    -- equipToDig: true, a dig that fails "No tool to dig with" with a tool aboard puts it on and digs again (it
    -- says so once).  Off for programs, which use T.withTool; claude's sessions turn it on.
    -- tools: nil, the tools a job keeps (T.isEssential).  Unset, every tool aboard is essential, never junk or
    -- stowed; set to names or globs ({ "*_pickaxe", "*_hoe" }, a set too; {} for none), only the tools equipped
    -- (or parked aboard by a swap) and those it names are, so T.stow and T.dumpJunk put looted ones away.
}

-- Block names the move functions are allowed to dig through.
T.diggable = {}

-- Fuel items, each with what one refuels (what CC:Tweaked gives: a
-- furnace's burn time / 20); T.fuel is their set.
T.FUEL_VALUE = {
    ["minecraft:coal"] = 80, ["minecraft:charcoal"] = 80, ["minecraft:coal_block"] = 800,
    ["minecraft:lava_bucket"] = 1000, ["minecraft:blaze_rod"] = 120, ["minecraft:dried_kelp_block"] = 200,
}
T.fuel = {}
for name in pairs(T.FUEL_VALUE) do T.fuel[name] = true end

-- Lists of names.  Wherever the library takes names of blocks or items to match (T.keep, T.diggable, moveTo's dig
-- and avoid, ...), it takes a list ({ "minecraft:stone", "*_planks" }), a set ({ ["minecraft:stone"] = true }) or
-- both in one table, and each name may be a glob; a name without a namespace ("stone") also matches the short name.
local function nameTest(spec)
    if spec == true then return function() return true end end
    if type(spec) == "function" then return spec end
    local globs = {}
    if type(spec) == "string" then
        globs[1] = spec
    elseif type(spec) == "table" then
        for _, g in ipairs(spec) do globs[#globs + 1] = g end
        for k, v in pairs(spec) do
            if type(k) == "string" and v then globs[#globs + 1] = k end
        end
    end
    local tests, short = {}, false
    for i, g in ipairs(globs) do
        tests[i] = { glob.compile(tostring(g)), not text.contains(tostring(g), ":") }
        short = short or tests[i][2]
    end
    return function(name)
        local bare = short and select(2, text.cut(name, ":"))
        for _, t in ipairs(tests) do
            if t[1](name) or (t[2] and bare and t[1](bare)) then return true end
        end
        return false
    end
end

-- Is the name in the list or set `spec` (as nameTest reads one)?  A set's own name is found at once.
local function listed(spec, name)
    if type(spec) == "table" and spec[name] then return true end
    return nameTest(spec)(name)
end

-- Items dumpDown never throws away by default: fuel and torches.  A set; a list of names or globs
-- ({ "minecraft:cobblestone", "*_planks" }) does as well.
T.keep = { ["minecraft:torch"] = true }
for name in pairs(T.fuel) do T.keep[name] = true end

--------------------------------------------------------------------------
-- Position tracking.  dir: 0=+z 1=+x 2=-z 3=-x
--------------------------------------------------------------------------
T.pos = { x = 0, y = 0, z = 0 }
T.dir = 0
local DX = { [0] = 0, [1] = 1, [2] = 0, [3] = -1 }
local DZ = { [0] = 1, [1] = 0, [2] = -1, [3] = 0 }
T.DX, T.DZ = DX, DZ

--------------------------------------------------------------------------
-- Position persistence.  Every successful move/turn is written to a small
-- file next to the program, so after Ctrl+T or a reboot `home` / `reset`
-- can still find the way back to the start.
--------------------------------------------------------------------------
T.mode = "flat"            -- "flat" or "terrain": which stepper to use going home

-- The program that loaded this copy of the library (nil without a shell)
local loadedBy = shell and shell.getRunningProgram and shell.getRunningProgram() or nil

-- The path of a data file kept next to the running program (/ccnix/turtle for one in the ROM),
-- moving an old copy down the first time it's asked for.
--
-- The programs moved from the repo's top folder into turtle/ on 2026-10-28; a file left up there (a job
-- half done) is moved down the first time it's asked for, so `--resume` and `reset` still find it.  A
-- program in ccnix's ROM (/rom/ccnix/turtle) keeps its files in /ccnix/turtle, where its updates go too
-- (the ROM is read-only); one from an install before ccnix (/cc-turtles/turtle) is moved there the same
-- way.
--
-- The program is the one that loaded this copy of turtlelib, whichever is running when the file is written: the
-- wrapped turtle functions of a program that has ended keep its position beside it, not beside the next program.
function T.dataPath(name)
    local prog = loadedBy or shell and shell.getRunningProgram and shell.getRunningProgram() or ""
    local dir = fs.getDir(prog)
    local inRom = text.stripPrefix(dir, "rom/")
    if inRom then
        dir = inRom
        if not fs.exists(dir) then fs.makeDir(dir) end
    end
    local path = fs.combine(dir, name)
    local old = fs.combine(fs.getDir(dir), name)
    if dir == "ccnix/turtle" and not fs.exists(old) then old = fs.combine("cc-turtles/turtle", name) end
    if text.endsWith("/" .. dir, "/turtle") and not fs.exists(path) and fs.exists(old) then fs.move(old, path) end
    return path
end

local POS_FILE = ".turtlepos"

-- Ctrl+T while a program runs under T.run: held back during a turtle
-- command, and raised here, once the move or turn is saved.
T.stopping = false

-- Write T.pos, T.dir and T.mode to the position file, so a stop or a reboot can still find the way
-- home.  Raises "Terminated" if a Ctrl+T was held back (see T.run).
function T.savePos()
    if not fileio.write(T.dataPath(POS_FILE), string.format("%d %d %d %d %s", T.pos.x, T.pos.y, T.pos.z, T.dir, T.mode)) then
        return
    end
    if T.stopping then
        T.stopping = false
        error("Terminated", 0)
    end
end

local COMMAND_EVENTS = { turtle_response = true, task_complete = true }

-- Run fn(...) so that Ctrl+T can't leave the saved position wrong: one that
-- comes during a turtle command is held back until the move or turn is saved.
--
-- Plain Ctrl+T stops a program wherever it's waiting, in the middle of a
-- turtle command too: the turtle still moves or turns, but the program never
-- records it, so its saved position or heading is off by one and going home
-- from there goes astray.  Under T.run a Ctrl+T that comes during a command
-- (or a peripheral call) is held back until it's done: the program stops at
-- the next saved move or turn (T.savePos), or the next ordinary wait (sleep, a
-- key), whichever comes first.
function T.run(fn, ...)
    local co = coroutine.create(fn)
    local args = table.pack(...)
    while true do
        local ok, filter = coroutine.resume(co, table.unpack(args, 1, args.n))
        if not ok then error(filter, 0) end
        if coroutine.status(co) == "dead" then return end
        if T.stopping and not COMMAND_EVENTS[filter] then
            T.stopping = false
            args = table.pack("terminate")
        else
            repeat
                args = table.pack(os.pullEventRaw())
                local hold = args[1] == "terminate" and COMMAND_EVENTS[filter]
                if hold then T.stopping = true end
            until not hold and (filter == nil or args[1] == filter or args[1] == "terminate")
        end
    end
end

-- The saved position as { x, y, z, dir, mode }, or nil if there is none.
function T.loadPos()
    local line = fileio.read(T.dataPath(POS_FILE))
    if not line then return nil end
    -- "x y z dir mode", as savePos writes it: three whole numbers, a digit, a word
    local w = text.words(line)
    local x, y, z, d, mode = w[1], w[2], w[3], w[4], w[5]
    if not (scan.isInteger(x) and scan.isInteger(y) and scan.isInteger(z) and scan.isUnsigned(d) and #d == 1
            and scan.isName(mode)) then
        return nil
    end
    return { x = tonumber(x), y = tonumber(y), z = tonumber(z), dir = tonumber(d), mode = mode }
end

-- The folder of the map (tl.world) in the data folder.  Its being there is how
-- the code below knows there is a map whose frame a re-zeroing would move.
T.MAP_DIR = ".map"

-- What turtlelib keeps in the turtle's frame (the protected areas, the junk chest) moves with
-- it: functions(move, turns) added below, where move(x, y, z) gives a cell's new x, y, z and
-- a heading h becomes (h + turns) % 4.
local reframers = {}
-- ...and what the modules keep, by data file: the T function (a registry name) that moves it.
-- The module is loaded only if its file is there.  (An unfinished T.build and the undo journal
-- are not moved: they belong to the frame they were made in, and are stamped with it; see T.frameStale.)
local REFRAMED_FILES = { [".chests"] = "reframeChests" }

-- The breadcrumb trail (T.trail, T.retrace): the cells the turtle moved through lately, oldest first, kept on the
-- turtle table so every copy of the library adds to the same one.  Up to TRAIL_MOST cells, in memory only (the
-- position file is written every move; the trail would make that write 200 times bigger).
local TRAIL_MOST = 200
local trailHolder = turtle or {}
local trail = trailHolder._ccnixTrail
if not trail then
    trail = { cells = {} }
    trailHolder._ccnixTrail = trail
end

-- The frame the turtle counts in, numbered: the data file .frame holds the number, one more each time a re-zero moves
-- where 0,0,0 is (or loses it).  What turtlelib keeps in the frame moves with it (below); the jobs saved in it (mine.job,
-- an unfinished T.build, the undo journal) are not moved but stamped with the number they were made in, so carrying one
-- on in another frame is refused rather than done in the wrong place.
local FRAME_FILE = ".frame"

-- The number of the frame the turtle counts in: one more at each re-zero that moves 0,0,0 (0 before the first).
function T.frameId()
    return convert.toInteger(text.trim(fileio.read(T.dataPath(FRAME_FILE)) or "")) or 0
end

-- Why a job saved in frame `stamp` can't be carried on now (a re-zero since), or nil if it can.
--
-- The stamp is a frame's number (T.frameId), or "stale" for a job found in another frame before and marked so; no stamp
-- (a job saved before frames were numbered) can be carried on.
function T.frameStale(stamp)
    if stamp == "stale" then return "it was marked stale (the turtle was re-zeroed after it was saved)" end
    local now = T.frameId()
    if stamp == nil or stamp == now then return nil end
    return "the turtle was re-zeroed after it was saved (frame " .. tostring(stamp) .. ", now " .. now
        .. "), so its cells are no longer where they were"
end

-- (x, z) turned by k quarter turns to the right, as tl.world turns its frames
local TURN_XZ = { [0] = { 1, 0, 0, 1 }, { 0, 1, -1, 0 }, { -1, 0, 0, -1 }, { 0, -1, 1, 0 } }

-- The frame the turtle counts in changed: the spot that was `old` ({ x, y, z, dir }, or nil
-- if that isn't known) is now the start, 0,0,0 facing 0.  What is kept in the turtle's frame
-- is moved to match, and the map (if there is one on disk) is told.  With `old` unknown, the
-- map is marked unaligned and the rest is left where it was (nobody knows better).
local function frameMoved(old)
    local home = old and old.x == 0 and old.y == 0 and old.z == 0 and old.dir == 0
    if home then return end
    fileio.write(T.dataPath(FRAME_FILE), tostring(T.frameId() + 1))
    if old then
        local turns = (0 - old.dir) % 4
        local m = TURN_XZ[turns]
        local function move(x, y, z)
            local px, pz = x - old.x, z - old.z
            return m[1] * px + m[2] * pz, y - old.y, m[3] * px + m[4] * pz
        end
        for _, fn in ipairs(reframers) do fn(move, turns) end
        for file, name in pairs(REFRAMED_FILES) do
            if fs.exists(T.dataPath(file)) then
                local f = T.need(name)
                if f then f(move, turns) end
            end
        end
    else
        trail.cells = {}               -- (nobody knows where the trail's cells are now)
    end
    if not fs.exists(T.dataPath(T.MAP_DIR)) then return end
    local changed = T.need("frameChanged")
    if changed then pcall(changed, old) end
end

-- Where the turtle was when T.clearPos last forgot it: the frame it left, for the map
local cleared

-- Delete the saved position file: the next job starts from home as (0,0,0).
function T.clearPos()
    local p = T.dataPath(POS_FILE)
    cleared = T.loadPos() or { x = T.pos.x, y = T.pos.y, z = T.pos.z, dir = T.dir }
    if fs.exists(p) then fs.delete(p) end
end

-- The spot the turtle stands on is (0,0,0) facing 0 from now on; it was `old` in the frame
-- before (nil: not known).
local function rezero(old)
    cleared = nil
    T.pos.x, T.pos.y, T.pos.z, T.dir = 0, 0, 0, 0
    T.savePos()
    frameMoved(old)
end

local withGps                                   -- (below, with the position from GPS)

-- Call at the start of a job: the turtle is at home, facing forward.
-- If a saved position says otherwise, returns it instead of resetting so
-- the program can warn the user.
--
-- Where it does reset, the spot the turtle stands on becomes (0,0,0) in a new frame; the
-- map (T.map, if one is kept) is told where that spot was in the old one, so it stays
-- right.  With no saved position (the file was deleted) and no T.clearPos before it,
-- nobody knows where that was, and the map is marked unaligned (T.alignMap).
--
-- With GPS (T.checkedPos), the saved position is checked first: corrected, found when it was lost, or (beyond
-- T.GPS_REACH) returned as it is, the turtle being somewhere else.
function T.startAtHome(force)
    local saved, note, far, unset
    if T.loadPos() or not cleared then          -- (T.clearPos just now: where it was is known)
        saved, note, far, unset = T.checkedPos()
        if note then print(note) end
    end
    -- In terrain mode home is the home column's ground (goHome settles onto it and calls that y = 0): GPS finding the
    -- turtle there at another height means that ground isn't where it was, and it is home, re-zeroed at it.
    local ground = saved and note and not far and saved.mode == "terrain" and saved.x == 0 and saved.z == 0
        and saved.dir == 0 and saved.y ~= 0
    if ground then
        print(string.format("Home's ground is %d block%s %s than when the frame was set: home is here.", math.abs(saved.y),
            math.abs(saved.y) == 1 and "" or "s", saved.y > 0 and "higher" or "lower"))
    end
    if saved and not force and not ground and (far or saved.x ~= 0 or saved.y ~= 0 or saved.z ~= 0 or saved.dir ~= 0) then
        return saved
    end
    local old = saved or cleared
    if far and force then                       -- (--here, far from where it was saved: where GPS puts it is what moves)
        local whereNow = T.need("gpsHere")
        local here, how = nil, "no GPS"
        if whereNow then here, how = withGps(whereNow) end
        if here then
            old = here
            print(string.format("Home moved here (%d,%d,%d in the old frame, facing from %s): the map and the origin follow.",
                here.x, here.y, here.z, how))
        else
            print("Home is here, but where it is wasn't found (" .. tostring(how or "no GPS") .. "): the map is kept as it was.")
        end
    end
    rezero(old)
    if unset then                               -- (no origin, no saved position: the origin from here, now it's home)
        local _, note2 = T.checkedPos(true)
        if note2 then print(note2) end
    end
    return nil
end

--------------------------------------------------------------------------
-- The position from GPS (ADR-0018)
--
-- Where the turtle has a wireless modem (or an ender modem) and GPS hosts
-- answer, its saved position is checked against a fix when a job starts,
-- at `reset` and `home`, and when claude starts a goal: corrected within
-- T.GPS_REACH blocks, found when it was lost, and the world origin set
-- from GPS when there's none.  The work is tl.world's (T.gpsCheck).  A
-- modem in the inventory is swapped in for the check, as the geo scanner
-- is for a scan (the chunk controller never comes off), and back after
-- (ADR-0018 D7, as amended).  Without a modem nothing is loaded and
-- nothing changes.  `sysctl turtle.gps=false` turns it off.
--------------------------------------------------------------------------

-- This run's check, once made: { far = true when GPS put the turtle beyond reach }
local gpsDone

-- The wireless modems a check can swap in from the inventory: the ender modem first.
local MODEM_ITEMS = { "computercraft:wireless_modem_advanced", "computercraft:wireless_modem_normal" }

-- Is there GPS to ask: the API, the setting, and a wireless modem: true when one is on the turtle, the item's name
-- when one is in the inventory (to swap in), false when there's none.
local function gpsAble()
    if not (gps and gps.locate and peripheral and peripheral.getNames) then return false end
    if T.setting("turtle.gps", true, "Check the turtle's saved position against GPS when a job starts (and correct it)")
            == false then
        return false
    end
    for _, side in ipairs(peripheral.getNames()) do
        if peripheral.getType(side) == "modem" and peripheral.call(side, "isWireless") then return true end
    end
    for _, name in ipairs(MODEM_ITEMS) do
        for slot = 1, 16 do
            local it = turtle.getItemDetail(slot)
            if it and it.name == name then return name end
        end
    end
    return false
end

-- Run fn(...) with GPS to ask: as it is with a wireless modem on, else one from the inventory swapped in and back.
-- fn's results, or nil alone when there's no GPS: no modem on or aboard, turtle.gps false, no side to swap one onto.
--
-- T.withGps(gps.locate) is a fix with a modem swapped in for it if need be; T.gpsHere uses it.  The swap is
-- T.withPeripheral's: the chunk controller never comes off.
function T.withGps(fn, ...)
    local how = gpsAble()
    if not how then return nil end
    if how == true then return fn(...) end
    local args = table.pack(...)
    local res = table.pack(T.withPeripheral(how, function() return fn(table.unpack(args, 1, args.n)) end))
    if not res[1] then return nil end
    return table.unpack(res, 2, res.n)
end
withGps = T.withGps

-- The saved position, checked against GPS where there is GPS: the position, and a line saying what GPS changed.
--
-- Third: true if GPS puts the turtle beyond T.GPS_REACH (nothing corrected: stop, and say the line).  Fourth: true if
-- there's no world origin and no saved position to set one from.  Asked once a run; `again` asks again.
function T.checkedPos(again)
    if gpsDone and not again then return T.loadPos(), nil, gpsDone.far, gpsDone.unset end
    gpsDone = { far = false }
    local saved = T.loadPos()
    if not gpsAble() then return saved end
    local check = T.need("gpsCheck")
    if not check then return saved end
    local res = table.pack(withGps(check, saved))
    if res.n == 1 and res[1] == nil then return saved end     -- (a modem aboard, but no side to swap it onto)
    local pos, note, far, unset = res[1], res[2], res[3], res[4]
    gpsDone.far, gpsDone.unset = far or false, unset
    return pos, note, far, unset
end

--------------------------------------------------------------------------
-- The turtle API, wrapped once
--
-- Loading turtlelib replaces turtle.dig/digUp/digDown, place/placeUp/
-- placeDown, forward/back/up/down and turnLeft/turnRight with versions
-- that know which cell they act on (from T.pos and T.dir), and
-- attack/attackUp/attackDown with ones that call the tool hook (T.hooks):
--   * a move or turn that succeeds updates T.pos / T.dir and saves them,
--     so the position is right whatever code made it (a program, or
--     claude's code calling turtle.forward() straight);
--   * a dig into a protected area, or at a chest, barrel, shulker box,
--     spawner or ComputerCraft block, returns false and why;
--   * every successful dig, placement and move is told to the listeners
--     (T.onChange).
-- The originals are kept in T.raw: T.forward and the rest use those, with
-- their own bookkeeping, so nothing is counted twice.
--
-- It happens once per turtle table, however many programs load turtlelib
-- (each program the shell runs, and claude's code, gets a copy of this
-- module of its own, but there is one `turtle`): the first load installs
-- the wrappers and a marker (turtle._ccnixWrap) holding the originals, the
-- listeners and the protected areas; later loads install nothing and take
-- over the marker's owner, the module whose T.pos the wrapped calls
-- update.  The newest load is the owner; T.claim() makes a module the
-- owner again (claude does after running a program).
--------------------------------------------------------------------------
local WRAP_KEY = "_ccnixWrap"
local WRAPPED = { "dig", "digUp", "digDown", "place", "placeUp", "placeDown",
                  "forward", "back", "up", "down", "turnLeft", "turnRight",
                  "attack", "attackUp", "attackDown" }

-- Which side of the turtle each digging and placing function acts on, and
-- the inspect that looks at the same side
local DIG_SIDE = { dig = "front", digUp = "up", digDown = "down" }
local PLACE_SIDE = { place = "front", placeUp = "up", placeDown = "down" }
local INSPECT_SIDE = { front = "inspect", up = "inspectUp", down = "inspectDown" }

-- How each move changes the position: dx, dy, dz from the heading
local MOVE_STEP = {
    forward = function() return DX[T.dir], 0, DZ[T.dir] end,
    back    = function() return -DX[T.dir], 0, -DZ[T.dir] end,
    up      = function() return 0, 1, 0 end,
    down    = function() return 0, -1, 0 end,
}
-- ...and how each turn changes the heading
local TURN_BY = { turnRight = 1, turnLeft = 3 }

-- What the dig functions refuse (the checks mine always made for itself):
-- a name that has one of these words in it, or starts with one of these
local NEVER_DIG_WORDS = { "chest", "barrel", "shulker", "spawner" }
local NEVER_DIG_PREFIXES = { "computercraft:" }
-- Blocks a hoe's dig turns into farmland (or a path) rather than breaking:
-- the wrapped dig looks again after digging one of these
local TILLED = { ["minecraft:dirt"] = true, ["minecraft:grass_block"] = true, ["minecraft:coarse_dirt"] = true,
                 ["minecraft:rooted_dirt"] = true, ["minecraft:dirt_path"] = true }

local W                                -- the marker: raw, listeners, areas, owner, impl
local raw = {}                         -- the turtle's own functions, as before wrapping
local impl = {}                        -- this module's versions (T.raw's counterpart)

if turtle then
    W = turtle[WRAP_KEY]
    if not W then
        W = { raw = {}, listeners = {} }
        for _, name in ipairs(WRAPPED) do
            if type(turtle[name]) == "function" then
                W.raw[name] = turtle[name]
                -- the installed function hands over to whichever module owns the marker now
                turtle[name] = function(...) return W.impl[name](...) end
            end
        end
        turtle[WRAP_KEY] = W
    end
    raw = W.raw
    W.owner, W.impl = T, impl
    W.areas = nil                      -- (read again from the file: another program may have changed it)
end
-- The turtle's functions as they were before the wrapping: the same ones
-- T.forward, T.digDir and the rest call underneath.  Nothing here tracks
-- the position, checks an area or tells a listener.
T.raw = raw

-- Hooks for whatever drives this module (claude sets them; each is called
-- only when it is set):
--   T.hooks.tool()    before the first dig or attack that goes ahead (the
--                     wrapped ones; not a dig of air, nor one refused) or
--                     T.usePrimaryTool: it is cleared, then
--                     called, so it runs once.  claude's chat listener puts
--                     the pickaxe back there, from where the chat box sat.
--   T.hooks.heard(e)  each chat message T.report.ask's wait reads that isn't
--                     its answer (lib/mc's event: e.player, e.text).
T.hooks = {}

-- Call the tool hook, if it's set, once.
local function needTool()
    local hook = T.hooks.tool
    if hook then
        T.hooks.tool = nil
        hook()
    end
end

-- Make this module the one the wrapped turtle functions keep up to date.
-- Loading turtlelib does it already; call it when another program's
-- module may have loaded since (claude, after run_program).
function T.claim()
    if W then W.owner, W.impl = T, impl end
end

-- Is this copy of turtlelib the one the wrapped turtle functions keep up to date (the last
-- loaded, or the last to T.claim)?  A module's listener that acts for its program (the undo
-- journal, autoDump) acts only while its copy owns the turtle.
function T.owns()
    return W ~= nil and turtle[WRAP_KEY] == W and W.owner == T
end

-- Call fn(event) for every successful dig, placement and move from now on, by any program on this
-- turtle; event.kind is "dig", "change", "place" or "move", with x, y, z.  Returns a function that removes the
-- listener.
--
-- For "dig", x, y, z is the cell, was the block's name and state the block's state table, as the inspect
-- before it gave them; for "place", x, y, z is the cell, item the name of what was placed, if the slot's
-- details have it, and block and state what the cell holds after (a torch item makes a wall_torch, seeds a
-- crop; bone meal leaves the crop it grew); for "move", x, y, z is the cell it arrived at and from = { x, y, z }.
-- A dig that left a block in the cell (a hoe tilling dirt into farmland) is kind "change", with was, and
-- block and state for what is there now.
--
-- A listener's error is dropped (except Ctrl+T), so one can't stop the turtle.  Listeners last until the
-- computer restarts: remove yours when the program ends.
function T.onChange(fn)
    if not W then return function() end end
    local list = W.listeners
    list[#list + 1] = fn
    return function()
        for i, f in ipairs(list) do
            if f == fn then table.remove(list, i); return end
        end
    end
end

-- Tell the listeners (if there are any) of an event, built from the
-- fields given.
local function tell(event)
    if not W or not W.listeners[1] then return end
    for _, fn in ipairs({ table.unpack(W.listeners) }) do
        local ok, err = pcall(fn, event)
        if not ok and err == "Terminated" then error(err, 0) end
    end
end

-- The cell the turtle acts on to its front, up or down.
local function targetOf(side)
    local v = T.DELTA[side == "front" and T.dir or side]
    return T.pos.x + v[1], T.pos.y + v[2], T.pos.z + v[3]
end

-- Add the cell the turtle moved into to the trail, after the one it left if the trail doesn't end there (its first move,
-- or the position was set by hand).  Kept to the last TRAIL_MOST cells.
local function crumb(fx, fy, fz)
    if trail.paused then return end
    local cells = trail.cells
    local last = cells[#cells]
    if not (last and last.x == fx and last.y == fy and last.z == fz) then cells[#cells + 1] = { x = fx, y = fy, z = fz } end
    cells[#cells + 1] = { x = T.pos.x, y = T.pos.y, z = T.pos.z }
    if #cells > 2 * TRAIL_MOST then trail.cells = { table.unpack(cells, #cells - TRAIL_MOST + 1) } end
end

-- A successful move: T.pos follows, the trail and the listeners hear, it's saved.
local function moved(name)
    local dx, dy, dz = MOVE_STEP[name]()
    local from = W and W.listeners[1] and T.here()
    local fx, fy, fz = T.pos.x, T.pos.y, T.pos.z
    T.pos.x, T.pos.y, T.pos.z = T.pos.x + dx, T.pos.y + dy, T.pos.z + dz
    crumb(fx, fy, fz)
    if from then tell({ kind = "move", x = T.pos.x, y = T.pos.y, z = T.pos.z, from = from }) end
    T.savePos()
end

-- A successful turn.
local function turned(by)
    T.dir = (T.dir + by) % 4
    T.savePos()
end

-- onOk() if the call's first result is true; the results as they were.
local function afterwards(onOk, ok, ...)
    if ok then onOk() end
    return ok, ...
end

-- Protected areas, as a list of { name, x1, y1, z1, x2, y2, z2 } (the
-- corners in order, low to high).  The list is the marker's, read from
-- the data file the first time it's needed, so every program has the
-- same one; a line of the file is "x1 y1 z1 x2 y2 z2 name" (the name may
-- have spaces).
local PROTECT_FILE = ".protected"

local function areas()
    if W and W.areas then return W.areas end
    local list = {}
    if W then W.areas = list end
    local data = fileio.read(T.dataPath(PROTECT_FILE))
    for _, line in ipairs(data and text.lines(data) or {}) do
        local w = text.words(line)
        local n, name = {}, text.afterWords(line, 6)
        for i = 1, 6 do n[i] = convert.toInteger(w[i]) end
        if name and n[1] and n[2] and n[3] and n[4] and n[5] and n[6] then
            list[#list + 1] = { name = name, n[1], n[2], n[3], n[4], n[5], n[6] }
        end
    end
    return list
end

-- Write the list back to the file (or delete it when empty); true, or nil
-- and why.  Inside T.batchAreas it's only noted, and written once at the end.
local batching, batchDirty = false, false
local function saveAreas(list)
    if batching then
        batchDirty = true
        return true
    end
    local path = T.dataPath(PROTECT_FILE)
    if #list == 0 then
        if fs.exists(path) then fs.delete(path) end
        return true
    end
    local lines = {}
    for _, a in ipairs(list) do
        lines[#lines + 1] = string.format("%d %d %d %d %d %d %s", a[1], a[2], a[3], a[4], a[5], a[6], a.name)
    end
    return fileio.write(path, table.concat(lines, "\n") .. "\n")
end

-- A re-zeroing moves every area with the frame, so each still guards the same blocks.
reframers[#reframers + 1] = function(move)
    local list = areas()
    if #list == 0 then return end
    for i, a in ipairs(list) do
        local x1, y1, z1 = move(a[1], a[2], a[3])
        local x2, y2, z2 = move(a[4], a[5], a[6])
        list[i] = { name = a.name, math.min(x1, x2), math.min(y1, y2), math.min(z1, z2),
                    math.max(x1, x2), math.max(y1, y2), math.max(z1, z2) }
    end
    saveAreas(list)
end

local function isWhole(n) return type(n) == "number" and n == math.floor(n) end

-- Protect the box between two corners (x, y, z in the turtle's frame, either order) under `name`:
-- a dig into it returns false, "protected: <name>" (placing and moving in it are not stopped).  True, or
-- nil and why.
--
-- It replaces a box of the same name.
function T.protect(name, x1, y1, z1, x2, y2, z2)
    if type(name) ~= "string" or name == "" or text.contains(name, "\n") then
        return nil, "an area needs a name (one line of text)"
    end
    local corners = { x1, y1, z1, x2, y2, z2 }
    for i = 1, 6 do
        if not isWhole(corners[i]) then return nil, "an area's corners are x1, y1, z1, x2, y2, z2: whole numbers" end
    end
    local list = areas()
    local area = { name = name, math.min(x1, x2), math.min(y1, y2), math.min(z1, z2),
                   math.max(x1, x2), math.max(y1, y2), math.max(z1, z2) }
    local at = #list + 1
    for i, a in ipairs(list) do
        if a.name == name then at = i end
    end
    list[at] = area
    local ok, err = saveAreas(list)
    if not ok then return nil, "couldn't save the protected areas: " .. tostring(err) end
    return true
end

-- Remove the area called `name`.  True, or false and why (none by that name).
function T.unprotect(name)
    local list = areas()
    for i, a in ipairs(list) do
        if a.name == name then
            table.remove(list, i)
            local ok, err = saveAreas(list)
            if not ok then return false, "couldn't save the protected areas: " .. tostring(err) end
            return true
        end
    end
    return false, "no protected area called " .. tostring(name)
end

-- Run fn(...) with the protected areas' file written once at the end, not after each T.protect and T.unprotect in it.
--
-- Each of those writes the whole list: hundreds of them one by one ran a computer past CC's limit without yielding,
-- in the field.  Returns fn's results; an error in fn is raised again, after the write.
function T.batchAreas(fn, ...)
    if batching then return fn(...) end
    batching, batchDirty = true, false
    local res = table.pack(pcall(fn, ...))
    batching = false
    if batchDirty then
        batchDirty = false
        saveAreas(areas())
    end
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

-- The names in `names` (one area's name, a list or a set of them) as a set { [name] = true }; an empty set for nil.
function T.areaSet(names)
    local set = {}
    if type(names) == "string" then
        set[names] = true
    elseif type(names) == "table" then
        for _, n in ipairs(names) do set[n] = true end
        for k, v in pairs(names) do
            if type(k) == "string" and v then set[k] = true end
        end
    end
    return set
end

-- The name of the first protected area that holds the cell, or nil.
-- `skip`, a name or a list of names, leaves those areas out (see T.guarded).
function T.protected(x, y, z, skip)
    local left = skip ~= nil and T.areaSet(skip) or {}
    for _, a in ipairs(areas()) do
        if not left[a.name] and x >= a[1] and x <= a[4] and y >= a[2] and y <= a[5] and z >= a[3] and z <= a[6] then
            return a.name
        end
    end
    return nil              -- (a value, so tostring(T.protected(...)) and the like work)
end

-- The protected areas, as a list of tables with named fields: { name =, x1 =, y1 =, z1 =, x2 =, y2 =, z2 = } (p.name,
-- p.x1, ...; copies: changing one changes nothing).
function T.protections()
    local out = {}
    for i, a in ipairs(areas()) do
        out[i] = { name = a.name, x1 = a[1], y1 = a[2], z1 = a[3], x2 = a[4], y2 = a[5], z2 = a[6] }
    end
    return out
end

-- The name of the protected area that stops the current job from digging
-- the cell: T.protected, but not counting the areas the job is working
-- inside (T.cfg.inside, set by T.inside).  nil if none.
function T.guarded(x, y, z)
    return T.protected(x, y, z, T.cfg.inside)
end

-- The six numbers of a box, the smallest corner first, or nil and why.  A box is { x1, y1, z1, x2, y2, z2 } or has the
-- fields x1 to z2, the corners in any order.
function T.boxOf(box)
    local v
    if type(box) ~= "table" then return nil, "a box is six numbers" end
    if box.x1 ~= nil then v = { box.x1, box.y1, box.z1, box.x2, box.y2, box.z2 } else v = { box[1], box[2], box[3], box[4], box[5], box[6] } end
    for i = 1, 6 do
        if not isWhole(v[i]) then return nil, "a box is six whole numbers" end
    end
    return math.min(v[1], v[4]), math.min(v[2], v[5]), math.min(v[3], v[6]), math.max(v[1], v[4]), math.max(v[2], v[5]), math.max(v[3], v[6])
end

-- A test of cells against an opts.exclude list (protected areas' names and boxes): test(c) is true for a cell
-- { x, y, z } in any of them.  Nil and why for an entry that is neither.
function T.excludeTest(list)
    local boxes = {}
    for _, e in ipairs(list or {}) do
        if type(e) == "string" then
            for _, a in ipairs(T.protections()) do
                if a.name == e then boxes[#boxes + 1] = { a.x1, a.y1, a.z1, a.x2, a.y2, a.z2 } end
            end
        else
            local x1, y1, z1, x2, y2, z2 = T.boxOf(e)
            if not x1 then return nil, "opts.exclude lists protected areas' names and boxes: " .. y1 end
            boxes[#boxes + 1] = { x1, y1, z1, x2, y2, z2 }
        end
    end
    return function(c)
        for _, b in ipairs(boxes) do
            if c.x >= b[1] and c.x <= b[4] and c.y >= b[2] and c.y <= b[5] and c.z >= b[3] and c.z <= b[6] then return true end
        end
        return false
    end
end

-- Run fn(...) as a job that owns the protected areas `names` (one name, or a list): digging in them
-- is allowed meanwhile (other areas still hold).  Puts it back after, even if fn errors (the error goes on); returns fn's results.
--
-- A cell in two areas can be dug when the job owns both: T.inside({ "keep", "wall" }, fn).  Inside another
-- T.inside the job owns the areas of both.
function T.inside(names, fn, ...)
    if type(names) ~= "string" and type(names) ~= "table" then error("T.inside wants an area's name or a list of names", 2) end
    local before = T.cfg.inside
    if before == nil then
        T.cfg.inside = names
    else
        local both = T.areaSet(before)
        for n in pairs(T.areaSet(names)) do both[n] = true end
        T.cfg.inside = tables.sortedKeys(both)
    end
    local res = table.pack(pcall(fn, ...))
    T.cfg.inside = before
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

-- Run fn(...) with digging allowed in the protected areas `names` (one name, or a list): T.inside by another name.
function T.withUnprotected(names, fn, ...)
    return T.inside(names, fn, ...)
end

-- Is this block one the dig functions refuse (a container, spawner or
-- ComputerCraft block)?  mine's own list of blocks never to dig.
function T.neverDig(name)
    for _, word in ipairs(NEVER_DIG_WORDS) do
        if text.contains(name, word) then return true end
    end
    for _, prefix in ipairs(NEVER_DIG_PREFIXES) do
        if text.startsWith(name, prefix) then return true end
    end
    return false
end

-- What's in the cell on `side` now: its name and state, or nil for air.
local function lookAt(side)
    local inspect = turtle[INSPECT_SIDE[side]]
    if not inspect then return nil end
    local ok, data = inspect()
    if ok and type(data) == "table" then return data.name, data.state end
    return nil
end

-- What the turtle saw itself lately (T.look), by "x,y,z": { name, state }, air as "minecraft:air".  T.liquidNear
-- reads it before the map, being newer.  It holds SEEN_MOST cells, then starts again; a dig or a placement forgets
-- its cell, and a re-zero all of them.
local SEEN_MOST = 256
local seen = { cells = {}, n = 0 }

local function noteSeen(x, y, z, name, state)
    if seen.n >= SEEN_MOST then seen.cells, seen.n = {}, 0 end
    local k = x .. "," .. y .. "," .. z
    if not seen.cells[k] then seen.n = seen.n + 1 end
    seen.cells[k] = { name = name, state = state }
end

local function forgetSeen(x, y, z) seen.cells[x .. "," .. y .. "," .. z] = nil end

reframers[#reframers + 1] = function() seen.cells, seen.n = {}, 0 end
reframers[#reframers + 1] = function(move)
    for _, c in ipairs(trail.cells) do c.x, c.y, c.z = move(c.x, c.y, c.z) end
end

-- What a dig with no tool on gets back from CC, and what puts one on for T.cfg.equipToDig (below, with the upgrades)
local NO_TOOL = "No tool to dig with"
local NOTHING_TO_DIG = "Nothing to dig here"         -- (what the game says to a dig of air, and of a fluid)
local equipToDig

-- Blocks a turtle moves into without digging them.  A dig of one is answered NOTHING_TO_DIG here, as the game
-- would, without the turtle command (a tick) the game takes to say so (the SampleWorld sim to z=19,728: mine's moves
-- into water and lava sent some 240,000 such digs, 3.3 game hours).
local FLUID = {
    ["minecraft:water"] = true, ["minecraft:flowing_water"] = true,
    ["minecraft:lava"] = true, ["minecraft:flowing_lava"] = true,
}

-- What a dig of these drops instead of the block itself (the common ones, with a pickaxe and no silk touch), for
-- T.cfg.digNeedsRoom and for joining a part stack; false, nothing
local DIG_DROP = { ["minecraft:stone"] = "minecraft:cobblestone", ["minecraft:deepslate"] = "minecraft:cobbled_deepslate",
                   ["minecraft:grass_block"] = "minecraft:dirt", ["minecraft:redstone_wire"] = "minecraft:redstone",
                   ["minecraft:glowstone"] = "minecraft:glowstone_dust", ["minecraft:sea_lantern"] = "minecraft:prismarine_crystals",
                   ["minecraft:clay"] = "minecraft:clay_ball", ["minecraft:snow_block"] = "minecraft:snowball",
                   ["minecraft:bookshelf"] = "minecraft:book", ["minecraft:melon"] = "minecraft:melon_slice",
                   ["minecraft:coal_ore"] = "minecraft:coal", ["minecraft:deepslate_coal_ore"] = "minecraft:coal",
                   ["minecraft:iron_ore"] = "minecraft:raw_iron", ["minecraft:deepslate_iron_ore"] = "minecraft:raw_iron",
                   ["minecraft:copper_ore"] = "minecraft:raw_copper", ["minecraft:deepslate_copper_ore"] = "minecraft:raw_copper",
                   ["minecraft:gold_ore"] = "minecraft:raw_gold", ["minecraft:deepslate_gold_ore"] = "minecraft:raw_gold",
                   ["minecraft:nether_gold_ore"] = "minecraft:gold_nugget", ["minecraft:nether_quartz_ore"] = "minecraft:quartz",
                   ["minecraft:diamond_ore"] = "minecraft:diamond", ["minecraft:deepslate_diamond_ore"] = "minecraft:diamond",
                   ["minecraft:emerald_ore"] = "minecraft:emerald", ["minecraft:deepslate_emerald_ore"] = "minecraft:emerald",
                   ["minecraft:lapis_ore"] = "minecraft:lapis_lazuli", ["minecraft:deepslate_lapis_ore"] = "minecraft:lapis_lazuli",
                   ["minecraft:redstone_ore"] = "minecraft:redstone", ["minecraft:deepslate_redstone_ore"] = "minecraft:redstone",
                   ["minecraft:glass"] = false, ["minecraft:glass_pane"] = false, ["minecraft:tinted_glass"] = "minecraft:tinted_glass",
                   ["minecraft:ice"] = false, ["minecraft:packed_ice"] = false, ["minecraft:blue_ice"] = false,
                   ["minecraft:air"] = false, ["minecraft:cave_air"] = false, ["minecraft:void_air"] = false,
                   ["minecraft:water"] = false, ["minecraft:flowing_water"] = false, ["minecraft:lava"] = false,
                   ["minecraft:flowing_lava"] = false, ["minecraft:fire"] = false, ["minecraft:soul_fire"] = false,
                   ["minecraft:bubble_column"] = false, ["minecraft:light"] = false }

-- What digging the block `name` gives (cobblestone for stone, glowstone dust for glowstone, raw iron for iron ore); nil
-- for air, a fluid, or a block that gives nothing (glass, ice: a pickaxe has no silk touch).
function T.digDrop(name)
    if name == nil or DIG_DROP[name] == false then return nil end
    if text.endsWith(name, "_stained_glass") or text.endsWith(name, "_stained_glass_pane") then return nil end
    return DIG_DROP[name] or name
end

-- (#349) CC: Tweaked puts a dug block's drop in the first slot, counting on from the selected one, that is empty or
-- holds it with room: an empty slot ahead of a part stack of it starts a second stack.  When that would happen, the
-- slot of a part stack is selected for the dig: the selected slot to put back after, or nil if nothing changed.
local function joinPartStack(name)
    local drop = T.digDrop(name)
    if not drop then return nil end
    local sel = turtle.getSelectedSlot()
    for i = 0, 15 do
        local s = (sel - 1 + i) % 16 + 1
        local n = turtle.getItemCount(s)
        if n == 0 then break end
        local it = turtle.getItemDetail(s)
        if it and it.name == drop and turtle.getItemSpace(s) > 0 then return nil end
    end
    for s = 1, 16 do
        local n = turtle.getItemCount(s)
        if n > 0 and turtle.getItemSpace(s) > 0 then
            local it = turtle.getItemDetail(s)
            if it and it.name == drop then
                turtle.select(s)
                return sel
            end
        end
    end
    return nil
end

-- Is there a slot for what digging `name` drops: a free one, or a stack of it with room?
local function roomForDrop(name)
    local drop = T.digDrop(name)
    if not drop then return true end
    for s = 1, 16 do
        if turtle.getItemCount(s) == 0 then return true end
        local it = turtle.getItemDetail(s)
        if it and it.name == drop and turtle.getItemSpace(s) > 0 then return true end
    end
    return false
end

-- The wrapped digs: refuse what's protected, look at what's there (the
-- listeners are told it), then dig (with the tool side the caller named,
-- if any).  With T.cfg.digNeedsRoom, a dig with no room for its drop is
-- refused too.  A dig of a block a hoe tills is looked at again after, since
-- the block may still be there, changed.  With T.cfg.equipToDig, a dig that
-- failed for want of a tool puts one aboard on and digs again.  With no
-- block there it says so as the game does and digs nothing, before the
-- tool hook: a dig of air doesn't swap the pickaxe on (ADR-0023).  Not with
-- a hoe on: it tills the dirt under a block of air.
local function hoeOn()
    if not (turtle.getEquippedLeft and turtle.getEquippedRight) then return true end   -- (can't tell without swaps)
    for _, it in ipairs({ turtle.getEquippedLeft() or false, turtle.getEquippedRight() or false }) do
        if it and it.name and text.endsWith(it.name, "_hoe") then return true end
    end
    return false
end
for name, side in pairs(DIG_SIDE) do
    impl[name] = function(...)
        local x, y, z = targetOf(side)
        local area = T.guarded(x, y, z)
        if area then return false, "protected: " .. area end
        local inspect = turtle[INSPECT_SIDE[side]]
        local ok, data = false, nil
        if inspect then ok, data = inspect() end
        if ok and type(data) == "table" and data.name and not T.cfg.digContainers and T.neverDig(data.name) then
            return false, "won't dig " .. data.name .. " (set T.cfg.digContainers = true to allow it)"
        end
        if T.cfg.digNeedsRoom and ok and type(data) == "table" and data.name and not roomForDrop(data.name) then
            return false, "no room for what digging " .. data.name .. " drops: every slot is full (T.cfg.digNeedsRoom; "
                .. "stow or drop something first, or set it false to let drops fall)"
        end
        if inspect and not ok and not hoeOn() then return false, NOTHING_TO_DIG end
        if ok and type(data) == "table" and FLUID[data.name] then return false, NOTHING_TO_DIG end
        needTool()
        local putBack = ok and type(data) == "table" and data.name and joinPartStack(data.name)
        local res = table.pack(raw[name](...))
        if not res[1] and res[2] == NO_TOOL and T.cfg.equipToDig and equipToDig() then res = table.pack(raw[name](...)) end
        if putBack then turtle.select(putBack) end
        return afterwards(function()
            forgetSeen(x, y, z)
            if not (W and W.listeners[1]) then return end
            local was = ok and data and data.name or nil
            local event = { kind = "dig", x = x, y = y, z = z, was = was, state = ok and data and data.state or nil }
            if was and TILLED[was] then
                local now, nowState = lookAt(side)
                if now then event.kind, event.block, event.state = "change", now, nowState end
            end
            tell(event)
        end, table.unpack(res, 1, res.n))
    end
end

-- The wrapped placements: place, then tell the listeners what went where
-- (the item, and what the cell holds now).  A place the game says failed
-- that used the item did place it: true, and what the game said and how
-- many it used.  (CC: Tweaked 1.120 on NeoForge says that of an item that
-- places itself, an AE2 facade: it goes on to its other places to try,
-- and may put a second one on a block nearby.  ccnix-mod fixes it; this
-- is right with the fix or without.)
for name, side in pairs(PLACE_SIDE) do
    impl[name] = function(...)
        local x, y, z = targetOf(side)
        local item
        if W and W.listeners[1] and turtle.getItemDetail then
            local it = turtle.getItemDetail(turtle.getSelectedSlot())
            item = it and it.name
        end
        local slot = turtle.getSelectedSlot and turtle.getSelectedSlot()
        local before = slot and turtle.getItemCount and turtle.getItemCount(slot) or 0
        local res = table.pack(raw[name](...))
        if not res[1] and before > 0 then
            local used = before - turtle.getItemCount(slot)
            if used > 0 then
                res = table.pack(true, string.format("placed, though the game said \"%s\" (it used %d)",
                    tostring(res[2]), used))
            end
        end
        return afterwards(function()
            forgetSeen(x, y, z)
            if not (W and W.listeners[1]) then return end
            local block, state = lookAt(side)
            tell({ kind = "place", x = x, y = y, z = z, item = item, block = block, state = state })
        end, table.unpack(res, 1, res.n))
    end
end

-- The wrapped moves and turns: keep the position.
for name in pairs(MOVE_STEP) do
    impl[name] = function() return afterwards(function() moved(name) end, raw[name]()) end
end
for name, by in pairs(TURN_BY) do
    impl[name] = function() return afterwards(function() turned(by) end, raw[name]()) end
end

-- The wrapped attacks: the tool hook first (T.hooks).
for _, name in ipairs({ "attack", "attackUp", "attackDown" }) do
    impl[name] = function(...)
        needTool()
        return raw[name](...)
    end
end

-- Turn a quarter turn to the right, keeping T.dir and the saved position right.
function T.turnRight() raw.turnRight(); turned(1) end
-- Turn a quarter turn to the left, keeping T.dir and the saved position right.
function T.turnLeft()  raw.turnLeft();  turned(3) end

-- Turn to face heading d (0 to 3, as T.dir) by the shorter way.
function T.face(d)
    if T.dir == d then return end
    if (T.dir + 1) % 4 == d then T.turnRight()
    elseif (T.dir + 3) % 4 == d then T.turnLeft()
    else T.turnRight(); T.turnRight() end
end

-- Face toward an adjacent column.
function T.faceToward(x, z)
    local dx, dz = x - T.pos.x, z - T.pos.z
    if dz == 1 then T.face(0) elseif dx == 1 then T.face(1)
    elseif dz == -1 then T.face(2) else T.face(3) end
end

-- The position as "(x,y,z)".
function T.posString()
    return string.format("(%d,%d,%d)", T.pos.x, T.pos.y, T.pos.z)
end

-- The heading is really d (a program worked it out from what's round the
-- turtle: the saved one can be off after a stop between a turn and its
-- save, or a turtle put back by hand).
--
-- Only the heading was wrong: the frame, and the map, protected areas and
-- chests kept in it, stay as they are (the program worked d out from its
-- own layout, which is in that frame).
function T.setDir(d)
    T.dir = d
    T.savePos()
end

-- What's beside the turtle, by quarter turns to the right of the way it faces:
-- seen[a] is the inspect data at a turns, or false for air.
--
-- For checking the heading, so it turns with the raw turtle calls (which leave
-- it facing as it was) and T.dir isn't touched.
function T.lookAround()
    local seen = {}
    for a = 0, 3 do
        local ok, data = turtle.inspect()
        seen[a] = ok and data or false
        raw.turnRight()
    end
    return seen
end

--------------------------------------------------------------------------
-- Fuel
--------------------------------------------------------------------------
-- Is there fuel for n moves?  (Always, with fuel turned off.)
function T.hasFuel(n)
    local level = turtle.getFuelLevel()
    return level == "unlimited" or level >= n
end

-- Burn the selected slot's items one at a time until the tank holds
-- `target`.  It stops when a burn doesn't raise the level: a full tank
-- burns nothing, and turtle.refuel still answers true.
local function burnTo(target)
    while turtle.getFuelLevel() < target do
        local before = turtle.getFuelLevel()
        if not turtle.refuel(1) or turtle.getFuelLevel() <= before then break end
    end
end

-- Burn fuel from the inventory until the tank holds `target`.  Only what
-- T.fuel lists is burnt: logs, planks, sticks, chests and crafting tables
-- burn too, but they're what chests and torches are made from.
--
-- A target over the tank's limit fills the tank and answers false.
function T.refuelTo(target)
    if turtle.getFuelLevel() == "unlimited" then return true end
    if turtle.getFuelLevel() >= target then return true end
    local asked = target
    local limit = turtle.getFuelLimit and turtle.getFuelLimit()
    if type(limit) == "number" then target = math.min(target, limit) end
    local sel = turtle.getSelectedSlot()
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it and T.fuel[it.name] then
            turtle.select(slot)
            if turtle.refuel(0) then burnTo(target) end
        end
        if turtle.getFuelLevel() >= target then break end
    end
    turtle.select(sel)
    return turtle.getFuelLevel() >= asked
end

-- Fuel to get home from here: straight-line moves by default.  Programs
-- that travel at a set height or dig down to a chest override it.
function T.homeCost()
    return math.abs(T.pos.x) + math.abs(T.pos.y) + math.abs(T.pos.z)
end

-- Set by a program: function() that goes home, refuels and comes back to
-- exactly where it was (see ensureFuel).
T.fuelTrip = nil
local onFuelTrip = false

-- Called before every move: when the tank is short of the trip home plus T.cfg.fuelMargin, tops it
-- up from the inventory; if that isn't enough, runs T.fuelTrip, else waits for the user once truly out.
--
-- On the trip itself, or with no T.fuelTrip set, it waits for the user once truly out, rather than
-- starting another trip.
function T.ensureFuel()
    local level = turtle.getFuelLevel()
    if level == "unlimited" then return end
    local need = T.cfg.lowFuel
    if onFuelTrip then need = 1                 -- budgeted for already: just don't stall
    elseif T.fuelTrip then need = math.max(need, T.homeCost() + T.cfg.fuelMargin) end
    if level >= need then return end
    T.refuelTo(math.max(need, T.cfg.topupFuel))
    if turtle.getFuelLevel() >= need then return end
    if T.fuelTrip and not onFuelTrip then
        onFuelTrip = true
        local ok, err = pcall(T.fuelTrip)
        onFuelTrip = false
        if not ok then error(err, 0) end
        if turtle.getFuelLevel() >= T.cfg.lowFuel then return end
    end
    while not T.refuelTo(T.cfg.topupFuel) and turtle.getFuelLevel() < need do
        print("Out of fuel at " .. T.posString() .. ". Add fuel, then press a key.")
        os.pullEvent("key")
    end
end

-- Fuel in tank plus the fuel value of the T.fuel items in the inventory.
-- Burns nothing.
function T.totalFuelAvailable()
    if turtle.getFuelLevel() == "unlimited" then return math.huge end
    local total = turtle.getFuelLevel()
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it and T.fuel[it.name] then total = total + (T.FUEL_VALUE[it.name] or 80) * it.count end
    end
    return total
end

-- Block until at least `needed` fuel is available (tank + inventory),
-- filling the tank up to `needed` from inventory first.
function T.requireFuel(needed)
    while true do
        T.refuelTo(needed)
        if T.totalFuelAvailable() >= needed then return end
        print(string.format("Need ~%d fuel on board; have %s. Add fuel, then press a key.",
            needed, tostring(turtle.getFuelLevel())))
        os.pullEvent("key")
    end
end

--------------------------------------------------------------------------
-- Tool upgrades
--
-- turtle.dig() with no side tries the LEFT tool first and only falls back
-- to the right if that fails.  With a pickaxe and a hoe both equipped, a
-- left-hand pickaxe will happily break the dirt the hoe was meant to till.
-- So rather than guess sides, usePrimaryTool() makes the program's tool
-- the ONLY tool equipped: any other tool is parked in the inventory for
-- the duration and restored afterwards.  Non-tool upgrades (chunky,
-- modem, ...) are never touched.
--------------------------------------------------------------------------
local TOOL_SUFFIXES = { "_pickaxe", "_hoe", "_shovel", "_axe", "_sword" }

-- Is the item `name` a tool (a pickaxe, hoe, shovel, axe or sword)?
function T.isTool(name)
    if not name then return false end
    for _, suffix in ipairs(TOOL_SUFFIXES) do
        if text.endsWith(name, suffix) then return true end
    end
    return false
end

-- The tools a swap has parked in the inventory (T.withTool, T.equipPeripheral) until it puts them back, by name: the
-- turtle's own, kept whatever T.cfg.tools says.  On the turtle table, so every copy of the library sees the same.
local parkHolder = turtle or {}
local parked = parkHolder._ccnixParked
if not parked then
    parked = {}
    parkHolder._ccnixParked = parked
end
local function park(name) parked[name] = (parked[name] or 0) + 1 end
local function unpark(name)
    local n = (parked[name] or 0) - 1
    parked[name] = n > 0 and n or nil
end

-- `what`, here and in the inventory helpers below, names an item or is a
-- function(name, item) that picks one.
local function picks(what, it)
    if type(what) == "function" then return what(it.name, it) end
    return it.name == what
end

-- The first empty slot, or nil if there is none.
function T.emptySlot()
    for slot = 1, 16 do
        if turtle.getItemCount(slot) == 0 then return slot end
    end
end

-- The first slot holding `what` (an item name, or a function(name, item) that picks one); nil if none.
function T.findSlot(what)
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it and picks(what, it) then return slot end
    end
end
local findEmptySlot, findItemSlot = T.emptySlot, T.findSlot

local function equipSide(side)
    if side == "left" then return turtle.equipLeft() else return turtle.equipRight() end
end

-- Name of the item equipped on `side`, or nil.  Uses getEquippedLeft/Right
-- (CC:Tweaked 1.110+); older versions are probed by swapping through an
-- empty slot, which needs one free slot.
function T.equipped(side)
    if turtle.getEquippedLeft then
        local it
        if side == "left" then it = turtle.getEquippedLeft() else it = turtle.getEquippedRight() end
        return it and it.name or nil
    end
    local empty = findEmptySlot()
    if not empty then error("Need one empty inventory slot to inspect tool upgrades", 0) end
    local sel = turtle.getSelectedSlot()
    turtle.select(empty)
    local name
    if equipSide(side) then
        local it = turtle.getItemDetail(empty)
        name = it and it.name
        equipSide(side)                   -- put it straight back
    end
    turtle.select(sel)
    return name
end

-- A tool whose name ends with `suffix` ("_pickaxe"): the one equipped,
-- else the first in the inventory; nil if there's none.
function T.findTool(suffix)
    for _, side in ipairs({ "left", "right" }) do
        local name = T.equipped(side)
        if name and text.endsWith(name, suffix) then return name end
    end
    local slot = T.findSlot(function(n) return text.endsWith(n, suffix) end)
    return slot and turtle.getItemDetail(slot).name or nil
end

-- Equip `name` from the inventory if it isn't already, unequip any OTHER
-- tool into the inventory, and return a function that restores the
-- original arrangement.  Errors if the tool is nowhere on the turtle.
--
-- The tool hook (T.hooks.tool) is called first.
function T.usePrimaryTool(name)
    needTool()
    local before = { left = T.equipped("left"), right = T.equipped("right") }
    local sel = turtle.getSelectedSlot()
    local freed

    local off = {}
    for _, side in ipairs({ "left", "right" }) do
        local item = before[side]
        if item and item ~= name and T.isTool(item) then
            local empty = findEmptySlot()
            if not empty then error("Need an empty inventory slot to unequip the " .. item, 0) end
            turtle.select(empty)
            equipSide(side)
            park(item)
            off[#off + 1] = item
            freed = freed or side
        end
    end

    if before.left ~= name and before.right ~= name then
        local slot = findItemSlot(name)
        if not slot then
            turtle.select(sel)
            error(name .. " is neither equipped nor in the inventory", 0)
        end
        local side = freed
            or (before.right == nil and "right")
            or (before.left == nil and "left")
        if not side then
            turtle.select(sel)
            error("Both sides hold non-tool upgrades; no room to equip " .. name, 0)
        end
        turtle.select(slot)
        equipSide(side)
    end
    turtle.select(sel)

    return function()
        local cur = turtle.getSelectedSlot()
        for _, side in ipairs({ "left", "right" }) do
            local want = before[side]
            if T.equipped(side) ~= want then
                local slot = want and findItemSlot(want) or findEmptySlot()
                if slot then turtle.select(slot); equipSide(side) end
            end
        end
        turtle.select(cur)
        for _, item in ipairs(off) do unpark(item) end
        off = {}
    end
end

-- Run fn with `name` as the only equipped tool, restoring the original
-- tools afterwards even if fn errors (the error is re-thrown).
function T.withTool(name, fn)
    local restore = T.usePrimaryTool(name)
    local ok, err = pcall(fn)
    restore()
    if not ok then error(err, 0) end
end

-- Back-compat: equip `name` onto `side` from the inventory, if present.
function T.equipTool(name, side)
    local slot = findItemSlot(name)
    if not slot then return false end
    local sel = turtle.getSelectedSlot()
    turtle.select(slot)
    local ok = equipSide(side or "right")
    turtle.select(sel)
    return ok
end

--------------------------------------------------------------------------
-- Peripheral upgrades.  A Geo Scanner, a chat box or a crafting table: CC
-- attaches one only while it is equipped, so using one takes a swap in and
-- a swap back.  The upgrade that comes off goes into the slot the new one
-- came from, so no free slot is needed unless the new one is a stack.
-- A chunk controller keeps the chunks round the turtle loaded, so it is
-- never taken off; nor is the upgrade on a side named in T.cfg.keepSide
-- (a side, "left" or "right", or a list of them).
--------------------------------------------------------------------------
local KEEP_UPGRADES = { ["advancedperipherals:chunk_controller"] = true }
local EQUIP_SIDES = { "left", "right" }

-- Is the upgrade `held` on `side` one to leave on?
local function upgradeKept(side, held)
    local keep = T.cfg.keepSide
    if keep == side then return true end
    if type(keep) == "table" then
        for _, s in ipairs(keep) do
            if s == side then return true end
        end
    end
    return held ~= nil and KEEP_UPGRADES[held] == true
end

-- Wait up to two seconds for a peripheral to show up on `side` (an
-- upgrade can take a moment after it is equipped: ask until it has
-- methods).  Returns the wrapped peripheral, or nil.
local function waitForPeripheral(side)
    for _ = 1, 20 do
        if peripheral.getType(side) then
            local methods = peripheral.getMethods(side)
            if methods and #methods > 0 then return peripheral.wrap(side) end
        end
        sleep(0.1)
    end
    return nil
end

-- Equip the item `name` on the side that holds no chunk controller (or kept side), and wait for
-- it to show up.  Returns the peripheral and a function that puts back what was there, or nil and why.
--
-- It prefers an empty side, then one with a tool, then another upgrade; opts.free = true takes only an
-- empty side or a tool's, so no upgrade comes off (a modem, a scanner).  Call the returned function
-- when done (calling it again does nothing): it returns true, or false and why it left the side as it
-- is: something else was equipped there since (that stays on), or what was there is gone or won't go
-- on (of several by that name, the first that equips goes back).  The reasons for nil: not on board,
-- a tool rather than a peripheral, both sides kept, no free slot for what comes off, or it never showed up.
function T.equipPeripheral(name, opts)
    local badOpts = T.checkOpts("equipPeripheral", opts, { "free" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    if T.isTool(name) then return nil, name .. " is a tool, not a peripheral (T.withTool)" end
    local before = { left = T.equipped("left"), right = T.equipped("right") }
    for _, side in ipairs(EQUIP_SIDES) do
        if before[side] == name then
            local p = waitForPeripheral(side)
            if p then return p, function() return true end end
            return nil, "the " .. name .. " on the " .. side .. " isn't showing up as a peripheral"
        end
    end
    local slot = T.findSlot(name)
    if not slot then return nil, "no " .. name .. " on board" end
    local side, rank
    for _, s in ipairs(EQUIP_SIDES) do
        local held = before[s]
        if not upgradeKept(s, held) then
            local r = held == nil and 0 or (T.isTool(held) and 1 or 2)
            if (not rank or r < rank) and not (opts.free and r == 2) then side, rank = s, r end
        end
    end
    if not side and opts.free then
        return nil, string.format("neither side is free (left %s, right %s; an upgrade stays on): nowhere to put the %s",
            before.left or "empty", before.right or "empty", name)
    elseif not side then
        return nil, "both sides hold an upgrade to keep (a chunk controller or T.cfg.keepSide): nowhere to put the " .. name
    end
    local was = before[side]
    if was and turtle.getItemCount(slot) > 1 and not T.emptySlot() then
        return nil, "no free slot for the " .. was .. " that comes off the " .. side
    end
    local sel = turtle.getSelectedSlot()
    turtle.select(slot)
    local ok, err = equipSide(side)
    turtle.select(sel)
    if not ok then return nil, "couldn't equip the " .. name .. (err and (": " .. tostring(err)) or "") end
    local tool = was and T.isTool(was) and was
    if tool then park(tool) end
    local done = false
    -- Puts back what was on the side, only while the side still holds the `name` put on (one equipped there since, by
    -- hand or by code, stays on).  `was` goes back from the first slot holding one that equips (a damaged or enchanted
    -- tool isn't an upgrade, so the next is tried); a side that was empty is emptied into an empty slot.  True, or
    -- false and why, the side left as it is (a tool that didn't go back stays the turtle's own while it's aboard).
    local function restore()
        if done then return true end
        done = true
        local function settle(back, why)
            if tool and (back or not T.findSlot(tool)) then unpark(tool) end
            return back, why
        end
        local known, now = pcall(T.equipped, side)
        if known and now ~= name then
            return settle(false, string.format("when it was to be put back, the %s side held %s, not the %s put on: left as it was, %s", side,
                now and ("the " .. now) or "nothing", name, was and ("and the " .. was .. " not put back") or "not emptied"))
        end
        local undo = was and ("put the " .. was .. " back on the " .. side) or ("take the " .. name .. " off the " .. side)
        local from = {}
        for slot = 1, 16 do
            local it = turtle.getItemDetail(slot)
            if was and it and it.name == was then from[#from + 1] = slot end
        end
        if not was then from[1] = T.emptySlot() end
        if #from == 0 then return settle(false, "couldn't " .. undo .. (was and ": it isn't on board" or ": no empty slot")) end
        local cur, ok, err = turtle.getSelectedSlot(), false, nil
        for _, slot in ipairs(from) do
            turtle.select(slot)
            ok, err = equipSide(side)
            if ok then break end
        end
        turtle.select(cur)
        if ok then return settle(true) end
        return settle(false, "couldn't " .. undo .. ": " .. (#from > 1 and ("none of the " .. #from .. " aboard would go on: ") or "")
            .. tostring(err or "it wouldn't go on"))
    end
    local p = waitForPeripheral(side)
    if not p then
        local back, notBack = restore()
        return nil, "the " .. name .. " didn't show up as a peripheral on the " .. side .. (back and "" or ("; " .. notBack))
    end
    return p, restore
end

-- Run fn(peripheral) with the item `name` equipped as a peripheral, and put back
-- what was on that side afterwards.  Returns true and what fn returned, or nil
-- and why it couldn't equip (see T.equipPeripheral).
--
-- The side is put back even if fn errors (the error is re-thrown).  When it
-- can't be (fn equipped something else there, or what was there is gone),
-- the side is left as it is and why is printed.
function T.withPeripheral(name, fn)
    local p, restore = T.equipPeripheral(name)
    if not p then return nil, restore end
    local res = table.pack(pcall(fn, p))
    local back, notBack = restore()
    if not back then print("T.withPeripheral: " .. tostring(notBack)) end
    if not res[1] then error(res[2], 0) end
    return true, table.unpack(res, 2, res.n)
end

-- The tools a dig can put on (T.cfg.equipToDig), best first: a pickaxe digs whatever a turtle can.
local DIG_TOOLS = { "_pickaxe", "_shovel", "_axe", "_hoe" }
local toldEquip = false                -- (said once a session that a dig put a tool on)

-- For a dig that failed for want of a tool (T.cfg.equipToDig): put a tool aboard on, on the side that holds no
-- chunk controller (nor T.cfg.keepSide's), an empty side first, else the other upgrade's (a modem or scanner, which
-- goes into the tool's slot).  The tools are those T.cfg.tools names (every one, unset), a pickaxe first; one that
-- won't go on (damaged or enchanted) is passed over for the next.  Says so the first time.  True if one went on.
equipToDig = function()
    -- (an old CC:Tweaked asks the sides by a swap through an empty slot: with none, no tool goes on)
    local okL, left = pcall(T.equipped, "left")
    local okR, right = pcall(T.equipped, "right")
    if not (okL and okR) then return false end
    local before = { left = left, right = right }
    local side, rank
    for _, s in ipairs(EQUIP_SIDES) do
        local held = before[s]
        if not upgradeKept(s, held) then
            local r = held == nil and 0 or (T.isTool(held) and 1 or 2)
            if not rank or r < rank then side, rank = s, r end
        end
    end
    if not side then return false end
    local slots, taken = {}, {}
    for _, suffix in ipairs(DIG_TOOLS) do
        for slot = 1, 16 do
            local it = turtle.getItemDetail(slot)
            if it and not taken[slot] and text.endsWith(it.name, suffix) and (T.cfg.tools == nil or listed(T.cfg.tools, it.name)) then
                slots[#slots + 1], taken[slot] = { slot = slot, name = it.name }, true
            end
        end
    end
    local sel = turtle.getSelectedSlot()
    for _, c in ipairs(slots) do
        turtle.select(c.slot)
        if equipSide(side) then
            turtle.select(sel)
            if not toldEquip then
                toldEquip = true
                print(string.format("A dig put the %s on the %s (T.cfg.equipToDig)%s.", c.name, side,
                    before[side] and string.format("; the %s it took off is in slot %d", before[side], c.slot) or ""))
            end
            return true
        end
    end
    turtle.select(sel)
    return false
end

--------------------------------------------------------------------------
-- Low-level moves.  Each keeps T.pos in sync, cuts through T.diggable
-- blocks, attacks mobs, and returns false and why if blocked by anything else.
--------------------------------------------------------------------------
-- The words for each move in a reason, and the side the turtle looks at for it
local MOVE_WORD = { up = "up", down = "down", forward = "forward", back = "back" }
local MOVE_SIDE = { up = "up", down = "down", forward = "front" }
local MOVE_DIG = { up = "digUp", down = "digDown", forward = "dig" }

-- Look at the cell a move goes into: true if the move may go on (nothing there, or a block T.diggable lists,
-- dug), and the dig's reason if that dig failed; or false and why the block stops it.
local function clearWay(move)
    local side = MOVE_SIDE[move]
    local ok, data = turtle[INSPECT_SIDE[side]]()
    if not ok then return true end
    local x, y, z = targetOf(side)
    local at = data.name .. " at " .. x .. "," .. y .. "," .. z
    if not listed(T.diggable, data.name) then return false, "blocked by " .. at end
    local dug, why = impl[MOVE_DIG[move]]()
    if not dug and why then return true, "couldn't dig " .. at .. ": " .. tostring(why) end
    return true
end

-- Why a move that was tried came to nothing: no fuel, the dig that failed, or what the turtle said.
local function stuck(move, digWhy, why)
    local level = turtle.getFuelLevel()
    if level ~= "unlimited" and level < 1 then return "no fuel" end
    if digWhy then return digWhy end
    return "can't move " .. MOVE_WORD[move] .. ": " .. (why or "something is in the way")
end

-- Something in the way of a move into an open cell ("Movement obstructed": a mob, a player, a minecart): for the
-- first T.cfg.waitBeforeHit real seconds it is waited for (a player steps aside: lib/realtime, at any server tick rate),
-- then hit.  `state.waited` keeps the time across tries.  True when it hit.  The game refuses a move this way only
-- when computercraft-server.toml has turtle.can_push = false (or the entity can't be pushed): by default it pushes.
local function inTheWay(why, hit, state)
    if why and tostring(why):find("obstructed", 1, true) and state.waited < (T.cfg.waitBeforeHit or 0) then
        realtime.sleep(0.5)
        state.waited = state.waited + 0.5
        return false
    end
    hit()
    sleep(0.3)
    return true
end

-- One move with fuel first: look, dig what T.diggable lists, move, waiting for and then attacking what's in the way.
local function step(move, attack)
    T.ensureFuel()
    local digWhy, why
    local hits, state = 0, { waited = 0 }
    while hits < 5 do
        local clear, said = clearWay(move)
        if not clear then return false, said end
        digWhy = said
        local moved_, rawWhy = raw[move]()
        if moved_ then moved(move); return true end
        why = rawWhy
        if inTheWay(rawWhy, attack, state) then hits = hits + 1 end
    end
    return false, stuck(move, digWhy, why)
end

-- Move up one block, digging what T.diggable lists and attacking what's in the way (fuel first): true, or false and
-- why.  It stops at T.cfg.maxHeight, 16 above the start by default.
--
-- Why is "maxHeight 16 reached (T.cfg.maxHeight)" (set it higher to climb), "blocked by <block> at x,y,z",
-- "couldn't dig ...", "can't move up: ..." or "no fuel".
function T.up()
    if T.pos.y >= T.cfg.maxHeight then return false, "maxHeight " .. T.cfg.maxHeight .. " reached (T.cfg.maxHeight)" end
    return step("up", turtle.attackUp)
end

-- Move down one block, digging what T.diggable lists and attacking what's in the way (fuel first): true, or false
-- and why.  It stops at T.cfg.maxDrop, 12 below the start by default.
--
-- Why is "maxDrop 12 reached (T.cfg.maxDrop)", "blocked by <block> at x,y,z" or the others T.up gives.
function T.down()
    if T.pos.y <= -T.cfg.maxDrop then return false, "maxDrop " .. T.cfg.maxDrop .. " reached (T.cfg.maxDrop)" end
    return step("down", turtle.attackDown)
end

-- Move forward one block, digging what T.diggable lists and attacking what's in the way (fuel first): true, or false
-- and why ("blocked by <block> at x,y,z", "couldn't dig ...", "can't move forward: ..." or "no fuel").
function T.forward()
    return step("forward", turtle.attack)
end

-- Back up a block without turning (saves turning round to go back the
-- way it came).  It can't see or dig behind it: false and why if anything is
-- there ("can't move back: something is in the way").
function T.back()
    T.ensureFuel()
    local ok, why = raw.back()
    if not ok then return false, stuck("back", nil, why) end
    moved("back")
    return true
end

-- Sink until resting on something solid.
function T.settle()
    while T.down() do end
end

-- Climb or sink to height y in the current column.
function T.toY(y)
    while T.pos.y < y and T.up() do end
    while T.pos.y > y and T.down() do end
    return T.pos.y == y
end

-- Return to y = 0.
function T.toStartHeight()
    T.toY(0)
end

-- What is directly below: a block name (or "air"), plus inspect details.
function T.below()
    local ok, d = turtle.inspectDown()
    if not ok then return "air" end
    return d.name, d
end

-- Check an opts table against the option names fn takes: nil when each key is one of them, else "<fn> has no
-- option <key> (it takes: a, b, c)".  Every T function with opts refuses an unknown one so.
--
-- (ADR-0024 D1, #439) A misspelt option fails loudly rather than doing nothing.  opts nil passes; something other
-- than a table doesn't.  `names` is a list of option names.  A helper of yours can check its own opts with it too.
function T.checkOpts(fn, opts, names)
    if opts == nil then return nil end
    if type(opts) ~= "table" then return fn .. "'s options are a table, not " .. type(opts) end
    local takes = {}
    for _, name in ipairs(names) do takes[name] = true end
    for _, key in ipairs(tables.sortedKeys(opts, function(a, b) return tostring(a) < tostring(b) end)) do
        if not takes[key] then
            return fn .. " has no option " .. tostring(key) .. " (it takes: " .. table.concat(tables.sortedKeys(takes), ", ") .. ")"
        end
    end
    return nil
end

--------------------------------------------------------------------------
-- Six directions: 0..3 as T.dir (0 = +z ahead, 1 = +x right, 2 = -z,
-- 3 = -x), plus "up" and "down".  Looking, digging, placing or moving in
-- one faces it first (up and down need no turn).  Positions are
-- { x, y, z } tables; T.posKey makes a table key of one (T.ckey does the
-- same for columns).
--------------------------------------------------------------------------
T.DELTA = {
    [0] = { 0, 0, 1 }, [1] = { 1, 0, 0 }, [2] = { 0, 0, -1 }, [3] = { -1, 0, 0 },
    up = { 0, 1, 0 }, down = { 0, -1, 0 },
}
T.OPP = { [0] = 2, [1] = 3, [2] = 0, [3] = 1, up = "down", down = "up" }

-- The direction a side (CC's "front", "top", "bottom", as for chests) is
-- in from the turtle as it faces now.
function T.sideDir(side)
    if side == "top" then return "up" end
    if side == "bottom" then return "down" end
    return T.dir
end

-- An error for a cell given as something else, saying what was meant: T.posKey({ 1, 2, 3 }) is a list, not a cell.
local function cellWanted(fn, got)
    local was = type(got) ~= "table" and tostring(got)
        or (got[1] ~= nil and ("a list { " .. tostring(got[1]) .. ", " .. tostring(got[2]) .. ", " .. tostring(got[3]) .. " }"))
        or "a table with no x"
    local hint = type(got) == "table" and got[1] ~= nil
        and (": write { x = " .. tostring(got[1]) .. ", y = " .. tostring(got[2]) .. ", z = " .. tostring(got[3]) .. " }") or ""
    error(fn .. " wants a cell { x =, y =, z = }, not " .. was .. hint, 3)
end

-- A copy of T.pos, by name: { x = , y = , z = } (p.x, not p[1]).
function T.here() return { x = T.pos.x, y = T.pos.y, z = T.pos.z } end
-- Is the turtle at p ({ x, y, z })?
function T.at(p)
    if type(p) ~= "table" or p.x == nil then cellWanted("T.at", p) end
    return T.pos.x == p.x and T.pos.y == p.y and T.pos.z == p.z
end
-- The key "x,y,z" for a position p.
function T.posKey(p)
    if type(p) ~= "table" or p.x == nil then cellWanted("T.posKey", p) end
    return p.x .. "," .. p.y .. "," .. p.z
end
-- Inverse of posKey: the x, y, z of "x,y,z" (whole numbers, as posKey
-- writes them); nil if k isn't one.
function T.keyPos(k)
    local part = text.split(k, ",", true)
    if #part ~= 3 then return nil end
    return convert.toInteger(part[1]), convert.toInteger(part[2]), convert.toInteger(part[3])
end
-- The taxicab distance between two positions.
function T.dist(a, b)
    if type(a) ~= "table" or a.x == nil then cellWanted("T.dist", a) end
    if type(b) ~= "table" or b.x == nil then cellWanted("T.dist", b) end
    return math.abs(a.x - b.x) + math.abs(a.y - b.y) + math.abs(a.z - b.z)
end

-- The block next to the turtle in direction d.
function T.neighbour(d)
    local v = T.DELTA[d]
    return { x = T.pos.x + v[1], y = T.pos.y + v[2], z = T.pos.z + v[3] }
end

-- The direction from the turtle to the block next to it at p.
function T.dirTo(p)
    if p.x > T.pos.x then return 1 elseif p.x < T.pos.x then return 3
    elseif p.y > T.pos.y then return "up" elseif p.y < T.pos.y then return "down"
    elseif p.z > T.pos.z then return 0 else return 2 end
end

-- Face direction d (0 to 3, "up" or "down") and inspect there: returns turtle.inspect's ok, data.
--
-- What it sees is remembered a while (the last 256 cells), so T.liquidNear knows of lava the turtle looked at even
-- with no map; and with the map module loaded and a map on disk, it goes in the map too (a look never starts one).
function T.look(d)
    local ok, data
    if d == "up" then ok, data = turtle.inspectUp()
    elseif d == "down" then ok, data = turtle.inspectDown()
    else
        T.face(d)
        ok, data = turtle.inspect()
    end
    local v = T.DELTA[d]
    if v then
        local seenOk = ok and type(data) == "table" and data.name
        local x, y, z = T.pos.x + v[1], T.pos.y + v[2], T.pos.z + v[3]
        local name = seenOk and data.name or "minecraft:air"
        noteSeen(x, y, z, name, seenOk and data.state or nil)
        local map = rawget(T, "map")
        -- (a block's state replaces the one the map had: {} when it has none)
        if map and fs.exists(T.dataPath(T.MAP_DIR)) then pcall(map.set, x, y, z, name, seenOk and (data.state or {}) or nil) end
    end
    return ok, data
end

-- Face direction d (0 to 3, "up" or "down") and dig there, through the wrapped dig, so a protected
-- area holds.  Returns turtle.dig's results (false and why if it can't).
function T.digDir(d)
    if d == "up" then return impl.digUp() end
    if d == "down" then return impl.digDown() end
    T.face(d)
    return impl.dig()
end

-- Face direction d (0 to 3, "up" or "down") and place the selected item there; text is written on a sign.
-- Returns turtle.place's results; one the game says failed that used the item is true (an AE2 facade).
--
-- The second value then says what the game said and how many it used: a facade's place may use a second one, on a
-- block nearby (CC: Tweaked's place on NeoForge; ccnix-mod fixes it at the source).
function T.placeDir(d, text)
    if d == "up" then return impl.placeUp(text) end
    if d == "down" then return impl.placeDown(text) end
    T.face(d)
    return impl.place(text)
end

-- Face direction d (0 to 3, "up" or "down") and attack there.  Returns turtle.attack's results.
function T.attackDir(d)
    if d == "up" then return turtle.attackUp() end
    if d == "down" then return turtle.attackDown() end
    T.face(d)
    return turtle.attack()
end

-- Face direction d (0 to 3, "up" or "down") and pick up items there.  Returns turtle.suck's results.
function T.suckDir(d)
    if d == "up" then return turtle.suckUp() end
    if d == "down" then return turtle.suckDown() end
    T.face(d)
    return turtle.suck()
end

-- Move one block in direction d (T.up/T.down/T.forward: digging what
-- T.diggable allows, attacking what's in the way).
function T.moveDir(d)
    if d == "up" then return T.up() end
    if d == "down" then return T.down() end
    T.face(d)
    return T.forward()
end

--------------------------------------------------------------------------
-- Moving to a cell in three dimensions, and saying why it stopped
--------------------------------------------------------------------------
-- For each axis letter of an order: the position field, and the direction
-- toward more and toward less
local AXIS = { x = { "x", 1, 3 }, y = { "y", "up", "down" }, z = { "z", 0, 2 } }

-- What moveTo goes round by default: lava, fire and doors (a turtle
-- can't open one), and the player's furnishings, which a run that may
-- dig would otherwise dig on its way: ladders, trapdoors, fence gates,
-- signs (standing, on a wall, hanging), lanterns, torches (on a wall,
-- soul and redstone too) and rails.  (Not sea lanterns or jack
-- o'lanterns: those are blocks to build with.)  The hazards alone are
-- T.HAZARDS: a route that fails for the furnishings is tried again
-- without them, to say where a way would go (tl.path).
local HAZARDS = { "minecraft:lava", "minecraft:flowing_lava", "minecraft:fire", "minecraft:soul_fire", "*_door" }
local DEFAULT_AVOID = { "*ladder", "*_trapdoor", "*_fence_gate", "*_sign", "lantern", "soul_lantern", "torch", "*_torch", "*rail*" }
for i, g in ipairs(HAZARDS) do table.insert(DEFAULT_AVOID, i, g) end
T.DEFAULT_AVOID = DEFAULT_AVOID           -- (tl.path routes round the same by default)
T.HAZARDS = HAZARDS

T.nameTest = nameTest                     -- (tl.path reads opts.dig and opts.avoid the same way)

--------------------------------------------------------------------------
-- Liquids and falling blocks: what opening a cell lets in or brings down
--------------------------------------------------------------------------
-- What flows into a cell opened beside it or under it, and the word a refusal uses: lava at any level, and water
-- from a source (water whose state gives no level above 0; a scan gives none, so the map's water counts)
local LIQUID_WORD = { ["minecraft:lava"] = "lava", ["minecraft:flowing_lava"] = "lava", ["minecraft:water"] = "water" }
local SOURCE_ONLY = { ["minecraft:water"] = true }
-- The sides of a cell liquid comes in by (what is below doesn't flow up)
local LIQUID_SIDES = { 0, 1, 2, 3, "up" }

-- The blocks that fall when what is under them goes (names, and globs for the families)
local fallingTest = nameTest({
    "minecraft:sand", "minecraft:red_sand", "minecraft:gravel", "minecraft:suspicious_sand", "minecraft:suspicious_gravel",
    "minecraft:*_concrete_powder", "minecraft:anvil", "minecraft:chipped_anvil", "minecraft:damaged_anvil",
    "minecraft:dragon_egg", "minecraft:pointed_dripstone",
})

-- The block in a cell as far as the turtle knows: what it looked at lately, else what the map holds (if one is
-- loaded); its name and state, or nil.
local function knownAt(x, y, z)
    local s = seen.cells[x .. "," .. y .. "," .. z]
    if s then return s.name, s.state end
    local map = rawget(T, "map")
    if not map then return nil end
    local name, state = map.get(x, y, z)
    if name then return name, type(state) == "table" and state or nil end
    return nil
end

-- Would this block, beside an opened cell, flow into it?  The word for what flows ("lava", "water"), or nil.
local function flowsIn(name, state)
    local word = LIQUID_WORD[name]
    if word and SOURCE_ONLY[name] and type(state) == "table" and state.level ~= nil and tonumber(state.level) ~= 0 then
        return nil
    end
    if not word and type(state) == "table" and state.waterlogged == true then word = "water" end
    return word
end

-- The liquid that would flow into the cell x, y, z (or a table { x, y, z }) if it were opened: its name and cell, or nil.
--
-- Lava, or a water source (a waterlogged block too), beside the cell or above it, as far as the map and what the
-- turtle looked at lately (T.look) know.  Lava under it doesn't flow up, so it isn't counted; water whose state says
-- it is flowing isn't either (the map's water from a scan has no state, so it counts as a source).  T.moveTo and
-- T.travel refuse to dig such a cell on their way unless opts.liquid, T.digCell too, and T.harvest leaves it.
function T.liquidNear(x, y, z)
    if type(x) == "table" then x, y, z = x.x, x.y, x.z end
    for _, d in ipairs(LIQUID_SIDES) do
        local v = T.DELTA[d]
        local nx, ny, nz = x + v[1], y + v[2], z + v[3]
        local name, state = knownAt(nx, ny, nz)
        if name and flowsIn(name, state) then return name, nx, ny, nz end
    end
    return nil
end

-- Does this block fall when what is under it goes (sand, gravel, concrete powder, an anvil, ...)?
function T.isFalling(name)
    return type(name) == "string" and fallingTest(name)
end

-- The refusal of a dig of the block `name` at `cell` that would let liquid in, or nil if none would.
local function liquidRefusal(name, cell)
    local lq, lx, ly, lz = T.liquidNear(cell.x, cell.y, cell.z)
    if not lq then return nil end
    local word = flowsIn(lq, select(2, knownAt(lx, ly, lz))) or "liquid"
    return "digging " .. name .. " at " .. T.posKey(cell) .. " would release " .. word .. " at " .. lx .. "," .. ly .. ","
        .. lz .. " (opts.liquid = true digs it anyway)"
end

-- A warning for a dig at `cell` with a falling block known over it, added to the list `warn` (once a cell).
local function warnFalling(warn, cell)
    if not warn or warn[T.posKey(cell)] then return end
    local over = knownAt(cell.x, cell.y + 1, cell.z)
    if over and T.isFalling(over) then
        warn[T.posKey(cell)] = true
        warn[#warn + 1] = "dug " .. T.posKey(cell) .. " under " .. over .. ", which may fall into it"
    end
end

-- The cells of a list or set (opts.digOnly) as a set of "x,y,z" keys, or nil and why.
--
-- Each is "x,y,z" or { x, y, z } (fields or the three numbers in order); a set's keys are "x,y,z" too, and one cell
-- { x =, y =, z = } on its own will do.
function T.cellSet(spec)
    if type(spec) ~= "table" then return nil, "cells are a list or set of \"x,y,z\" or { x, y, z }" end
    if spec.x ~= nil then spec = { spec } end
    local set = {}
    local function add(c)
        local x, y, z
        if type(c) == "string" then x, y, z = T.keyPos(c)
        elseif type(c) == "table" then x, y, z = c.x or c[1], c.y or c[2], c.z or c[3] end
        if not (isWhole(x) and isWhole(y) and isWhole(z)) then return false end
        set[x .. "," .. y .. "," .. z] = true
        return true
    end
    for _, c in ipairs(spec) do
        if not add(c) then return nil, "a cell is \"x,y,z\" or { x, y, z }, whole numbers: " .. tostring(c) end
    end
    for k, v in pairs(spec) do
        if type(k) == "string" and v and not add(k) then return nil, "a cell is \"x,y,z\", whole numbers: " .. k end
    end
    return set
end

-- One step in direction d for moveTo: look at what's there; refuse what's to be avoided, dig what may be dug (not
-- what is protected, not a cell outside rules.only, not one that would let liquid in unless rules.liquid), move,
-- attacking what's in the way.  true, or false, why, the block's name (if a block stopped it) and its cell.  A dig
-- under a falling block adds a warning to rules.warn.
local function stepInto(d, rules)
    local v = T.DELTA[d]
    local cell = { x = T.pos.x + v[1], y = T.pos.y + v[2], z = T.pos.z + v[3] }
    local at = T.posKey(cell)
    local move = (d == "up" or d == "down") and d or "forward"
    local name
    local hits, state = 0, { waited = 0 }
    while hits < 6 do
        local ok, data = T.look(d)
        name = ok and type(data) == "table" and data.name or nil
        if name and rules.avoid(name) then return false, "avoiding " .. name .. " at " .. at, name, cell end
        if name and not FLUID[name] then
            if not rules.mayDig(name) then return false, "blocked by " .. name .. " at " .. at, name, cell end
            if rules.only and not rules.only[at] then
                return false, "blocked by " .. name .. " at " .. at .. " (not a cell opts.digOnly lists)", name, cell
            end
            local area = T.guarded(cell.x, cell.y, cell.z)
            if area then return false, "protected: " .. area .. " (" .. name .. " at " .. at .. ")", name, cell end
            local wet = not rules.liquid and liquidRefusal(name, cell)
            if wet then return false, wet, name, cell end
            warnFalling(rules.warn, cell)
            local dug, why = T.digDir(d)
            if not dug then
                return false, "couldn't dig " .. name .. " at " .. at .. (why and (": " .. tostring(why)) or ""), name, cell
            end
        end
        local level = turtle.getFuelLevel()
        if level ~= "unlimited" and level < T.cfg.lowFuel then
            T.refuelTo(T.cfg.topupFuel)
            if turtle.getFuelLevel() < 1 then return false, "out of fuel at " .. T.posString(), nil, T.here() end
        end
        local moved_, why = raw[move]()
        if moved_ then moved(move); return true end
        if inTheWay(why, function() T.attackDir(d) end, state) then hits = hits + 1 end
    end
    return false, "can't move into " .. at .. (name and (" (" .. name .. ")") or ": something is in the way"), name, cell
end

-- Move to x, y, z, digging only what opts.dig allows: true (and a warning,
-- if any), or false, why, the block and cell that stopped it.  opts: order,
-- dig, digOnly, avoid, inside, liquid; path = true hands a blocked run to
-- T.travel.
--
-- It goes along the axes in the order opts.order names (default "yxz": up or
-- down first, then x, then z).  opts (all optional):
--   dig     false (default), true, a glob, or a list or set of globs: the
--           blocks it may dig on the way (a protected area, a chest or a
--           computer is never dug)
--   digOnly a list or set of cells ("x,y,z" or { x, y, z }, see T.cellSet):
--           the only cells it may dig (whatever block is there, unless
--           opts.dig says which); any other block stops it
--   avoid   a glob, a list or a set: blocks it stops at rather than enter
--           (default: lava, fire, doors and the player's furnishings:
--           ladders, trapdoors, fence gates, signs, lanterns, torches,
--           rails); {} avoids nothing
--   inside  the name of a protected area the move may dig in, or a list of
--           names (see T.inside)
--   liquid  true: dig a cell even when lava or a water source is beside it
--           or above it (T.liquidNear); by default that dig is refused
--   path    true, or a function(x, y, z, opts): when a straight run is
--           blocked, ask a route finder (T.travel, from the path module, if
--           there is one; or this function) to take it the rest of the way
-- The why is a sentence: "blocked by minecraft:obsidian at 3,12,-4" (with "; opts.path = true routes round it"
-- when opts.path wasn't given), "protected: castle (...)", "avoiding minecraft:lava at ...", "digging minecraft:stone at 1,0,0 would release lava
-- at 1,0,1 (opts.liquid = true digs it anyway)"; the cell is { x, y, z }.  The warning, when a cell it dug has a
-- falling block over it as far as it knows, is "dug 1,0,0 under minecraft:gravel, which may fall into it".  The
-- turtle stays wherever it got to.  (T.cfg.maxHeight and maxDrop, a program's grid, don't apply.)
function T.moveTo(x, y, z, opts)
    local badOpts = T.checkOpts("moveTo", opts,
        { "avoid", "avoidCells", "dig", "digOnly", "from", "hops", "inside", "limit", "liquid", "margin", "maxFuel",
          "move", "order", "path", "replans", "scan", "span" })
    if badOpts then return false, badOpts end
    opts = opts or {}
    for _, n in ipairs({ x, y, z }) do
        if not isWhole(n) then return false, "moveTo wants a cell of whole numbers: x, y, z" end
    end
    local order = opts.order or "yxz"
    for i = 1, #order do
        if not AXIS[order:sub(i, i)] then return false, "the order of axes is letters x, y and z, like \"yxz\"" end
    end
    local want = { x = x, y = y, z = z }
    local only, badCells
    if opts.digOnly ~= nil then
        only, badCells = T.cellSet(opts.digOnly)
        if not only then return false, "opts.digOnly: " .. badCells end
    end
    local rules = { mayDig = nameTest(opts.dig == nil and only and true or opts.dig), only = only, avoid = nameTest(opts.avoid == nil and DEFAULT_AVOID or opts.avoid),
                    liquid = opts.liquid, warn = {} }
    local function warning()
        if #rules.warn == 0 then return nil end
        return "warning: " .. table.concat(rules.warn, "; ")
    end
    local function run()
        for i = 1, #order do
            local field, more, less = table.unpack(AXIS[order:sub(i, i)])
            while T.pos[field] ~= want[field] do
                local ok, why, name, cell = stepInto(T.pos[field] < want[field] and more or less, rules)
                if not ok then
                    local finder = type(opts.path) == "function" and opts.path or opts.path and (T.need("travel") or T.need("path"))
                    if finder and name then
                        local routed, noRoute = finder(x, y, z, opts)
                        if routed and T.pos.x == x and T.pos.y == y and T.pos.z == z then
                            -- (the finder's second result, on success, is its own warning)
                            local mine = warning()
                            if mine and noRoute then return true, mine .. "; " .. tostring(noRoute) end
                            return true, mine or noRoute
                        end
                        if noRoute then
                            -- (the finder's why most often says "no route", or starts with this one, itself: not twice)
                            noRoute = tostring(noRoute)
                            if text.startsWith(noRoute, why) then why = noRoute
                            elseif text.startsWith(noRoute, "no route") then why = why .. " (" .. noRoute .. ")"
                            else why = why .. " (no route: " .. noRoute .. ")" end
                        end
                    elseif name and opts.path == nil and text.startsWith(why, "blocked by ") then
                        -- (it goes in straight runs; the caller didn't say, so say how to go round)
                        why = why .. "; opts.path = true routes round it"
                    end
                    return false, why, name, cell
                end
            end
        end
        return true, warning()
    end
    if opts.inside then return T.inside(opts.inside, run) end
    return run()
end

-- Blocks a dig destroys (a turtle's pickaxe has no silk touch): what each gives instead.  T.digCell refuses them
-- unless opts.lossy.
local LOSSY = { glowstone = "2 to 4 glowstone dust", sea_lantern = "2 or 3 prismarine crystals",
                ice = "nothing (water, where it stood on a block)", packed_ice = "nothing", blue_ice = "nothing",
                glass = "nothing", glass_pane = "nothing" }
local function lossyDrop(name)
    local short = name and (text.stripPrefix(name, "minecraft:") or name)
    if not short then return nil end
    if LOSSY[short] then return LOSSY[short] end
    if text.endsWith(short, "_stained_glass") or text.endsWith(short, "_stained_glass_pane") then return "nothing" end
    return nil
end

-- Names a turtle may stand in to dig a cell beside it
local STANDABLE = { ["minecraft:air"] = true, ["minecraft:cave_air"] = true, ["minecraft:void_air"] = true,
                    ["minecraft:water"] = true, ["minecraft:flowing_water"] = true }

-- Dig the one block at x, y, z and nothing else: go beside it (the path finder, digging nothing), dig it.  True, the block's
-- name (nil: it was empty) and a warning (sand over it); or false and why.
--
-- It refuses what T.moveTo refuses: a protected cell (opts.inside names the area the job owns), a chest or a computer
-- (T.cfg.digContainers), and a block with lava or a water source beside it or above it (T.liquidNear; opts.liquid digs
-- it anyway), checked before it goes and again when it is there.  It stands in a cell beside it the map (or what the
-- turtle saw) shows empty, else one never seen, the nearest first, going there with opts.move (T.moveTo's opts, default
-- { path = true, scan = false }; digging is turned off).  The dig goes into the map as every dig does.  The turtle
-- stays beside the cell.  opts.attached looks first at what the block holds, from the map (T.attachedTo: a torch on it,
-- a ladder or a sign on its side, a lantern under it): "refuse" refuses a dig that would drop any (a maybe too), naming
-- them; "warn" digs, and returns them as a fourth value, { attached = the list }, named in the warning (those surely held
-- go from the map as air).  A block the dig would destroy (glowstone gives dust; glass, its panes and ice give nothing)
-- is refused, saying what it gives, unless opts.lossy = true.
function T.digCell(x, y, z, opts)
    local badOpts = T.checkOpts("digCell", opts, { "attached", "inside", "liquid", "lossy", "move" })
    if badOpts then return false, badOpts end
    opts = opts or {}
    for _, n in ipairs({ x, y, z }) do
        if not isWhole(n) then return false, "digCell wants a cell of whole numbers: x, y, z" end
    end
    if opts.attached ~= nil and opts.attached ~= "refuse" and opts.attached ~= "warn" then
        return false, "opts.attached is \"refuse\" or \"warn\""
    end
    local cell = { x = x, y = y, z = z }
    local at = T.posKey(cell)
    if T.at(cell) then return true, nil end
    local function refusal(name)
        local area = T.guarded(x, y, z)
        if area then return "protected: " .. area .. " (" .. (name or "the block") .. " at " .. at .. ")" end
        local gives = not opts.lossy and lossyDrop(name)
        if gives then
            return "digging " .. name .. " at " .. at .. " destroys it: it gives " .. gives .. " (no silk touch); opts.lossy = true digs it anyway"
        end
        if not opts.liquid then return liquidRefusal(name or "the block", cell) end
    end
    local function run()
        local why = refusal(knownAt(x, y, z))
        if why then return false, why end
        local held, heldInfo
        if opts.attached then
            held, heldInfo = T.attachedTo(x, y, z)
            if not held then return false, "can't tell what " .. at .. " holds: " .. tostring(heldInfo) end
            if #held > 0 and opts.attached == "refuse" then
                return false, heldInfo.summary .. " (opts.attached = \"warn\" digs anyway)"
            end
        end
        -- where to stand: beside it, the turtle's own cell first, then empty ones, then unseen ones, the nearest first
        local stands = {}
        for _, d in ipairs({ "up", "down", 0, 1, 2, 3 }) do
            local v = T.DELTA[d]
            local s = { x = x + v[1], y = y + v[2], z = z + v[3] }
            local name = knownAt(s.x, s.y, s.z)
            s.rank = (T.at(s) and 0) or (name == nil and 2) or (STANDABLE[name] and 1) or nil
            if s.rank then
                s.dist = T.dist(T.pos, s)
                stands[#stands + 1] = s
            end
        end
        table.sort(stands, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            if a.dist ~= b.dist then return a.dist < b.dist end
            return T.posKey(a) < T.posKey(b)
        end)
        local move = tables.copy(opts.move or { path = true, scan = false })
        move.dig, move.digOnly = false, nil
        local reached, last = false, "no cell beside it is known to be empty or unseen"
        for _, s in ipairs(stands) do
            local ok, moveWhy = T.moveTo(s.x, s.y, s.z, move)
            if ok then reached = true; break end
            last = moveWhy
        end
        if not reached then return false, "couldn't get beside " .. at .. ": " .. tostring(last) end
        local d = T.dirTo(cell)
        local ok, data = T.look(d)
        local name = ok and type(data) == "table" and data.name or nil
        if not name then
            local map = rawget(T, "map")
            if map then pcall(map.set, x, y, z, "minecraft:air") end
            return true, nil
        end
        if FLUID[name] then return false, at .. " holds " .. name .. ": nothing to dig" end
        why = refusal(name)
        if why then return false, why end
        local warn = {}
        warnFalling(warn, cell)
        local dug, digWhy = T.digDir(d)
        if not dug then return false, "couldn't dig " .. name .. " at " .. at .. (digWhy and (": " .. tostring(digWhy)) or "") end
        if held and #held > 0 then
            -- (what it surely held dropped with it)
            for _, h in ipairs(held) do
                if h.sure then pcall(T.map.set, h.x, h.y, h.z, "minecraft:air") end
            end
            warn[#warn + 1] = "dug " .. at .. ", which held " .. heldInfo.what
        end
        return true, name, warn[1] and ("warning: " .. table.concat(warn, "; ")) or nil, held and { attached = held } or nil
    end
    if opts.inside then return T.inside(opts.inside, run) end
    return run()
end

-- The breadcrumb trail: the cells the turtle moved through lately (up to 200), oldest first, as {x=, y=, z=} tables (c.x,
-- not c[1]); the last is where it moved to last.
--
-- Every move through turtlelib or the turtle API adds to it, by any program; T.retrace walks it back.  It lives in memory
-- (a reboot starts it again) and moves with the frame when the turtle re-zeroes.
function T.trail()
    local cells, out = trail.cells, {}
    for i = math.max(1, #cells - TRAIL_MOST + 1), #cells do
        local c = cells[i]
        out[#out + 1] = { x = c.x, y = c.y, z = c.z }
    end
    return out
end

-- Walk back along the trail over the last n cells (default all of it), skipping loops.  True and the moves made, or false,
-- why and the moves made.
--
-- Each hop is a T.moveTo to the cell before, with opts (T.moveTo's: dig, avoid, path, ...; default none, so it goes only
-- where it went before).  A cell the trail passed through twice is a loop: from the later visit it goes straight on from
-- the earlier one.  The cells walked back are taken off the trail, so a second T.retrace goes further back, not forward.
function T.retrace(n, opts)
    local badOpts = T.checkOpts("retrace", opts,
        { "avoid", "avoidCells", "dig", "digOnly", "from", "hops", "inside", "limit", "liquid", "margin", "maxFuel",
          "move", "order", "path", "replans", "scan", "span" })
    if badOpts then return false, badOpts end
    opts = opts or {}
    local cells = trail.cells
    if #cells > TRAIL_MOST then
        trail.cells = { table.unpack(cells, #cells - TRAIL_MOST + 1) }
        cells = trail.cells
    end
    local last = cells[#cells]
    if last and not T.at(last) then cells[#cells + 1] = T.here() end      -- (it was put somewhere by hand)
    local i = #cells
    if i == 0 then return true, 0 end
    if n == nil then n = i - 1 end
    if not (isWhole(n) and n >= 0) then return false, "retrace wants a whole number of cells from 0", 0 end
    local stop = math.max(1, i - n)
    local first = {}
    for j = stop, i do
        local k = T.posKey(cells[j])
        if not first[k] then first[k] = j end
    end
    local hops = 0
    local function back()
        while i > 0 do
            i = first[T.posKey(cells[i])]                 -- (a loop through this cell is skipped)
            for j = #cells, i + 1, -1 do cells[j] = nil end
            if i <= stop then return true end
            local c = cells[i - 1]
            local ok, why = T.moveTo(c.x, c.y, c.z, opts)
            if not ok then return false, "retrace stopped short of " .. T.posKey(c) .. ": " .. tostring(why) end
            hops = hops + 1
            i = i - 1
        end
        return true
    end
    trail.paused = true
    local res = table.pack(pcall(back))
    trail.paused = false
    if not res[1] then error(res[2], 0) end
    if res[2] then return true, hops end
    return false, res[3], hops
end

-- Turns it takes to face direction d (none for up or down).
function T.turnsTo(d)
    if d == "up" or d == "down" or d == T.dir then return 0 end
    return (d - T.dir) % 4 == 2 and 2 or 1
end

-- Call fn(d) with each direction but `skip`, the fewest turns away first
-- (so up and down, and the way it faces, come before any turn).
function T.eachAround(skip, fn)
    local todo = {}
    for _, e in ipairs({ "up", "down", 0, 1, 2, 3 }) do
        if e ~= skip then todo[#todo + 1] = e end
    end
    while #todo > 0 do
        local best = 1
        for i = 2, #todo do
            if T.turnsTo(todo[i]) < T.turnsTo(todo[best]) then best = i end
        end
        fn(table.remove(todo, best))
    end
end

-- A step toward p (nearer by taxicab distance), the one needing the
-- fewest turns; nil when there.
function T.stepToward(p)
    local best
    for _, d in ipairs({ T.dir, "up", "down", 0, 1, 2, 3 }) do
        local n = T.neighbour(d)
        if T.dist(n, p) < T.dist(T.pos, p) and (not best or T.turnsTo(d) < T.turnsTo(best)) then best = d end
    end
    return best
end

--------------------------------------------------------------------------
-- Obstacle map (2D, by column) and BFS routing
--------------------------------------------------------------------------
T.blocked = {}
-- The key "x,z" for a column.
function T.ckey(x, z) return x .. "," .. z end

-- Inverse of ckey: the x, z a key ("x,z") was made from; nils if k isn't one.
function T.keyXZ(k)
    local part = text.split(k, ",", true)
    if #part ~= 2 then return nil, nil end
    return convert.toInteger(part[1]), convert.toInteger(part[2])
end
-- Mark column x, z as blocked, for T.bfs and T.goTo.
function T.markBlocked(x, z) T.blocked[T.ckey(x, z)] = true end
-- Forget every column marked blocked.
function T.clearBlocked() T.blocked = {} end

-- Sign and magnitude of a dimension: sgn(-20) -> -1, 20
local function sgn(n) if n < 0 then return -1, -n else return 1, n end end
T.sgn = sgn

-- Is column x, z inside the routing area (T.cfg.width and length, plus T.cfg.margin)?
function T.inBounds(x, z)
    local c = T.cfg
    local sx, w = sgn(c.width)
    local sz, l = sgn(c.length)
    local u, v = x * sx, z * sz           -- grid coords: 1..w, 1..l inside
    return u >= 1 - c.margin and u <= w + c.margin
       and v >= 1 - c.margin and v <= l + c.margin
end

local NEIGH = { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }

-- Shortest column path from the current position to (tx,tz), or nil.
--
-- Columns marked blocked are walls, and so are the ones outside the routing area.  A program can also set T.edgeOK to a
-- function(x, z, nx, nz) that says whether the step from column x, z into its neighbour nx, nz may be planned (mow, which
-- knows the height of the ground, refuses a step up or down more than it can make).
function T.bfs(tx, tz)
    local parent = { [T.ckey(T.pos.x, T.pos.z)] = false }
    local queue, head = { { T.pos.x, T.pos.z } }, 1
    while head <= #queue do
        local n = queue[head]; head = head + 1
        local x, z = n[1], n[2]
        if x == tx and z == tz then
            local path, k, node = {}, T.ckey(x, z), n
            while parent[k] do
                table.insert(path, 1, { x = node[1], z = node[2] })
                node = parent[k]; k = T.ckey(node[1], node[2])
            end
            return path
        end
        for _, d in ipairs(NEIGH) do
            local nx, nz = x + d[1], z + d[2]
            local nk = T.ckey(nx, nz)
            if T.inBounds(nx, nz) and parent[nk] == nil and not T.blocked[nk] and (not T.edgeOK or T.edgeOK(x, z, nx, nz)) then
                parent[nk] = n
                queue[#queue + 1] = { nx, nz }
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------
-- Column-stepping strategies.  Each moves one column in the current
-- facing and returns true, or marks that column blocked and returns false.
--------------------------------------------------------------------------

-- Flat: stay at the current height.
function T.stepFlat()
    local nx, nz = T.pos.x + DX[T.dir], T.pos.z + DZ[T.dir]
    if T.forward() then return true end
    T.markBlocked(nx, nz)
    return false
end

-- Terrain: climb up to maxClimb to get in, then sink onto the ground.
-- A drop deeper than maxClimb is a crevasse: back out and mark it.
function T.stepTerrain()
    local startY, startDir = T.pos.y, T.dir
    local nx, nz = T.pos.x + DX[T.dir], T.pos.z + DZ[T.dir]
    local climb = T.cfg.maxClimb
    while true do
        if T.forward() then
            while T.pos.y > startY - climb and T.down() do end
            if turtle.detectDown() then return true end
            -- crevasse: climb back, retreat, record the hole
            while T.pos.y < startY and T.up() do end
            T.face((startDir + 2) % 4)
            T.forward()
            T.face(startDir)
            T.settle()
            T.markBlocked(nx, nz)
            return false
        end
        if T.pos.y - startY >= climb or not T.up() then
            while T.pos.y > startY and T.down() do end
            T.markBlocked(nx, nz)
            return false
        end
    end
end

-- Active stepping strategy; programs set this.
T.step = T.stepFlat

-- Navigate to column (tx,tz) with BFS + re-planning.
function T.goTo(tx, tz)
    for _ = 1, T.cfg.maxReplans do
        if T.pos.x == tx and T.pos.z == tz then return true end
        local path = T.bfs(tx, tz)
        if not path then return false end
        local ok = true
        for _, n in ipairs(path) do
            T.faceToward(n.x, n.z)
            if not T.step() then ok = false; break end   -- obstacle learned
        end
        if ok then return true end
    end
    return false
end

-- Stretch the routing area (cfg.width/length) so it takes in column
-- (x,z) too: a turtle stopped outside it, on a farm bigger than the
-- defaults or one lying left of or behind home, would otherwise have no
-- route at all.
function T.coverColumn(x, z)
    local function cover(dim, p)
        if p == 0 then return dim end
        if (p > 0) ~= (dim > 0) then return p end      -- on the other side of home
        local s = p > 0 and 1 or -1
        return s * math.max(math.abs(dim), math.abs(p))
    end
    T.cfg.width = cover(T.cfg.width, x)
    T.cfg.length = cover(T.cfg.length, z)
end

-- Return to the start from wherever the saved position says we are (used by the `reset` subcommands
-- and home.lua).  Returns true if home.
--
-- In flat mode the trip is made at height opts.travelY (default 0, the start height), e.g. above tall
-- crops.  The routing area is cfg.width/length, stretched to take in the turtle's position.  opts.check, if
-- given, runs once at travel height before setting off (it may correct T.dir); false from it stops the trip.
function T.goHome(opts)
    local badOpts = T.checkOpts("goHome", opts, { "check", "travelY" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    local saved, note, far = T.checkedPos()        -- (GPS corrects it, or finds it when it was lost)
    if note then print(note) end
    if far then
        print("Not heading home from there.")
        return false
    end
    if not saved then
        print("No saved position; the turtle has not moved since its last job, or is already home.")
        return true
    end
    T.pos.x, T.pos.y, T.pos.z, T.dir = saved.x, saved.y, saved.z, saved.dir
    T.mode = saved.mode or "flat"
    T.step = (T.mode == "terrain") and T.stepTerrain or T.stepFlat
    T.clearBlocked()
    T.coverColumn(T.pos.x, T.pos.z)
    print(string.format("Last position %s facing %d (%s). Heading home.", T.posString(), T.dir, T.mode))

    if T.mode == "flat" then T.toY(opts.travelY or 0) end
    if opts.check and not opts.check() then return false end
    local ok = T.goTo(0, 0)
    if T.mode == "flat" then T.toStartHeight() else T.settle() end
    T.face(0)
    if ok and T.pos.x == 0 and T.pos.z == 0 then
        print("Home.")
        T.pos.y = 0
        T.savePos()
        return true
    end
    print("Couldn't reach home; stopped at " .. T.posString())
    return false
end

-- `reset --here`: the turtle was put back at home by hand, so accept where it is
-- (facing forward) as home without moving.
--
-- The saved position is the one the turtle had before it was carried, so it is not taken as
-- where this spot was: home is home, and the map, the protected areas and the chests stay put.
function T.setHomeHere()
    rezero({ x = 0, y = 0, z = 0, dir = 0 })
    print("Home set to the current position.")
end

-- Start a job: startAtHome, but when the saved position says the turtle
-- is elsewhere, print the standard warning (naming the program's reset
-- command) and return false so the program can stop.
function T.requireHome(force, prog)
    local stale = T.startAtHome(force)
    if not stale then return true end
    print(string.format("Turtle may not be at home: last saved position (%d,%d,%d).",
        stale.x, stale.y, stale.z))
    print("Run `" .. prog .. " reset` to send it home, or add --here to use this spot as home.")
    return false
end

-- A setting from CC's settings (`sysctl mine.width=5` at the prompt), defined
-- here so `sysctl -d` describes it with its description; its default where there is
-- no settings API.
function T.setting(name, default, description)
    if not settings then return default end
    settings.define(name, { description = description, default = default,
                            type = default ~= nil and type(default) or nil })
    return settings.get(name)
end

-- Keep values given on the command line ({ [name] = value }) as the
-- settings, so the next run without them (or the autostart) uses them.
function T.saveSettings(values)
    if not settings or next(values) == nil then return end
    for _, name in ipairs(tables.sortedKeys(values)) do settings.set(name, values[name]) end
    settings.save()
end

-- A program's options, read by lib/getopt (parseMixed: anywhere among the
-- words).  long names them as getopt's long table does: name = true a
-- flag (--here), name = "=" one that takes a word (--spacing 8, or
-- --spacing=8).  Returns opts (opts.here = true, opts.spacing = "8") and
-- the other words in order, or nil and getopt's message.
--
-- The turtles' words are free: sizes go negative (`mine -3 3 32`, three
-- blocks to the left) and claude's goal is any text, so only the
-- program's own options are options here.  Any other word starting with
-- a dash (-3, -x, --, --foo) is handed to getopt as a stand-in that
-- doesn't, and comes back as itself, an operand (or the word after an
-- option that takes one).
local STAND_IN = "\0"         -- (no word typed at a prompt has a NUL in it)

-- `a` is one of the options in long: "--name" for a flag, "--name" or
-- "--name=word" for one that takes a word
local function isOption(a, long)
    local body = text.stripPrefix(a, "--")
    if not body then return false end
    local name, value = text.cut(body, "=")
    local kind = long[name]
    return kind == "=" or (kind == true and value == nil)
end

-- Parse a program's command-line `args` with lib/getopt, options and operands
-- in any order.  Returns the options table and the operands, or nil and why.
--
-- `long` lists the long options: name = true for a flag, "=" for one with a
-- value.  A dash word that isn't one of them stays an operand.
function T.options(args, long)
    local given, held = {}, {}
    for i, a in ipairs(args) do
        if text.startsWith(a, "-") and not isOption(a, long) then
            given[i] = STAND_IN .. i
            held[given[i]] = a
        else
            given[i] = a
        end
    end
    local opts, operands = getopt.parseMixed(given, "", long)
    if not opts then return nil, operands end
    local function back(w) return held[w] or w end
    for name, v in pairs(opts) do opts[name] = back(v) end
    for i, w in ipairs(operands) do operands[i] = back(w) end
    return opts, operands
end

-- mine's job file (mine.job): "width height length spacing homes frame state",
-- length 0 for a tunnel with no end, frame the T.frameId it was saved in (a
-- file from before frames has none).  mine writes it; mine and autostart
-- read it.
local MINE_JOB = "mine.job"

-- The job: { width, height, length (nil: no end), spacing, homes, frame, state, stale }, or nil if there's none or it isn't one.
--
-- stale is why the job can't be carried on (T.frameStale): marked stale (state "stale"), or saved in another frame.
function T.loadMineJob()
    local job = fileio.read(T.dataPath(MINE_JOB))
    if not job then return nil end
    local w = text.words(job)
    local width, height, length = convert.toInteger(w[1]), convert.toInteger(w[2]), convert.toInteger(w[3])
    local frame, state = nil, w[6]
    if w[7] then frame, state = w[6], w[7] end
    if not (width and height and length and scan.isUnsigned(w[4]) and scan.isUnsigned(w[5]) and scan.isName(state)
            and (frame == nil or scan.isUnsigned(frame))) then
        return nil
    end
    frame = frame and tonumber(frame)
    return { width = width, height = height, length = length ~= 0 and length or nil,
             spacing = convert.toInteger(w[4]), homes = convert.toInteger(w[5]), frame = frame, state = state,
             stale = T.frameStale(state == "stale" and "stale" or frame) }
end

-- Save a job as loadMineJob reads it back, stamped with the frame it was made in (job.frame, else this one).
function T.saveMineJob(job)
    fileio.write(T.dataPath(MINE_JOB), string.format("%d %d %d %d %d %d %s", job.width, job.height,
        job.length or 0, job.spacing, job.homes, job.frame or T.frameId(), job.state))
end

-- Whether a mine.job file is there at all (a job that can't be read
-- still counts: mine was given one).
function T.hasMineJob() return fs.exists(T.dataPath(MINE_JOB)) end

--------------------------------------------------------------------------
-- Plans
--------------------------------------------------------------------------
-- Serpentine over the grid: columns along x, rows alternating in z.
-- Tiles are counted OUT from the start: x = 1..w, z = 1..l (signed), so
-- the start tile (0,0) is never part of the plan.
function T.serpentine(width, length)
    width, length = width or T.cfg.width, length or T.cfg.length
    local sx, w = sgn(width)
    local sz, l = sgn(length)
    local plan = {}
    for i = 1, w do
        if i % 2 == 1 then
            for j = 1, l do plan[#plan + 1] = { x = i * sx, z = j * sz } end
        else
            for j = l, 1, -1 do plan[#plan + 1] = { x = i * sx, z = j * sz } end
        end
    end
    return plan
end

-- Positions for light sources so that every tile of the grid is within taxicab distance `radius`
-- of one.  Returns a set keyed by T.ckey and an ordered list.
--
-- It uses the diamond lattice generated by (r, r+1) and (r+1, -r), which tiles the plane with L1 balls
-- exactly, and clamps lattice points that fall outside the grid onto its edge (which can only shorten
-- their distance to tiles inside).
--
-- Computed on a 0-based grid, then shifted to the 1-based, signed grid the plan uses; the start tile
-- (0,0) is outside it and never gets a torch.
function T.lightLattice(radius, width, length)
    width, length = width or T.cfg.width, length or T.cfg.length
    local sx, sz
    sx, width = sgn(width)
    sz, length = sgn(length)
    local r = radius
    local set, list = {}, {}
    local K = math.ceil((width + length) / r) + 2
    for a = -K, K do
        for b = -K, K do
            local x = a * r + b * (r + 1) + 1
            local z = a * (r + 1) - b * r + 1
            -- L1 distance from the point to the rectangle
            local dx = math.max(0, -x, x - (width - 1))
            local dz = math.max(0, -z, z - (length - 1))
            if dx + dz <= r then
                local cx = math.max(0, math.min(width - 1, x))
                local cz = math.max(0, math.min(length - 1, z))
                cx, cz = (cx + 1) * sx, (cz + 1) * sz
                local k = T.ckey(cx, cz)
                if not set[k] then
                    set[k] = true
                    list[#list + 1] = { x = cx, z = cz }
                end
            end
        end
    end
    return set, list
end

--------------------------------------------------------------------------
-- Inventory
--------------------------------------------------------------------------
-- Select the first slot holding `what` (a name, or a function(name,
-- item)); false if there's none.
function T.selectItem(what)
    local slot = T.findSlot(what)
    if slot then turtle.select(slot) end
    return slot ~= nil
end

-- How many of `what` the turtle carries.
function T.countItem(what)
    local n = 0
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it and picks(what, it) then n = n + it.count end
    end
    return n
end

-- Merge part stacks of the same item, move part stacks into the empty slots ahead of them and
-- select slot 1, so what's picked up next joins its stack.  Returns how many slots it freed.
--
-- Picked-up items go into the first slot, counting on from the selected one, that is empty or holds the
-- same item (CC:Tweaked's InventoryUtil), so an empty slot ahead of a part stack starts a second stack
-- of it.  A move takes as long as a step (a failed one hardly any); with nothing to do it only reads
-- the slots.
function T.tidyInventory()
    local items = {}
    for s = 1, 16 do items[s] = turtle.getItemDetail(s) end
    local before = T.freeSlots()
    local function part(s) return items[s] ~= nil and turtle.getItemSpace(s) > 0 end
    local function move(from, to)
        turtle.select(from)
        turtle.transferTo(to)
        items[from], items[to] = turtle.getItemDetail(from), turtle.getItemDetail(to)
    end
    for a = 1, 15 do
        for b = a + 1, 16 do
            if part(a) and part(b) and items[a].name == items[b].name and items[a].nbt == items[b].nbt then
                move(b, a)
            end
        end
    end
    for e = 1, 15 do
        if not items[e] then
            for p = 16, e + 1, -1 do
                if part(p) then move(p, e); break end
            end
        end
    end
    turtle.select(1)
    return T.freeSlots() - before
end

-- Is every slot taken?
function T.inventoryFull()
    for slot = 1, 16 do
        if turtle.getItemCount(slot) == 0 then return false end
    end
    return true
end

-- How many slots are empty.
function T.freeSlots()
    local n = 0
    for slot = 1, 16 do
        if turtle.getItemCount(slot) == 0 then n = n + 1 end
    end
    return n
end

-- Is the block name a chest or a barrel?
function T.isContainer(name)
    return text.contains(name, "chest") or text.contains(name, "barrel")
end

-- Is there a chest or barrel below the turtle?  (T.containerOn("bottom"))
function T.containerBelow() return T.containerOn("bottom") end

-- What a dump would drop: a list of { slot, n }.  keepCount(item, kept)
-- returns how many of that item to keep (default: all of T.keep items,
-- none of others).
local function dumpPlan(keepCount)
    local plan, kept = {}, {}
    local keeps = nameTest(T.keep)
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it then
            local keep
            if T.isTool(it.name) then
                keep = it.count                   -- never dump a parked tool
            elseif keepCount then
                keep = keepCount(it, kept[it.name] or 0)
            else
                keep = keeps(it.name) and it.count or 0
            end
            kept[it.name] = (kept[it.name] or 0) + math.min(keep, it.count)
            if it.count > keep then plan[#plan + 1] = { slot = slot, n = it.count - keep } end
        end
    end
    return plan
end

-- Would dumpDown(keepCount) get rid of anything?
function T.wouldDump(keepCount)
    return #dumpPlan(keepCount) > 0
end

-- Drop inventory into the container below.  Returns false if there is no
-- container below; otherwise true and how many items didn't fit (the
-- container is full).
function T.dumpDown(keepCount)
    if not T.containerBelow() then return false end
    local left = 0
    for _, d in ipairs(dumpPlan(keepCount)) do
        local before = turtle.getItemCount(d.slot)
        turtle.select(d.slot)
        turtle.dropDown(d.n)
        left = left + d.n - (before - turtle.getItemCount(d.slot))
    end
    T.tidyInventory()
    return true, left
end

-- dumpDown, but while the container is full, stop and wait for room,
-- checking every `interval` seconds.  Returns false if there is no
-- container below.
function T.dumpDownWait(keepCount, interval)
    local ok, left = T.dumpDown(keepCount)
    if not ok then return false end
    if left > 0 then
        print(string.format("Chest is full (%d items didn't fit); waiting for room.", left))
        repeat
            sleep(interval or 30)
            ok, left = T.dumpDown(keepCount)
        until not ok or left == 0
        print("Chest has room again; carrying on.")
    end
    return true
end

-- Print one line listing what the turtle is carrying.
function T.inventoryLine(label)
    local counts, order = {}, {}
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it then
            local name = (text.stripPrefix(it.name, "minecraft:") or it.name)
            if not counts[name] then order[#order + 1] = name; counts[name] = 0 end
            counts[name] = counts[name] + it.count
        end
    end
    local parts = {}
    for _, name in ipairs(order) do parts[#parts + 1] = counts[name] .. " " .. name end
    print(label .. ": " .. (#parts > 0 and table.concat(parts, ", ") or "nothing"))
end

local warnedRoom, dumpFreesNothing = false, false

-- Make sure at least `need` slots are free before working a tile whose drops
-- must not spill, calling goDump() (the trip to the chest) if short.  Returns
-- true, or false once still short (printing `warning` once).
--
-- It only calls goDump when dumping with keepCount would free something, and
-- stops making trips that free nothing (no chest) until slots open up again.
function T.ensureRoom(need, keepCount, goDump, warning)
    T.tidyInventory()
    if T.freeSlots() >= need then dumpFreesNothing = false; return true end
    if not dumpFreesNothing and T.wouldDump(keepCount) then
        local before = T.freeSlots()
        goDump()
        if T.freeSlots() >= need then return true end
        if T.freeSlots() <= before then dumpFreesNothing = true end
    end
    if warning and not warnedRoom then
        warnedRoom = true
        print(warning)
    end
    return false
end

--------------------------------------------------------------------------
-- Containers.  A chest or barrel as a peripheral on one of the turtle's three
-- interaction sides ("front", "top" or "bottom", the CC:Tweaked names for turtle.suck/
-- drop/inspect and their Up/Down variants): counting, tidying, restocking.
-- Everything degrades gracefully when it can't be wrapped (restocking
-- falls back to blind sucking).
--------------------------------------------------------------------------

-- The turtle.suck/drop/inspect triple for a given side.
local function sideFuncs(side)
    if side == "front" then return turtle.suck, turtle.drop, turtle.inspect end
    if side == "top" then return turtle.suckUp, turtle.dropUp, turtle.inspectUp end
    if side == "bottom" then return turtle.suckDown, turtle.dropDown, turtle.inspectDown end
    error("Unknown turtle side (want front/top/bottom): " .. tostring(side), 0)
end

-- Drop up to n items from the selected slot into whatever is on `side`
-- ("front", "top" or "bottom"): turtle.drop's results.  With nothing there
-- they land on the ground, as turtle.drop's do: T.dropInto refuses instead.
function T.dropSide(side, n) local _, drop = sideFuncs(side); return drop(n) end
-- Pick up up to n items from `side` ("front", "top" or "bottom") into the selected slot.
function T.suckSide(side, n) local suck = sideFuncs(side); return suck(n) end
-- turtle.inspect on `side` ("front", "top" or "bottom"): ok, data.
function T.inspectSide(side) local _, _, inspect = sideFuncs(side); return inspect() end

-- Is there a chest or barrel on `side`?
function T.containerOn(side)
    local ok, data = T.inspectSide(side)
    return ok and T.isContainer(data.name)
end

local DROP_SIDES = { front = "front", top = "top", up = "top", bottom = "bottom", down = "bottom" }

-- After the turtle moved items into or out of the container on `side`: a chest the list of chests knows (T.addChest)
-- is counted again, so T.where and T.fetch see what is there now (ADR-0024).  Nothing happens without a list.
local function recountKnown(side)
    if fs.exists(T.dataPath(".chests")) then pcall(T.recount, side) end
end

-- Drop the selected slot (or n of it) into the inventory on `side` ("front", "up" or "down"; "top" and "bottom" too),
-- never on the ground: how many went in, and why when fewer than asked.
--
-- It refuses, dropping nothing, when nothing on that side holds items: no block, or a block that isn't a chest or a
-- barrel and isn't an inventory the turtle can read (a hopper, a shulker box, a furnace).  turtle.drop and T.dropSide
-- throw the items on the ground there instead; that is what to use to throw junk away, or to feed a composter (not an
-- inventory).  A container that fills up takes what fits: the rest stays in the slot, and the why says so.  A chest
-- the list of chests knows is counted again after (T.recount), so T.where sees what went in.
function T.dropInto(side, n)
    local real = DROP_SIDES[side]
    if not real then return 0, "the side is \"front\", \"up\" or \"down\", not " .. tostring(side) end
    if n ~= nil and (type(n) ~= "number" or n < 1 or n ~= math.floor(n)) then
        return 0, "n is a whole number of 1 or more (or nil: the whole slot)"
    end
    local slot = turtle.getSelectedSlot()
    local have = turtle.getItemCount(slot)
    if have == 0 then return 0, "slot " .. slot .. " (the selected slot) is empty" end
    local ok, data = T.inspectSide(real)
    local p = ok and peripheral and peripheral.wrap(real)
    if not (ok and (T.isContainer(data.name) or (p and p.list and p.size))) then
        return 0, "nothing on the " .. side .. " holds items (" .. (ok and data.name or "no block") .. "): nothing dropped. "
            .. "Face a chest first; turtle.drop throws them on the ground"
    end
    local want = math.min(n or have, have)
    T.dropSide(real, want)
    local went = have - turtle.getItemCount(slot)
    if went > 0 then recountKnown(real) end
    if went < want then
        return went, "the " .. data.name .. " on the " .. side .. " is full: " .. (want - went) .. " stayed in slot " .. slot
    end
    return went
end

-- How many of each item the container on `side` holds ({ name = count }),
-- or nil if it can't be read.
function T.containerCounts(side)
    local chest = peripheral and peripheral.wrap(side)
    if not (chest and chest.list) then return nil end
    local n = {}
    for _, it in pairs(chest.list()) do n[it.name] = (n[it.name] or 0) + it.count end
    return n
end

-- How many `name` the container on `side` holds, or nil if it can't be read.
function T.countContainer(side, name)
    local counts = T.containerCounts(side)
    return counts and (counts[name] or 0)
end

-- What kind of thing an item is, for grouping like with like: the last
-- word of its id ("wheat_seeds" -> "seeds", "water_bucket" -> "bucket").
local function itemKind(name)
    local _, id = text.cutLast(name, ":")         -- (the id after the mod's name)
    local _, kind = text.cutLast(id or name, "_")
    kind = kind or id or name                     -- after the last _ or :
    return kind ~= "" and kind or name
end

-- Lay the container out in order from its first slot: by kind, then by
-- item, fullest stack first, so every item's stacks sit together and
-- similar items (all the seeds, all the buckets) side by side, with the
-- empty slots after them.  (It packed against the last slot until 0.59: a
-- drop then landed in slot 1, apart from its kind.)  Each stack is given a
-- slot (one already on a slot meant for a stack just like it stays there),
-- then stacks are moved into empty slots meant for them, and when no
-- empty slot is meant for anything, a stack in another's way goes to an
-- empty slot to make one.  A full container has no empty slot, so the
-- turtle holds one of its stacks meanwhile (if it has an empty slot
-- itself) and drops it back into the slot left for it at the end.
-- Returns true, or false and why it couldn't.
local function sortContainer(chest, self, side)
    local size = chest.size()
    local items = chest.list()
    local n = 0
    for _ in pairs(items) do n = n + 1 end
    local held, heldSlot
    if n >= size then
        for s = 1, 16 do
            if turtle.getItemCount(s) == 0 then heldSlot = s; break end
        end
        if not heldSlot then return false, "it is full, and the turtle has no empty slot to hold a stack while it sorts" end
        local suck = sideFuncs(side)
        local sel = turtle.getSelectedSlot()
        turtle.select(heldSlot)
        local took = suck()
        turtle.select(sel)
        if not took then return false, "it is full, and the turtle couldn't take a stack out to make room" end
        local d = turtle.getItemDetail(heldSlot)
        held = { name = d.name, nbt = d.nbt or "", count = d.count }
        items = chest.list()
    end
    local stacks, at = { held }, {}         -- at[slot] = the stack in it
    for slot, it in pairs(items) do
        local s = { slot = slot, name = it.name, nbt = it.nbt or "", count = it.count }
        stacks[#stacks + 1] = s
        at[slot] = s
    end
    table.sort(stacks, function(a, b)
        local ka, kb = itemKind(a.name), itemKind(b.name)
        if ka ~= kb then return ka < kb end
        if a.name ~= b.name then return a.name < b.name end
        if a.nbt ~= b.nbt then return a.nbt < b.nbt end
        if a.count ~= b.count then return a.count > b.count end
        return (a.slot or 0) < (b.slot or 0)
    end)
    -- Give each stack its slot: slot i gets a stack like stacks[i].
    local function like(s) return s.name .. "|" .. s.nbt .. "|" .. s.count end
    local home, wants = {}, {}              -- home[stack] = slot; wants[slot] = stack
    for i, s in ipairs(stacks) do
        local t = i
        local o = at[t]
        if o and like(o) == like(s) then home[o], wants[t] = t, o end
    end
    for i, s in ipairs(stacks) do
        local t = i
        if not wants[t] then
            for _, c in ipairs(stacks) do
                if not home[c] and like(c) == like(s) then home[c], wants[t] = t, c; break end
            end
        end
    end
    local function move(s, to)
        if chest.pushItems(self, s.slot, s.count, to) ~= s.count then error("chest sort: move failed", 0) end
        at[s.slot] = nil
        s.slot = to
        at[to] = s
    end
    local ok, err = pcall(function()
        while true do
            local filled = false
            for e = 1, size do
                local w = wants[e]
                if not at[e] and w and w ~= held then move(w, e); filled = true; break end
            end
            if not filled then
                -- no empty slot is meant for anything: move a stack that's
                -- in another's way to an empty slot (the held stack's, or
                -- one before the sorted block), freeing the slot it was in
                local blocker
                for e = 1, size do
                    local s = at[e]
                    if s and home[s] ~= e and wants[e] then blocker = s; break end
                end
                if not blocker then return end      -- all in place
                local empty
                for e = 1, size do
                    if not at[e] then empty = e; break end
                end
                if not empty then error("chest sort: no room", 0) end
                move(blocker, empty)
            end
        end
    end)
    if heldSlot then
        local _, drop = sideFuncs(side)
        local sel = turtle.getSelectedSlot()
        turtle.select(heldSlot)
        drop()
        turtle.select(sel)
    end
    if not ok then error(err, 0) end
    return true
end

-- Tidy the container on `side`: merge part stacks so each item has one at most, then lay it out from the first slot,
-- like with like.  True, info; false, why, info when it merged but couldn't sort; nil, why.
--
-- Hoppers, drops and the turtle's own partial takes leave small stacks scattered about; it fills the earliest part
-- stack from the latest, then sorts (sortContainer): by kind (the last word of the id: all the seeds, all the
-- buckets), then by item, full stacks first, the empty slots after.  A stack already where it belongs stays.  A full
-- container needs an empty slot in the turtle, to hold a stack meanwhile.  Info is { before, after, size }: the slots
-- in use before and after, and how many it has.  Uses the container's pushItems (a tick or so a stack moved).
-- The `tidy` program runs it from the shell.
function T.compactContainer(side)
    local chest = peripheral and peripheral.wrap(side)
    if not (chest and chest.list and chest.pushItems and chest.getItemDetail and chest.size) then
        return nil, "no container on the " .. tostring(side) .. " side"
    end
    local self = peripheral.getName(chest)
    local function used()
        local n = 0
        for _ in pairs(chest.list()) do n = n + 1 end
        return n
    end
    local info = { before = used(), size = chest.size() }
    local ok, sorted, why = pcall(function()
        local groups = {}
        for slot, it in pairs(chest.list()) do
            local key = it.name .. "|" .. (it.nbt or "")
            groups[key] = groups[key] or {}
            table.insert(groups[key], { slot = slot, count = it.count })
        end
        for _, g in pairs(groups) do
            if #g > 1 then
                local max = (chest.getItemDetail(g[1].slot) or {}).maxCount or 64
                local part = {}
                for _, s in ipairs(g) do
                    if s.count < max then part[#part + 1] = s end
                end
                table.sort(part, function(a, b) return a.slot < b.slot end)
                local i, j = 1, #part
                while i < j do
                    local n = chest.pushItems(self, part[j].slot,
                        math.min(max - part[i].count, part[j].count), part[i].slot)
                    if n == 0 then break end
                    part[i].count, part[j].count = part[i].count + n, part[j].count - n
                    if part[j].count == 0 then j = j - 1 end
                    if part[i].count >= max then i = i + 1 end
                end
            end
        end
        return sortContainer(chest, self, side)
    end)
    info.after = used()
    if not ok then return nil, "couldn't tidy the container on the " .. side .. " side: " .. tostring(sorted) end
    if not sorted then return false, "couldn't sort it: " .. why, info end
    return true, info
end

-- (ADR-0019 D6) Would the stack whose item detail is d go on as a turtle
-- upgrade?  Only a tool with no wear and no enchantments does.
local function upgradeOk(d)
    return (d.damage or 0) == 0 and not (d.enchantments and next(d.enchantments))
end

-- Which of the container's stacks of `name` (items: its list) to take:
-- the lowest slot, but for a tool one that would go on as an upgrade
-- first, and with `pick` only a stack whose item detail pick(detail) is
-- true for.  The slot, or nil.  The item detail is read only for a tool
-- or with `pick` (a call each).
local function stackToTake(chest, items, name, pick)
    local slots = {}
    for slot, it in pairs(items) do
        if it.name == name then slots[#slots + 1] = slot end
    end
    table.sort(slots)
    local tool = T.isTool(name)
    if not pick and not (tool and #slots > 1) then return slots[1] end
    local fallback
    for _, slot in ipairs(slots) do
        local d = chest.getItemDetail(slot)
        if d and (not pick or pick(d)) then
            if not tool or upgradeOk(d) then return slot end
            fallback = fallback or slot
        end
    end
    return fallback
end

-- Move a stack of `name` into the container's first slot, where sucking
-- from it takes from (which stack: stackToTake's, `pick` its test).
-- Whatever is in slot 1 goes to an empty slot, or,
-- with the container full, into an empty turtle slot (taken with `suck`,
-- the turtle.suck for the container's side) that is returned so the
-- caller can put it back.  Returns found, held.  That slot is never
-- `keep` (the slot the caller fills: T.takeInto's), and is one outside the
-- crafting grid when there is one (the last empty slot), as a craft round
-- fills the grid's cells one by one.
local function frontStack(chest, name, suck, keep, pick)
    local items = chest.list()
    local from = stackToTake(chest, items, name, pick)
    if not from then return false end
    if from == 1 then return true end
    local self = peripheral.getName(chest)
    local held
    if items[1] then
        local empty
        for s = 2, chest.size() do
            if not items[s] then empty = s; break end
        end
        if empty then
            chest.pushItems(self, 1, 64, empty)
        else
            for s = 16, 1, -1 do
                if s ~= keep and turtle.getItemCount(s) == 0 then held = s; break end
            end
            if not held then return false end
            turtle.select(held)
            suck(64)
        end
    end
    return chest.pushItems(self, from, 64, 1) > 0, held
end

-- How many the container's first slot holds (after frontStack, the wanted
-- stack).  A suck asks for no more than this: CC: Tweaked's suck goes on to
-- the next stack of the item asking for the whole count again, so a suck of k
-- from a front stack of fewer than k can bring more than k.
local function frontCount(chest)
    local first = chest.list()[1]
    return first and first.count or 0
end

local restockWarned = {}

-- Pull `name` out of the container on `side` until the turtle holds `target`
-- of it (opts: label for messages, quiet, room: free slots to leave, default 1).
--
-- Sucking from a side always takes from the container's first occupied slot
-- regardless of what it is, so with a readable container the wanted stack is
-- moved to the front first (frontStack) and exactly what's needed is taken.
-- Otherwise anything else that comes out is set aside and dropped back once
-- we're done (fuel is kept).
function T.restockFrom(side, name, target, opts)
    local badOpts = T.checkOpts("restockFrom", opts, { "label", "quiet", "room" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    local room = opts.room or 1
    local label = opts.label or name
    local suck, drop = sideFuncs(side)
    if target <= 0 or T.countItem(name) >= target then return end

    local chest = peripheral and peripheral.wrap(side)
    if chest and chest.list then
        local any = false
        for _, it in pairs(chest.list()) do
            if it.name == name then any = true; break end
        end
        if not any then
            local key = side .. "|" .. name
            if not opts.quiet and not restockWarned[key] then
                restockWarned[key] = true
                print("Nothing on the " .. side .. " to restock " .. label:lower() .. " from.")
            end
            return
        end
        restockWarned[side .. "|" .. name] = nil
    end

    local fronted = chest and chest.pushItems and chest.size and pcall(function()
        while T.countItem(name) < target and T.freeSlots() > room do
            local found, held = frontStack(chest, name, suck)
            if not found then break end
            turtle.select(1)
            local got = suck(math.min(64, target - T.countItem(name)))
            if held then turtle.select(held); drop() end
            if not got then break end
        end
    end)

    local junk = {}
    for _ = 1, 54 do                              -- a double chest's worth
        if fronted or T.countItem(name) >= target then break end
        local before = {}
        for s = 1, 16 do before[s] = turtle.getItemCount(s) end
        if T.freeSlots() <= room then break end   -- leave room for drops and tool swaps
        if not suck(64) then break end            -- container empty
        for s = 1, 16 do
            local got = turtle.getItemCount(s) - before[s]
            if got > 0 then
                local it = turtle.getItemDetail(s)
                if it and it.name ~= name and not T.fuel[it.name] then
                    junk[#junk + 1] = { slot = s, n = got }   -- only what came out
                end
            end
        end
    end
    for _, j in ipairs(junk) do
        turtle.select(j.slot)
        drop(j.n)
    end
    -- whole stacks come out, so hand back anything over the target
    local extra = T.countItem(name) - target
    for s = 16, 1, -1 do
        if extra <= 0 then break end
        local it = turtle.getItemDetail(s)
        if it and it.name == name then
            local n = math.min(extra, it.count)
            turtle.select(s)
            drop(n)
            extra = extra - n
        end
    end
    turtle.select(1)
    if not opts.quiet then
        print(string.format("%s on board: %d (target %d)", label, T.countItem(name), target))
    end
end

-- Take `name` from the container on `side` into slot `slot` (empty, or
-- with some already) until it holds n (a stack at most); opts.pick as
-- T.pull's.  Needs a readable container.  Returns how many the slot holds.
--
-- opts.pick(detail), true for a stack it may take, chooses by the
-- container's item detail (displayName, damage, enchantments...), as T.pull's does;
-- one that isn't a function is refused: the count, and why.
function T.takeInto(side, name, n, slot, opts)
    local badOpts = T.checkOpts("takeInto", opts, { "pick" })
    if badOpts then return nil, badOpts end
    local pick = opts and opts.pick
    if pick ~= nil and type(pick) ~= "function" then return turtle.getItemCount(slot), "opts.pick is a function(detail)" end
    local suck, drop = sideFuncs(side)
    local chest = peripheral and peripheral.wrap(side)
    if not (chest and chest.list and chest.pushItems and chest.size) then return turtle.getItemCount(slot) end
    local before = turtle.getItemCount(slot)
    for _ = 1, 64 do
        local have = turtle.getItemCount(slot)
        if have >= n then break end
        local found, held = frontStack(chest, name, suck, slot, pick)
        if not found then break end
        turtle.select(slot)
        local got = suck(math.min(n - have, frontCount(chest)))
        if held then turtle.select(held); drop() end
        if not got then break end
    end
    turtle.select(1)
    if turtle.getItemCount(slot) ~= before then recountKnown(side) end
    return turtle.getItemCount(slot)
end

-- Take n (default 1) of `name` from the container on `side` ("front", "top", "bottom") into the turtle; opts.pick(detail)
-- picks stacks by detail (displayName, damage, enchantments).  Returns how many it got, and why if short of n.
--
-- A part stack of it is topped up first, else an empty slot is used.  Sucking from a side takes the
-- container's first stack whatever it is, so each time the wanted stack is moved to the front first (as
-- T.takeInto does), and as many stacks are taken as it needs.  Of several stacks it takes the lowest slot's, but
-- a tool that would go on as an upgrade (not worn, not enchanted) before the rest; opts.pick(detail) chooses by
-- the container's item detail (name, count, displayName, damage, enchantments...): true for a stack it may take.  Needs a
-- container it can read (a chest or a barrel).  When short of n, why is: no container, none left in it (that
-- opts.pick takes), or no room in the turtle.  It moves stacks about in the container to get at them, so slot numbers
-- read before (list(), getItemDetail) are stale after.  A clean tool's detail has damage = 0, not nil: a pick for worn
-- ones tests (d.damage or 0) > 0.
function T.pull(side, name, n, opts)
    local badOpts = T.checkOpts("pull", opts, { "pick" })
    if badOpts then return 0, badOpts end
    n = n or 1
    local pick = opts and opts.pick
    if pick ~= nil and type(pick) ~= "function" then return 0, "opts.pick is a function(detail)" end
    if side ~= "front" and side ~= "top" and side ~= "bottom" then
        return 0, "the side is \"front\", \"top\" or \"bottom\", not " .. tostring(side)
    end
    local suck, drop = sideFuncs(side)
    local chest = peripheral and peripheral.wrap(side)
    if not (chest and chest.list and chest.pushItems and chest.size) then
        return 0, "no container I can read on the " .. side
    end
    local start, sel = T.countItem(name), turtle.getSelectedSlot()
    local why
    local ok, err = pcall(function()
        for _ = 1, 256 do
            local have = T.countItem(name) - start
            if have >= n then return end
            local found, held = frontStack(chest, name, suck, nil, pick)
            if not found then
                why = "the container on the " .. side .. " has no more " .. name .. (pick and " that opts.pick takes" or "")
                return
            end
            local into
            for s = 1, 16 do
                local it = turtle.getItemDetail(s)
                if s ~= held and it and it.name == name and turtle.getItemSpace(s) > 0 then into = s; break end
            end
            if not into then
                for s = 1, 16 do
                    if s ~= held and turtle.getItemCount(s) == 0 then into = s; break end
                end
            end
            if not into then
                if held then turtle.select(held); drop() end
                why = "no room in the turtle for " .. name
                return
            end
            turtle.select(into)
            local got = suck(math.min(64, n - have, frontCount(chest)))
            if held then turtle.select(held); drop() end
            if not got then
                why = "couldn't take " .. name .. " from the " .. side
                return
            end
        end
    end)
    turtle.select(sel)
    if not ok then
        if err == "Terminated" then error(err, 0) end
        why = tostring(err)
    end
    local got = T.countItem(name) - start
    if got > 0 then recountKnown(side) end
    if got >= n then return got end
    return got, (why or "short of " .. name) .. " (got " .. got .. " of " .. n .. ")"
end

--------------------------------------------------------------------------
-- Junk.  The library never drops anything on the ground or into lava:
-- what isn't wanted goes into a junk chest (T.setJunkChest), or stays in
-- the turtle.  What counts as junk is everything but what's kept: the
-- items in T.keep (put the job's building materials there), tools, fuel,
-- peripherals and what T.craft made this job.  (A program's own dumping,
-- like mine's bulk chest, is its own: T.dumpDown.)
--------------------------------------------------------------------------
local JUNK_FILE = ".junkchest"
-- The words for the side of a junk chest, as the file keeps them: a
-- heading (T.dir's 0 to 3) or up or down
local JUNK_SIDES = { up = "up", top = "up", down = "down", bottom = "down", [0] = 0, [1] = 1, [2] = 2, [3] = 3 }
-- Not junk by name: a bucket, a crafting table, anything of these mods
local NEVER_JUNK = { ["minecraft:bucket"] = true, ["minecraft:water_bucket"] = true, ["minecraft:crafting_table"] = true }
local NEVER_JUNK_PREFIXES = { "advancedperipherals:", "computercraft:" }
local crafted = {}                         -- what T.craft made this job

-- Remember the junk chest: it stands on `side` of the cell x, y, z (the turtle's
-- frame): "up" or "top", "down" or "bottom", or a heading 0 to 3.  True, or nil
-- and why.
--
-- The heading is T.dir's: 0 is +z, 1 is +x.  Kept in a data file, so every
-- program on the turtle uses the same one.
function T.setJunkChest(x, y, z, side)
    for _, n in ipairs({ x, y, z }) do
        if not isWhole(n) then return nil, "the junk chest's cell is x, y, z: whole numbers" end
    end
    local d = JUNK_SIDES[side]
    if d == nil then return nil, "the junk chest's side is \"up\", \"down\" or a heading 0 to 3, not " .. tostring(side) end
    if not fileio.write(T.dataPath(JUNK_FILE), string.format("%d %d %d %s", x, y, z, tostring(d))) then
        return nil, "couldn't save the junk chest's place"
    end
    return true
end

-- Where the junk chest is, as { x, y, z, side } (side a heading 0 to 3,
-- "up" or "down"), or nil if none is set.
function T.junkChest()
    local line = fileio.read(T.dataPath(JUNK_FILE))
    local w = line and text.words(line) or {}
    local x, y, z = convert.toInteger(w[1]), convert.toInteger(w[2]), convert.toInteger(w[3])
    local d = w[4] == "up" and "up" or w[4] == "down" and "down" or convert.toInteger(w[4])
    if x and y and z and JUNK_SIDES[d] ~= nil then return { x = x, y = y, z = z, side = d } end
    return nil
end

-- A re-zeroing moves the junk chest's place with the frame (a side that is a heading turns too).
reframers[#reframers + 1] = function(move, turns)
    local j = T.junkChest()
    if not j then return end
    local x, y, z = move(j.x, j.y, j.z)
    T.setJunkChest(x, y, z, type(j.side) == "number" and (j.side + turns) % 4 or j.side)
end

-- The craft module calls this for each item it makes, so it is never
-- junk for the rest of the job (until the computer restarts, or
-- T.clearCrafted()).
function T.markCrafted(name) crafted[name] = true end
-- Forget what T.markCrafted named: the end of a job.
function T.clearCrafted() crafted = {} end

-- Does the turtle keep the tool `name` (T.cfg.tools)?  Unset, every tool; set, one equipped, parked by a swap or
-- named in it.  (The sides are asked last: on an old CC:Tweaked that takes a swap through an empty slot.)
local function toolKept(name)
    local keep = T.cfg.tools
    if keep == nil or parked[name] or listed(keep, name) then return true end
    for _, side in ipairs({ "left", "right" }) do
        local ok, held = pcall(T.equipped, side)
        if ok and held == name then return true end
    end
    return false
end

-- Is the item `name` something a turtle needs whatever the job: a tool (with T.cfg.tools set, one equipped or
-- named), fuel, a bucket, a crafting table or a peripheral?  (Never junk, and never put away in a chest by T.stow.)
--
-- Every tool is, unless T.cfg.tools is set: then only the tools equipped (or parked aboard by T.withTool or
-- T.equipPeripheral until they go back on) and those it names, a list or set of names or globs
-- (T.cfg.tools = { "*_pickaxe", "minecraft:iron_hoe" }; {} keeps only what is equipped).  The rest are junk unless
-- T.keep names them, so T.stow and T.dumpJunk put away the swords and axes a job picked up.
function T.isEssential(name)
    if T.fuel[name] or NEVER_JUNK[name] or (T.isTool(name) and toolKept(name)) then return true end
    for _, prefix in ipairs(NEVER_JUNK_PREFIXES) do
        if text.startsWith(name, prefix) then return true end
    end
    return false
end

-- Is the item `name` junk?  False for what's in T.keep (a set or a list of names, globs too: put the job's
-- materials there), tools, fuel, buckets, a crafting table, peripherals and what was crafted this job.
--
-- Tools: the ones T.isEssential keeps (all of them, unless T.cfg.tools names the job's).
function T.isJunk(name)
    return not (crafted[name] or T.isEssential(name) or listed(T.keep, name))
end

-- Go to the junk chest, put every junk stack in it and come back facing as before; nothing is dropped
-- unless a chest is there.  Returns true, items dropped, items left; or false and why.
--
-- It looks at the chest first, and what doesn't fit stays aboard.  With no junk on board it goes
-- nowhere.  It goes along the axes, and round what is in the way with the path finder (T.travel, over
-- the map), never digging.  The reasons for false: no junk chest set, no way there, no chest there.
function T.dumpJunk()
    local spot = T.junkChest()
    if not spot then return false, "no junk chest set (T.setJunkChest)" end
    local plan = {}
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it and T.isJunk(it.name) then plan[#plan + 1] = { slot = slot, n = it.count } end
    end
    if #plan == 0 then return true, 0, 0 end
    local from, dir, sel = T.here(), T.dir, turtle.getSelectedSlot()
    -- (round what is in the way with the path finder, then a second try along the axes the other way round)
    local function go(p)
        if T.moveTo(p.x, p.y, p.z, { path = true, scan = false }) then return true end
        return T.moveTo(p.x, p.y, p.z, { order = "xzy", path = false })
    end
    local ok, why = go(spot)
    if not ok then
        go(from); T.face(dir)
        return false, "can't get to the junk chest: " .. tostring(why)
    end
    local side = spot.side == "up" and "top" or spot.side == "down" and "bottom" or "front"
    if side == "front" then T.face(spot.side) end
    if not T.containerOn(side) then
        go(from); T.face(dir)
        return false, "no chest at the junk chest's place: on the " .. side .. " of " .. T.posKey(spot)
    end
    local dropped, left = 0, 0
    for _, j in ipairs(plan) do
        local before = turtle.getItemCount(j.slot)
        turtle.select(j.slot)
        T.dropSide(side, j.n)
        local gone = before - turtle.getItemCount(j.slot)
        dropped, left = dropped + gone, left + j.n - gone
    end
    turtle.select(sel)
    local back, why2 = go(from)
    T.face(dir)
    if not back then return false, "put " .. dropped .. " junk in the chest but can't get back: " .. tostring(why2) end
    return true, dropped, left
end

-- Burn fuel from the container on `side` until the tank holds `target`, fuel on board first; empty
-- buckets go back in.  True if the target was reached.
--
-- It takes one item of a kind to learn what it's worth, then only as many as are needed (capped at
-- the tank's limit).
function T.refuelFrom(side, target)
    if turtle.getFuelLevel() == "unlimited" then return true end
    target = math.min(target, turtle.getFuelLimit())
    local _, drop = sideFuncs(side)
    local buckets = T.countItem("minecraft:bucket")
    T.refuelTo(target)
    -- in a fixed order (pairs has none, and which fuel is burnt first changes what is left): the least fuel an
    -- item first, so loose coal goes before blocks of it
    local names = {}
    for name in pairs(T.fuel) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        local va, vb = T.FUEL_VALUE[a] or 0, T.FUEL_VALUE[b] or 0
        if va ~= vb then return va < vb end
        return a < b
    end)
    for _, name in ipairs(names) do
        local per
        while turtle.getFuelLevel() < target and (T.countContainer(side, name) or 1) > 0 do
            local want = per and math.ceil((target - turtle.getFuelLevel()) / per) or 1
            local have = T.countItem(name)
            T.restockFrom(side, name, have + want, { quiet = true, room = 0 })
            if T.countItem(name) == have then break end
            local before = turtle.getFuelLevel()
            local sel = turtle.getSelectedSlot()
            for s = 1, 16 do
                local it = turtle.getItemDetail(s)
                if it and it.name == name then
                    turtle.select(s)
                    burnTo(target)
                end
            end
            turtle.select(sel)
            if turtle.getFuelLevel() == before then break end
            per = per or (turtle.getFuelLevel() - before)
        end
    end
    local sel = turtle.getSelectedSlot()
    for s = 16, 1, -1 do
        if T.countItem("minecraft:bucket") <= buckets then break end
        local it = turtle.getItemDetail(s)
        if it and it.name == "minecraft:bucket" then
            turtle.select(s)
            drop(math.min(it.count, T.countItem("minecraft:bucket") - buckets))
        end
    end
    turtle.select(sel)
    return turtle.getFuelLevel() >= target
end

--------------------------------------------------------------------------
-- Modules loaded when first used.  The big parts of the library (the map,
-- routes, building, crafting, ...) live beside this file, in turtle/tl/,
-- as modules named "tl.<name>" (Lua's require turns the dot into a
-- folder, and ccnix's boot has turtle/ on the path).  T.registry says
-- which module defines each function T doesn't have: { craft =
-- "tl.craft" }.  Using T.craft the first time requires that module, which
-- does `local T = require("turtlelib")` (it is handed this very T, loaded
-- already) and adds its functions to it; later uses are plain lookups.  A
-- program that never crafts never loads the recipes.
--
-- A module loads in this module's own world, as turtlelib does: the real
-- fs, io and require (in claude too: the guarded fs and io are only the
-- model's code's).  Each copy of turtlelib loads its own copy of a module,
-- as each program has its own require.
--------------------------------------------------------------------------
T.registry = {
    -- tl.world: the map, the frames and the scanner
    map = "tl.world", scan = "tl.world", scanBox = "tl.world", inspectAt = "tl.world", inspectAll = "tl.world",
    setOrigin = "tl.world", origin = "tl.world", toWorld = "tl.world", toLocal = "tl.world",
    alignMap = "tl.world", frameChanged = "tl.world", mergeScan = "tl.world",
    gpsCheck = "tl.world", gpsHere = "tl.world", dimension = "tl.world",
    -- tl.attach: what a block holds, which a dig would drop
    attachedTo = "tl.attach",
    -- tl.path: routes
    path = "tl.path", travel = "tl.path",
    -- tl.place: blocks placed with the state wanted, and fire
    placeAt = "tl.place", ignite = "tl.place", placeInfo = "tl.place", forgetPlacements = "tl.place", signFor = "tl.place",
    itemOfBlock = "tl.place", blockOfItem = "tl.place", dropsItself = "tl.place",
    -- tl.blueprint: building from a plan, checking it, swapping blocks
    blueprint = "tl.blueprint", build = "tl.blueprint", verify = "tl.blueprint", replace = "tl.blueprint",
    -- tl.lint: a build as a two-tall player meets it
    lint = "tl.lint", walkable = "tl.lint", blockKind = "tl.lint",
    -- tl.light: block light over the map, and where mobs could spawn
    light = "tl.light", darkCells = "tl.light", planLights = "tl.light",
    -- tl.craft: recipes, crafting from a chest, and smelting
    craft = "tl.craft", canCraft = "tl.craft", recipe = "tl.craft", addRecipe = "tl.craft", forgetRecipe = "tl.craft",
    packNine = "tl.craft", smelt = "tl.craft", fuelTicks = "tl.craft", smeltsTo = "tl.craft",
    craftBatch = "tl.craft", smeltAt = "tl.craft", craftPlan = "tl.craft",
    -- tl.store: the chests at home, what is in them, putting away and fetching
    addChest = "tl.store", forgetChest = "tl.store", chests = "tl.store", catalogue = "tl.store", where = "tl.store",
    fetch = "tl.store", stow = "tl.store", sortChests = "tl.store", autoDump = "tl.store", reframeChests = "tl.store",
    inventoryReport = "tl.store", prepare = "tl.store", recount = "tl.store",
    -- tl.area: work over a box: paving its floor, clearing it, picking up what lies in it
    pave = "tl.area", clearBox = "tl.area", sweep = "tl.area",
    -- tl.harvest: blocks by name, fuel from lava, and what a job will cost in fuel
    harvest = "tl.harvest", refuelFromLava = "tl.harvest", fuelFor = "tl.harvest",
    -- tl.journal: the job journal, the undo journal and reports to the player
    job = "tl.journal", report = "tl.journal", undo = "tl.journal", undoMark = "tl.journal", undoClear = "tl.journal",
}
local loadingModule = {}

-- The function T.<name>: as it is, or from the module the registry names,
-- loading that first.  Returns it, or nil and why (not a function of T,
-- or its module wouldn't load or lacks it).
function T.need(name)
    local f = rawget(T, name)
    if f ~= nil then return f end
    local mod = T.registry[name]
    if not mod then return nil, "turtlelib has no " .. tostring(name) end
    if loadingModule[mod] then return nil, mod .. " is loading: T." .. name .. " isn't defined yet" end
    loadingModule[mod] = true
    local owner, was = package.loaded.turtlelib, package.loaded[mod]
    package.loaded.turtlelib, package.loaded[mod] = T, nil
    local ok, err = pcall(require, mod)
    package.loaded.turtlelib = owner
    if not ok then package.loaded[mod] = was end
    loadingModule[mod] = nil
    if not ok then
        if err == "Terminated" then error(err, 0) end
        -- (require lists every place it looked: the first line says enough)
        return nil, "T." .. name .. " is in " .. mod .. ", which didn't load: " .. text.split(tostring(err), "\n", true)[1]
    end
    f = rawget(T, name)
    if f == nil then return nil, mod .. " loaded but doesn't define T." .. name end
    return f
end

-- A name T lacks that the registry knows is that module's function; one
-- whose module won't load becomes a function that raises the reason when
-- called, rather than "attempt to call a nil value".
setmetatable(T, { __index = function(_, name)
    if T.registry[name] == nil then return nil end
    local f, why = T.need(name)
    if f then return f end
    return function() error(why, 2) end
end })

-- T.cfg.autoDump = true (or a number of free slots) turns on the store module's dumping when the
-- inventory nearly fills, and T.cfg.undo = true the journal's record of every dig and placement; a
-- program only sets them, so setting one the first time loads the module.
setmetatable(T.cfg, { __newindex = function(cfg, key, value)
    rawset(cfg, key, value)
    if key == "autoDump" and value then pcall(T.need, "autoDump") end
    if key == "undo" and value then pcall(T.need, "undo") end
end })

-- A map on disk is kept right by every program that digs, places or moves, so its module
-- listens from the start (without a map, nothing is loaded).
if turtle and fs and fs.exists(T.dataPath(T.MAP_DIR)) then pcall(T.need, "map") end

return T
