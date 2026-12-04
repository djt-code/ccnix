-- sim/mine_spurs.lua
--
-- `mine` digging spurs (ADR-0033): tunnels one block wide dug sideways out
-- of a finished segment.  Short of bulk blocks for a shell in a lake, with
-- none in the homes or at the start, it digs a spur three high in the dry
-- segment before the lake rather than going back to the start.  Short of
-- fuel, with a Geo Scanner, it digs a spur out past what the tunnel's
-- scans saw, scans a cube no scan has seen and fetches its coal; once its
-- spurs together found less fuel than they spent, the hunt ends.  Water met on the way
-- out is sealed, the spur given up, and another place tried.  These run
-- with mine.spurDeep=0 (spurs first, as deep in a tunnel).
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local run = Mine.runner(PROJ)
local get, set, chestAt = Mine.get, Mine.set, Mine.chestAt
local setup, stock = Mine.setup, Mine.stock
local startAt, atStart, jobState = Mine.startAt, Mine.atStart, Mine.jobState
local check, logHas, leftIn = Mine.check, Mine.logHas, Mine.leftIn
local settleWater, isWater = Mine.settleWater, Mine.isWater
local SCANNER = "advancedperipherals:geo_scanner"

local function withSettings(chosen, fn)
    local defaults = {}
    settings = { define = function(name, o) defaults[name] = o.default end,
                 get = function(name) if chosen[name] ~= nil then return chosen[name] end return defaults[name] end,
                 set = function() end, save = function() end }
    fn()
    settings = nil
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

-- Water in the box x0..x1, y0..y1, z1..z2.
local function wetIn(x0, x1, y0, y1, z1, z2)
    local n = 0
    for x = x0, x1 do for y = y0, y1 do for z = z1, z2 do
        if isWater(get(x, y, z)) then n = n + 1 end
    end end end
    return n
end

-- Every bulk block out of the tunnel's chests (the start's and the homes'): a sorting system took them.  `keepStart`:
-- the start's stay.
local function noBulkAnywhere(keepStart)
    for _, c in ipairs(Mine.chests()) do
        for i, it in pairs(keepStart and c.z == 0 and {} or c.inv) do
            if type(i) == "number" and it.name:find("cobble") then c.inv[i] = nil end
        end
    end
end

--------------------------------------------------------------------------
-- 1. Bulk blocks from a spur: a 3x3 tunnel 160 long, homes every 32; a
--    lake from z=100 (home 3's segment, 97..127) on past the end.  As it
--    first runs short of blocks for the shell, every chest's bulk is taken
--    away.  It digs a spur three high half way along home 2's segment
--    (z=80), the dry one before the lake, takes the blocks it digs, fills
--    the spur's foot, and finishes; it never goes back to the start for them.
-- 2. The same with water 4 out from the right wall at z=80: that spur is
--    sealed off and given up, and the next place (the left wall) gives
--    the blocks.
-- 6. The same as 1, with the start's bulk chest still full: the spur comes
--    before the walk back past the dry segment (the SampleWorld sim: a walk
--    back 2,000 blocks through empty homes burnt the fuel the spur needed).
--------------------------------------------------------------------------
for _, case in ipairs({ { name = "1", pocket = false }, { name = "2", pocket = true }, { name = "6", keepStart = true } }) do
    setup(stock(8, 256))
    table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
    lake(-3, 5, -3, 5, 100, 170)
    if case.pocket then lake(6, 9, -1, 3, 78, 82) end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, PLACED = 20000, 20000, 0, 0
    WATERY = true
    settleWater()
    ONPRINT = function(line)
        if line:find("^Out of blocks for the shell") then noBulkAnywhere(case.keepStart) end
    end
    ONSLEEP = function()           -- (a wait at the start: the run ends there)
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "160", "--spacing", "32", "--no-lights") end)
    ONPRINT, ONSLEEP = nil, nil
    WATERY = false
    local S = "S" .. case.name .. ": "
    if case.pocket then
        check(S .. "the spur at z=80 (right wall) met the water: sealed and given up, the place noted",
            logHas("^Spur at z=80 %(right wall%) met water %d+ out: sealed, and given up")
            and (Mine.files["mine.spurs"] or ""):find("bad 80 1", 1, true) ~= nil, Mine.files["mine.spurs"])
        check(S .. "...the left wall's spur gave the blocks", logHas("^Spur for bulk blocks at z=80 %(left wall%): %d+ out, [1-9]%d* bulk"))
        check(S .. "...no water got into the tunnel by the spur: its foot filled", wetIn(0, 2, 0, 2, 1, 96) == 0
            and get(3, 0, 80) ~= nil and get(3, 1, 80) ~= nil and get(3, 2, 80) ~= nil,
            wetIn(0, 2, 0, 2, 1, 96) .. " blocks of water in the tunnel")
    else
        check(S .. "out of bulk blocks in the lake: a spur in the dry segment before it (z=80), not a trip to the start",
            logHas("^Spur for bulk blocks at z=80 %(right wall%): %d+ out, [1-9]%d* bulk blocks")
            and not logHas("^Out of bulk blocks for the shell at z=%d+: back to the start"),
            tostring(logCount("^Spur for bulk")) .. " bulk spurs")
        if case.keepStart then
            check(S .. "...before the walk back to the start's bulk chest, past the dry segment",
                not logHas("^Took %d+ bulk blocks from home 0"))
        end
        check(S .. "...dug three high, its foot filled again", get(4, 0, 80) == nil and get(4, 1, 80) == nil
            and get(4, 2, 80) == nil and get(3, 0, 80) ~= nil and get(3, 1, 80) ~= nil and get(3, 2, 80) ~= nil)
    end
    check(S .. "...the tunnel finished, dry, back at the start", jobState() == "done" and atStart()
        and leftIn(0, 2, 0, 2, 1, 160) == 0 and wetIn(0, 2, 0, 2, 1, 160) == 0,
        tostring(jobState()) .. ", " .. leftIn(0, 2, 0, 2, 1, 160) .. " left, " .. wetIn(0, 2, 0, 2, 1, 160) .. " water")
    check(S .. "...never waited at the start", (SLEPT or 0) == 0, tostring(SLEPT) .. " s")
