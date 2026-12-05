-- The shared benchmark: `mine` east from spawn through the owner's SampleWorld strip (12,560 blocks long), with the
-- chests the game has (27 slots, 54 when grown into a double chest; the start's are double chests, and its top one
-- is emptied of everything but supplies, as by a hopper into a sorting system).
--   python sim/run.py --one <this file>      (bench.sh sets the environment; see BRIEF.md)
-- Writes progress.txt, tally.txt and metrics.json into BENCH_OUT.  DO NOT EDIT: every experiment measures with it.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local run = Mine.runner(PROJ)
local chestAt = Mine.chestAt
local WORLD = (os.getenv("BENCH_WORLD") or (PROJ .. "/bench/world")) .. "/"

local function env(name) local v = os.getenv(name); if v == "" then return nil end; return v end
local LENGTH = tonumber(env("STRIP_LENGTH") or "") or 12500
local FUEL0 = tonumber(env("STRIP_FUEL") or "") or 1000
local COAL0 = tonumber(env("STRIP_COAL") or "") or 128
local CHESTS0 = tonumber(env("STRIP_CHESTS") or "") or 64
local TORCHES0 = tonumber(env("STRIP_TORCHES") or "") or 0
local SCAN = env("STRIP_SCANNER") ~= "0"
local SIZE = env("STRIP_SIZE") or "6"
local SIZEH = env("STRIP_HEIGHT") or SIZE
local OUT = assert(env("BENCH_OUT"), "BENCH_OUT: the folder for the results") .. "/"
-- (STRIP_SLOTS: every home chest that big, an accounting run only; unset, chests are the game's)
local homeSlots = tonumber(env("STRIP_SLOTS") or "")
if env("STRIP_LIMIT") then require("mock").FUEL_LIMIT = tonumber(env("STRIP_LIMIT")) end

local start = { { name = "minecraft:crafting_table", count = 1 } }
if SCAN then start[#start + 1] = { name = SCANNER, count = 1 } end
for _, it in ipairs(Mine.stock(CHESTS0, COAL0, TORCHES0 > 0 and TORCHES0 or nil)) do start[#start + 1] = it end
if env("STRIP_BUCKET") ~= "0" then start[#start + 1] = { name = "minecraft:bucket", count = 1 } end
Mine.setup(start)
Mine.set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
Mine.set(0, -1, 0, Mine.bigChest())
local STRIPDIR = WORLD .. (env("STRIP_DIR") or "tall40") .. "/"
Mine.strip(STRIPDIR .. "strip.lua", STRIPDIR .. "strip.bin")
-- (2026-12-04, for spurs) the wide band at the tunnel's height, x -104..109, y -12..17: past the tall strip's
-- x -24..32 the sim gave plain rock.  STRIP_WIDE= (empty) leaves it out.
local WIDE = os.getenv("STRIP_WIDE") or "wide40"
if WIDE ~= "" then Mine.strip(WORLD .. WIDE .. "/strip.lua", WORLD .. WIDE .. "/strip.bin", true) end
Mine.startAt(); Mine.inv, Mine.files = {}, {}

-- The start's top chest is swept of all but what the turtle needs to run, before every drop and suck it makes.
SWEPT = {}
local top, bottom = chestAt(0, 1, 0), chestAt(0, -1, 0)
CHEST_SLOTS = function(inv) if inv == top or inv == bottom then return nil end return homeSlots end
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
FUEL, LOWEST, DRY, SPILLED, SCANS, DIGS = FUEL0, FUEL0, 0, 0, 0, 0
DUG = {}
WATERY = true

-- ==== The trace (passive: it reads the run, it changes nothing in it) ====
-- Every move costs one fuel, so a move is a unit of fuel burned.  Each move is charged to the bin of the frontier
-- (the furthest z reached so far, BIN blocks a bin) and to a kind: face (at the frontier's last TRAVEL_BACK blocks,
-- inside the tunnel's 6x6), spur (out sideways), shaft (out up or down), or travel:<why> (behind, on a trip; the
-- why is the last trip line printed).  Each dig is charged to the frontier's bin and to its own z's bin.
local BIN, TRAVEL_BACK = 100, 100
local frontier, tripWhy, tripZ, tripAway = 0, nil, 0, false
local TB = {}                                         -- TB[bin] = { moves = {kind = n}, dugAt = {}, dugFor = {}, fuelMin, ... }
local function bin(z) return math.max(0, math.floor(z / BIN)) end
local function T_(b)
    local t = TB[b]
    if not t then t = { moves = {}, dugFor = {}, dugAt = {}, fuelMin = math.huge, fuelMax = -math.huge }; TB[b] = t end
    return t
end
ONMOVE = function(ox, oy, oz, nx, ny, nz)
    if nz > frontier and nx >= -1 and nx <= 6 and ny >= -1 and ny <= 6 then frontier = nz end
    -- a trip lasts from its line until the turtle is back at the z it left from (after going at least 3 back)
    if tripWhy then
        if nz < tripZ - 2 then tripAway = true elseif tripAway and nz >= tripZ then tripWhy, tripAway = nil, false end
    end
    local kind
    if tripWhy then kind = "travel:" .. tripWhy
    elseif nx < -1 or nx > 6 then kind = "spur"
    elseif ny < -1 or ny > 6 then kind = "shaft"
    elseif nz < frontier - TRAVEL_BACK then kind = "travel:other"
    else kind = "face" end
    local t = T_(bin(frontier))
    t.moves[kind] = (t.moves[kind] or 0) + 1
    if FUEL < t.fuelMin then t.fuelMin = FUEL end
    if FUEL > t.fuelMax then t.fuelMax = FUEL end
end
DUG_REAL = {}
local function onDug(item, n)
    local x, y, z = (LAST_DUG or "0,0,0"):match("^(-?%d+),(-?%d+),(-?%d+)$")
    local a, f = T_(bin(tonumber(z) or 0)).dugAt, T_(bin(frontier)).dugFor
    a[item] = (a[item] or 0) + n
    f[item] = (f[item] or 0) + n
end
local DUG_PROXY = setmetatable({}, { __index = DUG_REAL,
    __newindex = function(_, item, v) local d = v - (DUG_REAL[item] or 0); DUG_REAL[item] = v; onDug(item, d) end })
local events = assert(io.open(OUT .. "events.tsv", "w"))
events:write("moves\tfuel\tx\ty\tz\tfrontier\tline\n")
local function traceLine(line)
    events:write(string.format("%d\t%d\t%d\t%d\t%d\t%d\t%s\n", Mine.moves, FUEL, Mine.P.x, Mine.P.y, Mine.P.z, frontier,
        (line:gsub("[\t\n]", " "))))
    local why0 = tripWhy
    if line:find(": back to the start", 1, true) then
        local why = line:match("^(.-): back to the start") or "?"
        if why:find("bulk") or why:find("blocks") then tripWhy = "start-bulk"
        elseif why:find("[Ff]uel") then tripWhy = "start-fuel"
        elseif why:find("chests") then tripWhy = "start-chests"
        else tripWhy = "start-valuables" end
    elseif line:find("Not enough fuel to get out", 1, true) then tripWhy = "start-fuel"
    elseif line:find("^Built home") then tripWhy = nil
    elseif line:find(": back to home %d+%.$") and not line:find("^Inventory nearly full") then
        local why = line:match("^(.-) at ") or line
        if why:find("bulk") or why:find("blocks") then tripWhy = "home-bulk"
        elseif why:find("[Ff]uel") then tripWhy = "home-fuel"
        else tripWhy = "home-other" end
    elseif line:find("^Gathering") then tripWhy = "gather"
    elseif line:find("^Walking back to the start") and not tripWhy then tripWhy = "start-other" end
    if tripWhy ~= why0 then tripZ, tripAway = Mine.P.z, false end
end
-- (2026-12-04) the full trace, every call and the state now and then: trace/instrument.lua says what it writes
local inst = dofile(PROJ .. "/bench/instrument.lua")({ Mine = Mine, out = OUT, T_ = T_,
    bin = bin, frontier = function() return frontier end, trip = function() return tripWhy end })
-- ==== end of the trace's setup ====

local progress = assert(io.open(OUT .. "progress.txt", "w"))
local t0 = os.clock()
local waited
local COUNT = { lowFuel = 0, walksBack = 0, gathers = 0, noRoom = 0, hauls = 0 }
local lastHome, lastHomeZ = 0, 0
-- (BENCH_MAXSEC: a run that long is stopped, as if by Ctrl+T, and tallied where it stands: timed_out in the metrics)
local MAXSEC = tonumber(env("BENCH_MAXSEC") or "") or 6000
local timedOut = false
ONPRINT = function(line)
    if not timedOut and os.clock() - t0 > MAXSEC then
        timedOut = true
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    traceLine(line)
    inst.msg(line)
    local k, z = line:match("^Built home (%d+) at z=(%d+)")
    if k then lastHome, lastHomeZ = tonumber(k), tonumber(z) end
    if line:find("Low on fuel", 1, true) then COUNT.lowFuel = COUNT.lowFuel + 1 end
    if line:find("back to the start", 1, true) then COUNT.walksBack = COUNT.walksBack + 1 end
    if line:find("^Gather") then COUNT.gathers = COUNT.gathers + 1 end
    if line:find("^No room to bring back") then COUNT.noRoom = COUNT.noRoom + 1 end
    if line:find("[Hh]aul") then COUNT.hauls = COUNT.hauls + 1 end
    if line:find("^Built home") or line:find("back to the start") or line:find("Gather") or line:find("Crafting")
        or line:find("Stopp") or line:find("Low on fuel") or line:find("[Hh]aul") or line:find("Waiting") then
        progress:write(string.format("%7.0fs fuel %6d z %5d moves %8d  %s\n", os.clock() - t0, FUEL, Mine.P.z, Mine.moves, line))
        progress:flush()
    end
end
-- Waiting at the start for supplies: it couldn't keep itself going; the run ends there.
ONSLEEP = function()
    local last = Mine.log[#Mine.log] or ""
    if not last:find("Waiting at the start", 1, true) then return end       -- (another wait: a scanner's cooldown, say)
    waited = last
    STOPPED_HERE = true
    error("Terminated", 0)
end

local settings0 = settings
local defaults = {}
settings = { define = function(name, o) defaults[name] = o.default end,
             get = function(name) return defaults[name] end, set = function() end, save = function() end }
-- (STRIP_SET: settings for the run, "name=value,name=value"; numbers as numbers, true and false as booleans)
for pair in (env("STRIP_SET") or ""):gmatch("[^,]+") do
    local name, v = pair:match("^([^=]+)=(.*)$")
    local val = tonumber(v)
    if v == "true" then val = true elseif v == "false" then val = false elseif val == nil then val = v end
    local define = settings.define
    settings.define = function(n, o) define(n, o); if n == name then defaults[n] = val end end
end
local args = { SIZE, SIZEH, tostring(LENGTH) }
if env("STRIP_SPACING") then args[#args + 1] = "--spacing"; args[#args + 1] = env("STRIP_SPACING") end
DUG = DUG_PROXY
run(table.unpack(args))
settings = settings0
DUG = DUG_REAL
events:close()
local instMetrics = inst.finish()
do  -- the trace's bins, as JSON lines: one bin a line
    local tf = assert(io.open(OUT .. "bins.jsonl", "w"))
    local function obj(t)
        local parts = {}
        for k2, v in pairs(t) do parts[#parts + 1] = string.format("%q: %d", k2, v) end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    local bins = {}
    for b in pairs(TB) do bins[#bins + 1] = b end
    table.sort(bins)
    for _, b in ipairs(bins) do
        local t = TB[b]
        tf:write(string.format('{"bin": %d, "z0": %d, "fuelMin": %d, "fuelMax": %d, "moves": %s, "dugFor": %s, "dugAt": %s, "calls": %s, "fuelAt": %s, "fuelFor": %s}\n',
            b, b * BIN, t.fuelMin == math.huge and -1 or t.fuelMin, t.fuelMax == -math.huge and -1 or t.fuelMax,
            obj(t.moves), obj(t.dugFor), obj(t.dugAt), obj(t.calls or {}), obj(t.fuelAt or {}), obj(t.fuelFor or {})))
    end
    tf:close()
end

-- The tally
local function add(t, name, n) t[name] = (t[name] or 0) + n end
local function sorted(t)
    local names = {}
    for n in pairs(t) do names[#names + 1] = n end
    table.sort(names, function(a, b) if t[a] ~= t[b] then return t[a] > t[b] end return a < b end)
    return names
end
local where = { start = {}, homes = {}, board = {} }
local homeChests = 0
for _, c in ipairs(Mine.chests()) do
    local into = (c.z == 0) and where.start or where.homes
    if c.z ~= 0 then homeChests = homeChests + 1 end
    for _, it in pairs(c.inv) do if type(it) == "table" and it.name then add(into, it.name, it.count) end end
end
for s = 1, 16 do local it = Mine.inv[s]; if it then add(where.board, it.name, it.count) end end
local out = assert(io.open(OUT .. "tally.txt", "w"))
local function say(s) out:write(s .. "\n") end
local VALUE = { ["minecraft:coal"] = 80, ["minecraft:charcoal"] = 80, ["minecraft:coal_block"] = 800 }
local burnt = 0
for n, c in pairs(BURNT) do burnt = burnt + (VALUE[n] or 0) * c end
local state = tostring(Mine.jobState())
say(string.format("%sx%s, LENGTH %d, start fuel %d + %d coal, %d chests, %d torches; scanner %s; settings %s", SIZE, SIZEH,
    LENGTH, FUEL0, COAL0, CHESTS0, TORCHES0, tostring(SCAN), env("STRIP_SET") or "(defaults)"))
say(string.format("the furthest home %d (z=%d); ended at z=%d, fuel %d, job %s; %.0f s; moves %d, turns %d, digs %d, scans %d",
    lastHome, lastHomeZ, Mine.P.z, FUEL, state, os.clock() - t0, Mine.moves, Mine.turns, DIGS, SCANS))
if waited then say("waiting at the start: " .. tostring(waited)) end
for _, sec in ipairs({ { "Dug", DUG }, { "Burnt for fuel", BURNT }, { "Crafted", CRAFTED }, { "Swept out of the start's top chest", SWEPT },
                       { "In the start's chests", where.start }, { "In the homes (" .. homeChests .. " chests)", where.homes },
                       { "Aboard", where.board } }) do
    say("\n" .. sec[1] .. ":")
    for _, n in ipairs(sorted(sec[2])) do say(string.format("%9d  %s", sec[2][n], n)) end
end
say(string.format("\nThrown away: %d", THROWN or 0))
say("\nThe last lines:")
for i = math.max(1, #Mine.log - 40), #Mine.log do say("  " .. Mine.log[i]) end
out:close()
progress:close()

-- metrics.json: the numbers every experiment is compared on.
-- A kind is a supply (what the turtle needs to run), bulk (filler rock), or a valuable (everything else).
local BULKY = { cobblestone = true, cobbled_deepslate = true, andesite = true, diorite = true, granite = true, tuff = true,
                gravel = true, dirt = true, sand = true, deepslate = true, stone = true, calcite = true, clay_ball = true,
                smooth_basalt = true, dripstone_block = true, moss_block = true, asurine = true, limestone = true,
                ochrum = true, crimsite = true, veridium = true, sandstone = true, flint = true }
local function kindOf(name)
    if needed(name) then return "supply" end
    if BULKY[name:match(":(.+)$") or name] then return "bulk" end
    return "valuable"
end
local KEY = { diamond = "minecraft:diamond", raw_iron = "minecraft:raw_iron", raw_gold = "minecraft:raw_gold",
              raw_copper = "minecraft:raw_copper", redstone = "minecraft:redstone", lapis = "minecraft:lapis_lazuli",
              emerald = "minecraft:emerald" }
local function keyed(t)
    local k = { zinc = 0, platinum = 0, valuables = 0 }
    for short, name in pairs(KEY) do k[short] = t[name] or 0 end
    for name, n in pairs(t) do
        if name:find("zinc") then k.zinc = k.zinc + n end
        if name:find("platinum") then k.platinum = k.platinum + n end
        if kindOf(name) == "valuable" then k.valuables = k.valuables + n end
    end
    return k
end
local function supplies(t)
    return { chests = t["minecraft:chest"] or 0, torches = t["minecraft:torch"] or 0,
             coal = (t["minecraft:coal"] or 0) + (t["minecraft:charcoal"] or 0) + 9 * (t["minecraft:coal_block"] or 0) }
end
local delivered = {}
for n, c in pairs(SWEPT) do add(delivered, n, c) end
for n, c in pairs(where.start) do if kindOf(n) ~= "supply" then add(delivered, n, c) end end
local stranded = {}
for n, c in pairs(where.homes) do add(stranded, n, c) end
for n, c in pairs(where.board) do add(stranded, n, c) end
local atStart, inTunnel = supplies(where.start), supplies(stranded)
local m = {
    size = SIZE .. "x" .. SIZEH, length_asked = LENGTH, settings = env("STRIP_SET") or "", spacing = env("STRIP_SPACING") or "",
    job = state, stopped_waiting = waited or "", finished = (state == "done"), timed_out = timedOut,
    homes = lastHome, reach_z = lastHomeZ, moves = Mine.moves, turns = Mine.turns, digs = DIGS, scans = SCANS,
    fuel_spent = FUEL0 + burnt - FUEL, sim_seconds = math.floor(os.clock() - t0),
    kit = { fuel = FUEL0, coal = COAL0, chests = CHESTS0, torches = TORCHES0 },
    -- what the run drew from the start's kit and did not bring back (negative: it brought back more than it took)
    net_drawn = { chests = CHESTS0 - atStart.chests, coal = COAL0 - atStart.coal, torches = TORCHES0 - atStart.torches },
    supplies_left_in_tunnel = inTunnel,
    delivered = keyed(delivered),           -- valuables at the start when the run ended (swept out, or in its chests)
    stranded = keyed(stranded),             -- valuables left in the tunnel's home chests or aboard
    dug = keyed(DUG),
    coal_dug = DUG["minecraft:coal"] or 0, crafted_chests = CRAFTED["minecraft:chest"] or 0,
    crafted_torches = CRAFTED["minecraft:torch"] or 0, thrown_away = THROWN or 0, home_chests = homeChests,
    counts = COUNT,
}
-- (the full trace's: fuel gained by item, lava included, and by where it was taken: start, home, face, tunnel, shaft, spur)
m.fuel_by_item, m.fuel_by_where, m.fuel_gained = instMetrics.fuel_by_item, instMetrics.fuel_by_where, instMetrics.fuel_gained
m.delivered_per_1000_moves =m.moves > 0 and math.floor(m.delivered.valuables * 1000 / m.moves * 10) / 10 or 0
local function json(v, ind)
    if type(v) == "table" then
        local keys, parts = {}, {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do parts[#parts + 1] = ind .. "  " .. string.format("%q", k) .. ": " .. json(v[k], ind .. "  ") end
        return "{\n" .. table.concat(parts, ",\n") .. "\n" .. ind .. "}"
    elseif type(v) == "string" then return '"' .. v:gsub('[%c"\\]', " ") .. '"'
    else return tostring(v) end
end
local f = assert(io.open(OUT .. "metrics.json", "w"))
f:write(json(m, "") .. "\n")
f:close()
Mine.print(string.format("bench: %s, home %d (z=%d), job %s%s; delivered %d valuables (%d diamonds), stranded %d; drew %d chests, %d coal, %d torches; moves %d",
    m.size, m.homes, m.reach_z, state, waited and " (waiting at the start)" or "", m.delivered.valuables, m.delivered.diamond,
    m.stranded.valuables, m.net_drawn.chests, m.net_drawn.coal, m.net_drawn.torches, m.moves))
