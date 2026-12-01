-- sim/mine_water_pocket.lua
--
-- `mine` meeting a pocket of water inside the tunnel's box, mid-segment,
-- as the field had it: a 10x10 tunnel, 32 long (two segments), a 3x3x3
-- pocket of water sources in the second segment's box.  A lane digs into
-- it, the water it meets is sealed and dried, and that counts as open
-- water met (six sources close together).  With a scanner, a scan from
-- there shows nothing much is left: it carries on with that lane, sealing
-- as it goes (it used to go home, work the segment as open water from its
-- start and dig every lane again from the first).  Without one, the probe
-- says under half: the same.  Each is judged against the same tunnel dug
-- with no pocket.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
local run = Mine.runner(PROJ)
local get, set, chestAt = Mine.get, Mine.set, Mine.chestAt
local setup, stock = Mine.setup, Mine.stock
local startAt, atStart = Mine.startAt, Mine.atStart
local check, logHas, leftIn = Mine.check, Mine.logHas, Mine.leftIn
local settleWater, isWater = Mine.settleWater, Mine.isWater
local flow = Mine.flow

local W, H = 10, 10

local function wetIn(z1, z2)
    local n = 0
    for x = 0, W - 1 do for y = 0, H - 1 do for z = z1, z2 do
        if isWater(get(x, y, z)) then n = n + 1 end
    end end end
    return n
end

local function tunnel(scanner, pocket)
    local kit = stock(6, 256, 128)
    if scanner then table.insert(kit, 1, { name = SCANNER, count = 1 }) end
    setup(kit)
    local c = chestAt(0, -1, 0)
    for _ = 1, 8 do table.insert(c, { name = "minecraft:cobblestone", count = 64 }) end
    if pocket then
        for x = 5, 7 do for y = 4, 6 do for z = 22, 24 do
            set(x, y, z, { name = "minecraft:water", level = 0 })
        end end end
    end
    startAt(); Mine.inv, Mine.files = {}, {}
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    FUEL, DRY, PLACED = 20000, 0, 0
    WATERY = true
    settleWater()
    run(tostring(W), tostring(H), "32", "--spacing", "16")
    WATERY = false
    return Mine.moves
end

for _, v in ipairs({ { "P1", true }, { "P2", false } }) do
    local id, scanner = v[1], v[2]
    local dry = tunnel(scanner, false)
    local moves = tunnel(scanner, true)
    check(id .. ": finished", logHas("^Done"), moves .. " moves, " .. dry .. " with no pocket")
    if scanner then
        check(id .. ": a scan from where it met the water says to tunnel on",
            logHas("^Water at z=%d+: a scan from here sees %d+%% of the tunnel ahead and its sides wet %(%d+ of %d+%): tunnelling on"))
    else
        check(id .. ": the probe says to tunnel on", logHas("the probe met %d+%% %(under half%): tunnelling on"))
    end
    check(id .. ": no open water, no bulkhead", not logHas("^Open water at") and not logHas("^Bulkhead across"))
    check(id .. ": the tunnel is dry", wetIn(1, 32) == 0, wetIn(1, 32) .. " blocks of water")
    check(id .. ": dug to the end", leftIn(0, W - 1, 0, H - 1, 1, 32) == 0, leftIn(0, W - 1, 0, H - 1, 1, 32) .. " blocks left")
    check(id .. ": no more than a quarter more moves than with no pocket", moves <= dry * 1.25,
        moves .. " moves, " .. dry .. " with no pocket")
    check(id .. ": back at the start", atStart())
end

-- P3. water that is open water, met mid-segment by a lane part way up (a
--     lake over all but the bottom three rows, the ceiling and the walls,
--     z=20..26), a scanner on board: the scan from there says open water;
--     past it, the lanes carry on from where they had got to rather than
--     from the first
local kit = stock(6, 256, 128)
table.insert(kit, 1, { name = SCANNER, count = 1 })
setup(kit)
local c = chestAt(0, -1, 0)
for _ = 1, 12 do table.insert(c, { name = "minecraft:cobblestone", count = 64 }) end
for x = -3, W + 2 do for y = 3, H + 2 do for z = 20, 26 do
    set(x, y, z, { name = "minecraft:water", level = 0 })
