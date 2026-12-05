-- sim/mine_homes.lua
--
-- `mine` keeping going (ADR-0014): a home chest that fills grows into a
-- double chest (a second chest beside it joins it), the valuables one
-- picked up again once a haul has emptied it; a full bulk chest with no
-- chest to spare throws the overflow away instead of stopping; a full
-- valuables chest with nothing to grow sends it hauling to the start and
-- back out, and only a full start stops it; hauling every N homes;
-- waiting at the start for chests, carrying on once they're there; the
-- same tunnel asked for again carried on (not dug again), and a finished
-- one carried on when the length asked for is longer; and the supplies
-- coming home, at the end of a finished tunnel and with `mine haul
-- --supplies`.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
MINE_DEFAULTS = { ["mine.bulkEvery"] = 1 }   -- (written for a bulk chest at every home, as before ADR-0029)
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

local function fresh(chests, coal, opts)
    opts = opts or {}
    setup(stock(chests, coal))
    if opts.bigStart then
        set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
        set(0, -1, 0, Mine.bigChest())
    end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED = 2000, 2000, 0, 0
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

-- 30 kinds of ore in the last segment's floor-level lane, a stack each
-- of their own: more kinds than a single chest has slots, with the
-- supplies in it too
local KINDS = 30
local function oreField(z0, kinds)
    for i = 1, kinds or KINDS do
        local z = z0 + (i - 1) % 8
        local x = math.floor((i - 1) / 8) % 2
        local y = math.floor((i - 1) / 16)
        set(x, y, z, { name = "modded:gem" .. i .. "_ore" })
    end
end
local function oresAt(c)
    local _, n = contents(c)
    local k = 0
    for name in pairs(n) do if name:find("^modded:gem%d+_ore$") then k = k + 1 end end
    return k
end

--------------------------------------------------------------------------
-- 1. a 6x6 tunnel, homes every 48: the second segment's bulk (6x6x48,
--    over 1700 blocks) is more than one chest holds; with chests to
--    spare, home 1's bulk chest grows into a double chest (z=47 and 48),
--    nothing is thrown away, and it isn't a stop
fresh(10, 64, { bigStart = true })
run("6", "6", "96", "--spacing", "48")
local bulk1, bulk2 = chestAt(0, -1, 48), chestAt(0, -1, 47)
check("bulk chest grown: a double chest under the floor at z=47 and 48", bulk1 and bulk1 == bulk2 and Mine.sizeOf(bulk1) == 54
    and logHas("Home 1's bulk chest is a double chest now"), tostring(bulk1 and Mine.sizeOf(bulk1)))
check("its first half fuller than one chest holds", bulk1 and (function()
    local n = 0
    for s = 1, 54 do if bulk1[s] then n = n + 1 end end
    return n > 27
end)())
check("nothing thrown away, nothing spilled", (THROWN or 0) == 0 and (CHEST_SPILLED or 0) == 0,
    (THROWN or 0) .. " thrown, " .. (CHEST_SPILLED or 0) .. " spilled")
check("done, not stopped", jobState() == "done" and logHas("^Done") and logHas("Grew 1 home chests"), tostring(jobState()))
check("tunnel dug", leftIn(0, 5, 0, 5, 1, 96) == 0, leftIn(0, 5, 0, 5, 1, 96) .. " blocks left")
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 2. the same with only the chests the home takes: nothing to grow it
--    with, so the bulk that doesn't fit is thrown away behind the home
--    (it would despawn) and the run goes on to the end
fresh(2, 64, { bigStart = true })
run("6", "6", "96", "--spacing", "48")
local thrownAt = Mine.GROUND["0,0,47"] or {}
check("no chest to spare: the bulk chest stays single", chestAt(0, -1, 47) == nil and Mine.sizeOf(chestAt(0, -1, 48)) == 27)
check("the overflow thrown away behind the home, and said", (THROWN or 0) > 0 and #thrownAt > 0
    and logHas("Threw away %d+ bulk blocks"), (THROWN or 0) .. " thrown")
check("done, not stopped", jobState() == "done" and not logHas("is full"), tostring(jobState()))
check("back at the start", atStart())

-- 3. 2x2, homes every 8, 24 long, 30 kinds of ore in the last segment
--    and 10 chests: home 2's valuables chest (supplies and all) runs out
--    of slots, grows into a double chest in the wall at z=15, and the
--    run ends done; with mine.haul off (one load at the end, as before a
--    finished tunnel brought every load home: 3f), what the turtle can't
--    carry back stays in it
fresh(10, 64, { bigStart = true })
oreField(17)
withSettings({ ["mine.haul"] = false }, function() run("2", "2", "24", "--spacing", "8") end)
local val2, val2b = chestAt(-1, 0, 16), chestAt(-1, 0, 15)
check("valuables chest grown: a double chest in the wall at z=15 and 16", val2 and val2 == val2b and Mine.sizeOf(val2) == 54
    and logHas("Home 2's valuables chest is a double chest now"))
