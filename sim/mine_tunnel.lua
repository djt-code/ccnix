-- sim/mine_tunnel.lua
--
-- `mine` digging tunnels through mixed rock: ore veins running out of the
-- walls, floor and ceiling (part of one beyond the reach the turtle may
-- stray), ore inside the tunnel, a tag-only modded ore, lava in a wall and
-- inside the tunnel, gravel that falls in from above.  Checks the tunnel
-- is clear, every ore in reach is mined and none beyond it, no lava
-- touches open space, valuables end up at the start and bulk in the
-- homes, and it never moves on an empty tank.  Then homes along a longer
-- tunnel (supplies carried forward, valuables collected on the way
-- back), lit by torches in wall niches with no floor block dark enough
-- for mobs (one niche opening into a cave gets a block to stand its torch
-- on); --no-lights; a Geo Scanner (lined up with the tunnel from the scan,
-- fetching ore further out, far fewer turns, coal first when low on
-- fuel); a crevasse across the tunnel, which it bridges so a player can
-- walk the floor; the survey (with a scanner: fewer lanes, then scans from
-- as few spots as cover the walls, floor and ceiling, all round a 6x6 and
-- two across a 24-wide tunnel); a cavern filling the last segment, bridged with filler
-- from the homes behind (and its scans still trusted); the far end of a
-- tunnel whose length is a multiple of the spacing lit; the walk out past water standing in the next
-- segment (left to that one's going-over, no walking the one before again); a tunnel with no length that runs out of chests, then
-- `mine --resume` once more chests are added (twice: the second time a
-- home holds more valuables than fit, and the most valuable come back),
-- `mine haul` bringing the rest back, `mine reset` to the last home and
-- `--resume` from there; bedrock; running short of fuel; `mine reset` from inside a vein; and a
-- tunnel to the left and down.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
MINE_DEFAULTS = { ["mine.bulkEvery"] = 1 }   -- (written for a bulk chest at every home, as before ADR-0029)
local runMine = Mine.runner(PROJ)
local run              -- (below: with mine.takeBack off)
local P = Mine.P
local get, set, chest, ore, chestAt = Mine.get, Mine.set, Mine.chest, Mine.ore, Mine.chestAt
local setup, features, remember, stock = Mine.setup, Mine.features, Mine.remember, Mine.stock
local startAt, atStart, jobState = Mine.startAt, Mine.atStart, Mine.jobState
local check, logHas, contents = Mine.check, Mine.logHas, Mine.contents
local leftIn, checkFloor, checkLight = Mine.leftIn, Mine.checkFloor, Mine.checkLight
local checkOres, checkLava, checkStart, checkHomes = Mine.checkOres, Mine.checkLava, Mine.checkStart, Mine.checkHomes
local flow, settleWater, isWater, isOreBlock = Mine.flow, Mine.settleWater, Mine.isWater, Mine.isOreBlock

--------------------------------------------------------------------------
-- Scenarios
--------------------------------------------------------------------------
-- Run fn with these settings (the rest at their defaults).  (ADR-0028)
-- These scenarios run one world through many runs, putting things in the
-- homes' chests by hand between them and reading the chests after:
-- mine.takeBack and mine.ledger are off unless chosen, as they were
-- written (sim/mine_gather.lua and mine_homes.lua have them on).
local function withSettings(chosen, fn)
    local defaults = {}
    settings = { define = function(name, o) defaults[name] = o.default end,
                 get = function(name)
                     if chosen[name] ~= nil then return chosen[name] end
                     if name == "mine.takeBack" or name == "mine.ledger" then return false end
                     return defaults[name]
                 end,
                 set = function() end, save = function() end }
    fn()
    settings = nil
end
run = function(...)
    if settings ~= nil then return runMine(...) end
    local a = table.pack(...)
    withSettings({}, function() runMine(table.unpack(a, 1, a.n)) end)
end
-- mine as before it waited for supplies (mine.wait off): it stops when out of chests or fuel
local function runNoWait(...)
    local a = table.pack(...)
    withSettings({ ["mine.wait"] = false }, function() run(table.unpack(a, 1, a.n)) end)
end

-- 1. a 12x3x3 tunnel, no homes (12 is under the spacing)
setup(stock(4, 64)); features(); remember()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 1000, 1000, 0, 0
run("3", "3", "12")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 12) == 0, leftIn(0, 2, 0, 2, 1, 12) .. " blocks left")
checkOres(); checkLava(12); checkStart()
checkFloor(0, 2, -1, 1, 12)                         -- the gold ore was in it, at (2,-1,10)
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
check("nothing spilled", (SPILLED or 0) == 0, tostring(SPILLED or 0))
check("job done", jobState() == "done", tostring(jobState()))

-- 1u. a wireless modem and a chunk controller in the inventory (taken off, or never put on): they stay aboard
--     through every unload, not left in the start's chests
setup(stock(4, 64)); features(); remember()
startAt(); Mine.inv, Mine.files = {}, {}
Mine.inv[1] = { name = "computercraft:wireless_modem_advanced", count = 1 }
Mine.inv[2] = { name = "advancedperipherals:chunk_controller", count = 1 }
FUEL, LOWEST, DRY, SPILLED = 1000, 1000, 0, 0
run("3", "3", "12")
local function aboard(name)
    for _, it in pairs(Mine.inv) do if it and it.name == name then return true end end
    return false
end
check("the modem and the chunk controller stayed aboard", jobState() == "done"
    and aboard("computercraft:wireless_modem_advanced") and aboard("advancedperipherals:chunk_controller"))

-- 1l. the same with a bucket in the start chest: the lava sources, one in
--     the right wall and one in the tunnel, are taken up and burned (the
--     wall's hole filled as ever); the bucket comes back to the start
local stockB = stock(4, 64)
stockB[#stockB + 1] = { name = "minecraft:bucket", count = 1 }
setup(stockB); features(); remember()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 1000, 1000, 0, 0
local burntBefore = BURNT["minecraft:lava_bucket"] or 0
run("3", "3", "12")
check("with a bucket: both lava sources burned for fuel", (BURNT["minecraft:lava_bucket"] or 0) - burntBefore == 2
    and logHas("Burned 2 lava sources"), tostring((BURNT["minecraft:lava_bucket"] or 0) - burntBefore))
check("the wall's lava spot filled, the tunnel's left open", get(3, 0, 3) ~= nil and get(3, 0, 3).name ~= "minecraft:lava"
    and get(1, 2, 9) == nil, tostring((get(3, 0, 3) or {}).name) .. ", " .. tostring((get(1, 2, 9) or {}).name))
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 12) == 0, leftIn(0, 2, 0, 2, 1, 12) .. " blocks left")
checkLava(12)
local _, bt = contents(chestAt(0, 1, 0))
check("the bucket back in the start chest, empty", (bt["minecraft:bucket"] or 0) == 1 and not bt["minecraft:lava_bucket"],
    tostring(bt["minecraft:bucket"]) .. " buckets, " .. tostring(bt["minecraft:lava_bucket"]) .. " full")
check("back at the start", atStart())

-- 1b. no size: the settings' tunnel, 3x3 and 32 long unless they say
--     otherwise; a size given is saved in them
setup(stock(4, 64)); remember()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 1000, 1000, 0, 0
run()
check("no size, no settings API: a 3x3 tunnel 32 long", leftIn(0, 2, 0, 2, 1, 32) == 0 and get(0, 0, 33) ~= nil,
    leftIn(0, 2, 0, 2, 1, 32) .. " blocks left")
local SAVED = {}
settings = {
    define = function() end,
    get = function(name) return SAVED[name] end,
    set = function(name, v) SAVED[name] = v end,
    save = function() SAVED.saved = true end,
}
SAVED["mine.width"], SAVED["mine.height"], SAVED["mine.length"], SAVED["mine.spacing"], SAVED["mine.lights"] = 2, 2, 6, 0, true
setup(stock(4, 64)); remember()
startAt(); Mine.inv, Mine.files = {}, {}
run()
check("no size: the one in the settings (2x2, 6 long)", leftIn(0, 1, 0, 1, 1, 6) == 0 and get(0, 0, 7) ~= nil
    and get(2, 0, 1) ~= nil and get(0, 2, 1) ~= nil)
setup(stock(4, 64)); remember()
startAt(); Mine.inv, Mine.files = {}, {}
run("2", "3", "5")
check("a size given is kept in the settings", SAVED["mine.width"] == 2 and SAVED["mine.height"] == 3
    and SAVED["mine.length"] == 5 and SAVED.saved)
setup(stock(4, 64)); remember()
startAt(); Mine.inv, Mine.files = {}, {}
SAVED["mine.wait"] = false                       -- (out of chests, it stops rather than waits)
run("2", "2")
check("and no length given is kept as 0, no end", SAVED["mine.length"] == 0)
settings = nil

-- 1b. the options are getopt's (T.options): one missing its word says so,
--     with the usage, and nothing moves
setup(stock(4, 64))
startAt(); Mine.inv, Mine.files = {}, {}
run("3", "3", "--spacing")
check("an option with no word after it: getopt's message and the usage, nothing dug",
    logHas("mine: option '%-%-spacing' requires an argument") and logHas("Usage: mine") and Mine.moves == 0)

-- 2. 50 long with homes every 16: supplies go forward, valuables come back
setup(stock(8, 128, 64)); features()
set(-1, 1, 20, ore("minecraft:diamond_ore"))       -- in the wall near home 1
set(3, 0, 40, ore("minecraft:emerald_ore"))        -- in the wall near home 2
set(-2, 1, 9, nil); set(-1, 0, 9, nil)             -- a cave behind and under the niche at z=9
remember()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED, TRAVEL_DIGS = 200, 200, 0, 0, 0
run("3", "3", "50", "--spacing", "16")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 50) == 0, leftIn(0, 2, 0, 2, 1, 50) .. " blocks left")
check("room above each home's valuables chest, so a player can open it",
    not get(-1, 1, 16) and not get(-1, 1, 32) and not get(-1, 1, 48))
check("what it picked up joined its stack (it keeps its slots tidy)", SPLIT <= 2,
    SPLIT .. " pickups started a second part stack")
checkOres(); checkLava(50); checkFloor(0, 2, -1, 1, 50)
local tn = checkStart()
check("diamonds and emerald brought back", (tn["minecraft:diamond"] or 0) == 3 and (tn["minecraft:emerald"] or 0) == 1,
    (tn["minecraft:diamond"] or 0) .. " diamond, " .. (tn["minecraft:emerald"] or 0) .. " emerald")