end end end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, PLACED = 20000, 0, 0
WATERY = true
settleWater()
run(tostring(W), tostring(H), "32", "--spacing", "16")
WATERY = false
check("P3: finished", logHas("^Done"), Mine.moves .. " moves")
check("P3: open water", logHas("^Open water at"))
check("P3: past it, the lanes carry on where they had got to (not lane 1)",
    logHas("^Out of the water at z=%d+: the lanes carry on from lane [2-9]%d* of"))
check("P3: the tunnel is dry", wetIn(1, 32) == 0, wetIn(1, 32) .. " blocks of water")
local leftAt = {}
for x = 0, W - 1 do for y = 0, H - 1 do for z = 1, 32 do
    local b = get(x, y, z)
    if b and #leftAt < 8 then leftAt[#leftAt + 1] = x .. "," .. y .. "," .. z .. " " .. tostring(b.name) end
end end end
check("P3: dug to the end", leftIn(0, W - 1, 0, H - 1, 1, 32) == 0,
    leftIn(0, W - 1, 0, H - 1, 1, 32) .. " blocks left " .. table.concat(leftAt, "; "))
check("P3: back at the start", atStart())

-- P4. (turtle 40, home 22) P3's lake further along the segment, out of the scan from the home's reach: the lanes meet
--     it, a scan from there says open water, and open water from the home sees none ("Out of the water at z=17")
--     and leaves at once; the lanes meet it again and round it went, five times.  Now once: the water met after is
--     sealed as the lanes go.
kit = stock(6, 256, 128)
table.insert(kit, 1, { name = SCANNER, count = 1 })
setup(kit)
c = chestAt(0, -1, 0)
for _ = 1, 12 do table.insert(c, { name = "minecraft:cobblestone", count = 64 }) end
for x = -3, W + 2 do for y = 3, H + 2 do for z = 26, 32 do
    set(x, y, z, { name = "minecraft:water", level = 0 })
end end end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, PLACED = 20000, 0, 0
WATERY = true
settleWater()
run(tostring(W), tostring(H), "32", "--spacing", "16")
WATERY = false
local rounds = 0
for _, l in ipairs(Mine.log) do if l:find("^Out of the water at z=17:") then rounds = rounds + 1 end end
check("P4: finished", logHas("^Done"), Mine.moves .. " moves")
check("P4: open water from the home that found none, once at most", rounds <= 1, rounds .. " times")
check("P4: the tunnel is dry", wetIn(1, 32) == 0, wetIn(1, 32) .. " blocks of water")
check("P4: dug to the end", leftIn(0, W - 1, 0, H - 1, 1, 32) == 0, leftIn(0, W - 1, 0, H - 1, 1, 32) .. " blocks left")
check("P4: back at the start", atStart())

-- P5. (turtle 40, under an ocean) out of a fetch's path for room: water reaches the path's far end as it leaves (a
--     source put over it the moment it says "Inventory nearly full"), and the path, left open while it was away,
--     ran the water down into the tunnel.  Now each step out seals behind: the tunnel stays dry while it's away.
local PW, PH = 6, 6
kit = stock(6, 256, 128)
table.insert(kit, 1, { name = SCANNER, count = 1 })
setup(kit)
set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))          -- (room at the start for 30 kinds)
set(0, -1, 0, Mine.bigChest(chestAt(0, -1, 0)))
c = chestAt(0, -1, 0)
for _ = 1, 12 do table.insert(c, { name = "minecraft:cobblestone", count = 64 }) end
local n = 0
for z = 3, 12 do for y = 2, 4 do
    n = n + 1
    set(8, y, z, { name = "modded:gem" .. n .. "_ore" })        -- (30 kinds: the inventory fills on the way)
end end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, PLACED = 20000, 0, 0
WATERY = true
local poured, wetWhileAway = nil, 0
ONPRINT = function(line)
    local x, y, z = line:match("^Inventory nearly full at %((%-?%d+),(%-?%d+),(%-?%d+)%)")
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if x and not poured and x > PW then
        poured = { x, y + 1, z }
        set(x, y + 1, z, { name = "minecraft:water", level = 0 })
        flow(x, y + 1, z)
    end
