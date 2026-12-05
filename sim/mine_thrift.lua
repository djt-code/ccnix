-- sim/mine_thrift.lua
--
-- `mine` sparing its chests: a wet store (the bulk chest wet ground puts
-- under a home that keeps none) stays a single chest and is taken back,
-- its floor cell filled, once the work is a store's spacing on, but not
-- while it works in open water; out of chests with emptied homes behind
-- it, the way out from the start brings their chests and it carries on
-- without waiting (taking aboard the bulk blocks left in them); and a
-- craft the home's chest had no room for is done at the next home, as
-- soon as it's built.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local run = Mine.runner(PROJ)
local get, set, chestAt = Mine.get, Mine.set, Mine.chestAt
local setup, stock = Mine.setup, Mine.stock
local startAt, atStart, jobState = Mine.startAt, Mine.atStart, Mine.jobState
local check, logHas, contents, leftIn = Mine.check, Mine.logHas, Mine.contents, Mine.leftIn

local function withSettings(chosen, fn)
    local defaults = {}
    settings = { define = function(name, o) defaults[name] = o.default end,
                 get = function(name) if chosen[name] ~= nil then return chosen[name] end return defaults[name] end,
                 set = function() end, save = function() end }
    fn()
    settings = nil
end

local function count(c, name)
    local _, n = contents(c)
    return n[name] or 0
end

local function logCount(pat)
    local n = 0
    for _, l in ipairs(Mine.log) do if l:find(pat) then n = n + 1 end end
    return n
end

-- A body of water sources x0..x1, y0..y1, z0..z1.
local function lake(x0, x1, y0, y1, z0, z1)
    for x = x0, x1 do for y = y0, y1 do for z = z0, z1 do
        set(x, y, z, { name = "minecraft:water", level = 0 })
    end end end
end

local function solid(x, y, z)
    local b = get(x, y, z)
    return b ~= nil and not b.inv and not Mine.isWater(b)
end

--------------------------------------------------------------------------
-- T1. a 5x5 tunnel 128 long, homes every 16, a regular store at every
--     third home (mine.bulkEvery=3: homes 3 and 6), whose second segment
--     runs through a lake (z=20..28): wet ground from home 1 on, so the
--     other homes get a wet store each.  Hauling after every home, a trip
--     to the start takes back the wet stores the work has left a store's
--     spacing behind: home 1's once home 4 is the working home, home 2's
--     at home 5, home 4's at home 7.  At the end homes 5 and 7 have
--     theirs, the regular stores stand, the others' cells are floor again.
--     `lake2`: a second lake over home 7 (z=106..118), so its segment ends
--     under water (an end cap): on the trip made then, nothing is taken.
--------------------------------------------------------------------------
local W, H = 5, 5
local atHome7
local function wetRun(chosen, lake2)
    setup(stock(20, 256))
    for _ = 1, 20 do table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 }) end
    lake(-2, W + 1, -2, H + 1, 20, 28)
    if lake2 then lake(-2, W + 1, -2, H + 1, 106, 118) end
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, PLACED, THROWN, CHEST_SPILLED = 20000, 0, 0, 0, 0
    WATERY = true
    Mine.settleWater()
    chosen["mine.haulEvery"], chosen["mine.bulkEvery"] = 1, 3
    atHome7 = nil
    ONPRINT = function(line)
        if line:find("^Back out to home 7 ") then atHome7 = chestAt(0, -1, 64) ~= nil end
    end
    withSettings(chosen, function() run(tostring(W), tostring(H), "128", "--spacing", "16", "--no-lights") end)
    ONPRINT = nil
    WATERY = false
end
local function wetStores() return logCount("^Wet ground: a bulk chest at home") end
wetRun({})
check("T1: finished", logHas("^Done") and jobState() == "done", tostring(jobState()))
check("T1: wet ground: a wet store at each home that is no regular store (1, 2, 4, 5, 7)", wetStores() == 5
    and logHas("^Wet ground: a bulk chest at home 1,") and logHas("^Wet ground: a bulk chest at home 7,"), wetStores() .. " wet stores")