end

--------------------------------------------------------------------------
-- 3. Fuel from a spur: a 3x3 tunnel 64 long with a Geo Scanner, homes
--    every 32, no coal in the kit and little in the tank.  A seam of coal
--    lies 18 to 22 blocks out from the right wall by the first segment's
--    first place for a fuel spur (z=8: the segment has room for two, 17
--    apart), past what the tunnel's scans see.  Short of fuel at the
--    segment's end, it digs a spur 17 out from z=8, scans there,
--    fetches the coal, fills the spur's foot and goes on: more fuel than
--    it spent, and no trip to the start for fuel.
-- 4. The same with water 5 out from the right wall: given up, and the
--    seam is fetched from the left wall's spur instead (mirrored).
-- 5. No coal out there: the spur finds less than it spent, and it hunts no
--    further (one spur), but goes to the start.
-- 7. A spawner 2 out from the right wall (something it won't dig), the seam
--    on both sides: that spur is given up, not counted as a hunt that found
--    nothing, and the left wall's spur fetches the coal.
-- 14. (the owner: all four sides) Water 5 out from both walls, the seam
--    above the ceiling: both walls' spurs given up, and the ceiling's
--    fetches the coal.
-- 15. The same with water above the ceiling too, and the seam under the
--    floor: the floor's spur fetches it.
--------------------------------------------------------------------------
local function seam(x0, x1, y0, y1)
    local n = 0
    for x = x0, x1 do for y = y0 or -2, y1 or 2 do for z = 5, 11 do
        if (x + y + z) % 2 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }); n = n + 1 end
    end end end
    return n
end
local function coalLeft(x0, x1, y0, y1)
    local n = 0
    for x = x0, x1 do for y = y0 or -2, y1 or 2 do for z = 5, 11 do
        local b = get(x, y, z)
        if b and b.name == "minecraft:coal_ore" then n = n + 1 end
    end end end
    return n