end
ONMOVE = function(_, _, _, nx, ny, nz)
    if poured and nz == 0 and nx == 0 and ny == 0 and wetWhileAway == 0 then     -- (home: how much got in on the way)
        for x = 0, PW - 1 do for y = 0, PH - 1 do for z = 1, 16 do
            if isWater(get(x, y, z)) then wetWhileAway = wetWhileAway + 1 end
        end end end
        wetWhileAway = wetWhileAway + 0.5                     -- (counted once)
    end
end
run(tostring(PW), tostring(PH), "16", "--spacing", "16")
ONPRINT, ONMOVE = nil, nil
WATERY = false
check("P5: the water put over the path as it left for room", poured ~= nil, tostring(poured and table.concat(poured, ",")))
check("P5: none of it in the tunnel by the time it was home", wetWhileAway == 0.5, (wetWhileAway - 0.5) .. " blocks of water")
local wet5 = 0
for x = 0, PW - 1 do for y = 0, PH - 1 do for z = 1, 16 do if isWater(get(x, y, z)) then wet5 = wet5 + 1 end end end end
check("P5: finished, the tunnel dry", logHas("^Done") and wet5 == 0, wet5 .. " blocks of water")

-- P6. (turtle 40, the owner, 2026-12-01) under an ocean: water two blocks over the ceiling, falling from sources above
--     it, across the whole width and on past both sides, for z=22..50.  Each source traced and filled left another:
--     348 traces and fills, 2348 moves.  Where the scans see water spread wide over the hole, a block goes in over the
--     tunnel where it comes in, no tracing (a scan taken for it if none has seen there yet).  A stream falling from a
--     cave (mine_above) is still traced.
local OW, OH = 6, 6
kit = stock(16, 256, 128)
table.insert(kit, 1, { name = SCANNER, count = 1 })
setup(kit)
c = chestAt(0, -1, 0)
for _ = 1, 12 do table.insert(c, { name = "minecraft:cobblestone", count = 64 }) end
for x = -3, OW + 2 do for z = 22, 50 do
    for y = OH, OH + 1 do set(x, y, z, { name = "minecraft:water", level = 8 }) end
    for y = OH + 2, OH + 3 do set(x, y, z, { name = "minecraft:water", level = 0 }) end
end end
startAt(); Mine.inv, Mine.files = {}, {}
EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
FUEL, DRY, PLACED = 50000, 0, 0
WATERY = true
settleWater()
INGRESS = 0
run(tostring(OW), tostring(OH), "72", "--spacing", "36")
local ingress6 = INGRESS
WATERY = false
local traces = 0
for _, l in ipairs(Mine.log) do if l:find("^Traced the water") or l:find("still coming") then traces = traces + 1 end end
local wet6, left6 = 0, 0
for x = 0, OW - 1 do for y = 0, OH - 1 do for z = 1, 72 do
    local b = get(x, y, z)
    if isWater(b) then wet6 = wet6 + 1 elseif b then left6 = left6 + 1 end
end end end
check("P6: under an ocean, no tracing: a block over each hole", traces == 0, traces .. " traced or filled, " .. Mine.moves .. " moves")
check("P6: no more moves than 2100 (2348 tracing; 1652 plugging as water came in, 2000 sealing over the top row)",
    Mine.moves <= 2100, Mine.moves .. " moves, water flowed in " .. ingress6 .. " times")
-- (the owner, 2026-12-01: in game the ocean poured in at each block of the top row dug, before it was plugged, and the
-- turtle hunted it; the sim's water doesn't spread between the turtle's actions, so it shows no difference)
check("P6: it went up into each top-row block under the water as it dug it (174 under it), to seal over it",
    logHas("Went up to seal the water over 1%d%d blocks of the top row"), (Mine.log[#Mine.log - 1] or ""):sub(1, 120))
check("P6: the tunnel dry and dug to the end", wet6 == 0 and left6 == 0 and logHas("^Done"), wet6 .. " water, " .. left6 .. " left")