check("room above the new half cleared, for a player to open it", get(-1, 1, 15) == nil)
check("done", jobState() == "done", tostring(jobState()))
check("every ore mined", leftIn(0, 1, 0, 1, 17, 24) == 0)
local atStart3 = oresAt(chestAt(0, 1, 0))
check("some kinds back at the start, the rest still in home 2 (more than it carries)",
    atStart3 > 0 and atStart3 < KINDS and logHas("No room to bring back %d+ items from home 2"), atStart3 .. " kinds at the start")

-- 3h. `mine haul`: the rest comes back, and home 2's valuables chest,
--     empty now, gives back its second half (the wall filled, nothing
--     spilled); the chest goes to the start with the supplies
local chestsBefore = count(chestAt(0, 1, 0), "minecraft:chest")
startAt()
run("haul")
check("all 30 kinds at the start", oresAt(chestAt(0, 1, 0)) == KINDS, oresAt(chestAt(0, 1, 0)) .. " kinds")
check("the grown half picked up, the wall filled", chestAt(-1, 0, 15) == nil and get(-1, 0, 15) ~= nil
    and Mine.sizeOf(chestAt(-1, 0, 16)) == 27, tostring((get(-1, 0, 15) or {}).name))
check("nothing spilled from it", (CHEST_SPILLED or 0) == 0, tostring(CHEST_SPILLED))
check("the chest back at the start", count(chestAt(0, 1, 0), "minecraft:chest") == chestsBefore + 1,
    chestsBefore .. " before, " .. count(chestAt(0, 1, 0), "minecraft:chest") .. " after")
check("back at the start", atStart())

-- 3f. (the SampleWorld sim of 0.70.0: a finished 400-block tunnel brought one load home and left 11,177 of its
--     12,658 valuables in the homes) the same tunnel with mine.haul on, as it is unless turned off: finished, it
--     brings every load home.  The first walk back, then the supplies with valuables in the room they leave, then
--     out again for the rest; home 2's emptied second chest comes back too, and its wall is filled (with a block
--     taken along from the start's bulk chest: the supplies trip carries none)
fresh(10, 64, { bigStart = true })
oreField(17)
run("2", "2", "24", "--spacing", "8")
local gemsLeft = 0
for _, k in ipairs({ 1, 2 }) do gemsLeft = gemsLeft + oresAt(chestAt(-1, 0, 8 * k)) end
check("a finished tunnel, more valuables than one load: all 30 kinds at the start, none in the homes",
    oresAt(chestAt(0, 1, 0)) == KINDS and gemsLeft == 0 and jobState() == "done",
    oresAt(chestAt(0, 1, 0)) .. " kinds at the start, " .. gemsLeft .. " in the homes")
check("...in more than one load, and nothing said left behind", logHas("Home 2's valuables chest is a double chest now")
    and logCount("Walking back to the start") >= 2 and not logHas("No room to bring back"),
    logCount("Walking back to the start") .. " walks back")
check("...the supplies at the start too", logHas("The supplies are at the start")
    and count(chestAt(0, 1, 0), "minecraft:chest") >= 6, count(chestAt(0, 1, 0), "minecraft:chest") .. " chests")
check("...home 2's second chest picked up, the wall filled, nothing spilled", chestAt(-1, 0, 15) == nil
    and get(-1, 0, 15) ~= nil and (CHEST_SPILLED or 0) == 0, tostring((get(-1, 0, 15) or {}).name))
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 3s. (the owner, 2026-11-30: a 6x6's homes kept double chests holding a single chest's worth) 27 kinds of ore in
--     home 2's segment and the supplies are more than one chest holds: home 2's valuables chest grows.  Once home 3
--     is built and the supplies have gone on to it, what's left fits in one chest: all of it into the home's own
--     half, the other half dug and taken on, the wall filled, nothing spilled.  Grown at z=15 (z-1), and with a
--     torch at z=15 at z=17 (z+1), so the home's half is the second and then the first (the game's left and right).
local function gems()
    local n = 0
    for _, c in ipairs(Mine.chests()) do
        local _, have = contents(c.inv)
        for name, k in pairs(have) do if name:find("^modded:gem%d+_ore$") then n = n + k end end
    end
    for s = 1, 16 do
        local it = Mine.inv[s]
        if it and it.name:find("^modded:gem%d+_ore$") then n = n + it.count end
    end
    return n
end
for _, torch in ipairs({ false, true }) do
    local at = torch and 17 or 15
    fresh(10, 64, { bigStart = true })
    oreField(17, 27)
    if torch then set(-1, 0, 15, { name = "minecraft:torch" }) end
    local halves
    ONPRINT = function(line)
        if not halves and line:find("is a double chest now", 1, true) then
            local ok, d = Mine.inspectAt(-1, 0, 16)
            halves = ok and d.state.type
        end
    end
    -- (a column at a time: the stacks are counted for when the inventory fills that way)
    withSettings({ ["mine.bottomUp"] = false }, function() run("2", "2", "32", "--spacing", "8") end)
    ONPRINT = nil
    local tag = string.format("(grown at z=%d, the home's half %s) ", at, tostring(halves))
    check(tag .. "home 2's valuables chest grew, and shrank again on leaving for home 3",
        logHas("Home 2's valuables chest is a double chest now %(z=16 and " .. at .. "%)")
        and logHas("Home 2's valuables chest is a single chest again") and logHas("Made 1 double valuables chests single"),
        tostring(jobState()))
    check(tag .. "...the other half dug, the wall filled, a single chest left", chestAt(-1, 0, at) == nil
        and get(-1, 0, at) ~= nil and Mine.sizeOf(chestAt(-1, 0, 16)) == 27, tostring((get(-1, 0, at) or {}).name))
    check(tag .. "...nothing spilled, every ore kept", (CHEST_SPILLED or 0) == 0 and gems() == 27,
        (CHEST_SPILLED or 0) .. " spilled, " .. gems() .. " of 27 ores")
    check(tag .. "done", jobState() == "done" and atStart(), tostring(jobState()))
