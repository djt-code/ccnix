-- sim/mine_gather.lua
--
-- `mine` gathering, its ledger and taking chests back (ADR-0028): the wood
-- it passed (planks in the tunnel's wall, a mineshaft behind it) noted as
-- a find; out of chests with a crafting table at hand, it goes back there,
-- gathers the wood (through open cells without a Geo Scanner; with one,
-- by scans, rails and coal too), crafts chests and carries on; `mine
-- gather` does the same by hand; the ledger lets the walk out pass homes
-- without turning to their chests, and `mine where` lists it; an emptied
-- valuables chest taken back is put back when a home needs it again.

local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local Mine = require("mineworld")
MINE_DEFAULTS = { ["mine.bulkEvery"] = 1 }   -- (written for a bulk chest at every home, as before ADR-0029)
local run = Mine.runner(PROJ)
local get, set, chestAt = Mine.get, Mine.set, Mine.chestAt
local setup, stock = Mine.setup, Mine.stock
local startAt, atStart, jobState = Mine.startAt, Mine.atStart, Mine.jobState
local check, logHas, contents = Mine.check, Mine.logHas, Mine.contents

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

local PLANKS, TABLE, RAIL = "minecraft:oak_planks", "minecraft:crafting_table", "minecraft:rail"

-- A mineshaft off the left wall at z=4: planks in the wall itself (x=-1,
-- rows 0 and 1), and behind them a corridor two high (x=-2..-9, y=0..1)
-- with a planks floor and ceiling.  `gap`: rock between the wall and the
-- corridor (then nothing in the wall, the corridor from x=-1-gap); `to`:
-- the corridor's far end (-9).
local function mineshaft(gap, extra, to)
    local x0 = -2 - (gap or 0)
    LAST_X = to or -9
    if not gap then
        set(-1, 0, 4, { name = PLANKS }); set(-1, 1, 4, { name = PLANKS })
    end
    for x = x0, LAST_X, -1 do
        set(x, 0, 4, nil); set(x, 1, 4, nil)
        set(x, -1, 4, { name = PLANKS }); set(x, 2, 4, { name = PLANKS })
    end
    if extra then extra() end
end
local function planksLeft()
    local n = 0
    for x = -1, LAST_X, -1 do for y = -1, 2 do
        if (get(x, y, 4) or {}).name == PLANKS then n = n + 1 end
    end end
    return n
end

--------------------------------------------------------------------------
-- G1. no scanner, no crafting table: it passes the planks in the wall (no
--     wood wanted without a table) and notes them; out of chests after
--     home 1, it stops.  A table put in the start chest: `mine --resume`
--     takes it out to home 1, and out of chests again it goes back to the
--     wall, walks the mineshaft's open cells digging the planks, crafts
--     chests from them and builds home 2
--------------------------------------------------------------------------
setup(stock(2, 128, 16))
mineshaft()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 2000, 2000, 0, 0
withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8") end)
check("G1: no table: stopped out of chests after home 1, the planks left in the wall", jobState() == "stopped"
    and logHas("Out of chests") and planksLeft() == 18, jobState() .. ", " .. planksLeft() .. " planks left")
check("...and noted as a find", (Mine.files["mine.finds"] or ""):find("0 wood %-1 %d 4") ~= nil, Mine.files["mine.finds"])
table.insert(chestAt(0, 1, 0), { name = TABLE, count = 1 })
startAt()
withSettings({ ["mine.wait"] = false }, function() run("--resume") end)
check("G1: with a table, out of chests: it gathered from the mineshaft",
    logHas("gathering wood from where it found some") and logHas("Gathered %d+ blocks of wood"), "")
check("...most of the planks dug", planksLeft() <= 4, planksLeft() .. " left")
check("...crafted chests and built home 2", (CRAFTED["minecraft:chest"] or 0) >= 2 and chestAt(-1, 0, 16) ~= nil,
    tostring(CRAFTED["minecraft:chest"]))
check("...the segment marked done", (Mine.files["mine.finds"] or ""):find("0 done") ~= nil, Mine.files["mine.finds"])
check("...back at the start", atStart())
check("...nothing spilled, never dry", (SPILLED or 0) == 0 and DRY == 0)

--------------------------------------------------------------------------
-- G2. with a Geo Scanner: the corridor two blocks behind the wall, out to
--     x=-14, a rail on its floor and iron beside it, past a scan's reach
--     from the tunnel; the first run (no table) only scans and notes the
--     planks (those on the way to nothing it fetches stay); resumed with a
--     table, the gather tunnels out to them and walks the corridor (ADR-0029),
--     taking the planks
--------------------------------------------------------------------------
setup(stock(2, 128, 16))
table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 })
mineshaft(2, function()
    set(-6, 0, 4, { name = RAIL })
    set(-12, 0, 3, { name = "minecraft:iron_ore" })
end, -14)
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED, SCANS = 3000, 3000, 0, 0, 0
withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8") end)
local before = planksLeft()
check("G2: scanner, no table: the planks behind the wall noted, not dug", before == 22
    and (Mine.files["mine.finds"] or ""):find("wood") ~= nil, before .. " planks, finds: " .. tostring(Mine.files["mine.finds"]))
