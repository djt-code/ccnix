-- sim/tidy_chest.lua
--
-- `tidy` (T.compactContainer): a large chest left by drops, with part stacks
-- here and there and full stacks scattered, is merged (one part stack an
-- item) and laid out from the first slot, like with like, the free slots
-- after.  A second run moves nothing.  A full chest with no free slot in
-- the turtle merges but says why it didn't sort; a wrong side and a side
-- with no container are refused with why.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local M = require("mock")
local check = M.check

local S = M.state()
fs = M.fsApi(S)
shell = M.shellApi("tidy.lua")
sleep = function() end
M.capturePrint(S)
printError = function(...) print("printError: " .. table.concat({ ... }, " ")) end

local chest, SIZE = {}, 54
local chestPeripheral = M.containerPeripheral(chest, SIZE, "front")
peripheral = {
    getType = function(side) return side == "front" and "minecraft:chest" or nil end,
    getMethods = function() return {} end,
    wrap = function(side) return side == "front" and chestPeripheral or nil end,
    getName = function(p) return p._name end,
}
turtle = M.merge(M.inventoryApi(S), M.equipmentApi(S), M.fuelApi(S),
    M.actingApi(S, "suck", function(_, _, _, _, n) return M.suckFrom(S, chest, SIZE, n) end),
    M.actingApi(S, "drop", function(_, _, _, _, n) return M.dropInto(S, chest, SIZE, n) end))

local run = M.runner(S, PROJ .. "/turtle/tidy.lua", { before = function() PUSHES = 0 end, stats = function() return "pushes: " .. PUSHES end })

local SHORT = { netherrack = "NR", soul_soil = "SS", coal = "CO", redstone = "RS", gold_nugget = "GN",
                cobbled_deepslate = "CD", gravel = "GR", wheat = "WH", carrot = "CA" }
-- The chest as rows of 9: "NR64" a slot, ".." an empty one
local function rows()
    local out = {}
    for r = 0, SIZE / 9 - 1 do
        local cells = {}
        for c = 1, 9 do
            local d = chest[r * 9 + c]
            local id = d and d.name:sub(#"minecraft:" + 1)
            cells[c] = d and string.format("%s%2d", SHORT[id] or id, d.count) or " .. "
        end
        out[#out + 1] = "   | " .. table.concat(cells, " ")
    end
    return table.concat(out, "\n")
end
local function totals()
    local t = {}
    for s = 1, SIZE do
        local d = chest[s]
        if d then t[d.name] = (t[d.name] or 0) + d.count end
    end
    return t
end
-- No stack after an empty slot, one part stack an item, and each item's stacks side by side
local function packed()
    local gap, part, last, seen = nil, {}, nil, {}
    for s = 1, SIZE do
        local d = chest[s]
        if not d then
            gap = gap or s
        else
            if gap then return "a stack in slot " .. s .. " after the empty slot " .. gap end
            if d.count < 64 then
                if part[d.name] then return d.name .. " has two part stacks" end
                part[d.name] = true
            end
            if d.name ~= last then
                if seen[d.name] then return d.name .. " split up (slot " .. s .. ")" end
                seen[d.name], last = true, d.name
            end
        end
    end
    return "yes"
end
local function put(slot, id, count) chest[slot] = { name = "minecraft:" .. id, count = count } end

-- The chest in the screenshot: full stacks along the top, three small ones in the middle, part stacks at the end
for s = 1, 3 do put(s, "netherrack", 64) end
for s = 4, 12 do put(s, "soul_soil", 64) end
put(15, "soul_soil", 64)
put(28, "coal", 2); put(29, "redstone", 22); put(30, "gold_nugget", 8)
put(50, "cobbled_deepslate", 48); put(51, "soul_soil", 38); put(52, "gravel", 14)
put(53, "netherrack", 31); put(54, "soul_soil", 24)
local before = totals()
M.realPrint("chest before:\n" .. rows())
run()
M.realPrint("chest after:\n" .. rows())
check("laid out from the first slot, one part stack an item, like with like", packed() == "yes", packed())
local same = true
for name, n in pairs(before) do same = same and totals()[name] == n end
for name in pairs(totals()) do same = same and before[name] ~= nil end
check("the chest holds what it held", same)
check("the soul soil's two part stacks are one (38 + 24 = 62)", chest[20] and chest[20].name == "minecraft:soul_soil"
    and chest[20].count == 62)
check("it says the slots in use before and after", M.logHas(S, "^Tidied the container on the front side: 21 slots in use before, 20 after, of 54%.$"))

run("front")
check("a second run moves nothing", PUSHES == 0, PUSHES .. " pushes")

-- A full chest out of order, and no free slot in the turtle to hold a stack while it sorts: what merging frees is
-- room enough; with no part stacks to merge, it says why it didn't sort
for s = 1, SIZE do put(s, s % 2 == 0 and "wheat" or "carrot", 64) end
put(SIZE - 1, "wheat", 10); put(SIZE - 3, "wheat", 20)
for s = 1, 16 do S.inv[s] = { name = "minecraft:cobblestone", count = 64 } end
run()
local thirty = 0
for s = 1, SIZE do if chest[s] and chest[s].count == 30 then thirty = thirty + 1 end end
check("a full chest's part stacks are merged (wheat 20 + 10), which frees a slot to sort it with", thirty == 1
    and packed() == "yes", packed())
for s = 1, SIZE do put(s, s % 2 == 0 and "wheat" or "carrot", 64) end
run()
check("a full chest with no turtle slot free: it says why it didn't sort", M.logHas(S, "^printError: Merged the part stacks in the container on the front side %(54 slots in use before, 54 after, of 54%), but couldn't sort it: it is full, and the turtle has no empty slot to hold a stack while it sorts$"))
-- with a slot free in the turtle it sorts the full chest
for s = 1, SIZE do put(s, s % 2 == 0 and "wheat" or "carrot", 64) end
S.inv[16] = nil
run()
check("a full chest is sorted with a turtle slot to hold a stack", packed() == "yes" and S.inv[16] == nil, packed())

run("sideways")
check("a wrong side gives the usage", M.logHas(S, "^printError: Usage: tidy %[front|top|bottom|left|right|back%]$"))
run("top")
check("no container there: says so", M.logHas(S, "^printError: no container on the top side$"))