end
for _, case in ipairs({ { name = "3" }, { name = "4", water = true }, { name = "5", none = true },
                        { name = "7", blocked = true }, { name = "14", up = true }, { name = "15", down = true } }) do
    local kit = stock(8, 0)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    local x0, x1, y0, y1 = 20, 24, nil, nil
    if case.water then
        lake(7, 9, -2, 2, 6, 10)
        x0, x1 = -24, -20
    end
    if case.blocked then
        set(4, 0, 8, { name = "minecraft:spawner" })
        seam(20, 24)
        x0, x1 = -24, -20
    end
    if case.up or case.down then
        lake(7, 9, -2, 2, 6, 10)
        lake(-7, -5, -2, 2, 6, 10)
        x0, x1, y0, y1 = -1, 3, 20, 24
    end
    if case.down then
        lake(-1, 3, 7, 9, 6, 10)
        y0, y1 = -24, -20
    end
    local placed = case.none and 0 or seam(x0, x1, y0, y1)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL = case.down and 400 or 260          -- (the floor comes after three spurs that met water)
    LOWEST, DRY = FUEL, 0
    WATERY = (case.water or case.up or case.down) and true or false
    if WATERY then settleWater() end
    ONSLEEP = function()           -- (a wait at the start ends the run; the scanner's cooldown doesn't)
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "64", "--spacing", "32", "--no-lights") end)
    ONSLEEP = nil
    WATERY = false
    local S = "S" .. case.name .. ": "
    if case.none then
        check(S .. "a spur with no coal out there: fuel spent, not found, and no more hunting",
            logCount("^Spur for fuel at") == 1 and logHas("^Spur for fuel at z=8 %(right wall%): 17 out, fuel %-%d+ net"),
            logCount("^Spur for fuel at") .. " fuel spurs")
        check(S .. "...then the start, for fuel", logHas("^Low on fuel: back to the start") or logHas("Waiting at the start"))
    else
        local wall = (case.up and "ceiling") or (case.down and "floor") or ((case.water or case.blocked) and "left wall")
            or "right wall"
        if case.blocked then
            check(S .. "the right wall's spur met a spawner: given up, another place",
                logHas("^Spur at z=8 %(right wall%) blocked 2 out: given up") and get(4, 0, 8) ~= nil
                and get(4, 0, 8).name == "minecraft:spawner")
        end
        if case.water or case.up or case.down then
            check(S .. "the right wall's spur met water: sealed, given up",
                logHas("^Spur at z=8 %(right wall%) met water %d+ out: sealed, and given up")
                and wetIn(0, 2, 0, 2, 1, 64) == 0, wetIn(0, 2, 0, 2, 1, 64) .. " water in the tunnel")
        end
        if case.up or case.down then
            check(S .. "...the left wall's too", logHas("^Spur at z=8 %(left wall%) met water %d+ out: sealed, and given up"))
        end
        if case.down then
            check(S .. "...and the ceiling's", logHas("^Spur at z=8 %(ceiling%) met water %d+ out: sealed, and given up"))
        end
        local net = tonumber((table.concat(Mine.log, "\n"):match("Spur for fuel at z=8 %(" .. wall .. "%): 17 out, fuel %+(%d+) net")))
        check(S .. "short of fuel: a spur 17 out from the " .. wall .. " at z=8, its coal fetched, more fuel than it spent",
            net ~= nil and net > 0 and coalLeft(x0, x1, y0, y1) <= placed / 4,
            tostring(net) .. " fuel net, " .. coalLeft(x0, x1, y0, y1) .. " of " .. placed .. " coal ore left")
        check(S .. "...no trip to the start for fuel, the tunnel done", not logHas("^Low on fuel: back to the start")
            and jobState() == "done" and atStart() and leftIn(0, 2, 0, 2, 1, 64) == 0,
            tostring(jobState()) .. ", " .. leftIn(0, 2, 0, 2, 1, 64) .. " left")
        local foot = (case.up and { 1, 3 }) or (case.down and { 1, -1 }) or ((case.water or case.blocked) and { -1, 0 })
            or { 3, 0 }
        check(S .. "...the spur's foot filled again", get(foot[1], foot[2], 8) ~= nil)
    end
end

--------------------------------------------------------------------------
-- 8. A fuel hunt that found less than it spent doesn't end hunting for
--    good: a 3x3 tunnel 640 long with a Geo Scanner, 40 coal in the kit
--    and none near the start; a seam 17 to 21 out from the right wall
--    from z=360 on.  The first hunt's spur (z=104) finds nothing; 8
--    segments on (z=360) the rock is tried afresh, and the seam pays for
--    the tunnel's end.
--------------------------------------------------------------------------
do
    local kit = stock(16, 40)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    for x = 20, 24 do for y = -2, 2 do for z = 360, 640 do
        if (x + y + z) % 2 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }) end
    end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 400, 400, 0
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "640", "--spacing", "32", "--no-lights") end)
    ONSLEEP = nil
    check("S8: a spur that found less than it spent (z=104), then the rock 8 segments on tried afresh (z=360): fuel found",
        logHas("^Spur for fuel at z=104 %(right wall%): 17 out, fuel %-%d+ net")
        and logHas("^Spur for fuel at z=360 %(right wall%): 17 out, fuel %+%d+ net"),
        logCount("^Spur for fuel at") .. " fuel spurs")
    check("S8: ...the tunnel done, no wait at the start", jobState() == "done" and not logHas("Waiting at the start"),
        tostring(jobState()))
end

