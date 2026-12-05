-- sim/mine_depots.lua
--
-- `mine` keeping a depot at the wet front (ADR-0034): working where open
-- water was worked in the last few segments, the home it works from holds
-- the shell's bulk blocks and a leading home's fuel.  The walk out from
-- the start carries the depot's fuel and the bulk of the wet stores the
-- work has left behind (no longer thrown away), and leaves them there.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local run = Mine.runner(PROJ)
local get, set, chestAt = Mine.get, Mine.set, Mine.chestAt
local setup, stock = Mine.setup, Mine.stock
local startAt, atStart, jobState = Mine.startAt, Mine.atStart, Mine.jobState
local check, logHas, leftIn = Mine.check, Mine.logHas, Mine.leftIn
local settleWater, isWater = Mine.settleWater, Mine.isWater

local function withSettings(chosen, fn)
    local defaults = {}
    settings = { define = function(name, o) defaults[name] = o.default end,
                 get = function(name) if chosen[name] ~= nil then return chosen[name] end return defaults[name] end,
                 set = function() end, save = function() end }
    fn()
    settings = nil
end

-- A body of water sources x0..x1, y0..y1, z0..z1.
local function lake(x0, x1, y0, y1, z0, z1)
    for x = x0, x1 do for y = y0, y1 do for z = z0, z1 do
        set(x, y, z, { name = "minecraft:water", level = 0 })
    end end end
end

local function wetIn(x0, x1, y0, y1, z1, z2)
    local n = 0
    for x = x0, x1 do for y = y0, y1 do for z = z1, z2 do
        if isWater(get(x, y, z)) then n = n + 1 end
    end end end
    return n
end

local function count(c, pat)
    local n = 0
    for i, it in pairs(c or {}) do
        if type(i) == "number" and it.name:find(pat) then n = n + it.count end
    end
    return n
end

--------------------------------------------------------------------------
-- D1. A 3x3 tunnel 256 long, homes every 32, a haul after home 7 is built
--     (mine.haulEvery=7).  A small lake in home 1's segment (z=40..46)
--     leaves wet stores behind it; a lake in home 6's (z=196..206) makes
--     home 7 the wet front when the haul comes.  The walk back passes the
--     wet stores that hold bulk; the walk out takes them back with their
--     bulk aboard, and at home 7 the depot gets it and the fuel carried
--     out from the start's top chest.
--------------------------------------------------------------------------
local function d1(extra)
    setup(stock(40, 1280))
    lake(-3, 5, -3, 5, 40, 46)
    lake(-3, 5, -3, 5, 196, 206)
    if extra then extra() end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 20000, 20000, 0
    WATERY = true
    settleWater()
    withSettings({ ["mine.haulEvery"] = 7 }, function() run("3", "3", "256", "--spacing", "32", "--no-lights") end)
    WATERY = false
    local fuel, bulk = 0, 0
    for _, l in ipairs(Mine.log) do
        local f, b = l:match("^The depot at home 7 %(the wet front%): (%d+) fuel, (%d+) bulk blocks")
        if f then fuel, bulk = math.max(fuel, tonumber(f)), math.max(bulk, tonumber(b)) end
    end
    return fuel, bulk
end
do
    local fuel, bulk = d1()
    check("D1: the walk out took back a wet store the work had left behind with its bulk aboard, for the depot",
        logHas("^Took back the wet store at home %d+: [1-9]%d* bulk blocks aboard, on to the depot at home 7"))
    check("D1: ...the depot at home 7 (the wet front) holds more than a home's fuel stock, carried out from the start",
        fuel > 8 * 80, fuel .. " fuel")
    check("D1: ...and bulk blocks in its bulk chest", bulk > 0, bulk .. " bulk blocks")
    check("D1: ...the tunnel finished, dry, back at the start", jobState() == "done" and atStart()
        and leftIn(0, 2, 0, 2, 1, 256) == 0 and wetIn(0, 2, 0, 2, 1, 256) == 0,
        tostring(jobState()) .. ", " .. leftIn(0, 2, 0, 2, 1, 256) .. " left, " .. wetIn(0, 2, 0, 2, 1, 256) .. " water")
    check("D1: ...never waited at the start", (SLEPT or 0) == 0, tostring(SLEPT) .. " s")
end

--------------------------------------------------------------------------
-- D2. (the SampleWorld 30k sim: "The depot at home 475 (the wet front): 0
--     fuel", then "Stopping: The chests at home 475 (z=17100) are
--     missing." with them there) D1 with a water source under home 7's
--     valuables chest: the depot's bulk chest, put in on the walk out,
--     floods its cell once dug, and the turtle goes down into it to seal
--     it, turning; it faces the valuables chest again after
--------------------------------------------------------------------------
do
    local fuel = d1(function() set(-1, -1, 224, { name = "minecraft:water", level = 0 }) end)
    check("D2: the depot's flooded cell sealed: its fuel read from the valuables chest, and no chests \"missing\"",
        logHas("^Wet ground: a bulk chest at home 7,") and fuel > 8 * 80 and not logHas("are missing"),
        fuel .. " fuel")
    check("D2: ...the tunnel finished, back at the start", jobState() == "done" and atStart(), tostring(jobState()))
end
