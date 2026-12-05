-- A 9x9 `mine` east from spawn through the owner's SampleWorld (the strip export_strip.py wrote), y=6, with a
-- modest start: can it find the coal and wood to keep going?  python sim/run.py --one <this file>
-- (LENGTH, FUEL0 and the rest from the environment: STRIP_LENGTH, STRIP_FUEL, STRIP_COAL, STRIP_CHESTS)
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local run = Mine.runner(PROJ)
local chestAt = Mine.chestAt
local HERE = (os.getenv("BENCH_WORLD") or (PROJ .. "/bench/world")) .. "/"

local LENGTH = tonumber(os.getenv("STRIP_LENGTH") or "") or 12500
local FUEL0 = tonumber(os.getenv("STRIP_FUEL") or "") or 1000
local COAL0 = tonumber(os.getenv("STRIP_COAL") or "") or 16
local CHESTS0 = tonumber(os.getenv("STRIP_CHESTS") or "") or 8
local SCAN = os.getenv("STRIP_SCANNER") ~= "0"
local SIZE = os.getenv("STRIP_SIZE") or "9"
-- (the owner: chests that fill with valuables are left in place; no hauls)
CHEST_SLOTS = tonumber(os.getenv("STRIP_SLOTS") or "")
-- (an accounting run: a tank with no limit, so the coal it digs isn't needed and is counted, not burnt)
if os.getenv("STRIP_LIMIT") then require("mock").FUEL_LIMIT = tonumber(os.getenv("STRIP_LIMIT")) end

local start = { { name = "minecraft:crafting_table", count = 1 } }
if SCAN then start[#start + 1] = { name = SCANNER, count = 1 } end
-- (STRIP_TORCHES: torches in the start chest too; STRIP_BUCKET=1: an empty bucket)
for _, it in ipairs(Mine.stock(CHESTS0, COAL0, tonumber(os.getenv("STRIP_TORCHES") or ""))) do start[#start + 1] = it end
if os.getenv("STRIP_BUCKET") == "1" then start[#start + 1] = { name = "minecraft:bucket", count = 1 } end
Mine.setup(start)
Mine.set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
Mine.set(0, -1, 0, Mine.bigChest())
-- (STRIP_DIR: another export, at another height, under this folder)
local STRIPDIR = HERE .. ((os.getenv("STRIP_DIR") or "") ~= "" and (os.getenv("STRIP_DIR") .. "/") or "")
Mine.strip(STRIPDIR .. "strip.lua", STRIPDIR .. "strip.bin")
Mine.startAt(); Mine.inv, Mine.files = {}, {}

-- STRIP_SWEEP: the start's chests are the double chests they are in game (54 slots; the homes' stay STRIP_SLOTS),
-- and something (a hopper into a sorting system, say) takes out of the start's top chest everything the turtle
-- doesn't need to run: all but fuel, chests, wood, the crafting table and the scanner.  It runs before every drop
-- and suck the turtle makes, so the chest is swept whenever the turtle uses it.
local SWEEP = os.getenv("STRIP_SWEEP") == "1"
SWEPT = {}
local top, bottom = chestAt(0, 1, 0), chestAt(0, -1, 0)
if SWEEP or os.getenv("STRIP_REALSTART") == "1" then      -- (REALSTART alone: the control, the same start unswept)
    local homeSlots = CHEST_SLOTS
    CHEST_SLOTS = function(inv) if inv == top or inv == bottom then return nil end return homeSlots end
end
if SWEEP then
    local function needed(name)
        return name == "minecraft:coal" or name == "minecraft:charcoal" or name == "minecraft:coal_block"
            or name == "minecraft:chest" or name == "minecraft:crafting_table" or name == SCANNER
            or name:find("_log$") or name:find("_wood$") or name:find("_planks$") or name == "minecraft:stick"
            or name == "minecraft:torch" or name == "minecraft:soul_torch" or name == "minecraft:bucket"
            or name == "minecraft:lava_bucket"
    end
    local function sweep()
        for slot, it in pairs(top) do
            if type(slot) == "number" and it and not needed(it.name) then
                SWEPT[it.name] = (SWEPT[it.name] or 0) + it.count
                top[slot] = nil
            end
        end
    end
    for _, f in ipairs({ "drop", "dropUp", "dropDown", "suck", "suckUp", "suckDown" }) do
        local real = turtle[f]
        turtle[f] = function(...) sweep(); return real(...) end
    end
end
FUEL, LOWEST, DRY, SPILLED, SCANS, DIGS = FUEL0, FUEL0, 0, 0, 0, 0
DUG = {}
WATERY = true

local OUT = HERE .. (os.getenv("STRIP_OUT") or ".") .. "/"
local progress = assert(io.open(OUT .. "progress.txt", "w"))
local t0 = os.clock()
local waited
LEADFUEL = {}
local function fuelAtZ(z)
    local f, n = 0, 0
    for _, c in ipairs(Mine.chests()) do
        if c.z == z then
            for _, it in pairs(c.inv) do
                if it and it.name == "minecraft:coal" then f = f + it.count * 80 end
                if it and it.name == "minecraft:coal_block" then f = f + it.count * 800 end
            end
        end
    end
    return f
end
local function aboard()
    local f = 0
    for s = 1, 16 do local it = Mine.inv[s]; if it and it.name == "minecraft:coal" then f = f + it.count * 80 end end
    return f
end
ONPRINT = function(line)
    local k, z = line:match("^Built home (%d+) at z=(%d+)")
    if k then
        progress:write(string.format("LEAD home %s: lead chest %d, aboard %d, behind %d, tank %d\n", k, fuelAtZ(tonumber(z)), aboard(), fuelAtZ(tonumber(z) - 36), FUEL))
        progress:flush()
    end
    if line:find("^Built home") or line:find("back to the start") or line:find("Gather") or line:find("Crafting")
        or line:find("Stopp") or line:find("Low on fuel") or line:find("^Shaft") then
        progress:write(string.format("%7.0fs fuel %6d z %5d  %s\n", os.clock() - t0, FUEL, Mine.P.z, line))
        progress:flush()
    end
end
-- waiting at the start for supplies: it couldn't keep itself going; the run ends there
ONSLEEP = function(n)
    local last = Mine.log[#Mine.log] or ""
    if not last:find("Waiting at the start", 1, true) then        -- (another wait: a scanner's cooldown, say)
        progress:write(string.format("sleep %s after: %s\n", tostring(n), last))
        return
    end
    waited = last
    STOPPED_HERE = true
    error("Terminated", 0)
end

local settings0 = settings
local defaults = {}
settings = { define = function(name, o) defaults[name] = o.default end,
             get = function(name) return defaults[name] end, set = function() end, save = function() end }
-- (STRIP_SET: settings for the run, "name=value,name=value"; numbers as numbers, true and false as booleans)
for pair in (os.getenv("STRIP_SET") or ""):gmatch("[^,]+") do
    local name, v = pair:match("^([^=]+)=(.*)$")
    local val = tonumber(v)
    if v == "true" then val = true elseif v == "false" then val = false elseif val == nil then val = v end
    local define = settings.define
    settings.define = function(n, o) define(n, o); if n == name then defaults[n] = val end end
end
if (os.getenv("STRIP_SPACING") or "") ~= "" then run(SIZE, SIZE, tostring(LENGTH), "--spacing", os.getenv("STRIP_SPACING"))
else run(SIZE, SIZE, tostring(LENGTH)) end
settings = settings0

-- The tally
local function add(t, name, n) t[name] = (t[name] or 0) + n end
local function sorted(t)
    local names = {}
    for n in pairs(t) do names[#names + 1] = n end
    table.sort(names, function(a, b) return t[a] > t[b] end)
    return names
end
local where = { start = {}, homes = {}, board = {} }
local homeChests, fullish = 0, 0
for _, c in ipairs(Mine.chests()) do
    local into = (c.z == 0) and where.start or where.homes
    if c.z ~= 0 then homeChests = homeChests + 1 end
    local slots = 0
    for _, it in pairs(c.inv) do if it then add(into, it.name, it.count); slots = slots + 1 end end
end
for s = 1, 16 do local it = Mine.inv[s]; if it then add(where.board, it.name, it.count) end end
local out = assert(io.open(OUT .. "tally.txt", "w"))
local lastLines = {}
for i = math.max(1, #Mine.log - 30), #Mine.log do lastLines[#lastLines + 1] = Mine.log[i] end
local function say(s) out:write(s .. "\n"); Mine.print(s) end
say(string.format("%sx%s, LENGTH %d, start fuel %d + %d coal, %d chests; scanner %s", SIZE, SIZE, LENGTH, FUEL0, COAL0,
    CHESTS0, tostring(SCAN)))
local VALUE = { ["minecraft:coal"] = 80, ["minecraft:charcoal"] = 80, ["minecraft:coal_block"] = 800 }
local burnt, homes = 0, 0
for n, c in pairs(BURNT) do burnt = burnt + (VALUE[n] or 0) * c end
for _, l in ipairs(Mine.log) do homes = math.max(homes, tonumber(l:match("^Built home (%d+)") or 0)) end
say(string.format("fuel spent %d (burnt %d of it from coal); the furthest home %d; coal dug %d (%d fuel)",
    FUEL0 + burnt - FUEL, burnt, homes, DUG["minecraft:coal"] or 0, 80 * (DUG["minecraft:coal"] or 0)))
say(string.format("ended at z=%d, fuel %d, job %s; %.0f s; moves %d, digs %d, scans %d", Mine.P.z, FUEL,
    tostring(Mine.jobState()), os.clock() - t0, Mine.moves, DIGS, SCANS))
if waited then say("waiting at the start: " .. tostring(waited)) end
local total = 0
for _, n in pairs(DUG) do total = total + n end
say(string.format("\nDug: %d items in all", total))
for _, n in ipairs(sorted(DUG)) do say(string.format("%9d  %s", DUG[n], n)) end
say("\nBurnt for fuel:")
for _, n in ipairs(sorted(BURNT)) do say(string.format("%9d  %s", BURNT[n], n)) end
say("\nCrafted:")
for _, n in ipairs(sorted(CRAFTED)) do say(string.format("%9d  %s", CRAFTED[n], n)) end
say(string.format("\nThrown away: %d", THROWN or 0))
if SWEEP then
    say("\nSwept out of the start's top chest:")
    for _, n in ipairs(sorted(SWEPT)) do say(string.format("%9d  %s", SWEPT[n], n)) end
end
for _, k in ipairs({ "start", "homes", "board" }) do
    say(string.format("\nIn %s%s:", k, k == "homes" and (" (" .. homeChests .. " chests)") or ""))
    for _, n in ipairs(sorted(where[k])) do say(string.format("%9d  %s", where[k][n], n)) end
end
say("\nThe last lines:")
for _, l in ipairs(lastLines) do say("  " .. l) end
out:close()
progress:close()