check("T1: none of them grew into a double chest", not logHas("Home [12457]'s bulk chest is a double chest now"))
check("T1: the wet stores of homes 1, 2 and 4 taken back, once the work was a store's spacing on",
    chestAt(0, -1, 16) == nil and chestAt(0, -1, 32) == nil and chestAt(0, -1, 64) == nil
        and logHas("Took back 3 wet%-ground bulk chests"))
check("T1: ...their floor cells filled", solid(0, -1, 16) and solid(0, -1, 32) and solid(0, -1, 64))
check("T1: home 4's went on the trip made from home 7", atHome7 == false, tostring(atHome7))
check("T1: the wet stores nearer the work stay (homes 5 and 7), and the regular stores (3 and 6)",
    chestAt(0, -1, 80) ~= nil and chestAt(0, -1, 112) ~= nil and chestAt(0, -1, 48) ~= nil and chestAt(0, -1, 96) ~= nil)
check("T1: no chest dug with anything in it", (CHEST_SPILLED or 0) == 0, tostring(CHEST_SPILLED) .. " items spilled")
check("T1: the tunnel dug to its end", leftIn(0, W - 1, 0, H - 1, 1, 128) == 0, leftIn(0, W - 1, 0, H - 1, 1, 128) .. " blocks left")
check("T1: back at the start", atStart())
local kept = count(chestAt(0, 1, 0), "minecraft:chest")

-- T1n. mine.takeBack off: the wet stores stay where they are, as before
wetRun({ ["mine.takeBack"] = false })
check("T1n: mine.takeBack off: every wet store stays", jobState() == "done" and chestAt(0, -1, 16) ~= nil
    and chestAt(0, -1, 64) ~= nil and not logHas("wet%-ground bulk chests"), tostring(jobState()))
check("T1n: ...and the run with them taken back brought more chests home", kept > count(chestAt(0, 1, 0), "minecraft:chest"),
    kept .. " against " .. count(chestAt(0, 1, 0), "minecraft:chest"))

-- T1w. home 7 built under a second lake: the trip made from it, with the end cap up, takes no wet store
wetRun({}, true)
check("T1w: finished, the second lake worked as open water", jobState() == "done" and logHas("^Open water at z=1[01]%d"),
    tostring(jobState()))
check("T1w: open water at the working home: home 4's wet store stays on the trip made from home 7", atHome7 == true,
    tostring(atHome7))
check("T1w: the tunnel dug to its end", leftIn(0, W - 1, 0, H - 1, 1, 128) == 0, leftIn(0, W - 1, 0, H - 1, 1, 128) .. " blocks left")