checkHomes(16, 3)
checkLight(0, 2, -1, 1, 50)
local niches = {}
for z = 1, 50 do
    local b = get(-1, 1, z)
    if Mine.isTorch(b) then niches[#niches + 1] = z end
end
check("torches in wall niches a row up, every 17, none on a home", table.concat(niches, ",") == "9,26,43",
    "at z=" .. table.concat(niches, ","))
check("the niche over the cave got a block to stand the torch on", get(-1, 0, 9) ~= nil,
    tostring((get(-1, 0, 9) or {}).name))
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
check("nothing spilled", (SPILLED or 0) == 0, tostring(SPILLED or 0))
check("dug nothing on trips home and back", (TRAVEL_DIGS or 0) == 0, tostring(TRAVEL_DIGS or 0) .. " blocks")
check("job done", jobState() == "done", tostring(jobState()))

-- 2p. the chests of the start and of each home are protected areas while it
--     runs (a dig into one is refused, whoever calls it), each home's as it
--     is built, and let go of when it ends, however it ends (done, stopped
--     as if by Ctrl+T; a resume protects them again); `mine.protect` off
--     protects nothing
local function areasNow()
    local lib = package.loaded.turtlelib
    return lib and lib.protections() or {}
end
local function areaNames(list)
    local names = {}
    for _, a in ipairs(list) do names[#names + 1] = a.name end
    table.sort(names)
    return table.concat(names, ", ")
end
local function guardWorld()
    setup(stock(8, 128, 64)); remember()
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED = 1000, 1000, 0, 0
end
guardWorld()
local seen, early, refused = {}, nil, nil
ONMOVE = function(x, y, z, nx, ny, nz)
    local lib = package.loaded.turtlelib
    if nz == 3 and not early then early = areaNames(areasNow()) end           -- before home 1 exists
    if nz == 40 and not seen[40] then
        seen[40] = areaNames(areasNow())
        refused = { lib.guarded(0, 1, 0), lib.guarded(-1, 0, 16), lib.guarded(0, -1, 32), lib.guarded(1, 1, 20) }
    end
end
run("3", "3", "50", "--spacing", "16")
ONMOVE = nil
check("while it runs, the start's two chests are areas from the first move",
    early == "mine home 0 bulk, mine home 0 chest", tostring(early))
check("...and each home's two as it is built (homes 1 and 2 by z=40)",
    seen[40] == "mine home 0 bulk, mine home 0 chest, mine home 1 bulk, mine home 1 chest, mine home 2 bulk, mine home 2 chest",
    tostring(seen[40]))
check("a dig at the start's top chest, home 1's wall chest and home 2's bulk chest is refused; the tunnel is not",
    refused and refused[1] == "mine home 0 chest" and refused[2] == "mine home 1 chest" and refused[3] == "mine home 2 bulk"
        and refused[4] == nil, refused and (tostring(refused[1]) .. ", " .. tostring(refused[2]) .. ", " .. tostring(refused[3]) .. ", " .. tostring(refused[4])) or "nil")
check("when it ends, none is left, and the file is gone", #areasNow() == 0 and Mine.files[".protected"] == nil
    and areaNames(areasNow()) == "", areaNames(areasNow()))
check("the tunnel was dug as ever", leftIn(0, 2, 0, 2, 1, 50) == 0 and jobState() == "done", leftIn(0, 2, 0, 2, 1, 50) .. " blocks left")

guardWorld()
STOP_AT_DIG = 400
local midway
ONMOVE = function(x, y, z, nx, ny, nz) if nz == 40 and not midway then midway = areaNames(areasNow()) end end
run("3", "3", "50", "--spacing", "16")
ONMOVE = nil
STOP_AT_DIG = nil
check("stopped as if by Ctrl+T: the areas are let go of", midway and midway ~= "" and #areasNow() == 0,
    tostring(midway) .. " / " .. areaNames(areasNow()))
local resumed
run("reset")
ONMOVE = function(x, y, z, nx, ny, nz) if not resumed then resumed = areaNames(areasNow()) end end
run("--resume")
ONMOVE = nil
check("...and a resume protects the homes it has again at its first move", resumed and resumed:find("mine home 1 chest", 1, true)
    and resumed:find("mine home 0 bulk", 1, true), tostring(resumed))
check("...and lets them go at its end", #areasNow() == 0)

guardWorld()
local offNames = {}
local defaults, chosen = {}, { ["mine.protect"] = false }
settings = { define = function(name, o) defaults[name] = o.default end,
             get = function(name) if chosen[name] ~= nil then return chosen[name] end return defaults[name] end,
             set = function() end, save = function() end }
ONMOVE = function(x, y, z, nx, ny, nz) if nz == 20 then offNames[#offNames + 1] = areaNames(areasNow()) end end
run("3", "3", "30", "--spacing", "16")
ONMOVE = nil
settings = nil
check("mine.protect off: nothing is protected", #offNames > 0 and offNames[1] == "" and offNames[#offNames] == "", table.concat(offNames, "|"))

-- 3. no length, homes every 8, 5 chests: two homes, then out of chests
setup(stock(5, 64))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 100, 100, 0, 0
runNoWait("2", "2", "--spacing", "8")
check("stopped: out of chests", logHas("Out of chests"))
check("tunnel dug to z=24", leftIn(0, 1, 0, 1, 1, 24) == 0 and get(0, 0, 25) ~= nil, leftIn(0, 1, 0, 1, 1, 24) .. " blocks left")
checkHomes(8, 2)
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
check("job can be resumed (stopped by itself)", jobState() == "stopped", tostring(jobState()))

-- 4. four more chests in the start chest: `mine --resume` takes them out
--    to home 2 and carries on, two more homes
for _, it in ipairs(stock(4, 0)) do table.insert(chestAt(0, 1, 0), it) end
startAt()
runNoWait("--resume")
check("resumed from home 2", logHas("Back at home 2"))
check("stopped: out of chests again", logHas("Out of chests"))
check("tunnel dug to z=40", leftIn(0, 1, 0, 1, 1, 40) == 0, leftIn(0, 1, 0, 1, 1, 40) .. " blocks left")
checkHomes(8, 4)
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 4b. home 1 holds more than the turtle can carry: 10 stacks of string,
--     6 of raw iron and 2 of diamonds.  With two more chests it builds one
--     more home, then on the way back brings the diamonds and the iron and
--     as much string as fits, and goes back out for the rest of the string
--     (it used to say what it left, for `mine haul`)
local h1 = chestAt(-1, 0, 8)
for i = 1, 10 do table.insert(h1, { name = "minecraft:string", count = 64 }) end
for i = 1, 6 do table.insert(h1, { name = "minecraft:raw_iron", count = 64 }) end
for i = 1, 2 do table.insert(h1, { name = "minecraft:diamond", count = 64 }) end
for _, it in ipairs(stock(2, 0)) do table.insert(chestAt(0, 1, 0), it) end
startAt()
runNoWait("--resume")
local _, got = contents(chestAt(0, 1, 0))
check("brought back every diamond and all the iron", (got["minecraft:diamond"] or 0) == 128 and (got["minecraft:raw_iron"] or 0) == 384,
    (got["minecraft:diamond"] or 0) .. " diamond, " .. (got["minecraft:raw_iron"] or 0) .. " raw iron, "
    .. (got["minecraft:string"] or 0) .. " string")
check("went back out to home 1 for the string that didn't fit: all of it at the start, nothing said left",
    logHas("Out to home 1 %(z=8%) for the rest") and (got["minecraft:string"] or 0) == 640
    and not logHas("No room to bring back"), (got["minecraft:string"] or 0) .. " string")
local h1bulk = 0
for name, n in pairs(select(2, contents(chestAt(-1, 0, 8)))) do
    if not (name:find("string") or name:find("raw_iron") or name:find("diamond") or name:find("coal")
        or name:find("chest") or name:find("torch")) then h1bulk = h1bulk + n end
end
check("swapped nothing bulk into home 1's valuables chest to make room", h1bulk == 0, h1bulk .. " other items there")
check("back at the start", atStart())

-- 4c. `mine haul`: out to the last home (5) and back collecting, as many
--     trips as it takes (here one: 4b brought the string; mine_homes 3h
--     has the trips), until everything is at the start.  Bulk
--     never goes in a valuables chest, nor back to the start: cobblestone
--     put in home 3's valuables chest goes down into its bulk chest
local BULK_NAMES = { cobblestone = true, cobbled_deepslate = true, andesite = true, diorite = true,
                     granite = true, tuff = true, gravel = true, stone = true, deepslate = true }
local function bulkIn(c)
    local n = 0
    for name, count in pairs(select(2, contents(c))) do
        if BULK_NAMES[name:gsub("^%a+:", "")] then n = n + count end
    end
    return n
end
table.insert(chestAt(-1, 0, 24), { name = "minecraft:cobblestone", count = 40 })
local h3bulk = bulkIn(chestAt(0, -1, 24))
local startBulk = bulkIn(chestAt(0, -1, 0))
FUEL = 500
run("haul")
local inVal = {}
for k = 1, 5 do
    local n = bulkIn(chestAt(-1, 0, k * 8))
    if n > 0 then inVal[#inVal + 1] = n .. " in home " .. k end
end
check("no bulk in any home's valuables chest", #inVal == 0, table.concat(inVal, ", "))
check("home 3's cobblestone went down into its bulk chest", bulkIn(chestAt(0, -1, 24)) == h3bulk + 40,
    h3bulk .. " -> " .. bulkIn(chestAt(0, -1, 24)))
check("carried no bulk back to the start", bulkIn(chestAt(0, -1, 0)) == startBulk
    and bulkIn(chestAt(0, 1, 0)) == 0, startBulk .. " -> " .. bulkIn(chestAt(0, -1, 0)))
local _, got2 = contents(chestAt(0, 1, 0))
local _, h1left = contents(chestAt(-1, 0, 8))
check("home 1's string is all at the start", (got2["minecraft:string"] or 0) == 640 and not h1left["minecraft:string"],
    (got2["minecraft:string"] or 0) .. " string at the start")
check("said everything's at the start", logHas("All the valuables are at the start"))
local coalOut = 0
for k = 1, 5 do coalOut = coalOut + (select(2, contents(chestAt(-1, 0, k * 8)))["minecraft:coal"] or 0) end
check("left the supplies (the fuel stocks) in the homes", coalOut > 0, coalOut .. " coal in the homes")
check("back at the start", atStart())

-- 4d. stopped between homes 4 and 5: `mine reset` goes on to home 5 (the
--     last), and `mine --resume` carries on from there, not the start
P.x, P.y, P.z, P.d = 1, 1, 36, 0
Mine.files[".turtlepos"] = "1 1 36 0 flat"
run("reset")
check("reset to home 5 (z=40), facing its wall", P.x == 0 and P.y == 0 and P.z == 40 and P.d == 3)
for _, it in ipairs(stock(2, 0)) do table.insert(chestAt(-1, 0, 40), it) end   -- two more chests, out there
runNoWait("--resume")
check("resumed from home 5, not the start", not logHas("Back at home") and logHas("Built home 6"))
check("tunnel dug to z=48", leftIn(0, 1, 0, 1, 1, 48) == 0, leftIn(0, 1, 0, 1, 1, 48) .. " blocks left")
check("back at the start", atStart())

-- 4s. a re-zero since the tunnel was saved (another program started away from home, ADR-0012): the
--     tunnel is in the old frame, so `mine --resume` refuses, says why and marks the job stale
for _, it in ipairs(stock(2, 0)) do table.insert(chestAt(0, 1, 0), it) end
Mine.files[".frame"] = tostring((tonumber(Mine.files[".frame"]) or 0) + 1)    -- (what that re-zero leaves)
run("--resume")
check("--resume after a re-zero: refused with why, nothing dug, the job marked stale", logHas("can't be carried on") and logHas("re%-zeroed")
    and DIGS == 0 and atStart() and jobState() == "stale", tostring(jobState()))
run("reset")
check("...and `mine reset` refuses it too", logHas("can't be carried on") and logHas("marked stale") and atStart())

-- 5. bedrock across the tunnel at z=13: stops there and comes back
setup(stock(10, 64))
for x = 0, 1 do for y = 0, 1 do set(x, y, 13, { name = "minecraft:bedrock" }) end end
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, DRY = 100, 0
run("2", "2", "--spacing", "8", "--new")
check("stopped at the bedrock", logHas("Can't get through at %(%d,%d,12%) %(minecraft:bedrock%)"))
check("back at the start", atStart())

-- 5s. a spawner in the way (a dungeon's, at the floor of the start column
--     at z=10, a chest beside it): never dug, both are left standing and
--     gone round; the spawner gets a torch on each side that opens into
--     the tunnel and on top (not into the wall, x=-1), and the run goes on
--     to its end
local SPAWNER = { name = "minecraft:spawner" }
local function spawnerWorld()
    setup(stock(4, 64, 16))
    set(0, 0, 10, SPAWNER)
    set(2, 2, 10, Mine.chest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 2000, 2000, 0
end
local function torchOn(x, y, z, on)
    local b = get(x, y, z)
    return Mine.isTorch(b) and (on == nil or b.on == on)
end
spawnerWorld()
run("3", "3", "16", "--spacing", "8")
check("the run went on past the spawner to its end", logHas("^Done:") and not logHas("Can't get through"))
check("the spawner and the chest left standing", get(0, 0, 10) == SPAWNER and get(2, 2, 10) ~= nil and get(2, 2, 10).inv ~= nil)
check("a torch hung on each side of it in the tunnel (-z, +z, +x) and one stood on top",
    torchOn(0, 0, 9, "0,0,10") and torchOn(0, 0, 11, "0,0,10") and torchOn(1, 0, 10, "0,0,10") and torchOn(0, 1, 10, "0,0,10"),
    table.concat({ tostring(torchOn(0, 0, 9, "0,0,10")), tostring(torchOn(0, 0, 11, "0,0,10")),
                   tostring(torchOn(1, 0, 10, "0,0,10")), tostring(torchOn(0, 1, 10, "0,0,10")) }, " "))
check("none into the wall", not torchOn(-1, 0, 10))
check("the rest of the tunnel dug", leftIn(0, 2, 0, 2, 1, 16) == 6, leftIn(0, 2, 0, 2, 1, 16) .. " blocks left (6 wanted: the spawner, the chest, 4 torches)")
check("said so, and in the summary", logHas("Leaving the minecraft:spawner at %(0,0,10%) standing") and logHas("Lit the spawner at %(0,0,10%) with 4 torches")
    and logHas("Went round 2 blocks it doesn't dig %(1 spawners, lit with 4 torches%)"))
check("what it left standing kept for later runs", (Mine.files["mine.blocked"] or ""):find("0 0 10 minecraft:spawner\n", 1, true)
    and select(2, (Mine.files["mine.blocked"] or ""):gsub("minecraft:torch", "")) == 4, Mine.files["mine.blocked"])
check("back at the start", atStart())
-- 5t. the tunnel carried on further: the walk out goes round them again,
--     digging none of the torches
run("3", "3", "24", "--spacing", "8")
check("carried on past them to z=24", logHas("^Done:") and leftIn(0, 2, 0, 2, 17, 24) == 0, leftIn(0, 2, 0, 2, 17, 24) .. " blocks left")
check("its torches all still there", torchOn(0, 0, 9) and torchOn(0, 0, 11) and torchOn(1, 0, 10) and torchOn(0, 1, 10))
check("back at the start", atStart())
-- 5u. 1 wide and 2 tall: a torch on top would wall it off, so it's left out
setup(stock(4, 64, 16))
set(0, 0, 6, SPAWNER)
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 2000, 2000, 0
run("1", "2", "12")
check("1x2: went round over it", logHas("^Done:") and leftIn(0, 0, 0, 1, 1, 12) == 3, leftIn(0, 0, 0, 1, 1, 12) .. " blocks left")
check("...lit either side, the top left out", torchOn(0, 0, 5, "0,0,6") and torchOn(0, 0, 7, "0,0,6") and not torchOn(0, 1, 6)
    and logHas("with 2 torches %(1 more would have walled the tunnel off%)"))
-- 5v. 1 by 1: no way round, so it stops and says why
setup(stock(4, 64, 16))
set(0, 0, 6, SPAWNER)
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 2000, 2000, 0
run("1", "1", "12")
check("1x1: stopped, saying there's no way round", logHas("Can't get through at %(0,0,5%) %(minecraft:spawner: no way round it in a tunnel this size%)"))
check("back at the start", atStart())

-- 5r. with mine.report on and a player to tell (turtle.player), it tells the
--     player how the run ended, with where it is and its fuel: done, and
--     stopped (here by the bedrock); off, or with no player, it tells no one
local told = {}
-- a chat box attached (chatAttached), or one on board: as T.report sees it
local chatAttached = true
local function holdingChatBox()
    for slot = 1, 16 do
        local it = turtle.getItemDetail(slot)
        if it and it.name == "advancedperipherals:chat_box" then return true end
    end
    return false
end
package.loaded.mc = { new = function()
    return { has = { chat = (chatAttached or holdingChatBox()) and "chat box" or nil }, flush = function() return true end,
             tell = function(who, message)
                 local held = holdingChatBox()
                 told[#told + 1] = who .. ": " .. message .. (held and " {chat box aboard}" or "")
                 return true
             end,
             say = function(message)
                 told[#told + 1] = "everyone: " .. message
                 return true
             end }
end }
local function bedrockWorld()
    setup(stock(10, 64))
    for x = 0, 1 do for y = 0, 1 do set(x, y, 13, { name = "minecraft:bedrock" }) end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, DRY = 100, 0
end
bedrockWorld()
withSettings({ ["mine.report"] = true, ["turtle.player"] = "Tester" }, function() run("2", "2", "--spacing", "8", "--new") end)
check("mine.report on: the player is told once, how it stopped, with its fuel",
    #told == 1 and told[1]:find("^Tester: mine Stopped:") and told[1]:find("Stopped because: Can't get through at", 1, true)
        and told[1]:find("fuel ", 1, true), table.concat(told, " | "))
told = {}
local boxStock = stock(4, 64)
boxStock[#boxStock + 1] = { name = "advancedperipherals:chat_box", count = 1 }
setup(boxStock); startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 1000, 1000, 0
chatAttached = false                       -- (only the one in the chest)
withSettings({ ["mine.report"] = true, ["turtle.player"] = "Tester" }, function() run("2", "2", "6", "--new") end)
chatAttached = true
check("...and when it is done", #told == 1 and told[1]:find("^Tester: mine Done: ") and not told[1]:find("Stopped because", 1, true), table.concat(told, " | "))
local _, topNow = contents(chestAt(0, 1, 0))
check("...a chat box in the start's top chest is taken out for the telling, and put back",
    told[1] and told[1]:find("{chat box aboard}", 1, true) and topNow["advancedperipherals:chat_box"] == 1
        , tostring(topNow["advancedperipherals:chat_box"]))
told = {}
bedrockWorld()
withSettings({ ["turtle.player"] = "Tester" }, function() run("2", "2", "--spacing", "8", "--new") end)
check("mine.report off (the default): no one is told", #told == 0, table.concat(told, " | "))
bedrockWorld()
withSettings({ ["mine.report"] = true }, function() run("2", "2", "--spacing", "8", "--new") end)
check("on, but no player set: everyone is told (ADR-0013 D3)", #told == 1 and told[1]:find("^everyone: mine ") ~= nil,
    table.concat(told, " | "))
package.loaded.mc = nil

-- 5o. --origin x,y,z,facing: the world cell of the start and the way it
--     faces, for the map (T.origin, T.toWorld, T.toLocal); badly written, it
--     is refused with the reason and nothing is dug; with no facing and no
--     scanner to work it out from, it says so and mines on
setup(stock(4, 64)); startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 1000, 1000, 0
run("3", "3", "6", "--origin", "10,64,-20,east")
local lib = package.loaded.turtlelib
local origin = lib.origin()
local ahead, right = lib.toWorld(0, 0, 5), lib.toWorld(2, 1, 0)
check("--origin: said so, and the map has the start's world cell and facing",
    logHas("World origin: the start is at 10,64,%-20, facing east") and origin and origin.x == 10 and origin.y == 64
        and origin.z == -20 and origin.facing == "east", origin and (origin.x .. "," .. origin.y .. "," .. origin.z .. " " .. origin.facing) or "nil")
check("...so the tunnel's cells have world cells (5 along it is 5 east, 2 right of it is 2 south)",
    ahead and ahead.x == 15 and ahead.y == 64 and ahead.z == -20 and right and right.x == 10 and right.y == 65 and right.z == -18,
    ahead and (ahead.x .. "," .. ahead.y .. "," .. ahead.z) or "nil")
check("...and the tunnel was dug as ever", leftIn(0, 2, 0, 2, 1, 6) == 0 and jobState() == "done")
setup(stock(4, 64)); startAt(); Mine.inv, Mine.files = {}, {}
run("3", "3", "6", "--origin", "10,64")
check("--origin with two numbers is refused, with the usage, and nothing is dug",
    logHas("mine: %-%-origin wants x,y,z or x,y,z,facing") and logHas("Usage: mine") and leftIn(0, 2, 0, 2, 1, 6) > 0)
run("3", "3", "6", "--origin", "10,64,-20,up")
check("...and so is a facing that isn't a compass way", logHas("facing is north, east, south or west") and leftIn(0, 2, 0, 2, 1, 6) > 0)
run("3", "3", "6", "--origin", "10,64,x")
check("...and a coordinate that isn't a number", leftIn(0, 2, 0, 2, 1, 6) > 0)
setup(stock(4, 64)); startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 1000, 1000, 0
run("3", "3", "6", "--origin", "10,64,-20")
check("no facing and no scanner: it says why it isn't setting the origin, and mines on",
    logHas("Not setting the origin %(") and leftIn(0, 2, 0, 2, 1, 6) == 0 and package.loaded.turtlelib.origin() == nil)

-- 6. only a little fuel: stops while it can still get back
setup(stock(10, 6))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 0, math.huge, 0                -- empty: all it has is 6 coal
runNoWait("3", "3", "--spacing", "16")
check("stopped: not enough fuel", logHas("Not enough fuel"))
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
check("got back with its margin of 30 left", LOWEST >= 30, "lowest after a move " .. LOWEST)

-- 6b. a crevasse 11 blocks across cuts through the tunnel, 20 deep and
--     open above: the turtle bridges it with bulk so a player can walk
--     across, and a cave pocket under the floor further on is filled too
setup(stock(6, 64))
for x = -6, 8 do for y = -20, 10 do for z = 20, 30 do set(x, y, z, nil) end end end
for x = 0, 2 do set(x, -1, 34, nil); set(x, -2, 34, nil) end
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, DRY = 1000, 0
run("3", "3", "36", "--spacing", "16")
checkFloor(0, 2, -1, 1, 36)
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 6c. as in game: a cavern takes up the whole last segment (z=33..48, 20
--     deep), with a Geo Scanner on board.  The rock its own segment gives
--     home 2's bulk chest is dripstone, so bridging the 5-wide floor
--     takes more filler than it carries and that chest has: it fetches
--     more from the homes behind; dripstone blocks are filler too; the
--     blocks it puts where it dug (floor fillings) don't make the scan
--     look turned; and the tunnel's last block, at a multiple of the
--     spacing with no home there, still gets its torch
do
    local st = stock(6, 64, 16)
    st[#st + 1] = { name = SCANNER, count = 1 }
    setup(st)
end
for x = -6, 10 do for y = -20, 10 do for z = 33, 48 do set(x, y, z, nil) end end end
for x = -6, 10 do for z = 33, 48 do set(x, 11, z, { name = "minecraft:dripstone_block" }) end end
for x = 0, 4 do set(x, -1, 34, { name = "minecraft:pointed_dripstone" }) end   -- stalagmites where it bridges
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, SCANS = 3000, 0, 0
run("5", "3", "48", "--spacing", "16")
checkFloor(0, 4, -1, 1, 48)
check("never short of filler: took more from the homes behind", not logHas("no bulk blocks left"))
check("the scan wasn't taken for turned by its own floor fillings", not logHas("heading looks off"))
checkLight(0, 4, -1, 1, 48)
check("back at the start", atStart())

-- 6d. 3x3, 48 long, homes every 16 (as in game): the last torch is due
--     at z=48, a multiple of the spacing, but no home is built at the
--     tunnel's end, so it goes there; the far end isn't left dark
setup(stock(6, 64, 16))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, DRY = 2000, 0
run("3", "3", "48", "--spacing", "16")
checkLight(0, 2, -1, 1, 48)

-- 7. stopped inside a vein (a server restart): `mine reset` digs back to
--    the tunnel and goes home
Mine.files["mine.job"] = "3 3 12 64 0 active"
P.x, P.y, P.z, P.d = -3, 1, 4, 3
Mine.files[".turtlepos"] = "-3 1 4 3 flat"
FUEL = 500
run("reset")
check("reset from a vein got home", atStart())

-- 8. a tunnel to the left and down: `mine -2 -2 6`
setup(stock(4, 64, 8)); features()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, DRY = 1000, 0
run("-2", "-2", "6")
checkLight(-1, 0, -2, 1, 6)
check("left-and-down tunnel clear", leftIn(-1, 0, -1, 0, 1, 6) == 0, leftIn(-1, 0, -1, 0, 1, 6) .. " blocks left")
checkFloor(-1, 0, -2, 1, 6)
check("nothing dug right of or above it", get(1, 0, 3) ~= nil and get(0, 1, 3) ~= nil)
check("back at the start", atStart())

-- 9. a tunnel 10 wide is too wide to light from one wall: torches on both
setup(stock(4, 64, 16))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, DRY = 2000, 0
run("10", "2", "30")
checkLight(0, 9, -1, 1, 30)
local left, right = 0, 0
for z = 1, 30 do
    if Mine.isTorch(get(-1, 1, z)) then left = left + 1 end
    if Mine.isTorch(get(10, 1, z)) then right = right + 1 end
end
check("torches on both walls", left > 0 and left == right, left .. " left, " .. right .. " right")
check("back at the start", atStart())

-- 10. --no-lights: torches in the chest, but it leaves them there and
--     says nothing about lighting
setup(stock(4, 64, 16))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, DRY = 1000, 0
run("3", "3", "20", "--no-lights")
local placed = 0
for x = -2, 4 do for y = 0, 1 do for z = 1, 20 do
    if Mine.isTorch(get(x, y, z)) then placed = placed + 1 end
end end end
local _, top = contents(chestAt(0, 1, 0))
check("no torches placed, all 16 still in the chest", placed == 0 and (top["minecraft:torch"] or 0) == 16,
    placed .. " placed, " .. (top["minecraft:torch"] or 0) .. " in the chest")
check("nothing said about lighting", not logHas("torch"))
check("back at the start", atStart())

-- 11. a Geo Scanner in the start chest (and a chunk controller on the
--     other side): the turtle swaps it in to scan, lines the scan up with
--     the tunnel, and fetches ore that doesn't touch the walls, up to 6
--     out, diamonds and coal as far as a scan reaches and their veins on
--     from there however far they go; it turns
--     far less than the same tunnel without one
local function scanWorld(withScanner)
    local st = stock(4, 64)
    if withScanner then st[#st + 1] = { name = SCANNER, count = 1 } end
    setup(st)
    set(-1, 1, 5, ore("minecraft:iron_ore"))                   -- touching the left wall
    set(-5, 1, 12, ore("minecraft:deepslate_gold_ore")); set(-5, 2, 12, ore("minecraft:deepslate_gold_ore"))
    set(7, 0, 20, ore("minecraft:coal_ore")); set(8, 0, 20, ore("minecraft:coal_ore"))
    set(-9, 1, 25, ore("minecraft:diamond_ore"))               -- 9 out: no scan reaches it
    -- (scans are from the tunnel's middle, x=1: they reach x=-7 and x=9)
    set(-7, 1, 22, ore("minecraft:deepslate_diamond_ore"))     -- 7 out: the edge of a scan
    set(-8, 1, 22, ore("minecraft:deepslate_diamond_ore"))     -- its vein goes on past the scan
    set(-9, 1, 22, ore("minecraft:deepslate_diamond_ore"))
    set(-9, 2, 22, ore("minecraft:deepslate_diamond_ore"))
    set(9, 1, 16, ore("minecraft:diamond_ore"))                -- 7 out of the right wall: the other edge
    set(-7, 1, 8, ore("minecraft:deepslate_gold_ore"))         -- 7 out, not diamond: too far
    set(-9, 1, 3, ore("minecraft:coal_ore"))                   -- 9 out: no scan reaches it
    set(-7, 1, 10, ore("minecraft:deepslate_coal_ore"))        -- 7 out: the edge of a scan
    set(-8, 1, 10, ore("minecraft:deepslate_coal_ore"))        -- its vein goes on past the scan
    set(-9, 1, 10, ore("minecraft:deepslate_coal_ore"))
    set(-9, 0, 10, ore("minecraft:deepslate_coal_ore"))
    set(3, 1, 15, { name = "minecraft:lava", level = 0 })       -- in the right wall
    set(-1, 0, 18, nil); set(-2, 0, 18, nil)                    -- a cave opening in the left wall
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, SCANS = 2000, 0, 0
    run("3", "3", "30")
    return Mine.turns
end
local without = scanWorld(false)
WORLD_COORDS = true                     -- a scanner that gives world coordinates
scanWorld(true)
check("made sense of a scan in world coordinates, with no r/u/f (lined up from what's dug)",
    logHas("lined up") and not logHas("Geo scanner:"))
WORLD_COORDS = false
local withIt = scanWorld(true)
local function oreGone(x, y, z) return not isOreBlock(get(x, y, z)) end
check("lined the scan up with the tunnel", logHas("lined up"), SCANS .. " scans")
check("waited for the scanner to show up after equipping it", not logHas("Geo scanner:"))
check("iron touching the wall mined", oreGone(-1, 1, 5))
check("gold 5 out and coal 5-6 out fetched", oreGone(-5, 1, 12) and oreGone(-5, 2, 12) and oreGone(7, 0, 20) and oreGone(8, 0, 20))
check("diamond 9 out left", not oreGone(-9, 1, 25))
check("diamond 7 out (in the scan) mined, and its vein followed on past the scan",
    oreGone(-7, 1, 22) and oreGone(-8, 1, 22) and oreGone(-9, 1, 22) and oreGone(-9, 2, 22))
check("diamond 7 out of the right wall mined too (the scans are from the middle)", oreGone(9, 1, 16))
check("coal 9 out left", not oreGone(-9, 1, 3))
check("coal 7 out (in the scan) mined, and its vein followed on past the scan",
    oreGone(-7, 1, 10) and oreGone(-8, 1, 10) and oreGone(-9, 1, 10) and oreGone(-9, 0, 10))
check("(ADR-0029) gold 7 out, in the scan, mined too: every ore goes past 6 now", oreGone(-7, 1, 8))
checkLava(30)
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 30) == 0, leftIn(0, 2, 0, 2, 1, 30) .. " blocks left")
checkFloor(0, 2, -1, 1, 30)
check("far fewer turns with the scanner", withIt < without * 0.6, withIt .. " turns, " .. without .. " without")
check("chunk controller still on, pickaxe back", EQ.left == "advancedperipherals:chunk_controller" and EQ.right == "minecraft:diamond_pickaxe")
local _, top = contents(chestAt(0, 1, 0))
check("scanner back in the start chest", (top[SCANNER] or 0) == 1)
check("back at the start", atStart())

-- 11c. a field of small deposits off the left wall, all in one scan:
--      it goes from one to the next where that's shorter than going back
--      to the tunnel in between, and picked-up items join their stacks
setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 4 }, { name = "minecraft:coal", count = 64 } })
local FIELD = { { -4, 1, 6 }, { -5, 1, 8 }, { -4, 0, 10 }, { -6, 2, 11 }, { -5, 1, 13 }, { -3, 2, 14 }, { -6, 0, 15 } }
for _, o in ipairs(FIELD) do set(o[1], o[2], o[3], ore("minecraft:iron_ore")) end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { right = "minecraft:diamond_pickaxe" }   -- (no chunk controller here: the scanner swaps onto the free side)
FUEL, DRY, SCANS = 2000, 0, 0
local entries = 0
ONMOVE = function(x, y, z, nx, ny, nz)
    if x < 0 and nx >= 0 and nz >= 1 then entries = entries + 1 end
end
run("3", "3", "16")
ONMOVE = nil
local all = true
for _, o in ipairs(FIELD) do all = all and oreGone(o[1], o[2], o[3]) end
check("mined every deposit in the field", all)
check("went back into the tunnel from the field at most twice", entries <= 2, entries .. " times")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 16) == 0, leftIn(0, 2, 0, 2, 1, 16) .. " blocks left")
checkFloor(0, 2, -1, 1, 16)
check("back at the start", atStart())

-- 11m. what a scan sees goes in the map (T.map): the walls it looked at,
--      the air inside the tunnel, nothing out beyond its reach; the map
--      is on the disk, so it's there after a restart too, and a second
--      run from the same start adds to it.  With mine.map off, nothing is kept
local function mapAfterRestart()
    turtle._ccnixWorld = nil                       -- (as a new start of the computer does)
    turtle._ccnixWrap.listeners = {}
    package.loaded.turtlelib, package.loaded["tl.world"] = nil, nil
    return require("turtlelib")
end
local function mapHas(lib, x, y, z, name)
    local got = lib.map.get(x, y, z)
    return got == name, tostring(got)
end
setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 4 }, { name = "minecraft:coal", count = 64 } })
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, SCANS = 2000, 0, 0
run("3", "3", "12")
local tlib = require("turtlelib")
local rockOk, rockGot, rockCells = true, "", 0
for _, c in ipairs({ { -1, 1, 5 }, { 3, 1, 5 }, { 1, 3, 4 }, { 1, -1, 6 }, { -3, 0, 9 }, { 4, 2, 8 } }) do
    local want = get(c[1], c[2], c[3])
    if want then
        rockCells = rockCells + 1
        local ok, got = mapHas(tlib, c[1], c[2], c[3], want.name)
        rockOk = rockOk and ok
        if not ok then rockGot = rockGot .. string.format(" (%d,%d,%d) %s not %s;", c[1], c[2], c[3], got, want.name) end
    end
end
check("the walls the scans looked at are in the map by name", rockCells >= 4 and rockOk, rockCells .. " cells" .. rockGot)
check("the tunnel's own cells are air in the map", tlib.map.get(1, 1, 5) == "minecraft:air" and tlib.map.get(0, 0, 2) == "minecraft:air",
    tostring(tlib.map.get(1, 1, 5)))
check("a cell past the scans' reach isn't in the map", tlib.map.get(1, 1, 40) == nil and tlib.map.get(30, 1, 5) == nil)
local mapFiles = 0
for path in pairs(Mine.files) do if path:find("%.map/") then mapFiles = mapFiles + 1 end end
check("the map is on the disk", mapFiles >= 2, mapFiles .. " files")
tlib = mapAfterRestart()
check("...and read back after a restart", tlib.map.get(-1, 1, 5) == get(-1, 1, 5).name and tlib.map.get(1, 1, 5) == "minecraft:air",
    tostring(tlib.map.get(-1, 1, 5)))
local cellsBefore = tlib.map.stats().cubes
set(-3, 1, 30, ore("minecraft:iron_ore"))
local farZ                                       -- a wall block in the new part, 3 out on the right
for z = 25, 35 do if farZ == nil and get(3, 1, z) then farZ = z end end
run("3", "3", "36", "--new")
tlib = require("turtlelib")
check("a second run adds to the map: the far part is in it, the first part still is",
    farZ and tlib.map.get(3, 1, farZ) == get(3, 1, farZ).name and tlib.map.get(-1, 1, 5) == get(-1, 1, 5).name and tlib.map.stats().cubes > cellsBefore,
    tostring(farZ and tlib.map.get(3, 1, farZ)) .. ", " .. tlib.map.stats().cubes .. " cubes against " .. cellsBefore)

setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 4 }, { name = "minecraft:coal", count = 64 } })
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, SCANS = 2000, 0, 0
local defaults, chosen = {}, { ["mine.map"] = false }
settings = { define = function(name, o) defaults[name] = o.default end,
             get = function(name) if chosen[name] ~= nil then return chosen[name] end return defaults[name] end,
             set = function() end, save = function() end }
run("3", "3", "12")
settings = nil
local files = 0
for path in pairs(Mine.files) do if path:find("%.map/") then files = files + 1 end end
local names = {}; for path in pairs(Mine.files) do if path:find("%.map/") then names[#names + 1] = path end end
check("mine.map off: nothing is kept in the map", files == 0, files .. " files " .. table.concat(names, ","))

-- 11e. torches knocked off after they're placed: a scan's fetch going
--      through a niche lit before the scan (gold 4 out level with the
--      z=43 niche, row 1), and a vein through the
--      block the z=43 torch hangs on (with and without a scanner; without,
--      it's found from a lane dug after the torch).  Each torch is put
--      back, and no floor block is left dark
local THROUGH = { { -4, 1, 43, "minecraft:gold_ore" } }
local UNDER = { { -1, 2, 43, "minecraft:iron_ore" }, { -2, 2, 43, "minecraft:iron_ore" },
                { -2, 1, 43, "minecraft:iron_ore" } }
for _, case in ipairs({ { "a fetch through a lit niche", true, THROUGH, "TORCHES_DUG" },
                        { "a vein under a torch, with a scanner", true, UNDER, "TORCHES_DROPPED" },
                        { "a vein under a torch, no scanner", false, UNDER, "TORCHES_DROPPED" } }) do
    setup(stock(4, 64, 64))
    if case[2] then table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 }) end
    for _, o in ipairs(case[3]) do set(o[1], o[2], o[3], ore(o[4])) end
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, SCANS, TORCHES_DUG, TORCHES_DROPPED = 2000, 0, 0, 0, 0
    run("3", "3", "60")
    local gone = 0
    for _, o in ipairs(case[3]) do if not isOreBlock(get(o[1], o[2], o[3])) then gone = gone + 1 end end
    check(case[1] .. ": the torch was knocked off, and put back", _G[case[4]] == 1
        and Mine.isTorch(get(-1, 1, 43)) and logHas("1 put back"),
        "dug " .. TORCHES_DUG .. ", dropped " .. TORCHES_DROPPED .. ", z=43: " .. tostring((get(-1, 1, 43) or {}).name))
    check(case[1] .. ": the ore mined", gone == #case[3], gone .. " of " .. #case[3])
    checkLight(0, 2, -1, 1, 60); checkFloor(0, 2, -1, 1, 60)
    check("back at the start", atStart())
end

-- 11d. water: the tunnel runs through an underground lake (its own
--      blocks water sources, with more round them) and then under a lake
--      above its ceiling.  Water flows back into what it digs, so it
--      fills the sources and seals what feeds them, and leaves a dry
--      tunnel that no water gets into, without going round in circles.
--      With a scanner, the water in what it dug doesn't make it think its
--      heading is off; with a little fuel in the tank and coal in the
--      chest, the coal it carries keeps it from going home to refuel
setup(stock(4, 64))
table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 })
for x = -3, 5 do for y = -2, 4 do for z = 8, 13 do set(x, y, z, { name = "minecraft:water", level = 0 }) end end end
for x = -2, 4 do for y = 3, 5 do for z = 18, 23 do set(x, y, z, { name = "minecraft:water", level = 0 }) end end end
for x = -3, 5 do for z = 7, 24 do set(x, 6, z, { name = "minecraft:stone" }) end end
for _, it in ipairs({ { name = "minecraft:cobblestone", count = 64 }, { name = "minecraft:cobblestone", count = 64 } }) do
    table.insert(chestAt(0, -1, 0), it)                 -- bulk to seal with
end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, PLACED, SCANS = 300, 0, 0, 0
WATERY = true
run("3", "3", "30")
WATERY = false
check("scanned, and never thought its heading was off", SCANS > 0 and not logHas("heading looks off"), SCANS .. " scans")
check("no trips home to refuel (it carries coal)", not logHas("Low on fuel"))
local wetIn, wetOpen = 0, 0
for x = -4, 6 do for y = -3, 6 do for z = 1, 31 do
    local b = get(x, y, z)
    if isWater(b) then
        if x >= 0 and x <= 2 and y >= 0 and y <= 2 then wetIn = wetIn + 1 end
        for _, d in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }) do
            if not get(x + d[1], y + d[2], z + d[3]) then wetOpen = wetOpen + 1 end
        end
    end