--------------------------------------------------------------------------
-- 9. (no spurs; the SampleWorld sim of 0.73.1) A trip to the start for fuel
--    while it carries bulk blocks for a shell, and short of more: the
--    blocks came back with it.  They stayed in the start's bottom chest
--    before, and back at work it stopped for them (in the far run, then
--    ran dry on the walk back).  The lake of 1; at the first shortage the
--    tank is all but empty, 6 coal are put in the start's top chest, and
--    every chest's bulk is taken, the turtle left 64.
--------------------------------------------------------------------------
do
    setup(stock(8, 0))
    table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
    lake(-3, 5, -3, 5, 100, 170)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, PLACED = 20000, 20000, 0, 0
    WATERY = true
    settleWater()
    local done = false
    ONPRINT = function(line)
        if done or not line:find("^Out of blocks for the shell") then return end
        done = true
        FUEL = 150
        table.insert(chestAt(0, 1, 0), { name = "minecraft:coal", count = 6 })
        noBulkAnywhere()
        for s = 1, 16 do
            if Mine.inv[s] and Mine.inv[s].name:find("cobble") then Mine.inv[s] = nil end
        end
        for s = 1, 16 do
            if not Mine.inv[s] then Mine.inv[s] = { name = "minecraft:cobblestone", count = 64 }; break end
        end
    end
    ONSLEEP = function()
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurs"] = false }, function() run("3", "3", "160", "--spacing", "32", "--no-lights") end)
    ONPRINT, ONSLEEP = nil, nil
    WATERY = false
    check("S9: a trip for fuel with the shell's bulk blocks aboard brought them back: no stop for them",
        logHas("^Low on fuel: back to the start") and not logHas("Out of bulk blocks for the shell at z=%d+ %(needs"))
    check("S9: ...the tunnel dry behind the lake", wetIn(0, 2, 0, 2, 1, 99) == 0, wetIn(0, 2, 0, 2, 1, 99) .. " water")
end

--------------------------------------------------------------------------
-- 10. (the SampleWorld sim) A spur begun a few blocks short: the lake of 1,
--    and at the first shortage the turtle is left 187 bulk blocks (three
--    stacks less 5).  The second spur, a few short, digs on past the blocks
--    its foot takes: before, it dug a step, filled its foot with what it had
--    dug, 0 net, and the place was used up (three places in a row here).
--------------------------------------------------------------------------
do
    setup(stock(8, 256))
    lake(-3, 5, -3, 5, 100, 170)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, PLACED = 20000, 20000, 0, 0
    WATERY = true
    settleWater()
    local done = false
    ONPRINT = function(line)
        if not line:find("^Out of blocks for the shell") then return end
        noBulkAnywhere()
        if done then return end
        done = true
        for s = 1, 16 do
            if Mine.inv[s] and Mine.inv[s].name:find("cobble") then Mine.inv[s] = nil end
        end
        local left = 187
        for s = 1, 16 do
            if not Mine.inv[s] and left > 0 then
                Mine.inv[s] = { name = "minecraft:cobblestone", count = math.min(64, left) }
                left = left - math.min(64, left)
            end
        end
    end
    ONSLEEP = function()
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "160", "--spacing", "32", "--no-lights") end)
    ONPRINT, ONSLEEP = nil, nil
    WATERY = false
    check("S10: a spur begun a few blocks short gives blocks past its foot's: none dug for 0 net",
        logCount("^Spur for bulk blocks at z=%d+ %(%a+ wall%): %d+ out, 0 bulk blocks%.$") == 0
        and logCount("^Spur for bulk") >= 2,
        logCount("^Spur for bulk blocks at z=%d+ %(%a+ wall%): %d+ out, 0 bulk blocks%.$") .. " of "
        .. logCount("^Spur for bulk") .. " bulk spurs for 0 net")
    check("S10: ...the tunnel finished, never waited at the start", jobState() == "done" and (SLEPT or 0) == 0,
        tostring(jobState()))
end