--------------------------------------------------------------------------
-- T2. out of chests with emptied homes behind: a 2x2 tunnel, homes every
--     8 (a chest each: no bulk chests but the stores', 128 blocks apart),
--     6 chests.  Out of chests for home 6, its home and the homes behind
--     hold more valuables than one load (put in each as it's built: 14
--     stacks in home 5, 4 in each of the others), so the walk back is
--     full from the first home and takes no chest (0.70.0 then waited at
--     the start for one); the next trips empty the rest, and the way
--     out brings the emptied homes' chests: home 6 is built with no wait.
--------------------------------------------------------------------------
setup(stock(6, 128))
set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
set(0, -1, 0, Mine.bigChest())
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 4000, 4000, 0, 0, 0
local loaded = 0
ONPRINT = function(line)
    local k = tonumber(line:match("^Built home (%d) at"))
    if not k or k > 5 then return end
    loaded = loaded + 1
    local c, s = chestAt(-1, 0, 8 * k), 1
    for i = 1, k == 5 and 14 or 4 do
        while c[s] do s = s + 1 end
        assert(s <= Mine.SIZE, "no room in home " .. k .. "'s chest for the scenario's valuables")
        c[s] = { name = "modded:gem" .. (k * 20 + i), count = 64 }
    end
end
ONSLEEP = function()           -- (a wait at the start: the run ends there)
    ONSLEEP = nil
    STOPPED_HERE = true
    error("Terminated", 0)
end
run("2", "2", "56", "--spacing", "8")
ONPRINT, ONSLEEP = nil, nil
check("T2: out of chests for home 6", loaded == 5 and logHas("Out of chests to build the next home: back to the start"))
check("T2: every home emptied on the way (more trips for what one load couldn't take)", logHas("for the rest%."),
    logCount("for the rest%.") .. " more trips")
check("T2: the way out brought the emptied homes' chests", logHas("chests back from the homes behind on the way out"))
check("T2: no wait at the start for chests", not logHas("Waiting at the start") and not logHas("put them in the start's top chest"))
check("T2: home 6 built, and the tunnel done", logHas("Built home 6") and jobState() == "done", tostring(jobState()))
local gems = 0
for name, n in pairs(select(2, contents(chestAt(0, 1, 0)))) do
    if name:find("^modded:gem") then gems = gems + n end
end
check("T2: the valuables all at the start", gems == 30 * 64, gems .. " of " .. 30 * 64)
check("T2: no chest dug with anything in it", (CHEST_SPILLED or 0) == 0, tostring(CHEST_SPILLED) .. " items spilled")
check("T2: back at the start", atStart())

--------------------------------------------------------------------------
-- T5. T2 with a cobblestone in each home's valuables chest besides (as the
--     lean bench of 0.74.0 found them: homes with no bulk chest to put it
--     in).  The ledger counts bulk as nothing, so the way out counts on
--     those chests; it takes the cobblestone aboard and the chest back
--     (0.74.0 refused a chest with anything but fuel in it, and waited at
--     the start one chest short).
--------------------------------------------------------------------------
setup(stock(6, 128))
set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
set(0, -1, 0, Mine.bigChest())
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 4000, 4000, 0, 0, 0
ONPRINT = function(line)
    local k = tonumber(line:match("^Built home (%d) at"))
    if not k or k > 5 then return end
    local c, s = chestAt(-1, 0, 8 * k), 1
    for i = 1, k == 5 and 14 or 4 do
        while c[s] do s = s + 1 end
        c[s] = { name = "modded:gem" .. (k * 20 + i), count = 64 }
    end
    while c[s] do s = s + 1 end
    c[s] = { name = "minecraft:cobblestone", count = 1 }
end
ONSLEEP = function()
    ONSLEEP = nil
    STOPPED_HERE = true
    error("Terminated", 0)
end
run("2", "2", "56", "--spacing", "8")
ONPRINT, ONSLEEP = nil, nil
check("T5: a cobblestone in each home's chest: out of chests for home 6, and the way out brought the emptied homes' chests",
    logHas("Out of chests to build the next home: back to the start")
    and logHas("chests back from the homes behind on the way out"))
check("T5: no wait at the start for chests", not logHas("Waiting at the start") and not logHas("put them in the start's top chest"))
check("T5: home 6 built, and the tunnel done", logHas("Built home 6") and jobState() == "done", tostring(jobState()))
check("T5: no chest dug with anything in it", (CHEST_SPILLED or 0) == 0, tostring(CHEST_SPILLED) .. " items spilled")
check("T5: back at the start", atStart())