end end end
check("no water left in the tunnel", wetIn == 0, wetIn .. " blocks")
check("no water touching open space (sealed off)", wetOpen == 0, wetOpen .. " open faces")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 30) == 0, leftIn(0, 2, 0, 2, 1, 30) .. " blocks left")
checkFloor(0, 2, -1, 1, 30)
check("didn't go round in circles placing blocks", PLACED < 400, PLACED .. " blocks placed")
check("finished", logHas("^Done"))
check("back at the start", atStart())

-- 11e. a scan whose forward is really the turtle's right (as if its
--      heading were off): it says so and stops trusting scans
setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 4 }, { name = "minecraft:coal", count = 64 } })
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, SCANS = 2000, 0, 0
SCAN_TURN = 1
run("3", "3", "30")
SCAN_TURN = 0
check("a scan turned from its heading: said so, and skipped it", logHas("heading looks off"))
check("still dug the tunnel, by hand", leftIn(0, 2, 0, 2, 1, 30) == 0)
check("back at the start", atStart())

-- 11f. tunnelling past water in the walls (an aquifer right of it, at
--      every height) with torches: it never opens a block that touches
--      the water without standing in it, so water hardly gets in, and no
--      torch is washed away; with and without a scanner
local function wetWalls(withScanner)
    setup(stock(4, 64, 64))
    if withScanner then table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 }) end
    table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
    for x = 3, 6 do for y = -1, 3 do for z = 6, 30 do set(x, y, z, { name = "minecraft:water", level = 0 }) end end end
    for x = -1, 7 do for z = 5, 31 do set(x, 4, z, { name = "minecraft:stone" }); set(x, -2, z, { name = "minecraft:stone" }) end end
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, PLACED, SCANS, WASHED, INGRESS = 3000, 0, 0, 0, 0, 0
    WATERY, BOX = true, { 0, 2, 0, 2 }
    run("3", "3", "36")
    WATERY, BOX = false, nil
    local wetIn = 0
    for x = 0, 2 do for y = 0, 2 do for z = 1, 36 do if isWater(get(x, y, z)) then wetIn = wetIn + 1 end end end end
    local torches = 0
    for x = -1, 3 do for z = 1, 36 do if Mine.isTorch(get(x, 1, z)) then torches = torches + 1 end end end
    check("no water got into the tunnel past the block being dug", INGRESS <= 3,
        INGRESS .. " times water flowed into an open tunnel block")
    check("no torch washed away", WASHED == 0 and torches >= 2, WASHED .. " washed away, " .. torches .. " up")
    check("no water left in the tunnel", wetIn == 0, wetIn .. " blocks")
    check("tunnel clear", leftIn(0, 2, 0, 2, 1, 36) == 0, leftIn(0, 2, 0, 2, 1, 36) .. " blocks left")
    check("back at the start", atStart())