--------------------------------------------------------------------------
-- 11. (the SampleWorld sim) Short of the fuel for a spur, with fuel in the
--    homes behind: the lake of 1, and at the first shortage the tank holds
--    200 and no coal is aboard, too little for the spur and the way back.
--    It takes fuel from the homes behind and digs the spur: before, it
--    walked to the start for the blocks (in the lean run, 6 fuel short,
--    18,000 blocks there and back).
--------------------------------------------------------------------------
do
    setup(stock(8, 256))
    table.insert(chestAt(0, -1, 0), { name = "minecraft:cobblestone", count = 64 })
    lake(-3, 5, -3, 5, 100, 170)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, PLACED = 20000, 20000, 0, 0
    WATERY = true
    settleWater()
    local done, refilled = false, false
    ONPRINT = function(line)
        if done and not refilled and line:find("^Spur for bulk") then      -- (the rest of the job's fuel: not this check's)
            refilled = true
            FUEL = 20000
        end
        if not line:find("^Out of blocks for the shell") then return end
        noBulkAnywhere(true)
        if done then return end
        done = true
        FUEL = 200
        for _, c in ipairs(Mine.chests()) do       -- (the working home's own stock too: only homes 1 and 2 have fuel)
            for i, it in pairs(c.z >= 96 and c.inv or {}) do
                if type(i) == "number" and it.name:find("coal") then c.inv[i] = nil end
            end
        end
        for s = 1, 16 do
            if Mine.inv[s] and (Mine.inv[s].name:find("coal") or Mine.inv[s].name:find("cobble")) then Mine.inv[s] = nil end
        end
    end
    ONSLEEP = function()
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "160", "--spacing", "32", "--no-lights") end)
    ONPRINT, ONSLEEP = nil, nil
    WATERY = false
    check("S11: short of the fuel for a spur: fuel from the homes behind, then the spur, not the start",
        logHas("^Fuel from the homes behind") and logHas("^Spur for bulk blocks at z=80 %(right wall%): %d+ out, [1-9]%d* bulk")
        and not logHas("^Out of bulk blocks for the shell at z=%d+: back to the start"),
        logCount("^Spur for bulk") .. " bulk spurs")
    check("S11: ...the tunnel finished, never waited at the start", jobState() == "done" and (SLEPT or 0) == 0,
        tostring(jobState()))
end

--------------------------------------------------------------------------
-- 12. (the owner: the coal in the chests first, a hunt only once it's gone)
--    Deep in the tunnel (mine.spurDeep=0), less than 4 segments' fuel at
--    hand (2,736), with more in the homes behind: a 3x3 tunnel 320 long
--    with a Geo Scanner, homes every 32 (each keeps a stock of 8 coal), a
--    seam 20 to 24 out from the right wall all along.  As home 6 is built
--    (5 stocks behind it, 3,200) the tank is left 1,500, no coal aboard or
--    in the homes from it on.  No spur comes before the homes' coal: before,
--    deep in the tunnel, a spur came first, at the segment's end.
--------------------------------------------------------------------------
do
    local kit = stock(8, 256)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    for x = 20, 24 do for y = -2, 2 do for z = 1, 320 do
        if (x + y + z) % 2 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }) end
    end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 20000, 20000, 0
    local done, spurFirst = false, nil
    ONPRINT = function(line)
        if done and spurFirst == nil then
            if line:find("^Fuel from the homes behind") then spurFirst = false end
            if line:find("^Spur for fuel") then spurFirst = true end
        end
        if done or not line:find("^Built home 6 ") then return end
        done = true
        FUEL = 1500
        for _, c in ipairs(Mine.chests()) do
            for i, it in pairs(c.z >= 192 and c.inv or {}) do
                if type(i) == "number" and it.name:find("coal") then c.inv[i] = nil end
            end
        end
        for s = 1, 16 do
            if Mine.inv[s] and Mine.inv[s].name:find("coal") then Mine.inv[s] = nil end
        end
    end
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "320", "--spacing", "32", "--no-lights") end)
    ONPRINT, ONSLEEP = nil, nil
    check("S12: deep, less than 4 segments' fuel at hand, more in the homes behind: no spur before their coal",
        done and spurFirst ~= true, "a spur first: " .. tostring(spurFirst) .. ", " .. logCount("^Spur for fuel") .. " fuel spurs")
    check("S12: ...the tunnel done, no wait at the start", jobState() == "done" and not logHas("Waiting at the start"),
        tostring(jobState()))
end

--------------------------------------------------------------------------
-- 13. (the SampleWorld sim: at z=10,044 the way out and back was over the
--    tank's 20,000, a full load of valuables had left no slot for coal on
--    the walk back, and it waited at the start 218 fuel short with 180,000
--    in the homes)  A 1,200 tank, a 2x2 tunnel 672 long, homes every 32, a
--    haul every 5 homes.  On the last haul's walk back (from z=640: out and
--    back is 1,410) the coal it carries and the start's are taken away as
--    it nears the start.  It counts the homes' fuel on the way out, takes
--    it as it passes them, and finishes: before, it stopped asking for fuel
--    at the start.
--------------------------------------------------------------------------
do
    local mock = require("mock")
    local limit = mock.FUEL_LIMIT
    mock.FUEL_LIMIT = 1200
    setup(stock(60, 640))
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 1200, 1200, 0
    local hauls, stripped = 0, false
    ONPRINT = function(line)
        if line:find("^Walking back to the start") then hauls = hauls + 1 end
        if hauls == 4 and not stripped and line:find("^Fuel from the homes on the way") then
            stripped = true
            for s = 1, 16 do
                if Mine.inv[s] and Mine.inv[s].name:find("coal") then Mine.inv[s] = nil end
            end
            local top = chestAt(0, 1, 0)
            for i, it in pairs(top) do
                if type(i) == "number" and it.name:find("coal") then top[i] = nil end
            end
        end
    end
    withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 5 }, function() run("2", "2", "672", "--spacing", "32", "--no-lights") end)
    ONPRINT = nil
    check("S13: at the start short of the way out and back, the top chest empty: the homes' fuel on the way out",
        stripped and logHas("the rest from the homes on the way out") and logHas("^Fuel from home %d+ on the way out")
        and not logHas("put fuel in the start's top chest"), "stripped " .. tostring(stripped))
    check("S13: ...the tunnel done, never on an empty tank", jobState() == "done" and DRY == 0,
        tostring(jobState()) .. ", " .. DRY .. " dry")
    mock.FUEL_LIMIT = limit
