-- sim/mine_pack.lua
--
-- `mine` packing for the haul (mine.pack): at a home, with the crafting
-- table the supplies bring, nine of an ore's drop are crafted into its
-- block, the spare coal too (all but a loose stack); the valuables go
-- forward with the supplies to the new home, so they are packed and hauled
-- from one chest, and the home left behind gives its chest back; a walk
-- back brings the blocks, which go in the start's top chest as blocks
-- (mine.unpack, off by default: crafted back into items at a chest of
-- the turtle's own, put down in the tunnel's first block and taken back).  A run cut short carries on; without a crafting
-- table, and with mine.pack off, the valuables are carried as dug.  The
-- computer going down in the middle of a craft (nothing tidied up) is put
-- right by `mine reset` and `mine --resume`.  And a load of whole stacks
-- goes to the start as soon as the newest home holds one (mine.packLoad).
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

-- (ADR-0032 D6) mine.unpack is off by default: the scenarios of unpacking at the start turn it on.
local function runU(...)
    local a = { ... }
    withSettings({ ["mine.unpack"] = true }, function() run(table.unpack(a)) end)
end

-- A 2x2 tunnel 32 long, homes every 8 (at z=8, 16 and 24).  In the second and third segments: copper (3 raw
-- copper a block), diamond and coal ore, more than nine of each drop, and two stacks of coal in the kit.
local COPPER, DIAMOND, COAL = 14, 11, 30
local function fresh(table_, chests)
    local kit = stock(chests or 10, 128)
    if table_ then kit[#kit + 1] = { name = "minecraft:crafting_table", count = 1 } end
    setup(kit)
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    local n = { copper = 0, diamond = 0, coal = 0 }
    for z = 9, 23 do
        for x = 0, 1 do
            for y = 0, 1 do
                local i = (z * 4 + x * 2 + y) % 3
                if i == 0 and n.copper < COPPER then
                    n.copper = n.copper + 1
                    set(x, y, z, { name = "minecraft:copper_ore" })
                elseif i == 1 and n.diamond < DIAMOND then
                    n.diamond = n.diamond + 1
                    set(x, y, z, { name = "minecraft:diamond_ore" })
                elseif i == 2 and n.coal < COAL then
                    n.coal = n.coal + 1
                    set(x, y, z, { name = "minecraft:coal_ore" })
                end
            end
        end
    end
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED = 2000, 2000, 0, 0
    CHEST_SPILLED = 0
end

-- How many of `name` there are: in the start's top chest, in the tunnel's chests, aboard.
local function where(name)
    local at = { start = 0, homes = 0, board = 0 }
    for _, c in ipairs(Mine.chests()) do
        local _, have = contents(c.inv)
        if c.z == 0 then at.start = at.start + (have[name] or 0) else at.homes = at.homes + (have[name] or 0) end
    end
    for s = 1, 16 do
        local it = Mine.inv[s]
        if it and it.name == name then at.board = at.board + it.count end
    end
    return at
end
local function blocksAnywhere()
    local n = 0
    for _, name in ipairs({ "minecraft:raw_copper_block", "minecraft:diamond_block" }) do
        local at = where(name)
        n = n + at.start + at.homes + at.board
    end
    return n
end
-- No chest of the turtle's own left standing: the tunnel's first block, and over each home.
local function noWorkChest()
    if get(0, 0, 1) ~= nil then return false, "a block in the tunnel's first cell: " .. tostring(get(0, 0, 1).name) end
    for z = 8, 24, 8 do
        if get(0, 1, z) ~= nil then return false, "a block over the home at z=" .. z .. ": " .. tostring(get(0, 1, z).name) end
    end
    return true, ""
end

-- 1. the whole run: packed at the homes, unpacked at the start
fresh(true)
runU("2", "2", "32", "--spacing", "8")
local copper, diamond = where("minecraft:raw_copper"), where("minecraft:diamond")
check("packed at the homes: copper and diamond blocks crafted", (CRAFTED["minecraft:raw_copper_block"] or 0) >= 4
    and (CRAFTED["minecraft:diamond_block"] or 0) >= 1,
    (CRAFTED["minecraft:raw_copper_block"] or 0) .. " copper, " .. (CRAFTED["minecraft:diamond_block"] or 0) .. " diamond blocks")
check("...and unpacked at the start: every raw copper and diamond there as items", logHas("Unpacked %d+ blocks at the start")
    and copper.start == 3 * COPPER and diamond.start == DIAMOND,
    copper.start .. " of " .. 3 * COPPER .. " raw copper, " .. diamond.start .. " of " .. DIAMOND .. " diamonds")
check("...no block of them left anywhere", blocksAnywhere() == 0, blocksAnywhere() .. " blocks")
local clear, what = noWorkChest()
check("no work chest left standing, nothing spilled from one", clear and (CHEST_SPILLED or 0) == 0, what .. " " .. tostring(CHEST_SPILLED))
check("the pickaxe back on, the crafting table back with the supplies", EQ.right == "minecraft:diamond_pickaxe"
    and where("minecraft:crafting_table").start == 1, tostring(EQ.right) .. ", " .. where("minecraft:crafting_table").start .. " tables at the start")
check("the valuables went forward: the homes behind gave their chests back", logHas("Took back %d+ emptied valuables chests")
    and chestAt(-1, 0, 8) == nil and get(-1, 0, 8) ~= nil, tostring((get(-1, 0, 8) or {}).name))
check("the tunnel dug, done, back at the start", leftIn(0, 1, 0, 1, 1, 32) == 0 and jobState() == "done" and atStart(),
    leftIn(0, 1, 0, 1, 1, 32) .. " blocks left, " .. tostring(jobState()))
check("never moved on an empty tank", DRY == 0, "tried " .. DRY)

-- 2. cut short part way (as by Ctrl+T), reset and resumed: packing keeps no state of its own
fresh(true)
STOP_AT_DIG = 70
runU("2", "2", "32", "--spacing", "8")
STOP_AT_DIG = nil
runU("reset")
runU("--resume")
copper, diamond = where("minecraft:raw_copper"), where("minecraft:diamond")
check("cut short and resumed: every raw copper and diamond at the start as items", copper.start == 3 * COPPER
    and diamond.start == DIAMOND and blocksAnywhere() == 0,
    copper.start .. " raw copper, " .. diamond.start .. " diamonds, " .. blocksAnywhere() .. " blocks")
clear, what = noWorkChest()
check("...no work chest left standing, done", clear and jobState() == "done" and atStart(), what .. " " .. tostring(jobState()))

-- 3. mine.unpack off (the default): the blocks are delivered as blocks
fresh(true)
run("2", "2", "32", "--spacing", "8")
copper = where("minecraft:raw_copper")
local cblocks = where("minecraft:raw_copper_block")
check("mine.unpack off (the default): the blocks at the start as blocks, nothing lost", cblocks.start >= 4
    and copper.start + 9 * cblocks.start == 3 * COPPER and not logHas("Unpacked"),
    cblocks.start .. " blocks and " .. copper.start .. " raw copper")

-- 4. no crafting table: nothing is packed, said once, and the run is as before
fresh(false)
run("2", "2", "32", "--spacing", "8")
copper, diamond = where("minecraft:raw_copper"), where("minecraft:diamond")
check("no crafting table: said once, nothing packed, all of it at the start as dug",
    logHas("Not packing the valuables into blocks: no crafting table") and next(CRAFTED) == nil
    and copper.start == 3 * COPPER and diamond.start == DIAMOND,
    copper.start .. " raw copper, " .. diamond.start .. " diamonds")

-- 5. mine.pack off: as before (the valuables stay in their homes till the walk back; nothing crafted)
fresh(true)
local stayed
ONPRINT = function(line)
    if line:find("^Built home 3") then
        local _, h1 = contents(chestAt(-1, 0, 8))
        stayed = (h1["minecraft:raw_copper"] or 0) + (h1["minecraft:diamond"] or 0)
    end
end
withSettings({ ["mine.pack"] = false }, function() run("2", "2", "32", "--spacing", "8") end)
ONPRINT = nil
copper, diamond = where("minecraft:raw_copper"), where("minecraft:diamond")
check("mine.pack off: nothing crafted, the valuables left in their homes till the walk back", next(CRAFTED) == nil
    and (stayed or 0) > 0 and not logHas("Unpacked"), tostring(stayed) .. " in home 1 when home 3 was built")
check("...and all of it at the start as dug", copper.start == 3 * COPPER and diamond.start == DIAMOND,
    copper.start .. " raw copper, " .. diamond.start .. " diamonds")

-- 6. "fuel": only the spare coal is packed, all but a loose stack (three stacks of coal put in home 1's chest once
--    it's built); its blocks are fuel as they are, and come back to the start with the supplies
fresh(true)
ONPRINT = function(line)
    if line:find("^Built home 1") then
        for _ = 1, 3 do table.insert(chestAt(-1, 0, 8), { name = "minecraft:coal", count = 64 }) end
    end
end
withSettings({ ["mine.pack"] = "fuel" }, function() run("2", "2", "32", "--spacing", "8") end)
ONPRINT = nil
local cb = where("minecraft:coal_block")
check("mine.pack=fuel: coal blocks only, the valuables as dug", (CRAFTED["minecraft:coal_block"] or 0) >= 10
    and not CRAFTED["minecraft:raw_copper_block"] and not CRAFTED["minecraft:diamond_block"] and not logHas("Unpacked")
    and where("minecraft:raw_copper").start == 3 * COPPER,
    (CRAFTED["minecraft:coal_block"] or 0) .. " coal blocks, " .. where("minecraft:raw_copper").start .. " raw copper at the start")
check("...the blocks it didn't burn at the start with the supplies, none left in the homes or aboard", cb.start > 0
    and cb.homes == 0 and cb.board == 0, cb.start .. " at the start, " .. cb.homes .. " in the homes, " .. cb.board .. " aboard")

-- 7. the computer goes down in the middle of a craft at a home (a chunk unloading: nothing is tidied up, as a
--    Ctrl+T's is): the work chest stands over the home with the inventory in it, the crafting table is on and the
--    pickaxe in the home's chest.  `mine reset` puts that right, and `mine --resume` carries on.
local function chestOver()
    for z = 8, 24, 8 do
        if chestAt(0, 1, z) then return z end
    end
    return nil
end
fresh(true)
POWER_OFF_AT_CRAFT = 1
runU("2", "2", "32", "--spacing", "8")
local over = chestOver()
local held = 0
for _ in pairs(over and select(2, contents(chestAt(0, 1, over))) or {}) do held = held + 1 end
local _, inHome = contents(over and chestAt(-1, 0, over) or {})
check("down in mid-craft at a home: the work chest stands over it with the inventory, the table on, the pickaxe in the home's chest",
    over ~= nil and held > 0 and EQ.right == "minecraft:crafting_table" and (inHome["minecraft:diamond_pickaxe"] or 0) == 1,
    "chest over z=" .. tostring(over) .. " with " .. held .. " kinds, " .. tostring(EQ.right) .. " on")
Mine.powerOn()
runU("reset")
check("...`mine reset`: the pickaxe back on, the work chest emptied and taken back, said so",
    logHas("went down in the middle of a craft: the pickaxe is back on") and EQ.right == "minecraft:diamond_pickaxe"
    and chestOver() == nil and (CHEST_SPILLED or 0) == 0, tostring(EQ.right) .. ", chest over z=" .. tostring(chestOver()))
runU("--resume")
copper, diamond = where("minecraft:raw_copper"), where("minecraft:diamond")
check("...`mine --resume`: carried on, every raw copper and diamond at the start as items", copper.start == 3 * COPPER
    and diamond.start == DIAMOND and blocksAnywhere() == 0 and jobState() == "done" and atStart(),
    copper.start .. " raw copper, " .. diamond.start .. " diamonds, " .. blocksAnywhere() .. " blocks, " .. tostring(jobState()))
clear, what = noWorkChest()
check("...no work chest left standing, the crafting table back with the supplies", clear
    and where("minecraft:crafting_table").start == 1, what .. " " .. where("minecraft:crafting_table").start .. " tables at the start")

-- 8. ...and at the start, unpacking: the work chest stands in the tunnel's first block, with the blocks and the
--    pickaxe in it.  `mine --resume` (as the autostart runs it: the turtle is at the start) takes it back first;
--    nothing is lost (what was not unpacked yet goes in the top chest as blocks).
fresh(true)
ONMOVE = function(_, _, _, _, _, nz)
    if nz == 0 and Mine.moves > 100 then
        ONMOVE = nil
        POWER_OFF_AT_CRAFT = 1
    end
end
runU("2", "2", "32", "--spacing", "8")
ONMOVE = nil
local bench = chestAt(0, 0, 1)
local _, inBench = contents(bench or {})
check("down in mid-craft at the start: the work chest in the tunnel's first block, the pickaxe in it, the table on",
    bench ~= nil and (inBench["minecraft:diamond_pickaxe"] or 0) == 1 and EQ.right == "minecraft:crafting_table",
    tostring(bench ~= nil) .. ", " .. tostring(EQ.right) .. " on")
Mine.powerOn()
runU("--resume")
copper, diamond = where("minecraft:raw_copper"), where("minecraft:diamond")
local cb, db = where("minecraft:raw_copper_block"), where("minecraft:diamond_block")
check("...`mine --resume`: the work chest taken back, the pickaxe on, nothing lost", logHas("went down in the middle of a craft")
    and chestAt(0, 0, 1) == nil and EQ.right == "minecraft:diamond_pickaxe" and (CHEST_SPILLED or 0) == 0
    and copper.start + 9 * cb.start == 3 * COPPER and diamond.start + 9 * db.start == DIAMOND,
    copper.start .. " raw copper and " .. cb.start .. " blocks, " .. diamond.start .. " diamonds and " .. db.start .. " blocks at the start")
check("...and the tunnel done, back at the start", jobState() == "done" and atStart(), tostring(jobState()))

-- 9. a load of whole stacks (mine.packLoad): home 1's chest gets 14 whole stacks of gems and three part stacks as
--    it is built, and the kit has a bucket.  Leaving home 1, the chest holds a load: it goes to the start at once,
--    the whole stacks only (the part stacks wait in the tunnel), the bucket, the fuel and the torches staying in the
--    home's chest for the trip and taken again after.  With mine.packLoad off there is no such trip.
local function gemsAt(c)
    local whole, part = 0, 0
    for name, n in pairs(select(2, contents(c or {}))) do
        if name:find("^modded:gem") then whole, part = whole + math.floor(n / 64), part + n % 64 end
    end
    return whole, part
end
for _, load in ipairs({ true, false }) do
    local kit = stock(10, 128)
    kit[#kit + 1] = { name = "minecraft:crafting_table", count = 1 }
    kit[#kit + 1] = { name = "minecraft:bucket", count = 1 }
    setup(kit)
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 2000, 2000, 0, 0, 0
    local bucketLeft, atStartThen, partThen, bucketBack
    ONPRINT = function(line)
        if line:find("^Built home 1 at") then
            local c, s = chestAt(-1, 0, 8), 1
            for i = 1, 17 do
                while c[s] do s = s + 1 end
                c[s] = { name = "modded:gem" .. i, count = i <= 14 and 64 or 10 }
            end
        elseif line:find("^Walking back to the start") and bucketLeft == nil then
            bucketLeft = select(2, contents(chestAt(-1, 0, 8)))["minecraft:bucket"] or 0
        elseif line:find("^Back out to home 1") then
            atStartThen, partThen = gemsAt(chestAt(0, 1, 0))
        elseif line:find("^Built home 2 at") then
            bucketBack = 0
            for s = 1, 16 do
                if Mine.inv[s] and Mine.inv[s].name == "minecraft:bucket" then bucketBack = bucketBack + 1 end
            end
        end
    end
    withSettings({ ["mine.packLoad"] = load }, function() run("2", "2", "32", "--spacing", "8") end)
    ONPRINT = nil
    local whole, part = gemsAt(chestAt(0, 1, 0))
    if load then
        check("a load of whole stacks at home 1: hauled as soon as it was packed", logHas("A load of valuables is packed at home 1: back to the start"))
        check("...the whole stacks only: the part stacks waited in the tunnel", (atStartThen or 0) >= 10 and partThen == 0,
            tostring(atStartThen) .. " whole stacks and " .. tostring(partThen) .. " loose gems at the start when it went back out")
        check("...the bucket stayed in the home's chest for the trip, and was taken again after", bucketLeft == 1 and bucketBack == 1,
            tostring(bucketLeft) .. " in the chest on the walk back, " .. tostring(bucketBack) .. " aboard at home 2")
    else
        check("mine.packLoad off: no trip for a load", not logHas("A load of valuables is packed"))
    end
    check((load and "..." or "mine.packLoad off: ") .. "every gem at the start in the end, the tunnel done", whole == 14 and part == 30
        and jobState() == "done" and atStart(), whole .. " whole stacks and " .. part .. " loose, " .. tostring(jobState()))
end

-- 10. the fuel to spare (ADR-0031) comes to the start with a load: as 9, with twelve stacks of coal in home 1's chest
--     too.  Packed, that is more than the leading home keeps (nine stacks' worth: 57 blocks), so a slot of the load
--     is left for the coal blocks over it; and what a home is left with as its stock (a coal block is worth more
--     than the eight coal of a stock) doesn't keep its chest standing: home 1's is taken back.
do
    local kit = stock(10, 128)
    kit[#kit + 1] = { name = "minecraft:crafting_table", count = 1 }
    setup(kit)
    set(0, 1, 0, Mine.bigChest(chestAt(0, 1, 0)))
    set(0, -1, 0, Mine.bigChest())
    startAt(); Mine.inv, Mine.files = {}, {}
    FUEL, LOWEST, DRY, SPILLED, CHEST_SPILLED = 2000, 2000, 0, 0, 0
    local blocksThen, wholeThen
    ONPRINT = function(line)
        if line:find("^Built home 1 at") then
            local c, s = chestAt(-1, 0, 8), 1
            for i = 1, 26 do
                while c[s] do s = s + 1 end
                c[s] = i <= 14 and { name = "modded:gem" .. i, count = 64 } or { name = "minecraft:coal", count = 64 }
            end
        elseif line:find("^Back out to home 1") then
            blocksThen = select(2, contents(chestAt(0, 1, 0)))["minecraft:coal_block"] or 0
            wholeThen = gemsAt(chestAt(0, 1, 0))
        end
    end
    run("2", "2", "32", "--spacing", "8")
    ONPRINT = nil
    check("fuel to spare: the coal blocks over the leading home's nine stacks' worth came to the start with the load, in one slot",
        logHas("A load of valuables is packed at home 1") and (blocksThen or 0) >= 10 and (blocksThen or 0) <= 64
        and (wholeThen or 0) >= 9, tostring(blocksThen) .. " coal blocks and " .. tostring(wholeThen) .. " whole stacks of gems at the start when it went back out")
    check("...home 1 gave its chest back (what it kept was its stock), and the tunnel is done", chestAt(-1, 0, 8) == nil
        and logHas("Took back %d+ emptied valuables chests") and jobState() == "done" and atStart(), tostring(jobState()))
end

-- 11. (ADR-0032 D7) a modded world: tin ore drops raw tin, whose block is "modded:block_raw_tin" (not the name a guess
--     would give), and crafts back; ruby ore drops rubies, whose block doesn't craft back; amethyst clusters drop
--     shards, tagged a gem, whose block is 2 by 2 and never crafts back.  The first nine of raw tin and of rubies at
--     a home are tried once and remembered (mine.packs): raw tin is packed from then on, rubies aren't, and amethyst
--     is never tried.  A second tunnel packs raw tin with no trying, and unpacks it at the start (mine.unpack on) by
--     the recipe it learned.
local TIN, RUBY, AMETHYST = 7, 10, 4            -- blocks of each: 14 raw tin, 10 rubies, 16 shards
local function moddedWorld()
    fresh(true)
    Mine.NINE = { ["modded:raw_tin"] = { block = "modded:block_raw_tin" },
                  ["modded:ruby"] = { block = "modded:ruby_block", back = false } }
    Mine.itemTags = { ["modded:raw_tin"] = { ["c:raw_materials/tin"] = true }, ["modded:ruby"] = { ["c:gems/ruby"] = true },
                      ["minecraft:amethyst_shard"] = { ["c:gems/amethyst"] = true } }
    local n = { tin = 0, ruby = 0, amethyst = 0 }
    for z = 9, 23 do
        for x = 0, 1 do
            for y = 0, 1 do
                local b = get(x, y, z)
                if b and b.name ~= "minecraft:diamond_ore" then         -- (the copper and the coal give way)
                    if n.tin < TIN then
                        n.tin = n.tin + 1
                        set(x, y, z, { name = "modded:tin_vein", tags = { ["c:ores"] = true }, drop = "modded:raw_tin", dropCount = 2 })
                    elseif n.ruby < RUBY then
                        n.ruby = n.ruby + 1
                        set(x, y, z, { name = "modded:ruby_ore", drop = "modded:ruby" })
                    elseif n.amethyst < AMETHYST then
                        n.amethyst = n.amethyst + 1
                        set(x, y, z, { name = "minecraft:amethyst_cluster", drop = "minecraft:amethyst_shard", dropCount = 4 })
                    end
                end
            end
        end
    end
end
moddedWorld()
run("2", "2", "32", "--spacing", "8")
local tin, tinB = where("modded:raw_tin"), where("modded:block_raw_tin")
local ruby, rubyB = where("modded:ruby"), where("modded:ruby_block")
local shards = where("minecraft:amethyst_shard")
local packs = Mine.files["mine.packs"] or ""
check("a modded ore's drop: nine raw tin tried, its block found, packed, and the blocks at the start as blocks",
    logHas("Packing modded:raw_tin too: nine make modded:block_raw_tin, and it crafts back") and tinB.start >= 1
    and tin.start + 9 * tinB.start == 2 * TIN, tinB.start .. " blocks and " .. tin.start .. " raw tin at the start")
check("...a block that doesn't craft back: rubies not packed, the one block the trial made delivered, nothing lost",
    logHas("Not packing modded:ruby: nine make modded:ruby_block, which doesn't craft back")
    and (CRAFTED["modded:ruby_block"] or 0) == 1 and ruby.start + 9 * rubyB.start == RUBY,
    (CRAFTED["modded:ruby_block"] or 0) .. " ruby blocks made, " .. ruby.start .. " rubies and " .. rubyB.start .. " blocks at the start")
check("...amethyst shards never tried or packed, all at the start", (CRAFTED["minecraft:amethyst_block"] or 0) == 0
    and not logHas("amethyst_shard too") and not logHas("Not packing minecraft:amethyst") and shards.start == 4 * AMETHYST,
    shards.start .. " shards at the start")
check("...remembered in mine.packs: raw tin's block, rubies none, amethyst not there",
    packs:find("modded:raw_tin modded:block_raw_tin", 1, true) ~= nil and packs:find("modded:ruby -", 1, true) ~= nil
    and not packs:find("amethyst", 1, true), (packs:gsub("\n", "; ")))
check("...the tunnel done, back at the start", jobState() == "done" and atStart(), tostring(jobState()))

moddedWorld()
Mine.files["mine.packs"] = packs
local tried = 0
ONPRINT = function(line) if line:find("^Packing ") or line:find("^Not packing ") then tried = tried + 1 end end
runU("2", "2", "32", "--spacing", "8")
ONPRINT = nil
tin, tinB = where("modded:raw_tin"), where("modded:block_raw_tin")
check("a second tunnel: raw tin packed with nothing tried again, unpacked at the start by the recipe it learned",
    tried == 0 and (CRAFTED["modded:block_raw_tin"] or 0) >= 1 and tin.start == 2 * TIN and tinB.start == 0
    and (CRAFTED["modded:ruby_block"] or 0) == 0,
    tried .. " tried, " .. (CRAFTED["modded:block_raw_tin"] or 0) .. " blocks made, " .. tin.start .. " raw tin and "
    .. tinB.start .. " blocks at the start")
Mine.NINE, Mine.itemTags = nil, nil