table.insert(chestAt(0, 1, 0), { name = TABLE, count = 1 })
startAt()
withSettings({ ["mine.wait"] = false }, function() run("--resume") end)
check("G2: with a table: gathered by scanning", logHas("Gathered %d+ blocks of wood") and planksLeft() <= 2,
    planksLeft() .. " planks left")
-- (ADR-0029: the gather walks the corridor along its top, for wood only: the rail on its floor and the iron
-- beside it stay; ADR-0028's scanning gather took them)
check("...walked along the corridor's top: the rail on its floor and the iron beside it left",
    (get(-6, 0, 4) or {}).name == RAIL and (get(-12, 0, 3) or {}).name == "minecraft:iron_ore")
check("...built home 2", chestAt(-1, 0, 16) ~= nil)

--------------------------------------------------------------------------
-- G3. `mine gather` by hand, from the start: out to the last home, gather,
--     craft there, and back to the start
--------------------------------------------------------------------------
setup(stock(2, 128, 16))
mineshaft()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 2000, 2000, 0, 0
withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8") end)
startAt()
run("gather")
check("G3: `mine gather` from the start: nothing gathered without a crafting table anywhere",
    logHas("Nothing to gather"), "")
table.insert(chestAt(0, 1, 0), { name = TABLE, count = 1 })
startAt()
run("gather")
check("G3: a table in the start's top chest: taken out to the last home, gathered, crafted there, back at the start",
    logHas("Gathered %d+ blocks of wood") and (CRAFTED["minecraft:chest"] or 0) >= 2 and atStart()
    and count(chestAt(-1, 0, 8), "minecraft:chest") >= 2 and count(chestAt(-1, 0, 8), TABLE) == 1,
    tostring(CRAFTED["minecraft:chest"]))
run("where")
check("`mine where` lists what the homes' chests held", logHas("as last read") and logHas("home 1: "), "")

--------------------------------------------------------------------------
-- G4. the ledger: a tunnel of 4 homes stopped out of chests, resumed with
--     more: the walk out passes homes 1 to 3 (their chests hold only the
--     fuel stock, as the ledger says) without turning to them; with
--     mine.ledger off it turns to each
--------------------------------------------------------------------------
local function walkOut(useLedger)
    setup(stock(8, 192, 16))
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY = 3000, 3000, 0
    withSettings({ ["mine.wait"] = false, ["mine.ledger"] = useLedger },
        function() run("2", "2", "64", "--spacing", "8") end)
    for _, it in ipairs(stock(2, 0)) do table.insert(chestAt(0, 1, 0), it) end
    startAt()
    local turns = Mine.turns
    withSettings({ ["mine.wait"] = false, ["mine.ledger"] = useLedger }, function() run("--resume") end)
    return Mine.turns - turns
end
local with, without = walkOut(true), walkOut(false)
check("G4: the ledger saves turns on the walk out and back", with < without, with .. " turns with it, " .. without .. " without")

--------------------------------------------------------------------------
-- G5. a home whose valuables chest was taken back, resumed from (after
--     `mine reset --home 1`): its chest is put back from the chests on
--     board for the unload
--------------------------------------------------------------------------
setup(stock(6, 128, 16))
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 2000, 2000, 0
withSettings({ ["mine.wait"] = false }, function() run("2", "2", "24", "--spacing", "8") end)
check("G5: the run took back home 1's emptied chest", chestAt(-1, 0, 8) == nil
    and (Mine.files["mine.ledger"] or ""):find("1 gone") ~= nil, tostring(Mine.files["mine.ledger"]))
startAt()
run("reset", "--home", "1")
check("...`mine reset --home 1` takes a home with no valuables chest", logHas("At home 1"), "")
Mine.inv[16] = { name = "minecraft:chest", count = 2 }
withSettings({ ["mine.wait"] = false }, function() run("--resume") end)
-- (it carries on, out of chests again, and the walk back takes the emptied chest back once more)
check("...and the resume from it puts one back, and carries on", logHas("Put a valuables chest back at home 1")
    and not logHas("are missing") and logHas("Back at home 2"), "")

--------------------------------------------------------------------------
-- G6. a tunnel dug before mine noted finds (mine.finds gone): `mine gather
--     --at x,y,z` names the planks by their world cell (the start at
--     100,64,200 facing north: the left wall's (-1,1,4) is 99,65,196)
--------------------------------------------------------------------------
setup(stock(2, 128, 16))
mineshaft()
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY, SPILLED = 2000, 2000, 0, 0
withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8", "--origin", "100,64,200,north") end)
Mine.files["mine.finds"] = nil
table.insert(chestAt(-1, 0, 8), { name = TABLE, count = 1 })
startAt()
run("gather")
check("G6: no finds: nothing to gather", logHas("Nothing to gather"), "")
startAt()
run("gather", "--at", "99,65,196")
check("G6: `mine gather --at` the planks' world cell: gathered from there", logHas("Gathering from 99,65,196 first: z=4, 1 out")
    and logHas("Gathered %d+ blocks of wood") and planksLeft() <= 4 and atStart(), planksLeft() .. " planks left")
startAt()
run("gather", "--at", "99,65,100")
check("G6: a cell nowhere near the tunnel is refused", logHas("not beside the tunnel dug so far"), "")

--------------------------------------------------------------------------
-- G7. (ADR-0029 D2) with a scanner, a cave off the wall (open cells, no
--     wood, no rail): noted as openings, but no gather goes there
--------------------------------------------------------------------------
setup(stock(2, 128, 16))
table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 })
for x = -1, -6, -1 do for y = 0, 1 do set(x, y, 4, nil); set(x, y, 5, nil) end end
startAt(); Mine.inv, Mine.files = {}, {}
FUEL, LOWEST, DRY = 3000, 3000, 0
withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8") end)
table.insert(chestAt(0, 1, 0), { name = TABLE, count = 1 })
startAt()
withSettings({ ["mine.wait"] = false }, function() run("--resume") end)
check("G7: a cave (openings only) noted, but not gathered from", (Mine.files["mine.finds"] or ""):find("open") ~= nil
    and not logHas("Gathering round"), tostring(Mine.files["mine.finds"]))

