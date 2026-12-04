-- sim/mine_hauls.lua
--
-- `mine` hauling a long way: a walk to the start and back out that is
-- longer than the tank holds is made on fuel items carried beside it
-- (and a full tank never hangs a refuel).
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local mock = require("mock")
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

local function fresh(chests, coal, fuel)
    setup(stock(chests, coal))
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED = fuel, fuel, 0, 0
end

local function logCount(pat)
    local n = 0
    for _, l in ipairs(Mine.log) do if l:find(pat) then n = n + 1 end end
    return n
end

--------------------------------------------------------------------------
-- 1. A small tank (1,200), a 2x2 tunnel 672 long, homes every 32, a haul
--    every 5 homes (z=160, 320, 480, 640).  From z=400 the walk back's
--    fuel (the way to the start and a trip out and back: 3z) is more than
--    the tank holds, and from z=535 so is a trip out and back (2z + 130):
--    the rest rides as coal, burnt as the tank runs down.  It never waits
--    at the start for fuel the chest has, never hangs filling a full
--    tank, and the tank never holds more than its limit.
--------------------------------------------------------------------------
do
    local limit = mock.FUEL_LIMIT
    mock.FUEL_LIMIT = 1200
    fresh(60, 640, 1200)
    local over, carried = 0, 0
    ONPRINT = function(line)
        if FUEL > mock.FUEL_LIMIT then over = over + 1 end
        if line:find("^Back out to home 20 ") then
            for s = 1, 16 do
                local it = Mine.inv[s]
                if it and it.name == "minecraft:coal" then carried = carried + it.count end
            end
        end
    end
    withSettings({ ["mine.wait"] = false, ["mine.haulEvery"] = 5 }, function() run("2", "2", "672", "--spacing", "32", "--no-lights") end)
    ONPRINT = nil
    check("(a 1,200 tank, 672 long) hauled from z=640 and back out, and done", logCount("hauling every 5 homes") == 4
        and logHas("^Back out to home 20 ") and jobState() == "done" and atStart(), tostring(jobState()))
    check("...no fuel asked for at the start", not logHas("put fuel in the start's top chest")
        and not logHas("Not enough fuel"))
    check("...the way out to home 20 and back (1,410) on a 1,200 tank: the rest carried as coal", carried >= 3, carried .. " coal aboard")
    check("...the tank never over its limit, never moved on an empty tank", over == 0 and DRY == 0 and FUEL <= 1200,
        over .. " over, " .. DRY .. " dry, fuel " .. tostring(FUEL))
    check("...tunnel dug, the supplies home", leftIn(0, 1, 0, 1, 1, 672) == 0 and logHas("The supplies are at the start"),
        leftIn(0, 1, 0, 1, 1, 672) .. " blocks left")
    mock.FUEL_LIMIT = limit
end