end

-- 4. the same with only the 4 chests the two homes take: home 2's
--    valuables chest can't grow, so when it's full the turtle hauls
--    everything to the start and goes back out to carry on (mine.haul)
fresh(4, 64, { bigStart = true })
oreField(17)
run("2", "2", "24", "--spacing", "8")
check("full: hauled to the start and back out, then on", logHas("The valuables chest at home 2 %(z=16%) is full: back to the start")
    and logHas("Back out to home 2") and logHas("Hauled to the start %d+ times"))
check("done, not stopped", jobState() == "done" and logHas("^Done"), tostring(jobState()))
check("all 30 kinds at the start", oresAt(chestAt(0, 1, 0)) == KINDS, oresAt(chestAt(0, 1, 0)) .. " kinds")
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 4s. ...with a single chest at the start, the haul can't put it all
--     there: the start's chest being full is what stops it
fresh(4, 64)
oreField(17)
run("2", "2", "24", "--spacing", "8")
check("the start full: stopped, saying so", jobState() == "stopped" and logHas("The chests at the start are full"),
    tostring(jobState()))

-- 4n. mine.haul off: a full valuables chest stops it, as before, and the
--     message names the chest
fresh(4, 64, { bigStart = true })
oreField(17)
withSettings({ ["mine.haul"] = false }, function() run("2", "2", "24", "--spacing", "8") end)
check("mine.haul off: stopped, naming the valuables chest", jobState() == "stopped"
    and logHas("The valuables chest at home 2 %(z=16%) is full%."), tostring(jobState()))

-- 5. mine.haulEvery = 1: after each home it builds, it hauls to the start
--    and goes back out
fresh(10, 64, { bigStart = true })
withSettings({ ["mine.haulEvery"] = 1 }, function() run("2", "2", "24", "--spacing", "8") end)
check("hauled after home 1 and after home 2", logCount("hauling every 1 homes") == 2 and logHas("Hauled to the start 2 times"),
    logCount("hauling every 1 homes") .. " hauls")
check("done", jobState() == "done", tostring(jobState()))
check("back at the start", atStart())

-- 6. out of chests for home 2: back to the start to wait (it says so),
--    two chests put in while it waits, and it goes back out and carries
--    on to the end
fresh(2, 64, { bigStart = true })
ONSLEEP = function()
    table.insert(chestAt(0, 1, 0), { name = "minecraft:chest", count = 2 })
    ONSLEEP = nil
end
run("2", "2", "24", "--spacing", "8")
check("waited at the start for chests, once", logHas("it needs 2 more chests") and logHas("Waiting at the start")
    and SLEPT == 60, tostring(SLEPT) .. " s")
check("then on: home 2 built, done", logHas("Built home 2") and jobState() == "done", tostring(jobState()))
check("tunnel dug", leftIn(0, 1, 0, 1, 1, 24) == 0, leftIn(0, 1, 0, 1, 1, 24) .. " blocks left")
check("back at the start", atStart())

-- 6n. mine.wait off: it stops instead, as before
fresh(2, 64, { bigStart = true })
withSettings({ ["mine.wait"] = false }, function() run("2", "2", "24", "--spacing", "8") end)
check("mine.wait off: out of chests stops it", jobState() == "stopped" and logHas("Stopped because: Out of chests"),
    tostring(jobState()))

-- 7. the same tunnel asked for again with --new: carried on from its
--    last home, the finished part gone over, not dug again; then a
--    fresh 32-long tunnel for comparison
fresh(10, 64, { bigStart = true })
run("2", "2", "16", "--spacing", "8")
check("first: 16 long, done", jobState() == "done")
startAt()
run("2", "2", "32", "--spacing", "8", "--new")
local carriedMoves = Mine.workMoves()
check("--new on the same tunnel: carried on, not started again", logHas("is the same one: carrying it on from home 1"))
check("its finished segment gone over, not dug again", logHas("Going over z=9..16"))
check("dug to 32, done", leftIn(0, 1, 0, 1, 1, 32) == 0 and jobState() == "done", tostring(jobState()))
fresh(10, 64, { bigStart = true })
run("2", "2", "32", "--spacing", "8")
check("...in fewer moves than digging all 32 afresh", carriedMoves < Mine.workMoves(),
    carriedMoves .. " carried on, " .. Mine.workMoves() .. " afresh")

-- 7d. dug to its length already: the same tunnel again says so and
--     nothing moves
startAt()
run("2", "2", "32", "--spacing", "8", "--new")
check("same tunnel, no longer: says it's dug already", logHas("dug to its length %(32%) already") and Mine.moves == 0)