--------------------------------------------------------------------------
-- T3. a craft the home's chest has no room for: 3 chests and a crafting
--     table.  Home 1's chest gets 16 planks (two chests' worth) and is
--     filled with valuables as it's built, so at the end of its segment,
--     low on chests, there's no room in it to craft in.  Home 2 is built
--     from the chests it has, and the craft is done there at once, in the
--     new chest, before the next segment is dug (0.70.0 tried again only
--     at the end of that segment, with the chest at its fullest again;
--     here the tunnel ends there, and it never did).  That is with
--     mine.pack off.  T3p, with it on (the default): the turtle crafts at
--     a chest of its own, put down over the home for the moment, so the
--     full chest doesn't stop it: the torches it is short of are crafted
--     at home 1, there is never "no room in the chest to work in", and no
--     work chest is left standing.
--------------------------------------------------------------------------
for _, pack in ipairs({ false, true }) do
    local start = stock(3, 128)
    start[#start + 1] = { name = "minecraft:crafting_table", count = 1 }
    setup(start)
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 4000, 4000, 0, 0, 0
    local leftWhenCrafted
    ONPRINT = function(line)
        if line:find("^Built home 1 at") then
            local c, s = chestAt(-1, 0, 8), 1
            for i = 0, 20 do
                while c[s] do s = s + 1 end
                if s > Mine.SIZE then break end
                c[s] = i == 0 and { name = "minecraft:oak_planks", count = 16 } or { name = "modded:gem" .. i, count = 64 }
            end
        elseif line:find("^Crafted 2 chests") and not leftWhenCrafted then
            leftWhenCrafted = leftIn(0, 1, 0, 1, 17, 24)
        end
    end
    withSettings({ ["mine.haul"] = false, ["mine.pack"] = pack }, function() run("2", "2", "24", "--spacing", "8") end)
    ONPRINT = nil
    if pack then
        check("T3p: a work chest over the home: never no room in the chest to craft in",
            not logHas("no room in the chest to work in"))
        check("T3p: the torches crafted at home 1, its chest full of valuables",
            logHas("^Crafting 0 chests and 4 torches at home 1") and logHas("^Crafted 0 chests and 4 torches")
            and (CRAFTED["minecraft:torch"] or 0) == 4, tostring(CRAFTED["minecraft:torch"]) .. " torches crafted")
        check("T3p: no work chest left over a home, nothing spilled from one", get(0, 1, 8) == nil and get(0, 1, 16) == nil
            and (CHEST_SPILLED or 0) == 0, tostring((get(0, 1, 8) or get(0, 1, 16) or {}).name) .. ", " .. tostring(CHEST_SPILLED) .. " spilled")
        check("T3p: the pickaxe back on", EQ.right == "minecraft:diamond_pickaxe", tostring(EQ.right))
        check("T3p: the tunnel done", jobState() == "done", tostring(jobState()))
        check("T3p: back at the start", atStart())
    else
        check("T3: no room in home 1's chest to craft in", logHas("^Not crafting: no room in the chest to work in"))
        check("T3: crafted at home 2 as soon as it was built, before its segment was dug",
            logHas("^Crafting 2 chests and 0 torches at home 2") and leftWhenCrafted == 2 * 2 * 8,
            tostring(leftWhenCrafted) .. " blocks of the next segment left when it crafted")
        check("T3: the tunnel done", jobState() == "done", tostring(jobState()))
        check("T3: back at the start", atStart())
    end
end

--------------------------------------------------------------------------
-- T4. little wood, and chests to come from the tunnel behind: 6 chests, a
--     crafting table, one torch and 18 planks.  At the start, short of torches,
--     the planks make sticks and torches, not the two chests they would
--     also make (it has chests for two more homes); out of chests for home
--     6, with homes 1 to 4 holding chests a haul frees, the 16 planks left
--     are not made into chests and no wood is gathered: it hauls, the way
--     out brings the chests, and the planks come home with the supplies.
--     (Before, every plank went into chests, more chests then came back
--     from the tunnel, and the rest of the tunnel was dark.)  That is with
--     mine.pack off.  T4p, with it on (the default): the valuables go
--     forward with the supplies, so the homes behind are empty as it
--     leaves them, and at home 4 the chest holds a load of whole stacks
--     (16 of them: four a home; a load is 14 slots or so, with nothing
--     carried to unpack at the start with: mine.unpack is off), which goes
--     to the start at once; the way out brings the chests of homes 1 to 3,
--     so it never runs out of
--     chests at all.  The outcome is the same: no wood made into chests,
--     none gathered, no wait at the start, home 6 built, never out of
--     torches.
--------------------------------------------------------------------------
for _, pack in ipairs({ false, true }) do
    local T4 = pack and "T4p" or "T4"
    local start = stock(6, 128, 1)
    start[#start + 1] = { name = "minecraft:crafting_table", count = 1 }
    start[#start + 1] = { name = "minecraft:oak_planks", count = 18 }
    setup(start)
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 4000, 4000, 0, 0, 0
    ONPRINT = function(line)
        local k = tonumber(line:match("^Built home (%d) at"))
        if not k or k > 5 then return end
        local c, s = chestAt(-1, 0, 8 * k), 1
        for i = 1, 4 do
            while c[s] do s = s + 1 end
            assert(s <= Mine.SIZE, "no room in home " .. k .. "'s chest for the scenario's valuables")
            c[s] = { name = "modded:gem" .. (k * 20 + i), count = 64 }
        end
    end
    ONSLEEP = function()           -- (a wait at the start: the run ends there)
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.pack"] = pack }, function() run("2", "2", "56", "--spacing", "8") end)
    ONPRINT, ONSLEEP = nil, nil
    check(T4 .. ": with chests enough, the wood made torches before the first segment, and no chests",
        logHas("^Crafting 0 chests and 4 torches at home 0") and logCount("^Crafting [1-9]%d* chests") == 0,
        logCount("^Crafting [1-9]%d* chests") .. " crafts of chests")
    if pack then
        local standing = 0
        for k = 1, 4 do if chestAt(-1, 0, 8 * k) then standing = standing + 1 end end
        check("T4p: a load of whole stacks hauled from home 4 as soon as it was packed, the way out bringing the emptied homes' chests",
            logHas("A load of valuables is packed at home 4: back to the start")
            and logHas("chests back from the homes behind on the way out"))
        check("T4p: never out of chests: no wood gathered, no wait at the start, and the homes behind gave their chests back",
            not logHas("Out of chests") and not logHas("gathering wood") and not logHas("Waiting at the start")
            and logHas("Took back %d+ emptied valuables chests") and standing == 0,
            standing .. " of homes 1 to 4's chests still standing")
    else
        check(T4 .. ": out of chests for home 6: a haul, not the wood (none gathered)",
            logHas("Out of chests to build the next home: back to the start") and not logHas("gathering wood"))
        check("T4: the way out brought the emptied homes' chests, with no wait at the start",
            logHas("chests back from the homes behind on the way out") and not logHas("Waiting at the start"))
    end
    check(T4 .. ": home 6 built, the tunnel done and never out of torches",
        logHas("Built home 6") and jobState() == "done" and not logHas("Out of torches"), tostring(jobState()))
    check(T4 .. ": the 16 planks left came home with the supplies", count(chestAt(0, 1, 0), "minecraft:oak_planks") == 16,
        count(chestAt(0, 1, 0), "minecraft:oak_planks") .. " planks at the start")
    check(T4 .. ": no chest dug with anything in it", (CHEST_SPILLED or 0) == 0, tostring(CHEST_SPILLED) .. " items spilled")
    check(T4 .. ": back at the start", atStart())
end

--------------------------------------------------------------------------
-- T6. (ADR-0035 D3) chests made ahead: 6 chests (more than the 4 that set
--     off a craft before), torches for many segments, a crafting table and
--     64 planks.  The planks over what the torches' sticks want are made
--     into chests at the start, before the first segment; before, nothing
--     was crafted until it was down to 3 chests.
--------------------------------------------------------------------------
do
    local start = stock(6, 128, 64)
    start[#start + 1] = { name = "minecraft:crafting_table", count = 1 }
    start[#start + 1] = { name = "minecraft:oak_planks", count = 64 }
    setup(start)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 4000, 4000, 0, 0, 0
    withSettings({}, function() run("2", "2", "16", "--spacing", "8") end)
    check("T6: chests made ahead from the planks at the start, with 6 at hand",
        logHas("^Crafting [1-9]%d* chests and %d+ torches at home 0") and jobState() == "done",
        logCount("^Crafting [1-9]%d* chests") .. " crafts of chests, " .. tostring(jobState()))
    check("T6: back at the start", atStart())
end