end

--------------------------------------------------------------------------
-- 16. (the owner) More than one fuel spur a segment, from all four sides,
--    and no two scans overlapping: a 3x3 tunnel 192 long with a Geo
--    Scanner, homes every 32, no coal in the kit; thin coal 17 to 21
--    blocks out from each side (right, left, above, below) all along it.
--    Its spurs: some segment with more than one, three sides or more used
--    (the nearest first: a hunt there had enough before the floor), and
--    each spur's scan (from its end) more than 2 * 8 from every other's
--    and from the tunnel's own.
--------------------------------------------------------------------------
do
    local kit = stock(8, 0)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    local function thin(x, y, z)
        if (x * 7 + y * 13 + z * 31) % 41 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }) end
    end
    for z = 1, 192 do
        for a = -2, 4 do for b = 19, 23 do
            thin(b, a - 1, z); thin(-b + 2, a - 1, z)       -- (the walls: x 19..23 and -21..-17)
            thin(a - 1, b, z); thin(a - 1, -b + 2, z)       -- (above and below: y 19..23 and -21..-17)
        end end
    end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 260, 260, 0
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "192", "--spacing", "32", "--no-lights") end)
    ONSLEEP = nil
    local ends, perSeg, sides = {}, {}, {}
    local DIR = { ["right wall"] = { 1, 0, 2, 0 }, ["left wall"] = { -1, 0, 0, 0 }, ceiling = { 0, 1, 1, 2 },
                  floor = { 0, -1, 1, 0 } }
    for _, l in ipairs(Mine.log) do
        local z, side, out = l:match("^Spur for fuel at z=(%d+) %((.-)%): (%d+) out")
        if z then
            z, out = tonumber(z), tonumber(out)
            local d = DIR[side]
            local e = d[1] ~= 0 and { x = d[3] + d[1] * out, y = 0, z = z } or { x = d[3], y = d[4] + d[2] * out, z = z }
            ends[#ends + 1] = e
            local seg = math.floor(z / 32)
            perSeg[seg] = (perSeg[seg] or 0) + 1
            sides[side] = true
        end
    end
    local most, nSides = 0, 0
    for _, n in pairs(perSeg) do most = math.max(most, n) end
    for _ in pairs(sides) do nSides = nSides + 1 end
    local apart = true
    for i = 1, #ends do
        local p = ends[i]
        if p.x - 8 <= 2 + 8 and p.x + 8 >= 0 - 8 and p.y - 8 <= 2 + 8 and p.y + 8 >= 0 - 8 then apart = false end
        for j = i + 1, #ends do
            local q = ends[j]
            if math.max(math.abs(p.x - q.x), math.abs(p.y - q.y), math.abs(p.z - q.z)) <= 16 then apart = false end
        end
    end
    check("S16: fuel spurs from three sides or more (the floor: S15), more than one in a segment",
        nSides >= 3 and most >= 2, #ends .. " fuel spurs, " .. nSides .. " sides, at most " .. most .. " in a segment")
    check("S16: ...no two scans overlapping, nor the tunnel's", #ends > 0 and apart, #ends .. " fuel spurs")
    check("S16: ...the tunnel done, no wait at the start", jobState() == "done" and not logHas("Waiting at the start"),
        tostring(jobState()))
end

--------------------------------------------------------------------------
-- 17. (the owner: no scans overlapping) A shaft's scans see under the
--    floor: S15's water at the walls and over the ceiling, and its coal
--    under the floor at z=1..6 (past the shaft's scans, inside the floor
--    spur's), with shafts on (mine.shaft).  No spur from the floor
--    (its scan would see what the shaft's saw); the shaft takes the coal.
--------------------------------------------------------------------------
do
    local kit = stock(8, 0)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    lake(7, 9, -2, 2, 6, 10)
    lake(-7, -5, -2, 2, 6, 10)
    lake(-1, 3, 7, 9, 6, 10)
    for x = -1, 3 do for y = -24, -20 do for z = 1, 6 do
        if (x + y + z) % 2 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }) end
    end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 2000, 2000, 0           -- (enough for the shaft; less than the 4 segments' fuel kept at hand)
    WATERY = true
    settleWater()
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0, ["mine.shaft"] = 99 },
        function() run("3", "3", "64", "--spacing", "32", "--no-lights") end)
    ONSLEEP = nil
    WATERY = false
    check("S17: shafts on: no spur from the floor, where a shaft's scans saw",
        logHas("^Shaft at z=") and logHas("%(ceiling%) met water") and logCount("%(floor%)") == 0,
        logCount("%(floor%)") .. " floor spurs")
end

--------------------------------------------------------------------------
-- 18. (the owner: a spur near at hand before a walk far back) One spur
--    that found less than it spent doesn't end a hunt that's ahead: a
--    3x3 tunnel 64 long with a Geo Scanner, a little coal out from the
--    right wall at z=8 (more than that spur spends), none out from the
--    left, a seam over the ceiling.  The left wall's spur loses, the
--    hunt is still ahead, and the ceiling's spur is dug and fetches the
--    seam.
--------------------------------------------------------------------------
do
    local kit = stock(8, 0)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    for x = 21, 22 do for y = -1, 1 do for z = 7, 8 do set(x, y, z, { name = "minecraft:coal_ore" }) end end end
    local placed = seam(-1, 3, 20, 24)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 260, 260, 0
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "64", "--spacing", "32", "--no-lights") end)
    ONSLEEP = nil
    local function net(side)
        return tonumber((table.concat(Mine.log, "\n"):match("Spur for fuel at z=8 %(" .. side .. "%): 17 out, fuel ([%+%-]%d+) net")))
    end
    local right, left, up = net("right wall"), net("left wall"), net("ceiling")
    check("S18: a spur that found more than it spent, then one that found less",
        right ~= nil and right > 0 and left ~= nil and left <= 0, tostring(right) .. ", " .. tostring(left))
    check("S18: ...the hunt still ahead: the ceiling's spur next, its seam fetched",
        up ~= nil and up > 0 and coalLeft(-1, 3, 20, 24) <= placed / 4,
        tostring(up) .. " net, " .. coalLeft(-1, 3, 20, 24) .. " of " .. placed .. " coal ore left")