end
wetWalls(false)
wetWalls(true)

-- 11g. glow lichen in the walls and ceiling, waterlogged, with water
--      behind it: it looks like a block, but it's a water source.  The
--      turtle replaces it with a bulk block (dry lichen too, as it isn't
--      solid), so no water gets in; with and without a scanner
local function lichenWorld(withScanner)
    setup(stock(4, 64, 64))
    if withScanner then table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 }) end
    table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
    local LICHEN = { name = "minecraft:glow_lichen", waterlogged = true }
    set(3, 1, 10, LICHEN); set(4, 1, 10, { name = "minecraft:water", level = 0 })
    set(4, 0, 10, { name = "minecraft:water", level = 0 }); set(4, 2, 10, { name = "minecraft:water", level = 0 })
    set(-1, 0, 16, { name = "minecraft:glow_lichen", waterlogged = true })     -- in the left wall at floor level
    set(1, 3, 22, { name = "minecraft:glow_lichen", waterlogged = true })      -- in the ceiling, water above
    set(1, 4, 22, { name = "minecraft:water", level = 0 }); set(1, 5, 22, { name = "minecraft:water", level = 0 })
    set(3, 0, 26, { name = "minecraft:glow_lichen" })                          -- dry, in the right wall
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, WASHED, INGRESS, SCANS = 3000, 0, 0, 0, 0
    WATERY, BOX = true, { 0, 2, 0, 2 }
    run("3", "3", "30")
    WATERY, BOX = false, nil
    local wet, lichen = 0, 0
    for x = -2, 4 do for y = -1, 3 do for z = 1, 30 do
        local b = get(x, y, z)
        local touching = (x == -1 or x == 3 or y == -1 or y == 3) and (x >= -1 and x <= 3 and y >= -1 and y <= 3)
        if x >= 0 and x <= 2 and y >= 0 and y <= 2 and isWater(b) then wet = wet + 1 end
        if touching and b and b.name == "minecraft:glow_lichen" then lichen = lichen + 1 end
    end end end
    check("no lichen left in the walls, floor or ceiling", lichen == 0, lichen .. " left")
    check("no water got into the tunnel past the block being dug, and none's in it",
        INGRESS <= 3 and wet == 0, INGRESS .. " times water flowed in, " .. wet .. " blocks wet")
    check("no torch washed away", WASHED == 0)
    check("tunnel clear", leftIn(0, 2, 0, 2, 1, 30) == 0, leftIn(0, 2, 0, 2, 1, 30) .. " blocks left")
    check("back at the start", atStart())
end
lichenWorld(false)
lichenWorld(true)

-- 12. low on fuel with a scanner: the only fuel is coal 5 out from the
--     tunnel, which it goes for as soon as a scan finds it, and burns
setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 4 } })
for x = -5, -6, -1 do for y = 0, 1 do set(x, y, 10, ore("minecraft:coal_ore")) end end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, LOWEST, DRY = 250, math.huge, 0
run("3", "3", "40")
check("went for the coal when low", logHas("going for the coal"))
check("mined all 4 coal ore", oreGone(-5, 0, 10) and oreGone(-6, 0, 10) and oreGone(-5, 1, 10) and oreGone(-6, 1, 10))
check("finished the tunnel on it", logHas("^Done"), logHas("Stopped") and "stopped" or "")
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
check("back at the start", atStart())

-- 13. `mine reset` when the saved heading is wrong (a turn the program
--     never recorded): by a wall in a finished part of the tunnel it sees
--     which way it really faces, and gets home
local function dugTunnel()
    setup(stock(4, 64))
    for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do set(x, y, z, nil) end end end
    for _, z in ipairs({ 16, 32 }) do set(-1, 0, z, chest()); set(0, -1, z, chest()) end
    Mine.files = { ["mine.job"] = "3 3 0 16 2 active" }    -- homes at 16 and 32: dug to 32
    Mine.inv = {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY = 500, 0
end
dugTunnel()
P.x, P.y, P.z, P.d = 0, 1, 20, 1                      -- really faces +x ...
Mine.files[".turtlepos"] = "0 1 20 0 flat"                 -- ... saved as facing ahead
local before = leftIn(-3, 5, -3, 5, 1, 41)
run("reset")
check("saw it really faces right, and corrected it", logHas("really faces 1, not 0"))
check("went to the last home (z=32), facing its wall", P.x == 0 and P.y == 0 and P.z == 32 and P.d == 3)
check("dug nothing on the way", leftIn(-3, 5, -3, 5, 1, 41) == before)
-- 13b. the same with --to-start: all the way back to the start
dugTunnel()
P.x, P.y, P.z, P.d = 0, 1, 20, 1
Mine.files[".turtlepos"] = "0 1 20 0 flat"
run("reset", "--to-start")
check("--to-start went to the start", atStart())
-- 13b2. a finished tunnel: plain `mine reset` goes to the start (nothing to resume from the last home)
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 done"
P.x, P.y, P.z, P.d = 0, 1, 20, 1
Mine.files[".turtlepos"] = "0 1 20 1 flat"
run("reset")
check("a finished tunnel: reset went to the start, not the last home", atStart() and logHas("Heading back to the start"))
-- 13c. the last home (2, z=32) flooded: `mine reset --home 1` takes it
--      back a home, and `mine --resume` carries on from there, out to home
--      2 in one go (there already: not built again), going over the
--      flooded segment on the way, drying it out and sealing it (a trip
--      for bulk blocks to home 2, ahead), then on to the end
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 active"
for x = -2, 4 do for y = -1, 4 do for z = 22, 36 do
    if not chestAt(x, y, z) then set(x, y, z, { name = "minecraft:water", level = 0 }) end
end end end
for x = -2, 4 do for z = 21, 37 do set(x, 5, z, { name = "minecraft:stone" }) end end
for _, it in ipairs(stock(2, 64)) do table.insert(chestAt(-1, 0, 32), it) end     -- the supplies, out there
for _ = 1, 3 do table.insert(chestAt(0, -1, 16), { name = "minecraft:cobblestone", count = 64 }) end
P.x, P.y, P.z, P.d = 0, 0, 32, 3
set(0, 0, 32, nil)
Mine.files[".turtlepos"] = "0 0 32 3 flat"
FUEL = 3000
run("reset", "--home", "1")
FUEL = 400                              -- low: the fuel is out in home 2
check("reset --home 1 went back to home 1 (z=16), facing its wall", P.x == 0 and P.y == 0 and P.z == 16 and P.d == 3)
run("reset", "--home", "3")
check("there's no home 3: said so", logHas("no home 3"))
WATERY, PLACED = true, 0
run("--resume")
WATERY = false
check("resumed from home 1, and went on out to home 2 without building it again",
    logHas("Out to home 2") and logHas("Back at home 2") and not logHas("Built home 2"))
local wetIn, wetOpen = 0, 0
for x = -3, 5 do for y = -2, 6 do for z = 1, 41 do
    local b = get(x, y, z)
    if isWater(b) then
        if x >= 0 and x <= 2 and y >= 0 and y <= 2 then wetIn = wetIn + 1 end
        for _, d in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }) do
            if not get(x + d[1], y + d[2], z + d[3]) then wetOpen = wetOpen + 1 end
        end
    end
end end end
check("no water left in the tunnel", wetIn == 0, wetIn .. " blocks")
check("no water touching open space (sealed off)", wetOpen == 0, wetOpen .. " open faces")
check("tunnel dug to the end", leftIn(0, 2, 0, 2, 1, 40) == 0, leftIn(0, 2, 0, 2, 1, 40) .. " blocks left")
check("home 2's chests still there", chestAt(-1, 0, 32) and chestAt(0, -1, 32))
check("room above home 2's valuables chest (dug out of the flood, and dry)",
    not get(-1, 1, 32), tostring((get(-1, 1, 32) or {}).name))
check("low on fuel, with the fuel out in home 2: out to it in one go, no trips home to refuel",
    not logHas("Low on fuel") and not logHas("Fetching fuel"))
check("finished", logHas("^Done"))
check("back at the start", atStart())
-- 13r. resumed from home 1 through dry tunnel, diamonds on board and
--      more supplies in home 1 than it can carry (16 stacks): out to home
--      2 in one go with what fits, the diamonds kept on board (not left in
--      home 1), not shuttling the supplies forward trip after trip
--      (stopped, as if by Ctrl+T, at its first dig past home 2)
dugTunnel()
Mine.files["mine.job"] = "3 3 48 16 2 active"                -- (dug to 40: rock from 41)
for _, it in ipairs(stock(512, 320, 192)) do table.insert(chestAt(-1, 0, 16), it) end
for _, z in ipairs({ 9, 26 }) do set(-1, 1, z, { name = "minecraft:wall_torch", on = "-2,1," .. z }) end
Mine.inv[5] = { name = "minecraft:diamond", count = 3 }
P.x, P.y, P.z, P.d = 0, 0, 16, 3
Mine.files[".turtlepos"] = "0 0 16 3 flat"
FUEL, STOP_AT_DIG = 3000, 1
run("--resume")
STOP_AT_DIG = nil
local _, h1 = contents(chestAt(-1, 0, 16))
check("resumed from home 1: out to home 2 in one go", logHas("Out to home 2") and P.z >= 32, "at z=" .. P.z)
check("... the diamonds kept on board, not left in home 1",
    not h1["minecraft:diamond"] and require("mock").carried(Mine, "minecraft:diamond") == 3,
    tostring(h1["minecraft:diamond"]) .. " in home 1, " .. require("mock").carried(Mine, "minecraft:diamond") .. " on board")
check("... what fits taken along in one go, not shuttled trip after trip", Mine.moves < 40, Mine.moves .. " moves")