--------------------------------------------------------------------------
-- G8. (ADR-0029 D3) the mineshaft of G1, and a second room of planks off
--     its corridor behind two blocks of rock (z=7, x=-6..-7): the walk
--     can't see it; with a scanner, the scan after the walk does, and it
--     tunnels to it; without one it stays
--------------------------------------------------------------------------
local function room()
    for x = -6, -7, -1 do for y = 0, 1 do set(x, y, 7, { name = PLANKS }) end end
end
local function roomLeft()
    local n = 0
    for x = -6, -7, -1 do for y = 0, 1 do if (get(x, y, 7) or {}).name == PLANKS then n = n + 1 end end end
    return n
end
local function g8(scanner)
    setup(stock(2, 128, 16))
    if scanner then table.insert(chestAt(0, 1, 0), { name = SCANNER, count = 1 }) end
    mineshaft(nil, room)
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SCANS = 3000, 3000, 0, 0
    withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8") end)
    table.insert(chestAt(0, 1, 0), { name = TABLE, count = 1 })
    startAt()
    local scans = SCANS
    withSettings({ ["mine.wait"] = false }, function() run("--resume") end)
    return roomLeft(), SCANS - scans
end
local withLeft, withScans = g8(true)
local withoutLeft = g8(false)
check("G8: with a scanner, the room the walk couldn't see was found by a scan and dug", withLeft == 0
    and logHas("Gathered %d+ blocks of wood"), withLeft .. " planks left in it, " .. withScans .. " scans")
check("...without one, it stays", withoutLeft == 4, withoutLeft .. " left")

--------------------------------------------------------------------------
-- G9. (the SampleWorld dive bench, 2026-12-04: "Not enough fuel to gather"
--     at a depot with 17,108 fuel aboard and 44,800 in the chest beside
--     it) G1's tunnel, stopped out of chests after home 1, then walked to
--     home 1 (`mine reset --home 1`) with the tank nearly dry, no coal
--     aboard or at the start, and the table and the coal in home 1's
--     chest: the gather takes its fuel from that chest before its check,
--     both by hand (`mine gather`) and out of chests (`mine --resume`)
--------------------------------------------------------------------------
local function g9(how)
    setup(stock(2, 128, 16))
    mineshaft()
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED = 2000, 2000, 0, 0
    withSettings({ ["mine.wait"] = false }, function() run("3", "3", "24", "--spacing", "8") end)
    local start = chestAt(0, 1, 0)
    for i = #start, 1, -1 do if start[i].name == "minecraft:coal" then table.remove(start, i) end end
    for s = 1, 16 do if Mine.inv[s] and Mine.inv[s].name == "minecraft:coal" then Mine.inv[s] = nil end end
    table.insert(chestAt(-1, 0, 8), { name = TABLE, count = 1 })
    FUEL = 60
    startAt()
    run("reset", "--home", "1")
    local coal = count(chestAt(-1, 0, 8), "minecraft:coal")
    withSettings({ ["mine.wait"] = false }, function() run(table.unpack(how)) end)
    return coal, count(chestAt(-1, 0, 8), "minecraft:coal")
end
for _, how in ipairs({ { "gather" }, { "--resume" } }) do
    local before, after = g9(how)
    check("G9: `mine " .. how[1] .. "` at home 1, the tank short and the start dry: fuel from home 1's chest, and gathered",
        not logHas("Not enough fuel") and logHas("Gathered %d+ blocks of wood") and planksLeft() <= 4 and after < before,
        planksLeft() .. " planks left, home 1's coal " .. before .. " -> " .. after)
end