end

--------------------------------------------------------------------------
-- 19. (the owner: no holes in the surface) S14's water at both walls, and
--    over the ceiling the ground: dirt from y=10, grass at y=14, open air
--    over it; the coal under the floor.  The ceiling's spur digs up
--    through the dirt and stops short of the grass, which stays whole.
-- 20. (the owner: a surface isn't a cave; look for the grass beside it)
--    The same with a stone top at y=12 in the spur's column, grass round
--    it, open air over: the spur digs the stone, finds open air with
--    grass beside it, and puts dirt back in the hole.
-- 21. (the owner: ground level is usually 60 to 70) S14's water at both
--    walls, the coal under the floor, and --origin putting the tunnel at
--    y=50: a spur from the ceiling would end at y=69, so none is dug.
--------------------------------------------------------------------------
for _, case in ipairs({ { name = "19", grass = true }, { name = "20", opened = true }, { name = "21", origin = true } }) do
    local kit = stock(8, 0)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    lake(7, 9, -2, 2, 6, 10)
    lake(-7, -5, -2, 2, 6, 10)
    if case.grass then
        for x = -6, 8 do for z = 0, 16 do
            for y = 10, 13 do set(x, y, z, { name = "minecraft:dirt" }) end
            set(x, 14, z, { name = "minecraft:grass_block" })
            for y = 15, 30 do set(x, y, z, false) end
        end end
    end
    if case.opened then
        for y = 9, 11 do set(1, y, 8, { name = "minecraft:dirt" }) end
        for _, c in ipairs({ { 0, 8 }, { 2, 8 }, { 1, 7 }, { 1, 9 } }) do
            set(c[1], 12, c[2], { name = "minecraft:grass_block" })
        end
        for x = -6, 8 do for z = 0, 16 do for y = 13, 30 do set(x, y, z, false) end end end
    end
    for x = -1, 3 do for y = -24, -20 do for z = 5, 11 do
        if (x + y + z) % 2 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }) end
    end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 400, 400, 0
    WATERY = true
    settleWater()
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    local argv = { "3", "3", "64", "--spacing", "32", "--no-lights" }
    if case.origin then argv[#argv + 1] = "--origin"; argv[#argv + 1] = "0,50,0,north" end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run(table.unpack(argv)) end)
    ONSLEEP = nil
    WATERY = false
    local S = "S" .. case.name .. ": "
    if case.grass then
        local grass = 0
        for x = -6, 8 do for z = 0, 16 do
            local b = get(x, 14, z)
            if b and b.name == "minecraft:grass_block" then grass = grass + 1 end
        end end
        check(S .. "the ceiling's spur stopped short of the grass, the ground whole",
            logHas("^Spur at z=8 %(ceiling%) met the ground's surface 12 up: given up; another place") and grass == 15 * 17,
            grass .. " of " .. 15 * 17 .. " grass blocks")
    elseif case.opened then
        local b = get(1, 12, 8)
        check(S .. "the ceiling's spur opened the ground's top: dirt put back in the hole",
            logHas("^Spur at z=8 %(ceiling%) met the ground's surface %d+ up: given up %(the hole filled with dirt%)")
            and b ~= nil and b ~= false and b.name == "minecraft:dirt", tostring(b and b.name))
    else
        check(S .. "the tunnel at y=50: no spur from the ceiling", logHas("^World origin") and logCount("%(ceiling%)") == 0,
            logCount("%(ceiling%)") .. " ceiling spurs")
    end
    check(S .. "...the floor's spur fetched the coal", logHas("^Spur for fuel at z=8 %(floor%): 17 out, fuel %+"))
end

--------------------------------------------------------------------------
-- 22. (the owner: no walk of 5,000 blocks back for fuel when spurs closer
--    would give it; the far bench walked back 3,000 blocks at a time, and
--    dug none)  S12's seam beside a tunnel 448 long, stopped (as by
--    Ctrl+T) as home 13 is built (z=416).  Then the coal is taken from
--    every chest but home 2's, which gets 64 (5,120 fuel, 352 blocks back),
--    the ledger told so, and it is resumed on a tank of 1,200.  The walk
--    there and back is more than an eighth of that fuel, so at the end of
--    the segment, with less than 4 segments' fuel at hand, a spur comes
--    first.  At a half (0.74.0 before the far bench), those homes counted
--    as fuel at hand, and no spur was dug.
--------------------------------------------------------------------------
do
    local kit = stock(32, 256)
    kit[#kit + 1] = { name = SCANNER, count = 1 }
    setup(kit)
    for x = 20, 24 do for y = -2, 2 do for z = 1, 448 do
        if (x + y + z) % 2 == 0 then set(x, y, z, { name = "minecraft:coal_ore" }) end
    end end end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 20000, 20000, 0
    ONPRINT = function(line)
        if not line:find("^Built home 13 ") then return end
        ONPRINT = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("3", "3", "448", "--spacing", "32", "--no-lights") end)
    ONPRINT = nil
    local function noCoal(t)
        for i, it in pairs(t) do
            if type(i) == "number" and it.name:find("coal") then t[i] = nil end
        end
    end
    noCoal(Mine.inv)
    for _, c in ipairs(Mine.chests()) do noCoal(c.inv or {}) end
    local home2 = chestAt(-1, 0, 64)
    local slot = 1
    while home2[slot] do slot = slot + 1 end
    home2[slot] = { name = "minecraft:coal", count = 64 }
    local lines = {}
    for line in (Mine.files["mine.ledger"] or ""):gmatch("[^\n]+") do
        local w = {}
        for word in line:gmatch("%S+") do w[#w + 1] = word end
        local out = { w[1] }
        if w[2] == "gone" then out[2] = "gone" end
        for i = 2, #w - 1, 2 do
            if not w[i]:find("coal") then out[#out + 1] = w[i]; out[#out + 1] = w[i + 1] end
        end
        if w[1] == "2" then out[#out + 1] = "minecraft:coal"; out[#out + 1] = "64" end
        lines[#lines + 1] = table.concat(out, " ")
    end
    Mine.files["mine.ledger"] = table.concat(lines, "\n") .. "\n"
    FUEL = 1200
    local first
    ONPRINT = function(line)
        if first then return end
        if line:find("^Fuel from the homes behind") then first = "homes" end
        if line:find("^Spur for fuel") then first = "spur" end
    end
    ONSLEEP = function()
        if not logHas("Waiting at the start") then return end
        ONSLEEP = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    withSettings({ ["mine.spurDeep"] = 0 }, function() run("--resume") end)
    ONPRINT, ONSLEEP = nil, nil
    check("S22: the only fuel behind 352 blocks back (the walk more than an eighth of it): a spur at hand first",
        first == "spur", "first: " .. tostring(first) .. ", " .. logCount("^Spur for fuel") .. " fuel spurs, "
        .. logCount("^Fuel from the homes behind") .. " walks to the homes behind")
    check("S22: ...the tunnel done", jobState() == "done", tostring(jobState()))
end