-- 7r. `mine --resume` of the finished tunnel with a longer length in the
--     settings carries it on
startAt()
withSettings({ ["mine.width"] = 2, ["mine.height"] = 2, ["mine.length"] = 40 },
    function() run("--resume") end)
check("--resume, longer now: carried on to 40", logHas("Carrying the finished tunnel on: to 40")
    and leftIn(0, 1, 0, 1, 1, 40) == 0 and jobState() == "done", tostring(jobState()))

-- 8. supplies: a finished tunnel brings its last home's supplies back to
--    the start (but the fuel stock a home keeps); one that stopped
--    leaves them for --resume, and `mine haul --supplies` brings them
fresh(10, 64, { bigStart = true })
run("2", "2", "24", "--spacing", "8")
-- (ADR-0028: and home 1's valuables chest, taken back on the walk back: 6 spare and 1)
check("finished: the spare chests back at the start, none in the last home",
    count(chestAt(-1, 0, 16), "minecraft:chest") == 0 and count(chestAt(0, 1, 0), "minecraft:chest") == 7
    and logHas("The supplies are at the start"), count(chestAt(0, 1, 0), "minecraft:chest") .. " at the start")
check("the last home keeps its fuel stock", count(chestAt(-1, 0, 16), "minecraft:coal") == 8,
    tostring(count(chestAt(-1, 0, 16), "minecraft:coal")))
fresh(6, 64, { bigStart = true })
for x = 0, 1 do for y = 0, 1 do set(x, y, 21, { name = "minecraft:bedrock" }) end end
run("2", "2", "--spacing", "8")
check("stopped (bedrock): the supplies stay in the last home", jobState() == "stopped"
    and count(chestAt(-1, 0, 16), "minecraft:chest") == 2, tostring(count(chestAt(-1, 0, 16), "minecraft:chest")))
startAt()
run("haul", "--supplies")
-- (ADR-0028: the 2 spare, and home 1's valuables chest, taken back when it stopped)
check("`mine haul --supplies`: they come to the start", count(chestAt(-1, 0, 16), "minecraft:chest") == 0
    and count(chestAt(0, 1, 0), "minecraft:chest") == 3 and logHas("The supplies are at the start"),
    count(chestAt(0, 1, 0), "minecraft:chest") .. " at the start")
check("back at the start", atStart())

-- 9. walking back with its stack of filler kept (for water on the way),
--    at a home whose valuables chest holds bulk of the same kind and whose
--    bulk chest is full: what it took out of the valuables chest goes back
--    in, and no more (its own filler isn't put in a valuables chest)
fresh(4, 64, { bigStart = true })
for x = 0, 1 do for y = 0, 1 do set(x, y, 21, { name = "minecraft:bedrock" }) end end
withSettings({ ["mine.wait"] = false }, function() run("2", "2", "--spacing", "8") end)
local bulkHome2 = chestAt(0, -1, 16)
for s = 1, 27 do bulkHome2[s] = { name = "minecraft:dirt", count = 64 } end
table.insert(chestAt(-1, 0, 16), { name = "minecraft:cobblestone", count = 64 })
startAt()
withSettings({ ["mine.wait"] = false }, function() run("--resume") end)
check("bulk in a valuables chest, bulk chest full: only what it took goes back",
    count(chestAt(-1, 0, 16), "minecraft:cobblestone") == 64, tostring(count(chestAt(-1, 0, 16), "minecraft:cobblestone")))
check("back at the start", atStart())

-- 10. hauling far out (every 16 homes, z=256), carrying no coal (in the
--     field it goes into torches) and the start's top chest out of it (it
--     all went out with the supplies): the fuel in the tunnel's homes fills
--     the tank on the way back, and it goes back out without asking for
--     more at the start; the stock it took from a home is put back on the
--     way out from the start's top chest; only a tunnel with none left has
--     it ask
local function farHaul(emptyHomes, topUp, loot, more)
    fresh(40, 200, { bigStart = true })
    FUEL, LOWEST = 300, 300
    local hauling = false
    ONPRINT = function(line)
        if hauling or not line:find("back to the start with the valuables", 1, true) then return end
        hauling = true
        for s = 1, 16 do
            if Mine.inv[s] and Mine.inv[s].name == "minecraft:coal" then Mine.inv[s] = nil end
        end
        for k = 1, 16 do
            if emptyHomes(k) then
                local c = chestAt(-1, 0, 16 * k)
                for s = 1, Mine.SIZE do
                    if c[s] and c[s].name == "minecraft:coal" then c[s] = nil end
                end
            end
        end
        if topUp then table.insert(chestAt(0, 1, 0), { name = "minecraft:coal", count = topUp }) end
        for k = 1, 16 do
            for _ = 1, (loot and loot(k) or 0) do table.insert(chestAt(-1, 0, 16 * k), { name = "minecraft:diamond", count = 64 }) end
        end
    end
    local chosen = { ["mine.haulEvery"] = 16, ["mine.wait"] = false }
    for k, v in pairs(more or {}) do chosen[k] = v end
    withSettings(chosen, function() run("2", "2", "264", "--spacing", "16") end)
    ONPRINT = nil
    return hauling
end
local function homeCoal(k) return count(chestAt(-1, 0, 16 * k), "minecraft:coal") end
local function never() return false end

local hauled = farHaul(never)
check("far haul, no coal on board: the supplies in its home take it back out, no wait at the start",
    hauled and logHas("Fuel from the homes on the way") and not logHas("put fuel in the start's top chest")
    and jobState() == "done", tostring(jobState()))
-- (ADR-0028) the homes behind held only their fuel stock: their valuables chests are taken back, the stock aboard;
-- (ADR-0031) but not home 8's, a fuel stash (homes every 16: a stash every 8th home)
check("...the homes behind: their emptied valuables chests taken back, the stock with them, but not the stash's",
    chestAt(-1, 0, 16) == nil and chestAt(-1, 0, 240) == nil and chestAt(0, -1, 16) ~= nil and chestAt(-1, 0, 128) ~= nil
        and logHas("Took back 14 emptied"),
    tostring(chestAt(-1, 0, 16)) .. ", " .. tostring(chestAt(-1, 0, 240)))
check("back at the start", atStart())

-- (ADR-0035 D1) the same with mine.storeWindow 1 (a store spacing, 8 homes): home 8's stash is behind the window
-- (16 - 8), so the walk back burns its fuel into the tank and takes its chest back too
hauled = farHaul(never, nil, nil, { ["mine.storeWindow"] = 1 })
check("a stash behind the window (mine.storeWindow 1): its fuel burned into the tank, its chest taken back",
    hauled and jobState() == "done" and chestAt(-1, 0, 128) == nil and logHas("Took back 15 emptied")
        and logHas("fuel from the homes behind the window"),
    "chest there: " .. tostring(chestAt(-1, 0, 128) ~= nil) .. ", " .. tostring(jobState()))

-- (ADR-0035 D2) 26 stacks of diamonds put in each home's chest as it's built, no hauls (mine.haul off, mine.pack off:
-- they stay there), 16 coal and 1,200 in the tank: bringing them home is more fuel than it can reach, so before a new segment it says so and
-- looks for more; mine.homeRun off, it doesn't
local function reserveRun(more)
    fresh(40, 16, { bigStart = true })
    FUEL, LOWEST = 1200, 1200
    ONPRINT = function(line)
        local k = tonumber(line:match("^Built home (%d+) at"))
        if k then
            local c = chestAt(-1, 0, 16 * k)
            for s = 1, 26 do if not c[s] then c[s] = { name = "minecraft:diamond", count = 64 } end end
        end
    end
    local chosen = { ["mine.haul"] = false, ["mine.pack"] = false, ["mine.wait"] = false }
    for k, v in pairs(more or {}) do chosen[k] = v end
    withSettings(chosen, function() run("2", "2", "160", "--spacing", "16") end)
    ONPRINT = nil
    return logHas("^The fuel to bring everything home is short")
end
local said = reserveRun()
local saidOff = reserveRun({ ["mine.homeRun"] = false })
check("the fuel to bring everything home short: said before the next segment (mine.homeRun off: not)",
    said and not saidOff, tostring(said) .. ", off " .. tostring(saidOff))

hauled = farHaul(function(k) return k == 16 end)
check("its home out of fuel too: the stocks along the way take it back out",
    hauled and logHas("Fuel from the homes on the way") and not logHas("put fuel in the start's top chest")
    and jobState() == "done", tostring(jobState()))
check("...the stocks came aboard with the chests: none short, none to put back", not logHas("short of their fuel stock"))

hauled = farHaul(function(k) return k == 16 end, 64)
check("...with coal in the start's top chest too: back out without waiting",
    hauled and logHas("Fuel from the homes on the way") and not logHas("short of their fuel stock")
    and not logHas("put fuel in the start's top chest") and jobState() == "done", tostring(jobState()))

hauled = farHaul(function() return true end)
check("no fuel left in the tunnel: it asks at the start", hauled
    and logHas("put fuel in the start's top chest") and jobState() == "stopped", tostring(jobState()))

-- (the field, 2026-11-28) a haul every N homes with more valuables in the homes than the turtle carries: it fills
-- up a few homes into the walk back, and the homes after still give it fuel (a full inventory used to leave it no
-- slot to take fuel into: it reached the start short and asked for fuel there, with every home stocked); and a haul
-- every N homes brings one load, the rest left in the homes for the next (it used to walk out again for each load,
-- twice the tunnel's length a trip)
hauled = farHaul(function(k) return k == 16 end, nil, function() return 4 end)
check("(field) a periodic haul, the homes holding more than it carries: fuel from the homes after it filled up, "
    .. "none asked for at the start", hauled and logHas("Fuel from the homes on the way")
    and not logHas("put fuel in the start's top chest") and jobState() == "done", tostring(jobState()))
-- (the tunnel's end is another matter: finished, it goes out again for the rest: 3f)
local restBefore = false
for _, l in ipairs(Mine.log) do
    if l:find("for the rest", 1, true) then restBefore = true end
    if l:find("Back out to home 16", 1, true) then break end
end
check("(field) ...one load: no trips out again for the rest, which stays in the homes for the next haul",
    not restBefore and logHas("stay in their homes for the next haul")
    and count(chestAt(-1, 0, 256), "minecraft:diamond") == 0, count(chestAt(-1, 0, 256), "minecraft:diamond") .. " diamonds left in home 16")
check("back at the start", atStart())

-- 10b. (the SampleWorld sim of 0.70.0: its working home dry at z=1584, it walked to the start, where there was no
--      fuel either, and back out 15 times on what the homes it passed gave it) the working home (9, z=144) dry, no
--      coal aboard and a tank with the way back and a little: the fuel is in the homes behind (8 coal each).  It
--      takes theirs, the nearest first, and carries on, with no walk to the start; and the next trip out from the
--      start (a haul after home 10, coal in the top chest by then) fills home 8, a fuel stash, to its 64 (the other
--      homes' chests, empty, were taken back on the way)
fresh(40, 200, { bigStart = true })
FUEL, LOWEST = 300, 300
local dried, stashAfter, behindAfter = false, nil, nil
ONPRINT = function(line)
    if not dried and line:find("Built home 9 ", 1, true) then
        dried = true
        for s = 1, 16 do
            if Mine.inv[s] and Mine.inv[s].name == "minecraft:coal" then Mine.inv[s] = nil end
        end
        local c = chestAt(-1, 0, 144)
        for s = 1, Mine.SIZE do
            if c[s] and c[s].name == "minecraft:coal" then c[s] = nil end
        end
        FUEL = 144 + 60
        table.insert(chestAt(0, 1, 0), { name = "minecraft:coal", count = 64 })
        table.insert(chestAt(0, 1, 0), { name = "minecraft:coal", count = 64 })
    end
    if line:find("Fuel from the homes behind", 1, true) and not stashAfter then
        stashAfter, behindAfter = count(chestAt(-1, 0, 128), "minecraft:coal"), count(chestAt(-1, 0, 112), "minecraft:coal")
    end
end
withSettings({ ["mine.haulEvery"] = 10, ["mine.wait"] = false }, function() run("2", "2", "168", "--spacing", "16") end)
ONPRINT = nil
local lowWalk = false
for _, l in ipairs(Mine.log) do
    if l:find("Low on fuel: back to the start", 1, true) or l:find("Not enough fuel", 1, true) then lowWalk = true end
end
check("a dry working home, fuel in the homes behind: taken from them, no walk to the start for it",
    dried and logHas("Fuel from the homes behind %(8 back to %d+%)") and not lowWalk and jobState() == "done", tostring(jobState()))
check("...the nearest homes' fuel went into the tank (home 8's and home 7's chests have none)",
    stashAfter == 0 and behindAfter == 0, tostring(stashAfter) .. " and " .. tostring(behindAfter) .. " coal")
check("...and the next trip out from the start filled the stash (home 8) to its 64",
    logHas("Home 10 built %(hauling every 10 homes%)") and count(chestAt(-1, 0, 128), "minecraft:coal") == 64,
    count(chestAt(-1, 0, 128), "minecraft:coal") .. " coal in home 8")
check("tunnel dug", leftIn(0, 1, 0, 1, 1, 168) == 0, leftIn(0, 1, 0, 1, 1, 168) .. " blocks left")
check("back at the start", atStart())
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 11. (the field, 2026-11-30) a restart caught the turtle on its walk out, at an earlier home, short of the fuel to
--     get out to the last home and back; the fuel is at the start: it goes back for it (collecting on the way) and
--     walks out from there.  It used to stop there, asking for fuel in that home, and walk back to the start anyway.
fresh(8, 128, { bigStart = true })
withSettings({ ["mine.wait"] = false, ["mine.takeBack"] = false }, function() run("2", "2", "--spacing", "8") end)
check("four homes, then out of chests", logHas("Built home 4") and logHas("Out of chests"))
for s = 1, Mine.SIZE do
    local it = chestAt(-1, 0, 8)[s]
    if it and it.name == "minecraft:coal" then chestAt(-1, 0, 8)[s] = nil end
end
table.insert(chestAt(0, 1, 0), { name = "minecraft:coal", count = 64 })
startAt()
run("reset", "--home", "1")
FUEL = 58                    -- (enough to walk home from home 1, not to go out to home 4 and back)
for _, it in ipairs(stock(2, 0)) do table.insert(chestAt(0, 1, 0), it) end
ONSLEEP = function()           -- (an endless tunnel: out of chests at last, it waits at the start; stopped there)
    ONSLEEP = nil
    STOPPED_HERE = true
    error("Terminated", 0)
end
local carried
ONPRINT = function(line)
    if carried == nil and line:find("Out to home 4 along", 1, true) then
        carried = 0
        for sl = 1, 16 do
            if Mine.inv[sl] and Mine.inv[sl].name == "minecraft:coal" then carried = carried + Mine.inv[sl].count end
        end
    end
end
withSettings({ ["mine.takeBack"] = false }, function() run("--resume") end)
ONPRINT = nil
check("(the owner) ...from the start it carries only the fuel its chests' homes take (one here), not the start's stock",
    carried ~= nil and carried <= 8, tostring(carried) .. " coal carried out")
check("resumed at home 1 short of fuel: back to the start for it, then out to home 4",
    logHas("to the start for fuel first") and logHas("Back at home 4") and not logHas("Put some in home"),
    tostring(jobState()))

-- 12. (the field, 2026-11-30) supplies more than one load, far out: the check before going back for the rest counted
--     the way to the start twice, and at home 149 (z=2384) left the rest behind.  Here 900 chests (14 stacks), homes
--     every 64: from home 10 (z=640) on it wanted more than the tank is filled to.  Now every load goes forward.
fresh(900, 640, { bigStart = true })
withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 0 }, function() run("2", "2", "832", "--spacing", "64") end)
check("(field) far out, the supplies go forward in as many loads as they take: none left behind for want of fuel",
    not logHas("Not enough fuel to fetch the rest") and logHas("Built home 12"), tostring(jobState()))

-- 13. (the field, 2026-11-30) resumed from the start far out, with chests for many homes: it took one segment's fuel
--     from the start (0.62.2), so at z=2400 it walked the tunnel back for fuel after a segment, the start's top chest
--     full of it.  Here homes every 64, out of chests at home 2 (z=128), then 20 chests (10 homes) and 640 coal at
--     the start: it carries the fuel for the 10 homes, and digs the tunnel to its end (z=832) without a walk back.
fresh(4, 64, { bigStart = true })
withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 0 }, function() run("2", "2", "832", "--spacing", "64") end)
check("two homes, then out of chests", logHas("Built home 2") and logHas("Out of chests"), tostring(jobState()))
for _, it in ipairs(stock(20, 640)) do table.insert(chestAt(0, 1, 0), it) end
startAt()
FUEL = 300
local coalOut
ONPRINT = function(line)
    if coalOut == nil and line:find("Out to home 2 along", 1, true) then
        coalOut = 0
        for sl = 1, 16 do
            if Mine.inv[sl] and Mine.inv[sl].name == "minecraft:coal" then coalOut = coalOut + Mine.inv[sl].count end
        end
    end
end
withSettings({ ["mine.haulEvery"] = 0 }, function() run("--resume") end)
ONPRINT = nil
check("(field) from the start it carries the fuel for the homes its chests will build",
    coalOut ~= nil and coalOut >= 70, tostring(coalOut) .. " coal carried out")
check("(field) ...so no walks back for fuel: the ten homes built, the tunnel done",
    logCount("Low on fuel: back to the start") == 0 and logHas("Built home 12") and jobState() == "done",
    logCount("Low on fuel: back to the start") .. " walks back for fuel, " .. tostring(jobState()))

-- 14. (ADR-0029, the owner) one chest a home: 2x2, homes every 8, 160 long (19 homes; its end at z=160 isn't
--     one): a bulk chest only at every 16th home (about every 128 blocks), the excess bulk thrown away
MINE_DEFAULTS = nil
fresh(30, 640, { bigStart = true })
withSettings({ ["mine.wait"] = false }, function() run("2", "2", "160", "--spacing", "8") end)
local bulkChests = {}
for k = 1, 20 do if chestAt(0, -1, 8 * k) then bulkChests[#bulkChests + 1] = k end end
check("(ADR-0029) a bulk chest only at home 16", #bulkChests == 1 and bulkChests[1] == 16, table.concat(bulkChests, " "))
check("...the excess bulk thrown away, the run done", (THROWN or 0) > 0 and jobState() == "done",
    (THROWN or 0) .. " thrown, " .. tostring(jobState()))
Mine.checkHomes(8, 19)
check("back at the start", atStart())

-- 14b. the bulk haul mode: a bulk chest at every home, and the walk back at the end brings their bulk to the start
--      and takes back the bulk chests it empties (not the last home's)
fresh(30, 640, { bigStart = true })
withSettings({ ["mine.wait"] = false, ["mine.bulkHaul"] = true }, function() run("2", "2", "80", "--spacing", "8") end)
local left = {}
for k = 1, 10 do if chestAt(0, -1, 8 * k) then left[#left + 1] = k end end
local _, under = contents(chestAt(0, -1, 0))
check("(ADR-0029) bulk haul: the bulk chests emptied and taken back on the walk back, but the last home's (9)",
    #left == 1 and left[1] == 9 and logHas("took back 8 emptied bulk chests"), table.concat(left, " "))
check("...their bulk at the start", (under["minecraft:cobblestone"] or 0) + (under["minecraft:cobbled_deepslate"] or 0)
    + (under["minecraft:andesite"] or 0) + (under["minecraft:granite"] or 0) + (under["minecraft:diorite"] or 0) > 64,
    (contents(chestAt(0, -1, 0))))
check("...nothing thrown away", (THROWN or 0) == 0, (THROWN or 0) .. " thrown")
check("back at the start", atStart())

-- 15. (ADR-0031, the owner) a tunnel that digs far more fuel than it burns: a 2x2 lined with coal blocks for 96
--     blocks (384 of them, 307,200 fuel), homes every 32 (a fuel stash every 4th home).  Turtle 40's leading chest
--     held about 22 stacks of coal: each move on carried every bit of it forward.  Now no more than 9 stacks of
--     coal's worth (46,080) goes forward, the overflow stays behind, and the walk back brings the excess to the start,
--     leaving each home its stock, the stash its 64 coal's worth (a haul after home 5: the way back out tops it up).
fresh(20, 64, { bigStart = true })
for z = 1, 96 do for x = 0, 1 do for y = 0, 1 do set(x, y, z, { name = "minecraft:coal_block" }) end end end
local leadFuel, worstLead = {}, 0
local function fuelIn(c)
    local _, n = contents(c)
    return (n["minecraft:coal"] or 0) * 80 + (n["minecraft:coal_block"] or 0) * 800
end
ONPRINT = function(line)
    local k = tonumber(line:match("^Built home (%d+)"))
    if k then
        leadFuel[k] = fuelIn(chestAt(-1, 0, 32 * k))
        worstLead = math.max(worstLead, leadFuel[k])
    end
end
withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 5 }, function() run("2", "2", "192", "--spacing", "32") end)
ONPRINT = nil
check("(ADR-0031) coal-rich: every new leading home got at most 9 stacks of coal's worth (46,080)",
    worstLead > 0 and worstLead <= 46080 and leadFuel[5] ~= nil, "the most: " .. worstLead)
local atStartFuel = fuelIn(chestAt(0, 1, 0)) + fuelIn(chestAt(0, -1, 0))
check("...the excess brought back to the start", atStartFuel > 100000, atStartFuel .. " fuel at the start")
check("...the stash (home 4) keeps 64 coal's worth, and its chest", chestAt(-1, 0, 128) ~= nil
    and fuelIn(chestAt(-1, 0, 128)) >= 5120 and fuelIn(chestAt(-1, 0, 128)) < 5120 + 800,
    tostring(chestAt(-1, 0, 128) and fuelIn(chestAt(-1, 0, 128))))
local over = {}
for k = 1, 3 do
    local c = chestAt(-1, 0, 32 * k)
    if c and fuelIn(c) > 8 * 800 then over[#over + 1] = k .. ": " .. fuelIn(c) end
end
check("...the other homes behind keep no more than their stock", #over == 0, table.concat(over, ", "))
check("...done, back at the start", jobState() == "done" and atStart(), tostring(jobState()))

-- 15b. (ADR-0031, the SampleWorld sim of 0.69.0) the cap is 9 stacks of coal, but a load is only what fits aboard
--      beside the chests and the rest: capped, it took one load forward and never went back for more, and a 6x6 with
--      shafts ran out at the front, walking back to the start 46 times (home 52, where 0.64 reached 71).  Here home 1
--      gets 16 stacks of coal: home 2 should get 9 stacks, in as many loads as it takes, and no more.
fresh(20, 64, { bigStart = true })
local home2Fuel
ONPRINT = function(line)
    if line:find("^Built home 1 ") then
        for _ = 1, 16 do table.insert(chestAt(-1, 0, 32), { name = "minecraft:coal", count = 64 }) end
        -- (and supplies that fill most of a load, as in the field: 8 stacks of chests)
        for _ = 1, 8 do table.insert(chestAt(-1, 0, 32), { name = "minecraft:chest", count = 64 }) end
    elseif line:find("^Built home 2 ") then
        home2Fuel = fuelIn(chestAt(-1, 0, 64))
    end
end
withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 0 }, function() run("2", "2", "96", "--spacing", "32") end)
ONPRINT = nil
check("(ADR-0031) plain coal: the new leading home gets its 9 stacks, in as many loads as it takes, no more",
    home2Fuel ~= nil and home2Fuel >= 8 * 64 * 80 and home2Fuel <= 46080, tostring(home2Fuel))

-- 15c. (the SampleWorld sim, 2026-11-30: with the tank filled from lava, the coal to spare filled the start's top
--      chest, 50 stacks of it, and the run stopped there: "the chests at the start are full")  15's tunnel again,
--      the start's top chest holding 44 stacks of coal already, so under START_FREE (20) slots free: the walks back
--      bring it no more fuel, the excess stays in the homes behind, and the run ends done.
do
    fresh(20, 64, { bigStart = true })
    for z = 1, 96 do for x = 0, 1 do for y = 0, 1 do set(x, y, z, { name = "minecraft:coal_block" }) end end end
    for _ = 1, 44 do table.insert(chestAt(0, 1, 0), { name = "minecraft:coal", count = 64 }) end
    local before = fuelIn(chestAt(0, 1, 0))
    withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 5 }, function() run("2", "2", "192", "--spacing", "32") end)
    local after, behind, used = fuelIn(chestAt(0, 1, 0)), 0, 0
    for k = 1, 5 do
        local c = chestAt(-1, 0, 32 * k)
        if c then behind = behind + fuelIn(c) end
    end
    for _, it in pairs(chestAt(0, 1, 0)) do if type(it) == "table" and it.name then used = used + 1 end end
    check("(the start short of room) the fuel to spare stays in the homes behind, not brought to the start",
        behind > 100000 and after - before < 100000, behind .. " fuel in the homes; at the start " .. before .. " then " .. after)
    check("...the start's top chest not filled, and the run done", used < 54 and jobState() == "done" and atStart()
        and not logHas("chests at the start are full"), used .. " of 54 slots, " .. tostring(jobState()))
end