-- 13s. `mine where`: from the saved job and position, the last home it
--      passed (or the one it's at) and the next (nothing moves)
setup(stock(4, 64))
Mine.files = { ["mine.job"] = "3 3 0 64 59 active", [".turtlepos"] = "1 0 2950 0 flat" }
Mine.inv = {}
P.x, P.y, P.z, P.d = 1, 0, 2950, 0
run("where")
check("mine where: the last home it passed, 46, and the next, 47", logHas("Last home: 46 %(z=2944%), 6 blocks back")
    and logHas("Next home: 47 %(z=3008%)") and logHas("59 built %(the furthest at z=3776")
    and logHas("mine reset %-%-home 46") and Mine.moves == 0)
check("... between homes: `mine reset`, then `mine --resume` (--resume wants it at a home)",
    logHas("`mine reset`, then `mine %-%-resume`, carries on"))
Mine.files[".turtlepos"] = "0 0 2944 3 flat"
run("where")
check("... at home 46, where `mine --resume` alone carries on", logHas("At home 46 %(z=2944%)")
    and logHas("%(`mine %-%-resume` carries on%)") and not logHas("then `mine %-%-resume`"))
Mine.files[".turtlepos"] = "1 2 3800 0 flat"
run("where")
check("... past the furthest home", logHas("Last home: 59 %(z=3776%), 24 blocks back, the furthest built"))

-- 13d. resumed at home 1 with water standing in the tunnel behind it
--      (flood water spreads back along the floor) and a scanner on board:
--      scans show the water where it dug, which is no sign its heading's off
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 active"
for x = 0, 2 do for y = 0, 2 do for z = 10, 16 do
    if not (x == 0 and y == 0 and z == 16) then set(x, y, z, { name = "minecraft:water", level = 0 }) end
end end end
for _, it in ipairs(stock(2, 64)) do table.insert(chestAt(-1, 0, 16), it) end
P.x, P.y, P.z, P.d = 0, 0, 16, 3
Mine.files[".turtlepos"] = "0 0 16 3 flat"
Mine.inv = { { name = SCANNER, count = 1 } }
FUEL, SCANS = 3000, 0
run("--resume")
check("scanned, and the water behind didn't make it think its heading was off",
    SCANS > 0 and not logHas("heading looks off"), SCANS .. " scans")
check("finished", logHas("^Done"))
-- 13e. a source in the right wall at floor level near home 2, its water
--      spread along the tunnel floor: walking out to home 2 (resumed from
--      the start) it follows the flow back to where it comes in and seals it
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 active"
for _, it in ipairs(stock(2, 64)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
set(3, 0, 26, { name = "minecraft:water", level = 0 })
WATERY = true
flow(3, 0, 26)
settleWater()
local spread = 0
for x = 0, 2 do for z = 1, 40 do if isWater(get(x, 0, z)) then spread = spread + 1 end end end
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL = 3000
run("--resume")
WATERY = false
local left = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then left = left + 1 end end end end
check("followed the flow to the wall and sealed it: no water in the tunnel",
    spread > 5 and left == 0 and not isWater(get(3, 0, 26)), spread .. " floor blocks wet before, " .. left .. " after")
check("finished", logHas("^Done"))

-- 13k. resumed from the start, out to home 2 through a lit tunnel: the
--      torch at z=26 is gone (its niche empty), and water pours in through
--      a hole in the ceiling at the far side (x=2, z=22), out of sight of
--      the home's lane, flooding the tunnel (the torch at z=9, a row up,
--      stays).  On the way out it follows the water up to the hole and seals
--      it, and once the water's gone puts both torches back
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 active"
for _, it in ipairs(stock(2, 64, 16)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
set(-1, 1, 9, { name = "minecraft:wall_torch", on = "-2,1,9" }); set(-1, 1, 26, nil)
set(2, 3, 22, { name = "minecraft:water", level = 0 })
WATERY = true
flow(2, 3, 22)
settleWater()
local wetBefore = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then wetBefore = wetBefore + 1 end end end end
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL = 3000
run("--resume")
WATERY = false
local wetAfter = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then wetAfter = wetAfter + 1 end end end end
check("said it's walking out along the middle of the floor", logHas("along the middle of the floor, stopping only where water gets in"))
check("both torches back, once the water was sealed off",
    Mine.isTorch(get(-1, 1, 26)) and Mine.isTorch(get(-1, 1, 9)))
checkLight(0, 2, -1, 1, 40)
check("followed the water to the hole in the ceiling and sealed it",
    wetBefore > 5 and wetAfter == 0 and not isWater(get(2, 3, 22)), wetBefore .. " tunnel blocks wet before, " .. wetAfter .. " after")
check("finished", logHas("^Done"))
check("back at the start", atStart())

-- 13l. the same walk out through a dry tunnel whose torches are all up
--      (hung in their niches: wall torches, as the game names them): it
--      leaves them be, digging none; and cobblestone in home 1's
--      valuables chest goes down into its bulk chest as it passes (stopped,
--      as if by Ctrl+T, at its first dig: past home 2, before the walk back,
--      which would move it too)
dugTunnel()
Mine.files["mine.job"] = "3 3 48 16 2 active"                -- (dug to 40: rock from 41)
for _, it in ipairs(stock(2, 64, 16)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
for _, z in ipairs({ 9, 26 }) do set(-1, 1, z, { name = "minecraft:wall_torch", on = "-2,1," .. z }) end
table.insert(chestAt(-1, 0, 16), { name = "minecraft:cobblestone", count = 20 })
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL, TORCHES_DUG, STOP_AT_DIG = 3000, 0, 1
run("--resume")
STOP_AT_DIG = nil
check("stopped past home 2, at the first block of new tunnel", P.z > 32, "at z=" .. P.z)
check("left the torches that were up alone: none dug", (TORCHES_DUG or 0) == 0
    and Mine.isTorch(get(-1, 1, 9)) and Mine.isTorch(get(-1, 1, 26)), tostring(TORCHES_DUG) .. " dug")
local _, h1val = contents(chestAt(-1, 0, 16))
local _, h1bulk = contents(chestAt(0, -1, 16))
check("home 1's cobblestone moved down into its bulk chest on the way out",
    not h1val["minecraft:cobblestone"] and (h1bulk["minecraft:cobblestone"] or 0) >= 20,
    (h1val["minecraft:cobblestone"] or 0) .. " in the valuables chest, " .. (h1bulk["minecraft:cobblestone"] or 0) .. " below")

-- 13n. the walk out with a pool of water sources standing in home 2's
--      segment, just past home 1 (z=17..19), its water flowing back into
--      the segment before: going over that one it doesn't chase the water
--      into the next or walk its own again and again (the next segment's
--      going-over sees to it, straight after), and the tunnel ends up dry
dugTunnel()
Mine.files["mine.job"] = "3 3 32 16 2 active"
for _, it in ipairs(stock(2, 64, 16)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
table.insert(chestAt(0, -1, 16), { name = "minecraft:cobblestone", count = 64 })
for _, z in ipairs({ 9, 26 }) do set(-1, 1, z, { name = "minecraft:wall_torch", on = "-2,1," .. z }) end
for x = 0, 2 do for z = 17, 19 do set(x, 0, z, { name = "minecraft:water", level = 0 }) end end
WATERY = true
flow(1, 0, 18)
settleWater()
local function wetIn()
    local n = 0
    for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then n = n + 1 end end end end
    return n
end
local poolWet = wetIn()
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL = 3000
run("--resume")
WATERY = false
check("water from the next segment: the tunnel dry after the walk out", poolWet > 20 and wetIn() == 0,
    poolWet .. " wet before, " .. wetIn() .. " after")
check("... without going over the segment before again and again (a dry walk out and back: 64 moves;"
    .. " the middle, then the lit wall's lane where it met water)",
    Mine.workMoves() < 250, Mine.workMoves() .. " moves")
check("finished", logHas("^Done"))

-- 13w. the walk out through a dry 10x10 tunnel (dug to 40, homes at 16
--      and 32; no torches on board, so none dug for): one straight walk
--      along the middle of the floor a segment, not along every third
--      column's floor (by the lit walls: four lanes a segment, 198 moves);
--      stopped at its first dig, past the end of what's dug
dugTunnel()
for x = 0, 9 do for y = 0, 9 do for z = 1, 40 do
    if not chestAt(x, y, z) then set(x, y, z, nil) end
end end end
Mine.files["mine.job"] = "10 10 48 16 2 active"
for _, it in ipairs(stock(2, 64)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL, STOP_AT_DIG = 3000, 1
run("--resume")
STOP_AT_DIG = nil
check("10x10: stopped at the end of what's dug, at its first dig", P.z >= 40, "at z=" .. P.z)
check("10x10: out to home 2 in one straight walk a segment along the middle", Mine.workMoves() < 80,
    Mine.workMoves() .. " moves")

-- 13o. the walk out, its torch at z=26 gone, with water getting in through
--      the far wall beside that spot at two places (x=3, z=25 and 28),
--      so sealing one leaves water flowing from the other: standing there
--      the turtle keeps the water out of its own block, but it would flow
--      in once it moves on, and into the niche: no torch is put there
--      while water's beside it (none washed away), and once the water's
--      seen to, the torch goes back
dugTunnel()
Mine.files["mine.job"] = "3 3 32 16 2 active"
for _, it in ipairs(stock(2, 64, 16)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
table.insert(chestAt(0, -1, 16), { name = "minecraft:cobblestone", count = 64 })
set(-1, 1, 9, { name = "minecraft:wall_torch", on = "-2,1,9" })
set(3, 0, 25, { name = "minecraft:water", level = 0 }); set(3, 0, 28, { name = "minecraft:water", level = 0 })
WATERY, WASHED = true, 0
flow(3, 0, 25); flow(3, 0, 28)
settleWater()
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL = 3000
run("--resume")
WATERY = false
check("water beside a torch spot: no torch put where the water washed it away", (WASHED or 0) == 0,
    tostring(WASHED) .. " washed")
check("... and the torch there once the water was seen to", Mine.isTorch(get(-1, 1, 26)),
    tostring((get(-1, 1, 26) or {}).name))
check("finished", logHas("^Done"))

-- 13p. the walk out over a crevasse an older run bridged one block wide
--      (a cobblestone floor under the wall column, z=20..25, open under
--      the other two), carrying no bulk blocks from the start (its bottom
--      chest empty) but with some in home 1's bulk chest.  Dry, the patch
--      is left be (an older run's patches are everywhere: going across
--      for each costs more than it's worth); with water getting in beside
--      it (through the far wall at z=22), it takes bulk blocks from home
--      1 as it passes, and fills the floor under the other columns there
local function bridged(water)
    dugTunnel()
    Mine.files["mine.job"] = "3 3 32 16 2 active"
    for _, it in ipairs(stock(2, 64, 16)) do table.insert(chestAt(0, 1, 0), it) end
    table.insert(chestAt(0, -1, 16), { name = "minecraft:cobblestone", count = 64 })
    for _, z in ipairs({ 9, 26 }) do set(-1, 1, z, { name = "minecraft:wall_torch", on = "-2,1," .. z }) end
    for z = 20, 25 do
        set(0, -1, z, { name = "minecraft:cobblestone" })
        for x = 1, 2 do for y = -4, -1 do set(x, y, z, nil) end end
    end
    WATERY = water
    if water then
        -- (in the near wall: water from the far one drains into the pit under
        -- columns 1-2 and never crosses the floor lane, so it isn't seen,
        -- as the dry pit isn't)
        set(-1, 1, 22, { name = "minecraft:water", level = 0 })
        flow(-1, 1, 22)
        settleWater()
    end
    startAt()
    Mine.files[".turtlepos"] = "0 0 0 0 flat"
    FUEL = 3000
    run("--resume")
    WATERY = false
end
bridged(false)
check("a dry patch under the floor lane: left be, no going across (a dry walk out and back: 64 moves)",
    Mine.workMoves() <= 70, Mine.workMoves() .. " moves")
bridged(true)
checkFloor(0, 2, -1, 1, 32)
check("... with water beside it: the floor beside it filled, from bulk blocks taken at home 1 on the way",
    logHas("Back at home 2") and not logHas("Left %d+ floor holes"))
check("finished", logHas("^Done"))

-- 13q. the walk out along 64-block segments, water getting in through the
--      far wall (x=3) in three blocks at z=96..97: it dries it, going back
--      over just where it found water rather than the whole segment again
setup(stock(4, 64))
for x = 0, 2 do for y = 0, 2 do for z = 1, 128 do set(x, y, z, nil) end end end
for _, z in ipairs({ 64, 128 }) do set(-1, 0, z, chest()); set(0, -1, z, chest()) end
Mine.files = { ["mine.job"] = "3 3 128 64 2 active" }
Mine.inv = {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
for _, it in ipairs(stock(2, 64, 16)) do table.insert(chestAt(0, 1, 0), it) end
table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
table.insert(chestAt(0, -1, 64), { name = "minecraft:cobblestone", count = 64 })
for _, z in ipairs({ 9, 26, 43, 60, 77, 94, 111 }) do set(-1, 1, z, { name = "minecraft:wall_torch", on = "-2,1," .. z }) end
WATERY = true
for _, p in ipairs({ { 3, 0, 96 }, { 3, 1, 96 }, { 3, 0, 97 } }) do set(p[1], p[2], p[3], { name = "minecraft:water", level = 0 }) end
for _, p in ipairs({ { 3, 0, 96 }, { 3, 1, 96 }, { 3, 0, 97 } }) do flow(p[1], p[2], p[3]) end
settleWater()
local farWet = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 128 do if isWater(get(x, y, z)) then farWet = farWet + 1 end end end end
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL = 8000
run("--resume")
WATERY = false
local farAfter = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 128 do if isWater(get(x, y, z)) then farAfter = farAfter + 1 end end end end
check("water through the far wall of a 64-block segment: dried", farWet > 20 and farAfter == 0,
    farWet .. " wet before, " .. farAfter .. " after")
check("... going back over just where it was (the whole segment again each time: 1338 moves)", Mine.workMoves() < 1300,
    Mine.workMoves() .. " moves")

-- 13g. dug already, with waterlogged glow lichen in the right wall at
--      floor level near z=24, its water spread along the floor: `mine
--      reset --home 1` and `mine --resume` go over the segment, follow
--      the water to the lichen and replace it, without going back and
--      forth over it
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 active"
for _, it in ipairs(stock(2, 64)) do table.insert(chestAt(-1, 0, 32), it) end
for _ = 1, 2 do table.insert(chestAt(0, -1, 16), { name = "minecraft:cobblestone", count = 64 }) end
set(3, 0, 24, { name = "minecraft:glow_lichen", waterlogged = true })
WATERY = true
flow(3, 0, 24)
settleWater()
P.x, P.y, P.z, P.d = 0, 0, 32, 3
Mine.files[".turtlepos"] = "0 0 32 3 flat"
FUEL = 3000
run("reset", "--home", "1")
run("--resume")
WATERY = false
local wetLeft = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then wetLeft = wetLeft + 1 end end end end
check("followed the water to the lichen and replaced it", wetLeft == 0 and (get(3, 0, 24) or {}).name ~= "minecraft:glow_lichen",
    wetLeft .. " tunnel blocks wet")
LICHEN_MOVES, LICHEN_TURNS = Mine.moves, Mine.turns
check("finished", logHas("^Done"))

-- 13h. dug already, with waterlogged lichen in the ceiling at the far end
--      of the segment (z=31), its water falling and spreading back along
--      the floor: going over the segment it wades through the water and
--      follows it to the lichen, rather than stepping back and forth
dugTunnel()
Mine.files["mine.job"] = "3 3 40 16 2 active"
for _, it in ipairs(stock(2, 64)) do table.insert(chestAt(-1, 0, 32), it) end
for _ = 1, 2 do table.insert(chestAt(0, -1, 16), { name = "minecraft:cobblestone", count = 64 }) end
set(1, 3, 31, { name = "minecraft:glow_lichen", waterlogged = true })
WATERY = true
flow(1, 3, 31)
settleWater()
local spreadH = 0
for x = 0, 2 do for z = 1, 40 do if isWater(get(x, 0, z)) then spreadH = spreadH + 1 end end end
P.x, P.y, P.z, P.d = 0, 0, 32, 3
Mine.files[".turtlepos"] = "0 0 32 3 flat"
FUEL = 3000
run("reset", "--home", "1")
run("--resume")
WATERY = false
local wetH = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then wetH = wetH + 1 end end end end
check("followed the water to the lichen in the ceiling and replaced it",
    spreadH > 5 and wetH == 0 and (get(1, 3, 31) or {}).name ~= "minecraft:glow_lichen",
    spreadH .. " floor blocks wet before, " .. wetH .. " after")
check("finished", logHas("^Done"))

-- 13f. stopped (Ctrl+T) partway through a segment; then a hole opens in
--      the ceiling over what's dug, with water above, which pours in and
--      spreads (washing torches away).  `mine reset` and `mine --resume`:
--      it carries on from where it stopped (from its log of the segment,
--      not going over the lanes it finished), and on the way along the
--      bottom of what it dug it follows the water up to the hole and
--      seals it, and puts the torches back
local function holeWorld()
    setup(stock(4, 64, 64))
    for _ = 1, 3 do table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 }) end
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY = 3000, 0
end
holeWorld()
run("3", "3", "40")
local fullTurns = Mine.turns
-- stopped and resumed with no water about: about the turns of the whole
-- tunnel between the two runs (it doesn't go over the finished lanes again)
holeWorld()
STOP_AT_DIG = 200
run("3", "3", "40")
STOP_AT_DIG = nil
local firstTurns = Mine.turns
run("reset")
run("--resume")
check("stopped and resumed: about the turns of the whole tunnel, not more",
    firstTurns + Mine.turns < fullTurns * 1.25, firstTurns .. " + " .. Mine.turns .. " turns, " .. fullTurns .. " in one go")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 40) == 0, leftIn(0, 2, 0, 2, 1, 40) .. " blocks left")
holeWorld()
STOP_AT_DIG = 200
-- (a column at a time, so the ceiling is open by the 200th dig; the resume keeps the order the segment began in)
withSettings({ ["mine.bottomUp"] = false }, function() run("3", "3", "40") end)
STOP_AT_DIG = nil
check("the segment's progress keeps its order (a column at a time)", (Mine.files["mine.seg"] or ""):find(" cols$") ~= nil,
    tostring(Mine.files["mine.seg"]))
for x = -1, 3 do for z = 5, 11 do set(x, 4, z, { name = "minecraft:stone" }) end end
set(1, 3, 8, { name = "minecraft:water", level = 0 })   -- the hole, water standing in it
set(1, 4, 8, { name = "minecraft:water", level = 0 })
WATERY, WASHED = true, 0
flow(1, 3, 8)
settleWater()
local wetBefore = 0
for x = 0, 2 do for z = 1, 40 do if isWater(get(x, 0, z)) then wetBefore = wetBefore + 1 end end end
run("reset")
WASHED = 0
run("--resume")
WATERY = false
local wetAfter = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then wetAfter = wetAfter + 1 end end end end
check("carried on from its log of the segment", logHas("Carrying on with lane"))
check("...in the order it began in, with rows first the default now: nothing left undug", leftIn(0, 2, 0, 2, 1, 40) == 0,
    leftIn(0, 2, 0, 2, 1, 40) .. " blocks left")
check("found the water from the ceiling, followed it up and sealed the hole",
    wetBefore > 3 and wetAfter == 0 and not isWater(get(1, 3, 8)),
    wetBefore .. " floor blocks wet before, " .. wetAfter .. " tunnel blocks after")
local torches = 0
for x = -1, 3 do for z = 1, 40 do if Mine.isTorch(get(x, 1, z)) then torches = torches + 1 end end end
check("no torch washed away after the resume, and they're all up", WASHED == 0 and torches >= 2,
    WASHED .. " washed away, " .. torches .. " up")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 40) == 0, leftIn(0, 2, 0, 2, 1, 40) .. " blocks left")
check("back at the start", atStart())

-- 13i. stopped before the middle column's bottom lane is done (lane 4 of
--      8), then lichen in the left wall at floor level leaks into the
--      finished left column: the resume goes over that column's floor
--      instead (the middle one's isn't dug yet), finds the water, and
--      seals the lichen
holeWorld()
STOP_AT_DIG = 200
run("3", "3", "40")
STOP_AT_DIG = nil
set(-1, 0, 10, { name = "minecraft:glow_lichen", waterlogged = true })
WATERY = true
flow(-1, 0, 10)
settleWater()
run("reset")
run("--resume")
WATERY = false
local wetI = 0
for x = 0, 2 do for y = 0, 2 do for z = 1, 40 do if isWater(get(x, y, z)) then wetI = wetI + 1 end end end end
check("went over the finished left column's floor, found the leak and sealed it",
    logHas("Carrying on with lane 4") and wetI == 0 and (get(-1, 0, 10) or {}).name ~= "minecraft:glow_lichen",
    wetI .. " tunnel blocks wet")

-- 13m. stopped partway through a segment by an older mine.lua, whose
--      progress file names a lane of another plan (no lane count in it):
--      the resume goes over the segment from its first lane instead, and
--      digs all of it
holeWorld()
STOP_AT_DIG = 200
run("3", "3", "40")
STOP_AT_DIG = nil
Mine.files["mine.seg"] = (Mine.files["mine.seg"] or ""):match("^(%d+ %d+ %-?%d+)")
run("reset")
run("--resume")
check("an older progress file (no lane count): the segment again from its first lane, all dug",
    logHas("planned differently") and not logHas("Carrying on with lane") and leftIn(0, 2, 0, 2, 1, 40) == 0,
    leftIn(0, 2, 0, 2, 1, 40) .. " blocks left")
check("back at the start", atStart())

-- 13j. resuming from the start of a long tunnel (6 homes 64 apart, all
--      dug): the walk out to home 6 and back takes more than a segment's
--      fuel, so the tank is filled from the start's chest for it rather
--      than giving up; the fuel stocks left in homes 1-5 are untouched
setup(stock(2, 64))
for x = 0, 2 do for y = 0, 2 do for z = 1, 384 do set(x, y, z, nil) end end end
for k = 1, 6 do
    set(-1, 0, k * 64, chest({ { name = "minecraft:coal", count = 8 } }))
    set(0, -1, k * 64, chest())
end
Mine.files = { ["mine.job"] = "3 3 384 64 6 active" }
Mine.inv = {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
startAt()
Mine.files[".turtlepos"] = "0 0 0 0 flat"
FUEL, DRY = 500, 0
run("--resume")
check("filled up at the start and walked out to home 6 instead of giving up",
    logHas("Back at home 6") and not logHas("Not enough fuel"))
local stocks = 0
for k = 1, 5 do stocks = stocks + (select(2, contents(chestAt(-1, 0, k * 64)))["minecraft:coal"] or 0) end
check("the fuel stocks in homes 1-5 are still there", stocks == 40, stocks .. " coal")
check("finished and back at the start", logHas("^Done") and atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 14. in the middle of a 3-wide tunnel every way is open, so it can't
--     tell: it goes by the (wrong) saved heading, but stops, finding no
--     home chests where it ends up (or digging through far more rock than
--     the way back could take)
dugTunnel()
P.x, P.y, P.z, P.d = 1, 1, 20, 1
Mine.files[".turtlepos"] = "1 1 20 0 flat"
before = leftIn(-20, 20, -3, 5, 1, 41)
run("reset")
local dug = before - leftIn(-20, 20, -3, 5, 1, 41)
check("stopped, saying its position or heading must be wrong", logHas("position or heading must be wrong"))
check("dug no more than its limit (12)", dug <= 12, dug .. " blocks")

-- 15. through a mineshaft: oak planks and a rail in the tunnel, a rail in
--     the floor, and a chest minecart standing where home 1's wall chest
--     goes (placing a chest at it only right-clicks it).  2 chests, 1
--     torch, 16 oak logs and a crafting table in the start chest: after
--     home 1 it's low on both, so it swaps the table in for the pickaxe
--     and crafts chests, and torches for the segments they start; the
--     wood goes forward, never into the tank
local st = stock(2, 128, 1)
st[#st + 1] = { name = "minecraft:oak_log", count = 16 }
st[#st + 1] = { name = "minecraft:crafting_table", count = 1 }
setup(st); remember()
for z = 5, 8 do set(1, 1, z, { name = "minecraft:oak_planks" }) end
set(1, 0, 12, { name = "minecraft:rail" })
set(2, -1, 14, { name = "minecraft:rail" })
set(-1, 0, 16, nil)
Mine.ENTITIES["-1,0,16"] = { item = "minecraft:chest_minecart",
    inv = { { name = "minecraft:iron_ingot", count = 3 }, { name = "minecraft:rail", count = 5 } } }
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, LOWEST, DRY, SPILLED = 200, 200, 0, 0
run("3", "3", "50", "--spacing", "16")
check("tunnel clear", leftIn(0, 2, 0, 2, 1, 50) == 0, leftIn(0, 2, 0, 2, 1, 50) .. " blocks left")
check("broke the minecart, so home 1's wall chest is a real chest", chestAt(-1, 0, 16) ~= nil
    and not Mine.ENTITIES["-1,0,16"])
checkHomes(16, 3)
tn = checkStart()
check("the chest minecart, what it held and the rails brought back",
    (tn["minecraft:chest_minecart"] or 0) == 1 and (tn["minecraft:iron_ingot"] or 0) == 3
        and (tn["minecraft:rail"] or 0) == 7,
    (tn["minecraft:chest_minecart"] or 0) .. " minecart, " .. (tn["minecraft:iron_ingot"] or 0) .. " iron, "
        .. (tn["minecraft:rail"] or 0) .. " rails")
check("crafted chests and torches", (CRAFTED["minecraft:chest"] or 0) >= 4 and (CRAFTED["minecraft:torch"] or 0) >= 2,
    (CRAFTED["minecraft:chest"] or 0) .. " chests, " .. (CRAFTED["minecraft:torch"] or 0) .. " torches")
checkLight(0, 2, -1, 1, 50)
local burnt = {}
for name, n in pairs(BURNT) do
    if not (name == "minecraft:coal" or name == "minecraft:charcoal") then burnt[#burnt + 1] = n .. " " .. name end
end
check("burnt nothing but coal", #burnt == 0, table.concat(burnt, ", "))
local _, last = contents(chestAt(-1, 0, 48))
local _, startTop = contents(chestAt(0, 1, 0))
check("the tunnel finished: the crafting table and the spare wood come back to the start, none left in the last home",
    startTop["minecraft:crafting_table"] == 1 and ((startTop["minecraft:oak_log"] or 0) + (startTop["minecraft:oak_planks"] or 0)) > 0
        and not last["minecraft:crafting_table"] and not last["minecraft:chest"],
    tostring(startTop["minecraft:crafting_table"]) .. " table at the start; last home: " .. (contents(chestAt(-1, 0, 48))))
check("pickaxe back on, chunk controller still on",
    EQ.left == "advancedperipherals:chunk_controller" and EQ.right == "minecraft:diamond_pickaxe")
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
check("nothing spilled", (SPILLED or 0) == 0, tostring(SPILLED or 0))
check("job done", jobState() == "done", tostring(jobState()))

-- 16. wood: with a crafting table and few chests it seeks wood as it does
--     coal: a line of logs out of the left wall is followed to its end,
--     past the reach of an ordinary vein (no scanner), and with a scanner
--     logs that don't touch the tunnel are fetched.  Without a table, or
--     with chests enough for many homes, the logs are left
local function woodWorld(chests, withTable, withScanner)
    local st = stock(chests, 64, 16)
    if withTable then st[#st + 1] = { name = "minecraft:crafting_table", count = 1 } end
    if withScanner then st[#st + 1] = { name = SCANNER, count = 1 } end
    setup(st)
    for x = -1, -7, -1 do set(x, 1, 5, { name = "minecraft:oak_log" }) end   -- 7 out of the left wall
    set(-6, 0, 9, { name = "minecraft:spruce_log" }); set(-6, 1, 9, { name = "minecraft:spruce_log" })  -- 6 out, apart
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, SPILLED, SCANS = 2000, 0, 0, 0
    run("3", "3", "12")
end
local function logsLeft(name, cells)
    local n = 0
    for _, c in ipairs(cells) do if (get(c[1], c[2], c[3]) or {}).name == name then n = n + 1 end end
    return n
end
local LINE = {}
for x = -1, -7, -1 do LINE[#LINE + 1] = { x, 1, 5 } end
local APART = { { -6, 0, 9 }, { -6, 1, 9 } }

woodWorld(4, true, false)
local _, top = contents(chestAt(0, 1, 0))
check("table, 4 chests, no scanner: followed the logs out of the wall to the end, 7 out",
    logsLeft("minecraft:oak_log", LINE) == 0 and (top["minecraft:oak_log"] or 0) >= 7,
    logsLeft("minecraft:oak_log", LINE) .. " left, " .. (top["minecraft:oak_log"] or 0) .. " in the start chest")
check("and without a scanner, nothing it didn't touch", logsLeft("minecraft:spruce_log", APART) == 2)
check("said how much wood it dug", logHas("Dug %d+ blocks of wood"))
check("nothing spilled", (SPILLED or 0) == 0, tostring(SPILLED or 0))

woodWorld(4, true, true)
check("with a scanner: fetched the logs that don't touch the tunnel too",
    logsLeft("minecraft:spruce_log", APART) == 0 and logsLeft("minecraft:oak_log", LINE) == 0,
    logsLeft("minecraft:spruce_log", APART) .. " spruce, " .. logsLeft("minecraft:oak_log", LINE) .. " oak left")

woodWorld(4, false, true)
check("no crafting table: no wood sought, the logs stay",
    logsLeft("minecraft:oak_log", LINE) == 7 and logsLeft("minecraft:spruce_log", APART) == 2)

-- (chests count for the homes' chests, not for the sticks of their torches: with chests enough and no wood it made
-- no torches, and the SampleWorld sim's tunnel was dark from z=1909)
woodWorld(64, true, true)
check("chests enough for many more homes: wood sought only for their torches' sticks (4 logs: 2 planks a home), then "
    .. "no more", logHas("Dug 4 blocks of wood for chests and torches")
        and logsLeft("minecraft:oak_log", LINE) + logsLeft("minecraft:spruce_log", APART) > 0,
    logsLeft("minecraft:oak_log", LINE) .. " oak, " .. logsLeft("minecraft:spruce_log", APART) .. " spruce left")

-- 17. the survey (with a Geo Scanner): the walls aren't looked at while
--     digging, so every column gets as few lanes as cover its rows (a 6x6:
--     12 lanes, rows 1 and 4, not 24); once dug, it's scanned from as few spots as
--     cover its walls, floor and ceiling: a 6x6 from its middle, twice
--     along 24 blocks, reaching 5 past both walls, the floor and the
--     ceiling; lava behind a wall block in a row with no lane is sealed,
--     waterlogged lichen in another is replaced.  A tunnel 24 wide takes
--     two scans across, their spare reach out past the walls.  A 10x10
--     (wider and taller than a scan's radius + 1) scans from its four
--     corners, in a serpentine, and the next segment from its home first:
--     ore 6 out past each wall, the floor and the ceiling, beside the
--     corner furthest from it, is fetched (from the middle, a scan reaches
--     4 out of the left wall and the floor, 3 out of the right wall and the
--     ceiling)
local function surveyWorld(w, h, len, extra, ...)
    local st = stock(8, 128, 32)
    st[#st + 1] = { name = SCANNER, count = 1 }
    setup(st)
    extra()
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, SCANS = 6000, 0, 0
    run(tostring(w), tostring(h), tostring(len), ...)
end
surveyWorld(6, 6, 24, function()
    set(-5, 2, 12, ore("minecraft:iron_ore"))                  -- 5 out of the left wall
    set(10, 3, 12, ore("minecraft:iron_ore"))                  -- 5 out of the right wall
    set(2, 10, 12, ore("minecraft:iron_ore"))                  -- 5 over the ceiling
    set(3, -5, 12, ore("minecraft:iron_ore"))                  -- 5 under the floor
    set(-1, 1, 6, { name = "minecraft:lava", level = 0 })      -- behind the left wall, row 1: no lane
    set(6, 4, 18, { name = "minecraft:glow_lichen", waterlogged = true })   -- the right wall, row 4
    -- (tightRows: no lane on the floor or top row) a hole in the floor, water over the ceiling, lava under the floor
    set(2, -1, 9, false); set(2, -2, 9, false)
    set(3, 6, 15, { name = "minecraft:water", level = 0 })
    set(4, -1, 20, { name = "minecraft:lava", level = 0 })
end)
check("6x6 with a scanner: 12 lanes, rows 1 and 4 in every column (tightRows)", logHas("12 lanes"))
local function solidAt(x, y, z) local b = get(x, y, z); return b ~= nil and not isWater(b) and b.name ~= "minecraft:lava" end
check("...the floor's hole the scans showed filled, the water over the ceiling and the lava under the floor sealed",
    solidAt(2, -1, 9) and solidAt(3, 6, 15) and solidAt(4, -1, 20))
check("scanned twice, from the middle", SCANS == 2, SCANS .. " scans")
check("ore 5 out past both walls, over the ceiling and under the floor fetched",
    oreGone(-5, 2, 12) and oreGone(10, 3, 12) and oreGone(2, 10, 12) and oreGone(3, -5, 12))
checkLava(24)
check("the waterlogged lichen in a row with no lane replaced", (get(6, 4, 18) or {}).name ~= "minecraft:glow_lichen"
    and get(6, 4, 18) ~= nil, tostring((get(6, 4, 18) or {}).name))
check("tunnel clear", leftIn(0, 5, 0, 5, 1, 24) == 0, leftIn(0, 5, 0, 5, 1, 24) .. " blocks left")
checkFloor(0, 5, -1, 1, 24)
checkLight(0, 5, -1, 1, 24)
check("back at the start", atStart())

surveyWorld(24, 3, 16, function()
    set(-5, 1, 8, ore("minecraft:iron_ore"))                   -- 5 out of the left wall
    set(28, 1, 8, ore("minecraft:iron_ore"))                   -- 5 out of the right wall
    set(11, -4, 8, ore("minecraft:iron_ore"))                  -- under the middle of the floor
end)
check("24 wide: two scans across it", SCANS == 2, SCANS .. " scans")
check("their spare reach past the walls: ore 5 out of each fetched, and under the middle",
    oreGone(-5, 1, 8) and oreGone(28, 1, 8) and oreGone(11, -4, 8))
checkFloor(0, 23, -1, 1, 16)
check("back at the start", atStart())

SCAN_AT = {}
surveyWorld(10, 10, 32, function()
    set(-6, 9, 8, ore("minecraft:iron_ore"))                   -- 6 out of the left wall, the top row
    set(15, 0, 8, ore("minecraft:iron_ore"))                   -- 6 out of the right wall, the bottom row
    set(4, -6, 4, ore("minecraft:iron_ore"))                   -- 6 under the floor
    set(5, 15, 12, ore("minecraft:iron_ore"))                  -- 6 over the ceiling
    set(-6, 0, 24, ore("minecraft:iron_ore"))                  -- the second segment: 6 out, the bottom row
    set(15, 9, 24, ore("minecraft:iron_ore"))                  -- 6 out of the right wall, the top row
end, "--spacing", "16")
local at = table.concat(SCAN_AT, " ")
SCAN_AT = nil
check("10x10: the four corners, in a serpentine; the second segment (the last: its middle a block on, for the end) from its home first, then its corners",
    at == "0,0,8 9,0,8 9,9,8 0,9,8 0,0,16 0,0,25 9,0,25 9,9,25 0,9,25", at)
check("ore 6 out past both walls, the floor and the ceiling, by the far corners, fetched",
    oreGone(-6, 9, 8) and oreGone(15, 0, 8) and oreGone(4, -6, 4) and oreGone(5, 15, 12)
    and oreGone(-6, 0, 24) and oreGone(15, 9, 24))
check("10x10 tunnel clear", leftIn(0, 9, 0, 9, 1, 32) == 0, leftIn(0, 9, 0, 9, 1, 32) .. " blocks left")
check("back at the start", atStart())

-- 18. entities in the way, as in game (a move into one fails, "Movement
--     obstructed"): a player standing in the tunnel's start column for 2
--     seconds, a zombie in a lane (gone after 3 hits) and a minecart in
--     the tunnel: it waits for the player (who isn't hit), hits the
--     zombie and the minecart once they don't move, and digs the tunnel
--     out
setup(stock(4, 64))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 1000, 1000, 0
local player = { stay = 2 }
Mine.MOBS["0,0,3"] = player
Mine.MOBS["0,0,6"] = { hits = 3 }
Mine.ENTITIES["2,0,9"] = { item = "minecraft:minecart" }
set(2, 0, 9, nil)                                   -- (an open cell, as in a mineshaft)
run("3", "3", "12")
check("in the way: a player, a zombie and a minecart: the tunnel dug through", leftIn(0, 2, 0, 2, 1, 12) == 0
    and jobState() == "done", leftIn(0, 2, 0, 2, 1, 12) .. " blocks left, " .. tostring(jobState()))
check("...the player waited for, never hit", (player.hit or 0) == 0, tostring(player.hit or 0) .. " hits")
check("...the zombie hit until gone", Mine.MOBS["0,0,6"] == nil, tostring(HITS) .. " hits in all")
check("back at the start", atStart())

-- 19. ground as the field has it (MIXED_ROCK: patches of dripstone,
--     calcite, clay, moss, mud, dirt and gravel among the stone), with
--     copper, lapis and redstone ore that drop several items each: a
--     3x3 tunnel 48 long, homes every 16.  Everything the patches give
--     is bulk (clay gives clay balls, four a block), so it stays in the
--     homes' bulk chests and none of it in a valuables chest or at the
--     start; the ores' drops come back to the start
setup(stock(10, 64))
MIXED_ROCK = true
set(1, 1, 20, ore("minecraft:copper_ore")); set(1, 1, 30, ore("minecraft:lapis_ore"))
set(1, 1, 40, ore("minecraft:redstone_ore"))
-- a magma block and two of mossy cobblestone in the tunnel's way: rare, so valuables, though the game tags mossy
-- cobblestone as cobblestone (bulk by its tag)
set(1, 1, 10, { name = "minecraft:magma_block" })
set(0, 1, 26, { name = "minecraft:mossy_cobblestone" }); set(2, 1, 44, { name = "minecraft:mossy_cobblestone" })
local COBBLE_TAGS = { ["c:cobblestones"] = true, ["minecraft:stone_crafting_materials"] = true }
Mine.itemTags = { ["minecraft:cobblestone"] = COBBLE_TAGS,
                  ["minecraft:mossy_cobblestone"] = { ["c:cobblestones"] = true, ["c:cobblestones/mossy"] = true } }
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 3000, 3000, 0
run("3", "3", "48", "--spacing", "16")
MIXED_ROCK, Mine.itemTags = nil, nil
local clayDug = false
for z = 1, 48 do for x = 0, 2 do for y = 0, 2 do if get(x, y, z) == nil then clayDug = true end end end end
local _, top19 = contents(chestAt(0, 1, 0))
check("mixed ground: the ores' drops at the start (3 raw copper, 6 lapis, 4 redstone)", (top19["minecraft:raw_copper"] or 0) == 3
    and (top19["minecraft:lapis_lazuli"] or 0) == 6 and (top19["minecraft:redstone"] or 0) == 4,
    (contents(chestAt(0, 1, 0))))
local stray = {}
for _, z in ipairs({ 0, 16, 32 }) do
    local c = z == 0 and chestAt(0, 1, 0) or chestAt(-1, 0, z)
    local _, n = contents(c)
    for _, name in ipairs({ "minecraft:clay_ball", "minecraft:mud", "minecraft:moss_block", "minecraft:calcite",
                            "minecraft:dripstone_block", "minecraft:dirt", "minecraft:gravel" }) do
        if n[name] then stray[#stray + 1] = n[name] .. " " .. name .. " at z=" .. z end
    end
end
check("...none of what the patches give in a valuables chest or at the start", #stray == 0, table.concat(stray, ", "))
check("...the magma block and the 2 mossy cobblestone at the start, as valuables",
    (top19["minecraft:magma_block"] or 0) == 1 and (top19["minecraft:mossy_cobblestone"] or 0) == 2,
    (contents(chestAt(0, 1, 0))))
check("...done, back at the start", jobState() == "done" and atStart(), tostring(jobState()))

-- 20. the computer goes down (a chunk unloading) right after a move,
--     before the move is saved, in the middle of the second segment: the
--     saved position is a block behind.  `mine reset` gets it back to
--     its last home all the same (it checks the heading and the home's
--     chests there), and `mine --resume` finishes the tunnel
setup(stock(10, 64))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 3000, 3000, 0
REBOOT_AFTER = 260
run("3", "3", "32", "--spacing", "16")
local wentDown = REBOOT_AFTER == nil and not atStart()
run("reset")
check("down a move after its last save: `mine reset` back at its last home", wentDown and logHas("^At home 1 %(z=16%)"),
    tostring(wentDown) .. "; at " .. Mine.P.x .. "," .. Mine.P.y .. "," .. Mine.P.z)
run("--resume")
check("...and `mine --resume` finishes the tunnel", leftIn(0, 2, 0, 2, 1, 32) == 0 and jobState() == "done" and atStart(),
    leftIn(0, 2, 0, 2, 1, 32) .. " blocks left, " .. tostring(jobState()))

-- 21. the Geo Scanner's cooldown (SCAN_COOLDOWN, 2 s here: AP's own isn't
--     known yet): a scan too soon after the last one says so, and mine
--     waits a second and scans again, as many times as it takes; what
--     the scans show is fetched as before
SCAN_COOLDOWN = 2
scanWorld(true)
SCAN_COOLDOWN = nil
check("the scanner on cooldown: it waited and scanned again", (COOLED or 0) > 0 and logHas("lined up")
    and oreGone(-5, 1, 12) and oreGone(7, 0, 20), (COOLED or 0) .. " too soon, " .. SCANS .. " scans")

-- 22. lava that flows (LAVA_FLOWS, as in game: the field saw it pour in
--     from above): a shaft over the tunnel's ceiling with a lava source at
--     its top, the lava fallen down it onto the ceiling.  Digging the
--     top row under it lets it pour in: mine seals it, and leaves no lava
--     touching the tunnel; and a pocket of lava in a wall that runs out
--     when the wall's dug is sealed too
setup(stock(4, 64))
for y = 3, 7 do set(1, y, 10, nil) end
set(1, 8, 10, { name = "minecraft:lava", level = 0 })
set(4, 1, 14, { name = "minecraft:lava", level = 0 }); set(3, 1, 14, nil)     -- (behind the wall, an open cell before it)
LAVA_FLOWS = true
flow(1, 8, 10); flow(4, 1, 14)
settleWater()
local fallen = get(1, 3, 10)
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 2000, 2000, 0
BOX, LAVA_IN = { 0, 2, 0, 2 }, 0
run("3", "3", "16")
LAVA_FLOWS, BOX = nil, nil
check("lava from a shaft above: it had fallen onto the ceiling", fallen and fallen.name == "minecraft:lava",
    tostring(fallen and fallen.name))
checkLava(16)
check("...the tunnel dug and no lava in it", leftIn(0, 2, 0, 2, 1, 16) == 0, leftIn(0, 2, 0, 2, 1, 16) .. " blocks left, "
    .. (LAVA_IN or 0) .. " lava flowed in")
check("...done, back at the start", jobState() == "done" and atStart(), tostring(jobState()))
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

--------------------------------------------------------------------------
-- (ADR-0029) the fetch quota: with a Geo Scanner, 48 copper blocks each on
-- its own, 3 and 4 out of the walls, and coal only in the tunnel's own
-- cells: of copper, QUOTA_BASE (16) plus as many as the coal dug; with
-- mine.quota = 0, all of it
--------------------------------------------------------------------------
local function quotaRun(coal, ratio)
    setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 8 }, { name = "minecraft:coal", count = 128 } })
    for z = 1, 23, 2 do
        for _, x in ipairs({ -4, 6 }) do
            set(x, 0, z, ore("minecraft:copper_ore")); set(x, 2, z, ore("minecraft:copper_ore"))
        end
    end
    for z = 1, coal do set(1, 1, z, ore("minecraft:coal_ore")) end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SCANS = 5000, 5000, 0, 0
    withSettings({ ["mine.quota"] = ratio }, function() runMine("3", "3", "24", "--spacing", "8") end)
    local left = 0
    for z = 1, 23, 2 do
        for _, x in ipairs({ -4, 6 }) do
            for _, y in ipairs({ 0, 2 }) do if isOreBlock(get(x, y, z)) then left = left + 1 end end
        end
    end
    return 48 - left
end
local none, some, off = quotaRun(0, nil), quotaRun(10, nil), quotaRun(0, 0)
check("(ADR-0029) the quota: no coal, 16 copper fetched (QUOTA_BASE)", none == 16, none .. " fetched")
check("...10 coal dug in the tunnel: 26", some == 26, some .. " fetched")
check("...mine.quota = 0: all 48", off == 48, off .. " fetched")
check("...the counts kept for a resume", (Mine.files["mine.quota"] or ""):find("minecraft:copper_ore 48") ~= nil,
    tostring(Mine.files["mine.quota"]))

--------------------------------------------------------------------------
-- (ADR-0030) the shaft: with a Geo Scanner and mine.shaft = 50, one shaft
-- from each segment (3x3, homes every 8: shafts at z=4, 12 and 20, in the
-- far wall's bottom lane), down 50 blocks; diamond 25 and 40 down beside
-- the first two is fetched; bedrock 30 down in the third ends it there;
-- diamond 70 down, past the shaft and its scans, stays.  The top of each
-- shaft is filled again.  mine.shaft = 0 (the default), and no scanner:
-- no shafts.
--------------------------------------------------------------------------
local function shaftRun(depth, scanner)
    local kit = { { name = "minecraft:chest", count = 8 }, { name = "minecraft:coal", count = 128 } }
    if scanner then table.insert(kit, 1, { name = SCANNER, count = 1 }) end
    setup(kit)
    set(4, -25, 4, ore("minecraft:diamond_ore"))
    set(1, -40, 12, ore("minecraft:deepslate_diamond_ore"))
    set(2, -30, 20, { name = "minecraft:bedrock" })
    set(2, -70, 4, ore("minecraft:diamond_ore"))
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SCANS = 5000, 5000, 0, 0
    withSettings({ ["mine.shaft"] = depth }, function() runMine("3", "3", "24", "--spacing", "8") end)
end
shaftRun(50, true)
check("(ADR-0030) the shafts: 50 blocks down from z=4 and z=12", logHas("Shaft at z=4: 50 blocks down")
    and logHas("Shaft at z=12: 50 blocks down"))
check("...bedrock ends the third at 29", logHas("Shaft at z=20: 29 blocks down"))
check("...the diamond beside them fetched", not isOreBlock(get(4, -25, 4)) and not isOreBlock(get(1, -40, 12)))
check("...the one past their reach stays", isOreBlock(get(2, -70, 4)))
local function solid(b) return b ~= nil and not isWater(b) and b.name ~= "minecraft:lava" end
check("...the tops filled again", solid(get(2, -1, 4)) and solid(get(2, -1, 12)) and solid(get(2, -1, 20)))
check("...the summary counts them", logHas("Dug 3 shafts %(129 blocks down in all%)"))
check("...done, back at the start", jobState() == "done" and atStart(), tostring(jobState()))
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)
shaftRun(nil, true)
check("...mine.shaft = 0 (the default): none", not logHas("Shaft at") and isOreBlock(get(4, -25, 4)))
shaftRun(50, false)
check("...no scanner: none", not logHas("Shaft at") and isOreBlock(get(4, -25, 4)))

-- (turtle 40, 2026-11-30: "Too long without yielding" in a shaft's fetch at home 19) hundreds of deposits round a
-- shaft: choosing the next one weighs each against every step of the way back, and in game that ran past CC's
-- limit without a yield.  The longest stretch between yields stays under 1 million instructions (it was over 4
-- million in the field's world), and every deposit is still fetched.
do
    setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 8 }, { name = "minecraft:coal", count = 128 } })
    local placed = 0
    for x = -5, 9, 2 do for y = -3, -47, -2 do for z = 1, 7, 2 do
        if x < 0 or x > 2 then set(x, y, z, ore("minecraft:coal_ore")); placed = placed + 1 end
    end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SCANS = 20000, 20000, 0, 0
    local longest = Mine.watchYields()
    withSettings({ ["mine.shaft"] = 50 }, function() runMine("3", "3", "8", "--spacing", "8") end)
    local n, what, where, during = longest()
    Mine.watchYields(false)
    local left = 0
    for x = -5, 9, 2 do for y = -3, -47, -2 do for z = 1, 7, 2 do
        if (x < 0 or x > 2) and isOreBlock(get(x, y, z)) then left = left + 1 end
    end end end
    check("(turtle 40) " .. placed .. " deposits round a shaft: no stretch of over 1M instructions without a yield",
        n < 1000000, n .. " instructions, ended by " .. tostring(what) .. (n >= 1000000 and ("\nat 1M in:" .. tostring(during) .. "\nended:" .. tostring(where)) or ""))
    check("...and every one fetched", left == 0 and logHas("Shaft at z=4"), left .. " left")
end

-- (the sim of the owner's world, 2026-11-30: 415 of a run's 711 trips for room came up out of a shaft with more
-- rubble aboard than valuables) rubble thrown where it's dug (mine.dump).  A shaft 50 down from a 3x3 8 long (its
-- home is the start), with ore of seven kinds three blocks out all the way down, so the slots fill.  With
-- mine.dump off, the trips for room go up the shaft with the rubble; on (the default), the rubble is thrown away
-- in the shaft and its fetch: fewer trips, fewer moves, and the same ore at the start.  In the tunnel itself
-- nothing is thrown: its home (the start) takes bulk.
do
    local KINDS = { "minecraft:iron_ore", "minecraft:copper_ore", "minecraft:gold_ore", "minecraft:redstone_ore",
                    "minecraft:lapis_ore", "minecraft:diamond_ore", "minecraft:emerald_ore" }
    local SPOTS = { { 5, 2 }, { -1, 6 }, { 5, 6 }, { -1, 2 } }
    local function rubbleRun(dump)
        setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 8 }, { name = "minecraft:coal", count = 128 } })
        local i = 0
        for y = -10, -48, -2 do for _, c in ipairs(SPOTS) do
            i = i + 1
            set(c[1], y, c[2], ore(KINDS[i % #KINDS + 1]))
        end end
        startAt(); Mine.inv, Mine.files = {}, {}
        FUEL, LOWEST, DRY, SCANS = 20000, 20000, 0, 0
        withSettings({ ["mine.shaft"] = 50, ["mine.dump"] = dump, ["mine.quota"] = 0 },
            function() runMine("3", "3", "8", "--spacing", "8") end)
        local r = { trips = 0, left = 0, got = 0, inTunnel = 0, moves = Mine.moves, thrown = THROWN or 0, dry = DRY }
        for _, l in ipairs(Mine.log) do if l:find("Inventory nearly full", 1, true) then r.trips = r.trips + 1 end end
        for y = -10, -48, -2 do for _, c in ipairs(SPOTS) do
            if isOreBlock(get(c[1], y, c[2])) then r.left = r.left + 1 end
        end end
        local _, top = contents(chestAt(0, 1, 0))
        for name, n in pairs(top) do
            if name:find("raw_") or name:find("diamond") or name:find("emerald") or name:find("redstone")
                    or name:find("lapis") then r.got = r.got + n end
        end
        for x = 0, 2 do for y = 0, 2 do for z = 1, 8 do
            if #(Mine.GROUND[x .. "," .. y .. "," .. z] or {}) > 0 then r.inTunnel = r.inTunnel + 1 end
        end end end
        r.done = jobState() == "done" and atStart()
        return r
    end
    local off, on = rubbleRun(false), rubbleRun(nil)
    check("(mine.dump off) a shaft with rubble: trips for room up the shaft, nothing thrown away", off.trips >= 2
        and off.thrown == 0 and off.left == 0 and off.done, off.trips .. " trips, " .. off.thrown .. " thrown, "
        .. off.left .. " ore left, " .. off.moves .. " moves")
    check("(mine.dump, the default) the rubble thrown where it's dug: fewer trips, fewer moves", on.trips < off.trips
        and on.moves < off.moves and on.thrown > 0 and on.done, on.trips .. " trips, " .. on.thrown .. " thrown, "
        .. on.moves .. " moves")
    check("...the same ore fetched and at the start", on.left == 0 and on.got == off.got and on.got > 0,
        on.got .. " against " .. off.got .. ", " .. on.left .. " ore left")
    check("...none of it thrown in the tunnel (its home takes bulk)", on.inTunnel == 0, on.inTunnel .. " cells")
    check("never moved on an empty tank", on.dry == 0 and off.dry == 0, "tried " .. on.dry .. " and " .. off.dry)
end

-- (the sim of the owner's world, 2026-12-01: a trip for room from out at a deposit walked the whole way back to the
-- shaft and out along it again, about 590 moves against 160 from the shaft) a trip out of a fetch starts from the
-- foot of its way (mine.windBack).  Forty deposits wind down round a shaft 50 deep, three blocks out, each four
-- steps from the last, so the way from one to the next grows to a hundred steps and more while the shaft is never
-- more than six away; twice on the way down a run of nine new kinds fills the slots.  With mine.windBack off, each
-- trip for room walks the way back and, after, out again.  On (the default), the way is wound back once, the trip
-- made from the shaft, and the next deposit gone to from there: the same two trips, a fifth fewer moves (700
-- against 890), the same ore at the start, nothing spilled.  With water and lava beside the way (water that flows, and lava that does):
-- none left open to the shaft.  And stopped a few digs after such a trip (a reboot): `mine reset` climbs out to
-- the start, and `mine --resume` fetches the rest.
do
    local SHAFT_Z = 4    -- the shaft of a 3-wide tunnel 8 long: half way along
    local DEPOSITS = 40
    -- (round three sides of the shaft and back, a block lower each time)
    local function cellOf(i)
        local ring = { { 3, 0 }, { 3, 3 }, { 0, 3 }, { -3, 3 }, { -3, 0 }, { -3, 3 }, { 0, 3 }, { 3, 3 } }
        local r = ring[i % #ring + 1]
        return 2 + r[1], -10 - i, SHAFT_Z + r[2]
    end
    -- (of every 20: eleven of four common kinds, then nine kinds met nowhere else; an ore the sim has no drop for
    -- drops itself, one item a block)
    local function kindOf(i)
        local j = i % 20
        if j < 11 then return "sim:common" .. (j % 4) .. "_ore" end
        return "sim:rare" .. (j - 11) .. "_ore"
    end
    local function withWind(wind, ...)
        local a = table.pack(...)
        withSettings({ ["mine.shaft"] = 50, ["mine.windBack"] = wind, ["mine.quota"] = 0 },
            function() runMine(table.unpack(a, 1, a.n)) end)
    end
    local function tally(r)
        r.left, r.got, r.moves, r.dry, r.spilled = 0, 0, Mine.moves, DRY, SPILLED or 0
        for i = 0, DEPOSITS - 1 do if isOreBlock(get(cellOf(i))) then r.left = r.left + 1 end end
        local _, top = contents(chestAt(0, 1, 0))
        for name, n in pairs(top) do if name:find("^sim:") then r.got = r.got + n end end
        -- what's open to the shaft (air, from its bottom): water or lava beside any of it?
        local seen, todo = {}, { { 2, -50, SHAFT_Z } }
        r.wet, r.open = 0, 0
        while #todo > 0 do
            local c = table.remove(todo)
            local k = c[1] .. "," .. c[2] .. "," .. c[3]
            if not seen[k] and c[2] < 0 and c[2] >= -52 and math.abs(c[1]) <= 12 and math.abs(c[3]) <= 14 then
                seen[k] = true
                local b = get(c[1], c[2], c[3])
                if b and (b.name == "minecraft:lava" or isWater(b)) then r.wet = r.wet + 1
                elseif not b then
                    r.open = r.open + 1
                    for _, d in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }) do
                        todo[#todo + 1] = { c[1] + d[1], c[2] + d[2], c[3] + d[3] }
                    end
                end
            end
        end
        r.top = solid(get(2, -1, SHAFT_Z))
        r.done = jobState() == "done" and atStart()
        return r
    end
    local function windRun(wind, fluid, flows, stopAfterTrip)
        setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 8 }, { name = "minecraft:coal", count = 128 } })
        for i = 0, DEPOSITS - 1 do
            local x, y, z = cellOf(i)
            set(x, y, z, ore(kindOf(i)))
        end
        if fluid then
            -- a water source over the way between two deposits at three heights, and a lava source at a fourth
            for _, i in ipairs({ 5, 14, 27 }) do
                local x, y, z = cellOf(i)
                set(x, y + 1, z - 1, { name = "minecraft:water", level = 0 })
            end
            local x, y, z = cellOf(33)
            set(x, y + 1, z - 1, { name = "minecraft:lava", level = 0 })
        end
        startAt(); Mine.inv, Mine.files = {}, {}
        FUEL, LOWEST, DRY, SCANS, SPILLED = 20000, 20000, 0, 0, 0
        WATERY, LAVA_FLOWS = fluid, flows
        local r = { trips = 0 }
        if stopAfterTrip then
            ONPRINT = function(line)
                if line:find("Inventory nearly full", 1, true) and not r.stopAt then
                    r.stopAt = (DIGS or 0) + stopAfterTrip
                    STOP_AT_DIG = r.stopAt
                end
            end
        end
        withWind(wind, "3", "3", "8", "--spacing", "8")
        ONPRINT, STOP_AT_DIG = nil, nil
        r.sealed = 0
        for _, l in ipairs(Mine.log) do
            if l:find("Inventory nearly full", 1, true) then r.trips = r.trips + 1 end
            r.sealed = tonumber(l:match("(%d+) fluid blocks sealed")) or r.sealed
        end
        if stopAfterTrip then
            r.stoppedAt = { x = P.x, y = P.y, z = P.z }
            withWind(wind, "reset")
            r.resetHome, r.resetSpilled = atStart(), SPILLED or 0
            withWind(wind, "--resume")
        end
        WATERY, LAVA_FLOWS = nil, nil
        return tally(r)
    end
    local off, on = windRun(false), windRun(nil)
    check("(mine.windBack off) a trip for room from out along a fetch's way: the way walked back and out again",
        off.trips >= 2 and off.left == 0 and off.done, off.trips .. " trips, " .. off.moves .. " moves, " .. off.left
        .. " ore left")
    check("(mine.windBack, the default) the way wound back once and the trip made from the shaft: far fewer moves",
        on.trips >= 2 and on.moves <= 710 and off.moves >= 860 and on.done, on.trips .. " trips, " .. on.moves
        .. " moves against " .. off.moves .. " (700 against 890 when this was written)")
    check("...the same ore fetched and at the start, nothing spilled", on.left == 0 and on.got == DEPOSITS
        and on.got == off.got and on.spilled == 0, on.got .. " against " .. off.got .. ", " .. on.left .. " ore left, "
        .. on.spilled .. " spilled")
    check("...the shaft's top filled, and never a move on an empty tank", on.top and on.dry == 0 and off.dry == 0,
        "tried " .. on.dry .. " and " .. off.dry)
    local wet = windRun(nil, true)
    check("(water and lava beside the way) sealed as it goes and as it winds back: none left open to the shaft",
        wet.wet == 0 and wet.sealed >= 3 and wet.open > 150 and wet.left == 0 and wet.top and wet.done,
        wet.wet .. " fluid cells beside " .. wet.open .. " open ones, " .. wet.sealed .. " sealed, " .. wet.left
        .. " ore left, " .. wet.trips .. " trips")
    local hot = windRun(nil, true, true)
    check("(lava that flows) the same", hot.wet == 0 and hot.sealed >= 3 and hot.left == 0 and hot.top and hot.done,
        hot.wet .. " fluid cells beside " .. hot.open .. " open ones, " .. hot.sealed .. " sealed, " .. hot.left
        .. " ore left")
    local cut = windRun(nil, false, false, 6)
    check("(stopped six digs after a wound-back trip, out along the next way) `mine reset` climbs out to the start",
        cut.stoppedAt.y < -8 and (cut.stoppedAt.x ~= 2 or cut.stoppedAt.z ~= SHAFT_Z) and cut.resetHome
        and cut.resetSpilled == 0, "stopped at " .. cut.stoppedAt.x .. "," .. cut.stoppedAt.y .. "," .. cut.stoppedAt.z
        .. ", at the start " .. tostring(cut.resetHome))
    check("...and `mine --resume` fetches the rest", cut.left == 0 and cut.got == DEPOSITS and cut.top and cut.done,
        cut.left .. " ore left, " .. cut.got .. " at the start, job " .. tostring(jobState()))
end

-- (the sim of the owner's world, 2026-11-30: 62 lava sources burned in 44 shafts, with lakes of 41 to 338 within a
-- scan of four of the first 22) the lava round a shaft fills the tank (mine.lava).  A lake of 24 sources two blocks
-- from the shaft, 40 down, a bucket in the kit, 3000 fuel: it goes to the lake, takes up source after source
-- (stepping into what it emptied for the next) till the tank has no room for another, and plugs the way behind it:
-- no lava left touching what's open to the shaft.  mine.lava off: the lake is left alone.  And with lava that
-- flows (LAVA_FLOWS, as in game: it follows the turtle in), the same, the shaft's top filled and the tunnel dry.
do
    local function lakeRun(lavaOn, flows)
        setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 8 }, { name = "minecraft:coal", count = 128 },
                { name = "minecraft:bucket", count = 1 } })
        for x = 4, 7 do for y = -41, -40 do for z = 3, 5 do set(x, y, z, { name = "minecraft:lava", level = 0 }) end end end
        startAt(); Mine.inv, Mine.files = {}, {}
        FUEL, LOWEST, DRY, SCANS = 3000, 3000, 0, 0
        LAVA_FLOWS = flows
        withSettings({ ["mine.shaft"] = 50, ["mine.lava"] = lavaOn }, function() runMine("3", "3", "8", "--spacing", "8") end)
        LAVA_FLOWS = nil
        local r = { burned = 0, sources = 0, fuel = FUEL, dry = DRY, done = jobState() == "done" and atStart() }
        for _, l in ipairs(Mine.log) do if l:find("Burned a lava source", 1, true) then r.burned = r.burned + 1 end end
        for x = 4, 7 do for y = -41, -40 do for z = 3, 5 do
            local b = get(x, y, z)
            if b and b.name == "minecraft:lava" and b.level == 0 then r.sources = r.sources + 1 end
        end end end
        -- what's open to the shaft (air, from its bottom): lava beside any of it?
        local seen, todo, hot = {}, { { 2, -50, 4 } }, 0
        while #todo > 0 do
            local c = table.remove(todo)
            local k = c[1] .. "," .. c[2] .. "," .. c[3]
            if not seen[k] and c[2] < 0 and c[2] >= -52 and math.abs(c[1]) <= 12 and math.abs(c[3]) <= 12 then
                seen[k] = true
                local b = get(c[1], c[2], c[3])
                if b and b.name == "minecraft:lava" then hot = hot + 1
                elseif not b then
                    for _, d in ipairs({ { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }) do
                        todo[#todo + 1] = { c[1] + d[1], c[2] + d[2], c[3] + d[3] }
                    end
                end
            end
        end
        r.hot = hot
        r.top = solid(get(2, -1, 4))
        r.inTunnel = 0
        for x = 0, 2 do for y = 0, 2 do for z = 1, 8 do
            local b = get(x, y, z)
            if b and b.name == "minecraft:lava" then r.inTunnel = r.inTunnel + 1 end
        end end end
        return r
    end
    local on = lakeRun(nil)
    check("(mine.lava, the default) a lake by the shaft: the tank filled from it", on.burned >= 16 and on.fuel >= 15000
        and logHas("Filled the tank from the lava by the shaft") and on.done, on.burned .. " sources burned, fuel "
        .. on.fuel .. ", " .. on.sources .. " left")
    check("...the way to it plugged: no lava touching what's open to the shaft; the shaft's top filled",
        on.hot == 0 and on.top, on.hot .. " lava cells open to the shaft")
    check("never moved on an empty tank", on.dry == 0, "tried " .. on.dry)
    local off = lakeRun(false)
    check("(mine.lava off) the lake is left alone", off.burned == 0 and off.sources == 24 and off.done,
        off.burned .. " burned, " .. off.sources .. " sources left")
    local flowing = lakeRun(nil, true)
    check("(lava that flows) the tank filled, the shaft's top filled, no lava in the tunnel", flowing.burned >= 12
        and flowing.top and flowing.inTunnel == 0 and flowing.done, flowing.burned .. " burned, fuel " .. flowing.fuel
        .. ", " .. flowing.inTunnel .. " in the tunnel, " .. flowing.hot .. " lava cells open to the shaft")
end

-- (ADR-0035 D7) A lava well: a lake of 60 sources by the shaft, the tank nearly full (95,000 of 100,000) when the
-- shaft is dug, so it takes a few and leaves the rest it saw.  Home 1 built, a haul (mine.haulEvery 1), the tank
-- drained (as by a long walk) as it sets off back to the start: the walk goes down the shaft again, fills the tank
-- from the lake, and fills the shaft's top again.  mine.wells off: it walks past.  (`again`) Two chests aboard and
-- eight put in the start's top chest when it says it's out, no haul: out of chests for home 2, the walk back draws
-- some of the lake (the tank 25,000 short), the way out (drained again) the rest, and home 2 is built straight after.
do
    local function wellRun(wellsOn, again, walkFuel)
        setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = again and 2 or 8 },
                { name = "minecraft:coal", count = 128 }, { name = "minecraft:bucket", count = 1 } })
        for x = 4, 7 do for y = -42, -40 do for z = 2, 6 do set(x, y, z, { name = "minecraft:lava", level = 0 }) end end end
        startAt(); Mine.inv, Mine.files = {}, {}
        local limit = turtle.getFuelLimit()
        FUEL, LOWEST, DRY, SCANS = limit - 5000, limit - 5000, 0, 0
        local drained, back, wells = false, nil, 0
        -- (where the walk back set off from, and the furthest it went before its first well was drawn)
        local w = { lastZ = 0, walkWell = false }
        ONMOVE = function(x, y, z, nx, ny, nz)
            w.lastZ = nz
            if w.walkZ and not w.walkWell then w.furthest = math.max(w.furthest, nz) end
        end
        ONPRINT = function(line)
            if not drained and line:find("^Walking back to the start") then
                drained, FUEL = true, again and limit - 25000 or walkFuel or 3000
                w.walkZ, w.furthest = w.lastZ, w.lastZ
                -- (`walkFuel`: no coal aboard or in the homes either)
                if walkFuel then
                    for s = 1, 16 do
                        if Mine.inv[s] and Mine.inv[s].name == "minecraft:coal" then Mine.inv[s] = nil end
                    end
                    for _, c in ipairs(Mine.chests()) do
                        if c.z > 0 then
                            for s, it in pairs(c.inv) do
                                if type(it) == "table" and it.name == "minecraft:coal" then c.inv[s] = nil end
                            end
                        end
                    end
                end
            end
            if w.walkZ and not w.walkWell and line:find("^Lava well at") then w.walkWell = true end
            if drained and not back and line:find("^Back out to home") then
                back = FUEL
                -- (`again`: the walk back's well takes some, the tank 25,000 short; drained as it sets off back out, the
                -- way out (viaStart's refillStocks) draws the rest, and home 2 is built after it)
                if again then FUEL = 3000 end
            end
            if line:find("^Lava well at") then wells = wells + 1 end
            -- (`again`: the player puts eight chests in the start's top chest when it says it's out)
            if again and line:find("^Out of chests to build the next home") and not again.put then
                again.put = true
                table.insert(chestAt(0, 1, 0), { name = "minecraft:chest", count = 8 })
            end
        end
        -- (`walkFuel`: waiting at the start for fuel, the run is stopped there, as by Ctrl+T)
        ONSLEEP = walkFuel and function()
            if not logHas("Waiting at the start") then return end
            ONSLEEP = nil
            STOPPED_HERE = true
            error("Terminated", 0)
        end or nil
        withSettings({ ["mine.shaft"] = 50, ["mine.wells"] = wellsOn, ["mine.haulEvery"] = not again and 1 or nil },
            function() runMine("3", "3", again and "24" or "16", "--spacing", "8") end)
        ONPRINT, ONMOVE, ONSLEEP = nil, nil, nil
        -- (the homes' chests stand in the walls, never in the tunnel's 3x3)
        local inTunnel = 0
        for x = 0, 2 do for y = 0, 2 do for z = 1, 24 do
            local b = get(x, y, z)
            if b and b.name == "minecraft:chest" then inTunnel = inTunnel + 1 end
        end end end
        return { back = back or 0, dry = DRY, drained = drained, done = jobState() == "done" and atStart(),
                 top = solid(get(2, -1, 4)), wells = wells, inTunnel = inTunnel, walkZ = w.walkZ or -1,
                 furthest = w.furthest or -1, walkWell = w.walkWell, home = atStart() }
    end
    local on = wellRun(nil)
    check("(mine.wells, the default) the walk back, its tank drained, filled it again at the shaft's lake",
        on.drained and logHas("^Lava well at z=4: %d+ sources") and on.back >= 40000 and on.done,
        "fuel " .. on.back .. " back at the start")
    -- (the 0.77.1 bench: the walk back reached a well by way of the working home's segment, out at the front, 30,000
    -- moves from a well near the start, and the tank ran dry)
    check("...the walk back went down to the well, never out past where it set off",
        on.walkWell and on.furthest <= on.walkZ,
        "set off at z=" .. on.walkZ .. ", furthest z=" .. on.furthest .. " before the well")
    check("...the shaft's top filled again, never a move on an empty tank", on.top and on.dry == 0, "tried " .. on.dry)
    local off = wellRun(false)
    check("(mine.wells off) the walk back passes it", off.drained and not logHas("^Lava well") and off.back < 5000
        and off.done, "fuel " .. off.back .. " back at the start")
    -- (the 0.77.0 bench: a well drawn on the way out left it on the shaft's column, and the next home was built from
    -- there: its chest in the tunnel, dug out by the next segment, "The chests at home 143 are missing")
    local again = wellRun(nil, {})
    check("(a well drawn on the way out) the next home's chests in the wall, not in the tunnel",
        again.wells >= 2 and again.inTunnel == 0 and again.done and logHas("^Back out to home 1")
            and not logHas("are missing"),
        again.wells .. " well visits, " .. again.inTunnel .. " chests in the tunnel")
    -- (the sim of the nearest well, 2026-12-09: a walk back on 300 fuel went down a well 50 deep and ran dry in it)
    local low = wellRun(nil, nil, 100)
    check("(a walk back on 100 fuel, no coal behind) the well passed, short of the visit and the way back: it got to the"
        .. " start (and waits there for fuel), never dry",
        logHas("^Passing the lava well at z=4: the fuel %(%d+%) is short") and not logHas("^Lava well at")
            and low.dry == 0 and low.home,
        "tried " .. low.dry .. " moves dry, " .. (low.home and "at the start" or "not at the start"))
end

-- (ADR-0035 D7, the owner 2026-12-09: the work uses the well with lava nearest it; the wells nearer the start only on
-- walks back for something else) The lake under the first shaft, the tank nearly full as it's dug, so it's kept as a
-- well.  At home 2 the turtle is all but dry, with no coal aboard or in the homes: its trip for fuel goes down the
-- nearest well with lava, not to the homes behind or the start.
do
    setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 16 },
            { name = "minecraft:coal", count = 128 }, { name = "minecraft:bucket", count = 1 } })
    for x = 4, 7 do for y = -42, -40 do for z = 2, 6 do set(x, y, z, { name = "minecraft:lava", level = 0 }) end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    local limit = turtle.getFuelLimit()
    FUEL, LOWEST, DRY, SCANS = limit - 5000, limit - 5000, 0, 0
    local dried, first = false, nil
    ONPRINT = function(line)
        if not dried and line:find("^Built home 2 ") then
            dried = true
            for s = 1, 16 do
                if Mine.inv[s] and Mine.inv[s].name == "minecraft:coal" then Mine.inv[s] = nil end
            end
            for _, c in ipairs(Mine.chests()) do
                if c.z > 0 then
                    for s, it in pairs(c.inv) do if type(it) == "table" and it.name == "minecraft:coal" then c.inv[s] = nil end end
                end
            end
            FUEL = 300
        end
        if dried and not first then
            if line:find("^Low on fuel %(%d+%): to the lava well at z=%d+") then first = line
            elseif line:find("^Fuel from the homes behind") or line:find("^Spur for fuel")
                    or line:find("^Low on fuel: back to the start") then first = line end
        end
    end
    withSettings({ ["mine.shaft"] = 50 }, function() runMine("3", "3", "48", "--spacing", "8") end)
    ONPRINT = nil
    check("(the work short of fuel) its trip for fuel went down the nearest well with lava first",
        dried and first and first:find("^Low on fuel %(%d+%): to the lava well") and jobState() == "done" and DRY == 0,
        tostring(first) .. "; " .. tostring(jobState()) .. ", " .. DRY .. " dry moves")
end

-- (the owner, 2026-12-09) The way out tops up at the well with lava nearest the work; one nearer the start only when
-- it must.  Two lakes, one under each shaft (z=8 and z=24, out of each other's scans), both kept as wells while the
-- tank is full; a haul after home 2, the walk back on a full tank; then, leaving the start, the tank drained: with
-- room for the way, only the well at z=24 is drawn; on 120 fuel and no coal (short of the way to it and down), the
-- one at z=8 first.
do
    local function twoWells(outFuel)
        setup({ { name = SCANNER, count = 1 }, { name = "minecraft:chest", count = 16 },
                { name = "minecraft:coal", count = 128 }, { name = "minecraft:bucket", count = 1 } })
        for _, z0 in ipairs({ 6, 22 }) do
            for x = 4, 7 do for y = -42, -40 do for z = z0, z0 + 4 do
                set(x, y, z, { name = "minecraft:lava", level = 0 })
            end end end
        end
        startAt(); Mine.inv, Mine.files = {}, {}
        local limit = turtle.getFuelLimit()
        FUEL, LOWEST, DRY, SCANS = limit - 5000, limit - 5000, 0, 0
        local out, drawn = false, {}
        ONPRINT = function(line)
            if line:find("^Walking back to the start") then FUEL = limit end
            if not out and line:find("^Back out to home") then
                out = true
                FUEL = outFuel
                for s = 1, 16 do
                    if Mine.inv[s] and Mine.inv[s].name == "minecraft:coal" then Mine.inv[s] = nil end
                end
                for _, c in ipairs(Mine.chests()) do
                    for s, it in pairs(c.inv) do
                        if type(it) == "table" and it.name == "minecraft:coal" then c.inv[s] = nil end
                    end
                end
            end
            local z = out and #drawn < 2 and line:match("^Lava well at z=(%d+)")
            if z then drawn[#drawn + 1] = tonumber(z) end
        end
        withSettings({ ["mine.shaft"] = 50, ["mine.haulEvery"] = 2 },
            function() runMine("3", "3", "48", "--spacing", "16") end)
        ONPRINT = nil
        return { out = out, drawn = table.concat(drawn, " "), dry = DRY }
    end
    local roomy = twoWells(60000)
    check("(the way out, room in the tank) topped up only at the well nearest the work (z=24), not the one at z=8",
        roomy.out and roomy.drawn == "24" and roomy.dry == 0, "drawn: " .. roomy.drawn)
    local short = twoWells(155)
    check("(the way out on 155 fuel, no coal: short of the way to z=24 and down it) the well at z=8 first, as it must; never dry",
        short.out and short.drawn:find("^8") ~= nil and short.dry == 0, "drawn: " .. short.drawn .. ", " .. short.dry .. " dry")
end
