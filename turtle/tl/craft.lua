-- craft.lua -- crafting and smelting: recipes as data, T.craft, T.craftBatch, T.canCraft, T.smelt, what burns and smelts
--
-- Loaded by turtlelib the first time one of its functions is used (T.craft, T.craftBatch, T.craftPlan, T.canCraft,
-- T.recipe, T.addRecipe, T.smelt, T.smeltAt, T.fuelTicks, T.smeltsTo).
--
-- Recipes are written as the game's data packs write them: up to three rows of letters (a dot is an empty cell), what
-- each letter stands for (a name, a list of names or a glob like "*_planks", minecraft: assumed), what comes out and
-- how many.  A family is one entry: "minecraft:{}_stairs" over a list of blocks makes every one's stairs, the {} being
-- the block's name without its ending (oak_planks gives oak, stone_bricks gives stone_brick); a map entry gives the
-- block each result is made from (chiseled forms from their slabs).  A block of nine (coal, iron, gold, copper,
-- redstone, lapis, emerald, diamond, bone meal and the rest, nuggets into ingots) is made both ways: nine into the
-- block, the block back into nine.  T.addRecipe adds more, for modded items.  The table is T.RECIPES (it exists once
-- this module has loaded), the newest first.
--
-- A turtle crafts through the crafting table as a peripheral, and only when every slot outside the grid is empty.  So
-- T.craft works from a chest: it checks the chest has room for the whole inventory, puts the crafting table on (through
-- T.withPeripheral: a chunk controller stays on), stashes everything in the chest, the pickaxe too, pulls each round's
-- ingredients into the grid's slots (1-3, 5-7 and 9-11), crafts, stashes again, and at the end puts the inventory back
-- and the product with it.  What it made is never junk (T.markCrafted).  T.canCraft says what is short, from the
-- inventory and the chest.  A craft does the recipe asked for; an ingredient that is itself crafted (planks from logs,
-- sticks from planks) is made first with its own T.craft, or in the same T.craftBatch: that stashes the inventory once
-- for a list of recipes, each product going back in the chest for the next to use, and puts the inventory back at the
-- end (T.craft is a batch of one that takes its product aboard).  T.craftPlan works the whole tree out first (torches
-- need sticks, sticks planks, planks logs) against the inventory and the chests: the steps, the base materials, what
-- is short; T.craftBatch takes the plan.
--
-- T.smelt runs a furnace: a furnace takes fuel through its sides, the item through its top, and gives the result
-- through its underside only.  It sets the furnace up in front of the turtle, one block up, so the cell under it is
-- free to stand in, drops the fuel from beside, the item from above, sucks the results from below as they cook (ten
-- seconds an item), and takes the furnace back.  T.smeltAt does the same at a furnace standing in the world (fuel from
-- a side, the item from the top, the results from below), and need not wait for it.  What burns and how long
-- (T.fuelTicks; the nether's woods do not) and what smelts into what (T.smeltsTo) are tables: T.FURNACE_FUEL and
-- T.SMELTS.

local T = require("turtlelib")
local text = require("text")
local glob = require("glob")
local tables = require("tables")

local NS = "minecraft:"
local TABLE = "minecraft:crafting_table"
local FURNACE = "minecraft:furnace"
local SIDES = { "front", "top", "bottom" }           -- where a chest may be, as for turtle.suck
local STACK = 64
local SMELT_TICKS = 200                              -- ticks a furnace takes to cook an item (ten seconds)
-- Items that stack to less than 64, by the end of their name and by name (without the namespace): a boat or a bed is
-- one to a slot, a sign or a bucket sixteen.  Tools are one too (T.isTool).
local STACK_BY_ENDING = { _boat = 1, _raft = 1, _bed = 1, _sign = 16, _banner = 16 }
local STACK_BY_NAME = { bucket = 16, snowball = 16, egg = 16, ender_pearl = 16, armor_stand = 16, honey_bottle = 16,
                        water_bucket = 1, lava_bucket = 1, milk_bucket = 1, minecart = 1, saddle = 1, cake = 1 }

-- A name with its namespace (minecraft: if it has none).
local function full(name)
    if text.contains(name, ":") then return name end
    return NS .. name
end

-- The name without its namespace.
local function shortName(name)
    local _, after = text.cut(name, ":")
    return after or name
end

local function isWhole(n) return type(n) == "number" and n == math.floor(n) end

-- A copy of a list or table of counts.
local function copyOf(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

--------------------------------------------------------------------------
-- Materials: the woods, the stones and what is made of them
--------------------------------------------------------------------------

local LOG_WOODS = { "oak", "spruce", "birch", "jungle", "acacia", "dark_oak", "mangrove", "cherry", "pale_oak" }
local STEM_WOODS = { "crimson", "warped" }            -- the nether's: stems and hyphae, and they do not burn
local PLANK_WOODS = {}                                -- every wood with planks
for _, list in ipairs({ LOG_WOODS, { "bamboo" }, STEM_WOODS }) do
    for _, w in ipairs(list) do PLANK_WOODS[#PLANK_WOODS + 1] = w end
end

-- Full names from a form with {} for the wood or stone: each(LOG_WOODS, "{}_planks")
local function each(list, form)
    local out = {}
    for i, w in ipairs(list) do out[i] = NS .. text.replace(form, "{}", w) end
    return out
end

-- Lists put end to end.
local function joined(...)
    local out = {}
    for _, list in ipairs({ ... }) do
        for _, v in ipairs(list) do out[#out + 1] = v end
    end
    return out
end

local PLANKS = each(PLANK_WOODS, "{}_planks")
local LOG_PLANKS = each(LOG_WOODS, "{}_planks")
local WOODEN_SLABS = each(PLANK_WOODS, "{}_slab")       -- the game's #wooden_slabs (not the bamboo mosaic's)
-- Everything planks are made from: logs and wood, stripped or not; the nether's stems and hyphae
local LOGS = joined(each(LOG_WOODS, "{}_log"), each(LOG_WOODS, "{}_wood"), each(LOG_WOODS, "stripped_{}_log"),
    each(LOG_WOODS, "stripped_{}_wood"), each(STEM_WOODS, "{}_stem"), each(STEM_WOODS, "{}_hyphae"),
    each(STEM_WOODS, "stripped_{}_stem"), each(STEM_WOODS, "stripped_{}_hyphae"))

-- The blocks that have stairs, slabs and walls (without the namespace)
local STAIR_STONES = {
    "cobblestone", "mossy_cobblestone", "stone", "stone_bricks", "mossy_stone_bricks", "andesite", "polished_andesite",
    "diorite", "polished_diorite", "granite", "polished_granite", "sandstone", "smooth_sandstone", "red_sandstone",
    "smooth_red_sandstone", "bricks", "nether_bricks", "red_nether_bricks", "quartz_block", "smooth_quartz",
    "purpur_block", "prismarine", "prismarine_bricks", "dark_prismarine", "end_stone_bricks", "blackstone",
    "polished_blackstone", "polished_blackstone_bricks", "cobbled_deepslate", "polished_deepslate", "deepslate_bricks",
    "deepslate_tiles", "mud_bricks", "tuff", "polished_tuff", "tuff_bricks",
}
local SLAB_STONES = joined(STAIR_STONES, { "smooth_stone", "cut_sandstone", "cut_red_sandstone" })
local WALL_STONES = {
    "cobblestone", "mossy_cobblestone", "stone_bricks", "mossy_stone_bricks", "andesite", "diorite", "granite",
    "sandstone", "red_sandstone", "bricks", "nether_bricks", "red_nether_bricks", "end_stone_bricks", "prismarine",
    "blackstone", "polished_blackstone", "polished_blackstone_bricks", "cobbled_deepslate", "polished_deepslate",
    "deepslate_bricks", "deepslate_tiles", "mud_bricks", "tuff", "polished_tuff", "tuff_bricks",
}
local STAIR_BLOCKS = joined(each(STAIR_STONES, "{}"), PLANKS, { NS .. "bamboo_mosaic" })
local SLAB_BLOCKS = joined(each(SLAB_STONES, "{}"), PLANKS, { NS .. "bamboo_mosaic" })
local WALL_BLOCKS = each(WALL_STONES, "{}")

-- Blocks made of four (or one) of another, 2 by 2: result = what it is made of
local SQUARE_OF_4 = {
    stone_bricks = "stone", polished_andesite = "andesite", polished_diorite = "diorite", polished_granite = "granite",
    polished_blackstone = "blackstone", polished_blackstone_bricks = "polished_blackstone",
    polished_deepslate = "cobbled_deepslate", deepslate_bricks = "polished_deepslate",
    deepslate_tiles = "deepslate_bricks", polished_tuff = "tuff", tuff_bricks = "polished_tuff",
    cut_sandstone = "sandstone", cut_red_sandstone = "red_sandstone", end_stone_bricks = "end_stone",
    mud_bricks = "packed_mud", quartz_bricks = "quartz_block", purpur_block = "popped_chorus_fruit",
}
local SQUARE_OF_1 = {
    sandstone = "sand", red_sandstone = "red_sand", bricks = "brick", nether_bricks = "nether_brick",
    quartz_block = "quartz", prismarine = "prismarine_shard", glowstone = "glowstone_dust",
}
-- Blocks of nine: block = the item nine of make it, and one block crafts back into the nine (a nugget's ingot too)
local BLOCK_OF_NINE = {
    coal_block = "coal", iron_block = "iron_ingot", gold_block = "gold_ingot", copper_block = "copper_ingot",
    redstone_block = "redstone", lapis_block = "lapis_lazuli", emerald_block = "emerald", diamond_block = "diamond",
    netherite_block = "netherite_ingot", raw_iron_block = "raw_iron", raw_gold_block = "raw_gold",
    raw_copper_block = "raw_copper", bone_block = "bone_meal", slime_block = "slime_ball", hay_block = "wheat",
    dried_kelp_block = "dried_kelp", iron_ingot = "iron_nugget", gold_ingot = "gold_nugget",
}
-- Chiseled and pillar forms: two of the slab, one over the other
local CHISELED = {
    chiseled_stone_bricks = "stone_brick_slab", chiseled_sandstone = "sandstone_slab",
    chiseled_red_sandstone = "red_sandstone_slab", chiseled_quartz_block = "quartz_slab",
    chiseled_nether_bricks = "nether_brick_slab", chiseled_polished_blackstone = "polished_blackstone_slab",
    chiseled_deepslate = "cobbled_deepslate_slab", chiseled_tuff = "tuff_slab", chiseled_tuff_bricks = "tuff_brick_slab",
    purpur_pillar = "purpur_slab",
}

--------------------------------------------------------------------------
-- Fuel and smelting: what burns for how long, what smelts into what
--------------------------------------------------------------------------

-- Ticks a furnace burns each fuel (20 a second; an item smelts in 200).  Wood things are filled in below from
-- WOOD_FUEL; the nether's woods are not in it, and burn nowhere.
local FURNACE_FUEL = {
    ["minecraft:coal"] = 1600, ["minecraft:charcoal"] = 1600, ["minecraft:coal_block"] = 16000,
    ["minecraft:lava_bucket"] = 20000, ["minecraft:blaze_rod"] = 2400, ["minecraft:dried_kelp_block"] = 4001,
    ["minecraft:stick"] = 100, ["minecraft:bamboo"] = 50, ["minecraft:scaffolding"] = 50,
    ["minecraft:bamboo_mosaic"] = 300, ["minecraft:ladder"] = 300, ["minecraft:chest"] = 300,
    ["minecraft:trapped_chest"] = 300, ["minecraft:barrel"] = 300, ["minecraft:crafting_table"] = 300,
    ["minecraft:bookshelf"] = 300, ["minecraft:lectern"] = 300, ["minecraft:jukebox"] = 300,
    ["minecraft:note_block"] = 300, ["minecraft:loom"] = 300, ["minecraft:composter"] = 300,
    ["minecraft:cartography_table"] = 300, ["minecraft:fletching_table"] = 300, ["minecraft:smithing_table"] = 300,
    ["minecraft:bowl"] = 100, ["minecraft:bow"] = 300, ["minecraft:crossbow"] = 300, ["minecraft:fishing_rod"] = 300,
    ["minecraft:daylight_detector"] = 300, ["minecraft:wooden_sword"] = 200, ["minecraft:wooden_pickaxe"] = 200,
    ["minecraft:wooden_axe"] = 200, ["minecraft:wooden_shovel"] = 200, ["minecraft:wooden_hoe"] = 200,
}
-- What each form of wood burns for, and the woods that do (with logs, with boats)
local WOOD_FUEL = {
    planks = 300, stairs = 300, slab = 150, fence = 300, fence_gate = 300, door = 200, trapdoor = 300,
    button = 100, pressure_plate = 300, sign = 200,
}
local LOG_FUEL = { log = 300, wood = 300, stripped_log = 300, stripped_wood = 300, boat = 1200 }
for _, w in ipairs(joined(LOG_WOODS, { "bamboo" })) do
    for form, ticks in pairs(WOOD_FUEL) do FURNACE_FUEL[NS .. w .. "_" .. form] = ticks end
end
for _, w in ipairs(LOG_WOODS) do
    FURNACE_FUEL[NS .. w .. "_log"], FURNACE_FUEL[NS .. w .. "_wood"] = LOG_FUEL.log, LOG_FUEL.wood
    FURNACE_FUEL[NS .. "stripped_" .. w .. "_log"] = LOG_FUEL.stripped_log
    FURNACE_FUEL[NS .. "stripped_" .. w .. "_wood"] = LOG_FUEL.stripped_wood
    FURNACE_FUEL[NS .. w .. "_boat"] = LOG_FUEL.boat
    FURNACE_FUEL[NS .. w .. "_sapling"] = 100
end

-- What a furnace smelts, result by item.  Wood and logs of the overworld make charcoal; the nether's stems do not.
local SMELTS = {
    cobblestone = "stone", stone = "smooth_stone", sand = "glass", red_sand = "glass", clay_ball = "brick",
    clay = "terracotta", netherrack = "nether_brick", cobbled_deepslate = "deepslate", stone_bricks = "cracked_stone_bricks",
    deepslate_bricks = "cracked_deepslate_bricks", deepslate_tiles = "cracked_deepslate_tiles",
    nether_bricks = "cracked_nether_bricks", polished_blackstone_bricks = "cracked_polished_blackstone_bricks",
    sandstone = "smooth_sandstone", red_sandstone = "smooth_red_sandstone", quartz_block = "smooth_quartz",
    basalt = "smooth_basalt", cactus = "green_dye", kelp = "dried_kelp", sea_pickle = "lime_dye",
    wet_sponge = "sponge", chorus_fruit = "popped_chorus_fruit",
    raw_iron = "iron_ingot", iron_ore = "iron_ingot", deepslate_iron_ore = "iron_ingot",
    raw_gold = "gold_ingot", gold_ore = "gold_ingot", deepslate_gold_ore = "gold_ingot", nether_gold_ore = "gold_ingot",
    raw_copper = "copper_ingot", copper_ore = "copper_ingot", deepslate_copper_ore = "copper_ingot",
    ancient_debris = "netherite_scrap", coal_ore = "coal", deepslate_coal_ore = "coal", lapis_ore = "lapis_lazuli",
    deepslate_lapis_ore = "lapis_lazuli", redstone_ore = "redstone", deepslate_redstone_ore = "redstone",
    diamond_ore = "diamond", deepslate_diamond_ore = "diamond", emerald_ore = "emerald",
    deepslate_emerald_ore = "emerald", nether_quartz_ore = "quartz",
    beef = "cooked_beef", porkchop = "cooked_porkchop", mutton = "cooked_mutton", chicken = "cooked_chicken",
    rabbit = "cooked_rabbit", cod = "cooked_cod", salmon = "cooked_salmon", potato = "baked_potato",
}
for name, result in pairs(copyOf(SMELTS)) do
    SMELTS[name] = nil
    SMELTS[NS .. name] = NS .. result
end
for _, log in ipairs(joined(each(LOG_WOODS, "{}_log"), each(LOG_WOODS, "{}_wood"), each(LOG_WOODS, "stripped_{}_log"),
    each(LOG_WOODS, "stripped_{}_wood"))) do
    SMELTS[log] = NS .. "charcoal"
end

T.FURNACE_FUEL = FURNACE_FUEL
T.SMELTS = SMELTS
T.SMELT_TICKS = SMELT_TICKS

-- Fuels to try first for a smelt, when none is named (never the chest or the crafting table, which burn too)
local FUEL_PREFER = { "minecraft:charcoal", "minecraft:coal", "minecraft:coal_block", "minecraft:blaze_rod",
    "minecraft:dried_kelp_block", "*_planks", "*_log" }

--------------------------------------------------------------------------
-- Recipes: the table, and finding the ones that make an item
--------------------------------------------------------------------------

-- The end of a name to take off for a family's {}, and what goes in its place.  One rule is applied (the first that
-- fits), after a "stripped_" start is taken off.
local STEM_ENDS = {
    { "_planks", "" }, { "_bricks", "_brick" }, { "_tiles", "_tile" }, { "_block", "" }, { "_log", "" },
    { "_wood", "" }, { "_stem", "" }, { "_hyphae", "" },
}

-- The stem of an item name, for a family's {}: oak_planks gives oak, stone_bricks gives stone_brick.
local function stem(item)
    local s = shortName(item)
    s = text.stripPrefix(s, "stripped_") or s
    if s == "bricks" then return "brick" end
    for _, rule in ipairs(STEM_ENDS) do
        local base = text.stripSuffix(s, rule[1])
        if base then return base .. rule[2] end
    end
    return s
end

-- A test on item names from a spec: a name, a glob (minecraft: assumed) or a list of those.
local function matcher(spec)
    local list = type(spec) == "table" and spec or { spec }
    local exact, tests = {}, {}
    for _, s in ipairs(list) do
        local g = full(s)
        if glob.hasWildcards(g) then tests[#tests + 1] = glob.compile(g) else exact[g] = true end
    end
    return function(name)
        if exact[name] then return true end
        for _, test in ipairs(tests) do
            if test(name) then return true end
        end
        return false
    end
end

-- A spec in words for a message: "oak_planks", "*_planks", "coal or charcoal".
local function labelOf(spec)
    if type(spec) ~= "table" then return shortName(spec) end
    local parts = {}
    for i = 1, math.min(#spec, 3) do parts[i] = shortName(spec[i]) end
    return table.concat(parts, " or ") .. (#spec > 3 and " or ..." or "")
end

-- The recipes, newest first.  A row: out (a name, or with {} for a family), count, shape (rows of letters),
-- key (letter = spec), mixed (one letter may stand for different items), and for a family of: the letter whose item
-- gives the {}, with from (the list of items) or map (result = item).
local rows = {}

-- Check a recipe spec: nil if it is a recipe, else why not.
local function checkRow(spec)
    if type(spec) ~= "table" then return "a recipe is a table: { out, count, shape, key }" end
    if type(spec.out) ~= "string" or spec.out == "" then return "a recipe needs out, the name of what it makes" end
    if spec.count ~= nil and not (isWhole(spec.count) and spec.count >= 1) then
        return "a recipe's count is a whole number of 1 or more, not " .. tostring(spec.count)
    end
    local shape = spec.shape
    if type(shape) ~= "table" or #shape < 1 or #shape > 3 then return "a recipe's shape is 1 to 3 rows of letters" end
    local letters, any = {}, false
    for i, line in ipairs(shape) do
        if type(line) ~= "string" or #line < 1 or #line > 3 then
            return "a recipe's shape rows are 1 to 3 characters wide, not row " .. i
        end
        for c = 1, #line do
            local ch = line:sub(c, c)
            if ch ~= "." and ch ~= " " then letters[ch] = true; any = true end
        end
    end
    if not any then return "a recipe's shape has no ingredient in it" end
    local derived = spec.from ~= nil or spec.map ~= nil
    if derived then
        if type(spec.of) ~= "string" or not letters[spec.of] then
            return "a family names the letter of the shape it is made of: of = \"X\""
        end
        if (spec.from == nil) == (spec.map == nil) then return "a family has from (a list) or map (result = item), not both" end
        if spec.from ~= nil and (type(spec.from) ~= "table" or #spec.from < 1) then return "from is a list of item names" end
        if spec.from ~= nil and not text.contains(spec.out, "{}") then return "a family's out has {} in it: \"minecraft:{}_stairs\"" end
    end
    for letter in pairs(letters) do
        local k = (spec.key or {})[letter]
        local made = derived and spec.of == letter
        if not made then
            if type(k) == "table" then
                if #k < 1 then return "key " .. letter .. " is an empty list" end
                for _, s in ipairs(k) do
                    if type(s) ~= "string" then return "key " .. letter .. " lists names, as text" end
                end
            elseif type(k) ~= "string" then
                return "the shape uses " .. letter .. " but the key does not say what it is"
            end
        end
    end
    return nil
end

-- A recipe row from a spec, with the names in full.  (Not checked: see checkRow.)
local function rowOf(spec)
    local row = { out = full(spec.out), count = spec.count or 1, shape = copyOf(spec.shape), key = {},
                  mixed = spec.mixed == true, of = spec.of, tests = {} }
    for letter, k in pairs(spec.key or {}) do row.key[letter] = type(k) == "table" and copyOf(k) or k end
    if spec.from then
        row.from = {}
        for i, item in ipairs(spec.from) do row.from[i] = full(item) end
    end
    if spec.map then
        row.map = {}
        for result, item in pairs(spec.map) do row.map[full(result)] = full(item) end
    end
    return row
end

local function define(spec)
    rows[#rows + 1] = rowOf(spec)
end

-- Which cells of a shape are filled, as text ("1,1 2,1"): two recipes with the same are the same layout.
local function cellsKey(shape)
    local out = {}
    for y, line in ipairs(shape) do
        for x = 1, #line do
            local ch = line:sub(x, x)
            if ch ~= "." and ch ~= " " then out[#out + 1] = x .. "," .. y end
        end
    end
    return table.concat(out, " ")
end

-- The built-in recipes: vanilla's building and tool basics, and the redstone a build wants.
-- Wood
define { out = "{}_planks", count = 4, shape = { "L" }, of = "L", from = LOGS }
define { out = "stick", count = 4, shape = { "P", "P" }, key = { P = "*_planks" }, mixed = true }
define { out = "crafting_table", shape = { "PP", "PP" }, key = { P = "*_planks" }, mixed = true }
define { out = "chest", shape = { "PPP", "P.P", "PPP" }, key = { P = "*_planks" }, mixed = true }
define { out = "barrel", shape = { "PSP", "P.P", "PSP" }, key = { P = "*_planks", S = WOODEN_SLABS }, mixed = true }
define { out = "composter", shape = { "S.S", "S.S", "SSS" }, key = { S = WOODEN_SLABS }, mixed = true }
define { out = "ladder", count = 3, shape = { "S.S", "SSS", "S.S" }, key = { S = "stick" } }
define { out = "{}_door", count = 3, shape = { "XX", "XX", "XX" }, of = "X", from = PLANKS }
define { out = "{}_trapdoor", count = 2, shape = { "XXX", "XXX" }, of = "X", from = PLANKS }
define { out = "{}_fence", count = 3, shape = { "XSX", "XSX" }, key = { S = "stick" }, of = "X", from = PLANKS }
define { out = "{}_fence_gate", shape = { "SXS", "SXS" }, key = { S = "stick" }, of = "X", from = PLANKS }
define { out = "{}_button", shape = { "X" }, of = "X", from = PLANKS }
define { out = "{}_pressure_plate", shape = { "XX" }, of = "X", from = PLANKS }
define { out = "{}_sign", count = 3, shape = { "XXX", "XXX", ".S." }, key = { S = "stick" }, of = "X", from = PLANKS }
define { out = "{}_boat", shape = { "X.X", "XXX" }, of = "X", from = LOG_PLANKS }
-- Stairs, slabs and walls: of each wood's planks and each stone (the bamboo mosaic too)
define { out = "{}_stairs", count = 4, shape = { "X..", "XX.", "XXX" }, of = "X", from = STAIR_BLOCKS }
define { out = "{}_slab", count = 6, shape = { "XXX" }, of = "X", from = SLAB_BLOCKS }
define { out = "{}_wall", count = 6, shape = { "XXX", "XXX" }, of = "X", from = WALL_BLOCKS }
-- Stone
define { out = "furnace", shape = { "CCC", "C.C", "CCC" }, key = { C = { "cobblestone", "blackstone", "cobbled_deepslate" } }, mixed = true }
do
    local four, one, pillars = {}, {}, {}
    for result, item in pairs(SQUARE_OF_4) do four[result] = item end
    for result, item in pairs(SQUARE_OF_1) do one[result] = item end
    for result, item in pairs(CHISELED) do pillars[result] = item end
    define { out = "bricks", count = 4, shape = { "XX", "XX" }, of = "X", map = four }
    define { out = "bricks", count = 1, shape = { "XX", "XX" }, of = "X", map = one }
    define { out = "chiseled", shape = { "X", "X" }, of = "X", map = pillars }
    define { out = "quartz_pillar", count = 2, shape = { "X", "X" }, key = { X = "quartz_block" } }
end
-- Light and metal
define { out = "torch", count = 4, shape = { "C", "S" }, key = { C = { "coal", "charcoal" }, S = "stick" } }
define { out = "bone_meal", count = 3, shape = { "B" }, key = { B = "bone" } }
define { out = "soul_torch", count = 4, shape = { "C", "S", "X" },
         key = { C = { "coal", "charcoal" }, S = "stick", X = { "soul_sand", "soul_soil" } } }
define { out = "lantern", shape = { "NNN", "NTN", "NNN" }, key = { N = "iron_nugget", T = "torch" } }
define { out = "soul_lantern", shape = { "NNN", "NTN", "NNN" }, key = { N = "iron_nugget", T = "soul_torch" } }
define { out = "chain", shape = { "N", "I", "N" }, key = { N = "iron_nugget", I = "iron_ingot" } }
define { out = "iron_bars", count = 16, shape = { "III", "III" }, key = { I = "iron_ingot" } }
define { out = "glass_pane", count = 16, shape = { "GGG", "GGG" }, key = { G = "glass" } }
define { out = "bucket", shape = { "I.I", ".I." }, key = { I = "iron_ingot" } }
define { out = "nether_brick_fence", count = 6, shape = { "NIN", "NIN" }, key = { N = "nether_bricks", I = "nether_brick" } }
define { out = "iron_door", count = 3, shape = { "II", "II", "II" }, key = { I = "iron_ingot" } }
define { out = "soul_campfire", shape = { ".S.", "SXS", "LLL" }, key = { S = "stick", X = { "soul_sand", "soul_soil" }, L = LOGS },
         mixed = true }
define { out = "respawn_anchor", shape = { "OOO", "GGG", "OOO" }, key = { O = "crying_obsidian", G = "glowstone" } }
-- Redstone
define { out = "redstone_torch", shape = { "R", "S" }, key = { R = "redstone", S = "stick" } }
define { out = "repeater", shape = { "TRT", "SSS" }, key = { T = "redstone_torch", R = "redstone", S = "stone" } }
define { out = "lever", shape = { "S", "C" }, key = { S = "stick", C = "cobblestone" } }
define { out = "stone_button", shape = { "S" }, key = { S = "stone" } }
-- Blocks of nine, each way (coal blocks into coal, bone meal into a bone block, nuggets into an ingot)
for _, block in ipairs(tables.sortedKeys(BLOCK_OF_NINE)) do
    local item = BLOCK_OF_NINE[block]
    define { out = block, shape = { "XXX", "XXX", "XXX" }, key = { X = NS .. item } }
    define { out = item, count = 9, shape = { "X" }, key = { X = NS .. block } }
end

-- (A map row's out is only a placeholder: what it makes is the map's keys.)
T.RECIPES = rows

-- The recipes that make `outName`, each { row, fixed = { letter = item } }: fixed is the item the family's letter
-- stands for.  Newest first.
local function candidatesFor(outName)
    local found = {}
    for _, row in ipairs(rows) do
        if row.map then
            local item = row.map[outName]
            if item then found[#found + 1] = { row = row, fixed = { [row.of] = item } } end
        elseif row.from then
            -- (every item that makes it: oak planks come from an oak log, oak wood, or either stripped)
            for _, item in ipairs(row.from) do
                if text.replace(row.out, "{}", stem(item)) == outName then
                    found[#found + 1] = { row = row, fixed = { [row.of] = item } }
                end
            end
        elseif row.out == outName then
            found[#found + 1] = { row = row, fixed = {} }
        end
    end
    return found
end

-- The cells of a recipe's shape that hold an item: a list of { slot, letter }, in reading order.  The turtle's grid is
-- the top left 3 by 3 of its 4 by 4 inventory: slots 1-3, 5-7 and 9-11.
local function cellsOf(row)
    local cells = {}
    for r, line in ipairs(row.shape) do
        for c = 1, #line do
            local ch = line:sub(c, c)
            if ch ~= "." and ch ~= " " then cells[#cells + 1] = { slot = (r - 1) * 4 + c, letter = ch } end
        end
    end
    return cells
end

-- The test for the items a letter may be (cached on the row).
local function testFor(row, letter)
    local test = row.tests[letter]
    if not test then
        test = matcher(row.key[letter])
        row.tests[letter] = test
    end
    return test
end

--------------------------------------------------------------------------
-- Working out a craft from a stock of items
--------------------------------------------------------------------------

-- The item in `left` (counts by name, `sorted` its names) that passes `test`, has at least `need` and the most.
local function pick(test, need, left, sorted)
    local best
    for _, name in ipairs(sorted) do
        local have = left[name]
        if have >= need and test(name) and (not best or have > left[best]) then best = name end
    end
    return best
end

-- Lay a recipe out for p crafts from `left` (counts by name, taken from as it goes): the item in each cell as a list of
-- { slot, item }, or nil if the stock cannot give every cell p of something.  A letter that is not "mixed" is one item
-- all through.
local function lay(cand, cells, p, left, sorted)
    local row = cand.row
    local count, chosen, layout = {}, {}, {}
    for _, c in ipairs(cells) do count[c.letter] = (count[c.letter] or 0) + 1 end
    for _, c in ipairs(cells) do
        local item = cand.fixed[c.letter]
        if not item then
            item = chosen[c.letter]
            if not (item and (not row.mixed or left[item] >= p)) then
                item = pick(testFor(row, c.letter), row.mixed and p or p * count[c.letter], left, sorted)
            end
            if not item then return nil end
            chosen[c.letter] = item
        end
        if (left[item] or 0) < p then return nil end
        left[item] = left[item] - p
        layout[#layout + 1] = { slot = c.slot, item = item }
    end
    return layout
end

-- How many of the item make a stack (64 for most).  A family's output may still read "{}_boat".
local function stackOf(name)
    local short = shortName(name)
    if STACK_BY_NAME[short] then return STACK_BY_NAME[short] end
    for ending, n in pairs(STACK_BY_ENDING) do
        if text.endsWith(short, ending) then return n end
    end
    if T.isTool(full(short)) then return 1 end
    return STACK
end

-- The rounds of crafting that make `crafts` crafts from the stock: a list of { p, layout } (p crafts at once, at most 64
-- and as many as the free slots can hold the product of), and how many crafts they come to.
local function plan(cand, cells, crafts, stock)
    local left = copyOf(stock)
    local sorted = tables.sortedKeys(left)
    -- (no more than the free slots outside the grid hold: CC drops what a craft can't store)
    local cap = math.max(1, math.floor(stackOf(cand.row.out) * (15 - #cells) / cand.row.count))
    local rounds, done = {}, 0
    while done < crafts do
        local p, layout
        for try = math.min(crafts - done, STACK, cap), 1, -1 do
            local trial = copyOf(left)
            layout = lay(cand, cells, try, trial, sorted)
            if layout then p, left = try, trial; break end
        end
        if not p then break end
        rounds[#rounds + 1] = { p = p, layout = layout }
        done = done + p
    end
    return rounds, done
end

-- What is short for `crafts` crafts of a candidate: a list of { item, need, have, short } (item in words).
local function shortOf(cand, cells, crafts, stock)
    local row, count, order, out = cand.row, {}, {}, {}
    for _, c in ipairs(cells) do
        if not count[c.letter] then order[#order + 1] = c.letter; count[c.letter] = 0 end
        count[c.letter] = count[c.letter] + 1
    end
    for _, letter in ipairs(order) do
        local need, item, have = count[letter] * crafts, cand.fixed[letter], 0
        if item then
            have = stock[item] or 0
        else
            local test = testFor(row, letter)
            for name, n in pairs(stock) do
                if test(name) then
                    if row.mixed then have = have + n elseif n > have then have = n end
                end
            end
        end
        if have < need then
            out[#out + 1] = { item = item and shortName(item) or labelOf(row.key[letter]), need = need, have = have,
                              short = need - have }
        end
    end
    return out
end

-- The short list in a sentence: "short of oak_planks: need 6, have 4; stick: ...".
local function shortText(short)
    local parts = {}
    for i, s in ipairs(short) do parts[i] = s.item .. ": need " .. s.need .. ", have " .. s.have end
    return "short of " .. table.concat(parts, "; ")
end

-- How many of each item the turtle carries, plus what the container on `side` holds (if any).
local function stockOf(side)
    local n = {}
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it then n[it.name] = (n[it.name] or 0) + it.count end
    end
    for name, count in pairs((side and T.containerCounts(side)) or {}) do n[name] = (n[name] or 0) + count end
    return n
end

-- Which candidate to use for n of the item: the first that can be made in full; with partial, the one that makes
-- the most; else nil, why and what is short.  Returns cand, cells, rounds, crafts wanted, crafts it makes.
local function choose(cands, n, stock, partial)
    local best, bestShort, bestWhy
    for _, cand in ipairs(cands) do
        local cells = cellsOf(cand.row)
        local need = math.ceil(n / cand.row.count)
        local rounds, done = plan(cand, cells, need, stock)
        if done >= need then return cand, cells, rounds, need, done end
        if partial and done > 0 and (not best or done > best.done) then
            best = { cand = cand, cells = cells, rounds = rounds, need = need, done = done }
        end
        local short = shortOf(cand, cells, need, stock)
        local total = 0
        for _, s in ipairs(short) do total = total + s.short end
        if #short == 0 then short = { { item = "room in the grid", need = need, have = done, short = need - done } } end
        if not bestShort or total < bestShort.total then bestShort = { list = short, total = total } end
    end
    if best then return best.cand, best.cells, best.rounds, best.need, best.done end
    return nil, shortText(bestShort.list), bestShort.list
end

--------------------------------------------------------------------------
-- Reading and adding recipes, and asking what is short
--------------------------------------------------------------------------

-- Add a recipe (modded items, say): out (the item made), count, shape, key, mixed, and for a family of, from or map.
-- True, or nil and why not.
--
-- spec = { out = "mod:widget", count = 2, shape = { "AA", "B." }, key = { A = "minecraft:iron_ingot", B = "*_planks" } }.
-- A letter in the shape is a name, a list of names or a glob (a name with no namespace is minecraft:'s); a dot is an
-- empty cell; mixed = true lets one letter stand for different items (any planks).  A family has out with {} in it and
-- of = "X" for the letter that is the block, with from = a list of blocks, or map = { result = block }.  The newest
-- recipe is tried first.  A recipe added before (by T.addRecipe, not a built-in) for the same item with the same cells
-- filled is replaced, so a wrong one put right doesn't stay behind to be tried when the right one runs short; then
-- the second value says so, as it does when a built-in recipe makes the item too (yours is tried first:
-- T.forgetRecipe takes it away).  Kept in memory only: put the calls in /claude/helpers.lua to have them each session.
function T.addRecipe(spec)
    local why = checkRow(spec)
    if why then return nil, why end
    local row = rowOf(spec)
    row.added = true
    local cells, note = cellsKey(row.shape), nil
    for i = #rows, 1, -1 do
        local old = rows[i]
        if old.added and old.out == row.out and cellsKey(old.shape) == cells then
            table.remove(rows, i)
            note = "replaces the recipe for " .. row.out .. " added before, with the same cells filled"
        end
    end
    -- (ADR-0027) one added for a plain item a built-in makes is tried first: say so, and how to have the built-in back
    if not row.map and not row.from then
        for _, cand in ipairs(candidatesFor(row.out)) do
            if not cand.row.added then
                note = (note and (note .. "; ") or "") .. "tried before the built-in recipe for " .. row.out ..
                    " (T.forgetRecipe(\"" .. row.out .. "\") takes yours away)"
                break
            end
        end
    end
    table.insert(rows, 1, row)
    return true, note
end

-- Take away the recipes T.addRecipe added for an item (all of them), so the built-in one is used again.  True and how
-- many went; or false and why (none were added for it).
function T.forgetRecipe(name)
    if type(name) ~= "string" then return false, "T.forgetRecipe wants an item name, like minecraft:composter" end
    name = full(name)
    local gone = 0
    for i = #rows, 1, -1 do
        if rows[i].added and rows[i].out == name then
            table.remove(rows, i)
            gone = gone + 1
        end
    end
    if gone == 0 then return false, "no recipe added for " .. name .. " (the built-in ones stay)" end
    return true, gone
end

-- The first recipe that makes an item: { out, count, shape, key, mixed } or nil and why.
--
-- shape is the rows of letters, key what each letter is (a name, a glob, a list of names; for a family the block this
-- item is made from), mixed whether one letter may be several items.  There may be more than one recipe for it; this
-- is the first (the newest added, else the built-in).
function T.recipe(name)
    if type(name) ~= "string" then return nil, "T.recipe wants an item name, like minecraft:chest" end
    name = full(name)
    local cands = candidatesFor(name)
    if #cands == 0 then return nil, "no recipe for " .. name .. " (T.addRecipe adds one)" end
    local row, cand = cands[1].row, cands[1]
    local key = {}
    for _, c in ipairs(cellsOf(row)) do
        key[c.letter] = cand.fixed[c.letter] or (type(row.key[c.letter]) == "table" and copyOf(row.key[c.letter])) or row.key[c.letter]
    end
    return { out = name, count = row.count, shape = copyOf(row.shape), key = key, mixed = row.mixed }
end

-- Is n a count of items to make?
local function isCount(n) return isWhole(n) and n >= 1 end

-- The container to craft from without going anywhere: opts.chest if it is a side ("front", "top", "bottom") with
-- a container on it, else the first of those with one.  Nil if none.
local function chestSide(opts)
    if type(opts.chest) == "string" then
        if T.containerOn(opts.chest) then return opts.chest end
        return nil
    end
    if opts.chest ~= nil then return nil end
    for _, side in ipairs(SIDES) do
        if T.containerOn(side) then return side end
    end
    return nil
end

-- Can the item be crafted: true, or false, why and the short list.  Counts the inventory and the chest.
--
-- name is the item, n how many to have (default 1; whole crafts, so more may come out).  The chest is the container
-- opts.chest names (front, top or bottom) or the first there is; nothing moves.  Returns true and { crafts,
-- makes }; or false, a sentence ("short of oak_planks: need 6, have 4") and the list of { item, need, have, short }.
-- It does the one recipe asked for: an ingredient that is itself crafted, planks from logs, counts as short.
function T.canCraft(name, n, opts)
    local badOpts = T.checkOpts("canCraft", opts, { "chest" })
    if badOpts then return false, badOpts end
    opts = opts or {}
    if type(name) ~= "string" then return false, "T.canCraft wants an item name, like minecraft:chest" end
    n = n == nil and 1 or n
    if not isCount(n) then return false, "how many to make is a whole number of 1 or more" end
    name = full(name)
    local cands = candidatesFor(name)
    if #cands == 0 then return false, "no recipe for " .. name .. " (T.addRecipe adds one)" end
    local stock = stockOf(chestSide(opts))
    local cand, cells, rounds, need, done = choose(cands, n, stock, false)
    if not cand then return false, cells, rounds end
    return true, { crafts = need, makes = need * cand.row.count }
end

--------------------------------------------------------------------------
-- Planning: the recipe tree against what there is
--------------------------------------------------------------------------

-- Give the rest of the computer a turn when planning has run for a while (CC stops code that goes seven seconds without
-- yielding).
local lastYield = 0
local function breathe()
    local t = os.clock()
    if t - lastYield > 0.4 then
        lastYield = t
        if os.queueEvent then os.queueEvent("tl_breathe"); os.pullEvent("tl_breathe") else sleep(0) end  -- (no tick; sleep(0) takes one)
    end
end

-- Every item some recipe makes, by name, sorted (what a glob like "*_planks" may be made as).  Kept until a recipe is added.
local outputs = { rows = -1 }
local function allOutputs()
    if outputs.rows == #rows then return outputs.list end
    local seen = {}
    for _, row in ipairs(rows) do
        if row.map then
            for result in pairs(row.map) do seen[result] = true end
        elseif row.from then
            for _, item in ipairs(row.from) do seen[text.replace(row.out, "{}", stem(item))] = true end
        else
            seen[row.out] = true
        end
    end
    outputs.rows, outputs.list = #rows, tables.sortedKeys(seen)
    return outputs.list
end

-- A plan's working state: left (what there is, by name), spare (made over what was asked, by name), base (taken from
-- what there is), short (found nowhere and not to be made), steps ({ name, n, crafts } in order), via (by the name of
-- an item short because each recipe for it goes round through it: what the nearest recipe would have taken).
local function newState(stock)
    return { left = copyOf(stock), spare = {}, base = {}, short = {}, steps = {}, roundTo = {}, via = {} }
end

local function copyState(st)
    local out = { left = copyOf(st.left), spare = copyOf(st.spare), base = copyOf(st.base), short = copyOf(st.short), steps = {},
                  roundTo = copyOf(st.roundTo), via = {} }
    for k, v in pairs(st.via) do out.via[k] = v end
    for i, s in ipairs(st.steps) do out.steps[i] = { name = s.name, n = s.n, crafts = s.crafts } end
    return out
end

local function shortTotal(st)
    local n = 0
    for _, k in pairs(st.short) do n = n + k end
    return n
end

local resolve                                         -- (below: resolve and expand call each other)

-- Of the names in `names` (what one letter of a recipe may be), the one to make n of: the first that can be made in
-- full.  If none can, the letter is short, as `label` ("coal or charcoal", "*_planks"); if every one goes round in a
-- loop, st.loop says so.  One name is simply made.  Changes st.
local function makeOneOf(st, names, label, n, visiting)
    if #names == 1 then return resolve(st, names[1], n, visiting) end
    local before, loops = shortTotal(st), 0
    for _, name in ipairs(names) do
        local trial = copyState(st)
        resolve(trial, name, n, visiting)
        if trial.loop then
            loops = loops + 1
        elseif shortTotal(trial) == before then
            for k, v in pairs(trial) do st[k] = v end
            return
        end
    end
    if #names > 0 and loops == #names then
        st.loop = true
        return
    end
    st.short[label] = (st.short[label] or 0) + n
end

-- The names a letter of a recipe may be, to make some of: its list, or the items some recipe makes that match it.
local function makeable(row, letter)
    local spec = row.key[letter]
    if type(spec) == "table" then
        local out = {}
        for i, s in ipairs(spec) do out[i] = full(s) end
        return out
    end
    if not glob.hasWildcards(full(spec)) then return { full(spec) } end
    local test, out = testFor(row, letter), {}
    for _, name in ipairs(allOutputs()) do
        if test(name) then out[#out + 1] = name end
    end
    return out
end

-- The names in what there is that a letter may be, with some left: the most first.
local function inStock(st, test)
    local out = {}
    for _, name in ipairs(tables.sortedKeys(st.left)) do
        if st.left[name] > 0 and test(name) then out[#out + 1] = name end
    end
    table.sort(out, function(a, b)
        if st.left[a] ~= st.left[b] then return st.left[a] > st.left[b] end
        return a < b
    end)
    return out
end

-- n crafts' worth of a recipe's ingredients, then its step.  `cand` is a candidate from candidatesFor.
local function expand(st, cand, name, n, visiting)
    local row = cand.row
    local crafts = math.ceil(n / row.count)
    local count, order = {}, {}
    for _, c in ipairs(cellsOf(row)) do
        if not count[c.letter] then order[#order + 1] = c.letter; count[c.letter] = 0 end
        count[c.letter] = count[c.letter] + 1
    end
    for _, letter in ipairs(order) do
        local need = count[letter] * crafts
        local item = cand.fixed[letter]
        if item then
            resolve(st, item, need, visiting)
        else
            local have = inStock(st, testFor(row, letter))
            if row.mixed then                          -- (any mix: what there is of each, then the rest made)
                for _, got in ipairs(have) do
                    if need == 0 then break end
                    local take = math.min(need, st.left[got])
                    resolve(st, got, take, visiting)
                    need = need - take
                end
                if need > 0 then makeOneOf(st, makeable(row, letter), labelOf(row.key[letter]), need, visiting) end
            elseif have[1] then                        -- (one item all through: the one there is most of)
                resolve(st, have[1], need, visiting)
            else
                makeOneOf(st, makeable(row, letter), labelOf(row.key[letter]), need, visiting)
            end
        end
    end
    local made = crafts * row.count
    local last = st.steps[#st.steps]
    if last and last.name == name then                -- (the same item again straight after: one step)
        last.n, last.crafts = last.n + made, last.crafts + crafts
    else
        st.steps[#st.steps + 1] = { name = name, n = made, crafts = crafts }
    end
    st.spare[name] = (st.spare[name] or 0) + made - n
end

-- n of the item: what was made over before first, then what there is (unless `top`: a target is made), then made by
-- the recipe that leaves the least short; what is left is short.  A recipe that needs the item it is making on the way
-- (coal from a coal block from coal) is not one: st.loop says it went round, even when what there is would cover it (an
-- ingot from a block from the ingots there are).  A target whose every recipe goes round is taken from what there is;
-- when there isn't enough, the item itself is short (ADR-0023 D4: an ingot, not the block it would come from), and
-- st.via says what the nearest of those recipes would have taken.  Changes st.
local function fromStock(st, name, n)
    local use = math.min(st.left[name] or 0, n)
    if use > 0 then
        st.left[name] = st.left[name] - use
        st.base[name] = (st.base[name] or 0) + use
    end
    return n - use
end

function resolve(st, name, n, visiting, top)
    if visiting[name] then
        st.loop = true
        st.roundTo[name] = true
        return
    end
    local spare = math.min(st.spare[name] or 0, n)
    if spare > 0 then st.spare[name] = st.spare[name] - spare; n = n - spare end
    if not top then n = fromStock(st, name, n) end
    if n == 0 then return end
    visiting[name] = true
    local best, bestShort, round, roundShort
    local before, came = shortTotal(st), {}
    for _, cand in ipairs(candidatesFor(name)) do
        local trial = copyState(st)
        expand(trial, cand, name, n, visiting)
        for k in pairs(trial.roundTo) do came[k] = true end
        local s = shortTotal(trial) - before
        -- (a trial that only works by making this item out of itself is a loop too, even when the loop was found a
        -- level down: 9 ingots from a block that is short is no way to an ingot)
        local roundHere = trial.roundTo[name] and not st.roundTo[name]
        if roundHere and not trial.loop and (not round or s < roundShort) then round, roundShort = trial, s end
        if not trial.loop and not roundHere and (not best or s < bestShort) then best, bestShort = trial, s end
        if best and s == 0 then break end
        breathe()
    end
    visiting[name] = nil
    -- (a target whose recipe goes round back to it, when there is enough of it, is taken from what there is: an ingot
    -- isn't made from a block made from the ingots there are)
    local roundTo = best and best.roundTo or came
    if top and roundTo[name] and (st.left[name] or 0) >= n then
        fromStock(st, name, n)
        return
    end
    if not best then
        for k in pairs(came) do st.roundTo[k] = true end
        st.short[name] = (st.short[name] or 0) + n
        if round then
            local took = {}
            for k, v in pairs(round.short) do
                if v > (st.short[k] or 0) and k ~= name then took[k] = v - (st.short[k] or 0) end
            end
            if next(took) then st.via[name] = took end
        end
        return
    end
    for k, v in pairs(best) do st[k] = v end
end

-- What there is to plan with: opts.stock (counts by name), else the inventory and the chest at opts.chest (a side), else
-- the inventory and the chests T.catalogue has read within reach (opts.maxDistance, near, far: T.chests' reach).  The
-- counts by name, and with the chests also what the chests beyond the reach hold and the nearest of them; nil and why
-- for a bad reach.
local function planStock(opts)
    if type(opts.stock) == "table" then
        local n = {}
        for name, count in pairs(opts.stock) do n[full(name)] = count end
        return n
    end
    if opts.chest ~= nil then return stockOf(chestSide(opts)) end
    local n, far = stockOf(nil), {}
    if not fs.exists(T.dataPath(".chests")) then return n, far end
    local chests = T.need("chests")
    if not chests then return n, far end
    local near, beyond = chests({ maxDistance = opts.maxDistance, near = opts.near, far = opts.far })
    if not near then return nil, beyond end
    for _, c in ipairs(near) do
        for name, count in pairs(c.items) do n[name] = (n[name] or 0) + count end
    end
    for _, c in ipairs(beyond) do
        for name, count in pairs(c.items) do far[name] = (far[name] or 0) + count end
    end
    return n, far, beyond
end

-- Counts by name as words, sorted: "coal 2, stick 1".
local function countsText(counts)
    local parts = {}
    for _, name in ipairs(tables.sortedKeys(counts)) do parts[#parts + 1] = shortName(name) .. " " .. counts[name] end
    return table.concat(parts, ", ")
end

-- Plan crafting { [name] = n } down the recipe tree against the inventory and chests within 48 blocks: { steps, base, short, ok },
-- and why when short; nil, why.  T.prepare{ need = plan.base } fetches it, T.craftBatch(plan) crafts it.
--
-- `targets` is { [name] = n } or { { name, n }, ... }.  The tree is followed down (torches need sticks and coal, sticks
-- planks, planks logs) against what the inventory and the chests T.catalogue has read hold (opts.chest, a side: the
-- inventory and that chest instead; opts.stock: counts by name to plan with): what there is is used first, what isn't is
-- made, and what can't be made is short.  The targets themselves are made, not taken from what there is.  Smelting is
-- not planned: charcoal or glass that isn't there is short.  The plan is { targets, steps = { { name, n, crafts } } in
-- the order to make them, base = { name = n } (what to have at the chest: T.prepare{ need = plan.base } fetches it),
-- short = { name = n } (a name, or what would do: "coal or charcoal", "*_planks"; an item whose every recipe goes round
-- through it, as an ingot with none there, is short itself, and the why says what it would be made from), ok, far }.
-- As T.fetch, only chests within opts.maxDistance (48) of the turtle (or opts.near) count; opts.far = true counts them
-- all.  A short plan's far ({ name = n }) is what the chests beyond would give it, and the why says where they are.
function T.craftPlan(targets, opts)
    local badOpts = T.checkOpts("craftPlan", opts, { "chest", "far", "maxDistance", "near", "stock" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    if type(targets) ~= "table" then return nil, "T.craftPlan wants the items to make: { [name] = n } or { { name, n }, ... }" end
    local want, order = {}, {}
    local list = #targets > 0 and targets or {}
    if #targets == 0 then
        for _, name in ipairs(tables.sortedKeys(targets)) do list[#list + 1] = { name, targets[name] } end
    end
    for i, e in ipairs(list) do
        local name, n = type(e) == "table" and (e.name or e[1]) or nil, type(e) == "table" and (e.n or e[2] or 1) or nil
        if type(name) ~= "string" or not isCount(n) then return nil, "target " .. i .. " is not { name, n } with n a whole number of 1 or more" end
        name = full(name)
        if not want[name] then order[#order + 1] = name end
        want[name] = (want[name] or 0) + n
    end
    if #order == 0 then return nil, "nothing to plan: no targets" end
    local stock, far, beyond = planStock(opts)
    if not stock then return nil, far end
    local st = newState(stock)
    for _, name in ipairs(order) do resolve(st, name, want[name], {}, true) end
    local plan = { targets = want, steps = st.steps, base = st.base, short = st.short, ok = next(st.short) == nil }
    if plan.ok then return plan end
    local why = "short of " .. countsText(st.short) .. " (not there, and not to be crafted from what is)"
    for _, name in ipairs(tables.sortedKeys(st.via)) do
        if st.short[name] then
            local took = {}
            for _, k in ipairs(tables.sortedKeys(st.via[name])) do took[#took + 1] = st.via[name][k] .. " " .. shortName(k) end
            why = why .. "; " .. shortName(name) .. " would be made from " .. table.concat(took, ", ")
        end
    end
    if not (far and next(far)) then return plan, why end
    -- (ADR-0019 D2) what the chests beyond the reach would add: the plan again with them counted, and what it takes
    -- over what is here; the nearest chest that holds some of it said)
    local all = copyOf(stock)
    for name, n in pairs(far) do all[name] = (all[name] or 0) + n end
    local withFar = newState(all)
    for _, name in ipairs(order) do resolve(withFar, name, want[name], {}, true) end
    local extra = {}
    for name, n in pairs(withFar.base) do
        if n > (stock[name] or 0) then extra[name] = n - (stock[name] or 0) end
    end
    if not next(extra) then return plan, why end
    plan.far = extra
    local at
    for _, c in ipairs(beyond) do
        for name in pairs(extra) do
            if (c.items[name] or 0) > 0 then at = at or c end
        end
    end
    return plan, why .. "; only at a far base: " .. countsText(extra) .. " (the nearest at " .. T.posKey(at.cell) .. ", " ..
        at.distance .. " blocks off: opts.far = true counts those chests)"
end

--------------------------------------------------------------------------
-- Crafting from a chest
--------------------------------------------------------------------------

-- Put every stack the turtle carries into the container on `side`.  True, or false and why (it filled up).
local function stashAll(side)
    local left = 0
    for s = 1, 16 do
        local n = turtle.getItemCount(s)
        if n > 0 then
            turtle.select(s)
            T.dropSide(side, n)
            left = left + turtle.getItemCount(s)
        end
    end
    if left > 0 then return false, "the chest filled up with " .. left .. " items still in the turtle" end
    return true
end

-- One round: fill the grid from the chest for r.p crafts and craft.  Returns how many of the item that made, and why it
-- stopped short (a cell came up short: which ingredient and how many; the crafting refused) or nil.
local function oneRound(bench, side, outName, r)
    for _, c in ipairs(r.layout) do T.takeInto(side, c.item, r.p, c.slot) end
    local most, short = r.p, nil
    for _, c in ipairs(r.layout) do
        local n = turtle.getItemCount(c.slot)
        if n < most then most, short = n, c end
    end
    local shortWhy = short and ("short of " .. shortName(short.item) .. ": a round of " .. r.p .. " crafts needs " .. r.p ..
        " a cell, the chest gave " .. most .. " (" .. tostring(T.countContainer(side, short.item) or "?") .. " still in it)")
    if most < 1 then return 0, shortWhy end
    turtle.select(16)                                    -- (what is made goes in from here)
    local before = T.countItem(outName)
    local ok, res, msg = pcall(bench.craft, most)
    local made = T.countItem(outName) - before
    if not ok then
        if res == "Terminated" then error(res, 0) end
        return made, "the crafting failed: " .. tostring(res)
    end
    if res == false then
        local held, seen = {}, {}
        for _, c in ipairs(r.layout) do
            if not seen[c.item] then seen[c.item] = true; held[#held + 1] = shortName(c.item) end
        end
        return made, "the crafting table would not craft: " .. tostring(msg or "no recipe matched") .. " (the grid held "
            .. table.concat(held, ", ") .. " for " .. shortName(outName) .. ": is that recipe right? T.addRecipe replaces one)"
    end
    return made, shortWhy
end

-- Rounds of one recipe, the inventory stashed already: fill the grid, craft, stash the product, round after round.
-- Returns how many of the item they made, and why they stopped short (nil if they didn't).
local function runRounds(bench, side, outName, rounds)
    local made = 0
    for _, r in ipairs(rounds) do
        local m, roundWhy = oneRound(bench, side, outName, r)
        made = made + m
        local again, againWhy = stashAll(side)
        if roundWhy then return made, roundWhy end
        if not again then return made, againWhy end
    end
    return made
end

-- Crafting with the table on, T.craft's and T.craftBatch's alike: the inventory stashed once, work() run (its products
-- go into the chest), then each stack put back into the slot it came from (what was used up is not there to come
-- back), then back() (to take products aboard).  Returns why the stash failed (work never ran), or nil.
local function workWith(side, work, back)
    local snap = {}
    for s = 1, 16 do
        local it = turtle.getItemDetail(s)
        if it then snap[#snap + 1] = { slot = s, name = it.name, count = it.count } end
    end
    local stashWhy
    local sel = turtle.getSelectedSlot()
    local ok, err = pcall(function()
        local stashed, why = stashAll(side)
        if not stashed then stashWhy = why; return end
        work()
    end)
    for _, e in ipairs(snap) do T.takeInto(side, e.name, e.count, e.slot) end
    if back then back() end
    turtle.select(sel)
    if not ok then error(err, 0) end
    return stashWhy
end

-- At the chest on `side`, with nothing moved yet: a crafting table to hand (on a side, in the turtle or in the chest),
-- and room in the chest for the whole inventory, `products` stacks (`what`, for the message) and a spare.  Then the table
-- out of the chest if it is there, put on, run(bench), and the table back where it came from.  Returns true, or nil and
-- why (nothing was touched, or the table wouldn't go on).
local function atBench(side, products, what, run)
    local chest = peripheral.wrap(side)
    local equippedTable = T.equipped("left") == TABLE or T.equipped("right") == TABLE
    local inChest = T.countContainer(side, TABLE) or 0
    local pulled = false
    if not equippedTable and T.countItem(TABLE) == 0 and inChest == 0 then
        return nil, "no crafting table on the turtle or in the chest"
    end
    local used = 0
    for s = 1, 16 do
        if turtle.getItemCount(s) > 0 then used = used + 1 end
    end
    local free = chest.size()
    for _ in pairs(chest.list()) do free = free - 1 end
    if free < used + products + 1 then
        return nil, "no room in the chest to work in: it needs " .. (used + products + 1) .. " free slots (the inventory " ..
            "is " .. used .. " stacks, " .. what .. " " .. products .. ", and one spare), it has " .. free
    end
    if not equippedTable and T.countItem(TABLE) == 0 then
        local got, why = T.pull(side, TABLE, 1)
        if got < 1 then return nil, "couldn't take the crafting table out of the chest: " .. tostring(why) end
        pulled = true
    end
    local sel = turtle.getSelectedSlot()
    local ran, err = T.withPeripheral(TABLE, run)
    if pulled then                                       -- the table goes back where it came from
        if T.selectItem(TABLE) then T.dropSide(side, 1) end
    end
    turtle.select(sel)
    if not ran then return nil, "couldn't put the crafting table on: " .. tostring(err) end
    return true
end

-- The chest on `side` read again into the chests' list (T.recount), if it is a chest the list knows: a craft there has
-- taken from it and left in it.
local function recount(side)
    if not fs.exists(T.dataPath(".chests")) then return end
    local again = T.need("recount")
    if again then again(side) end
end

-- Is there a container on `side` that can be read and taken from?
local function readable(side)
    local chest = peripheral.wrap(side)
    return chest and chest.list and chest.size and chest.pushItems and true or false
end

-- Craft with the chest on `side`: all of it but the walking.  See T.craft.
local function craftAt(side, name, n, cands, opts)
    if not readable(side) then return nil, "no container I can read on the " .. side end
    local stock = stockOf(side)
    local cand, cells, rounds, need, done = choose(cands, n, stock, opts.partial)
    if not cand then
        return nil, cells, rounds
    end
    local count = cand.row.count
    local made, why, left = 0, nil, 0
    local ran, benchWhy = atBench(side, math.ceil(done * count / stackOf(name)), "the product", function(bench)
        why = workWith(side, function()
            made, why = runRounds(bench, side, name, rounds)
        end, function()
            if made > 0 then left = made - T.pull(side, name, made) end
        end) or why
    end)
    if not ran then return nil, benchWhy end
    recount(side)
    if made > 0 then T.markCrafted(name) end
    if why then return false, why .. " (made " .. made .. " of " .. need * count .. ")", made end
    if left > 0 then
        return false, left .. " of the " .. made .. " are in the chest: no room for them in the turtle (free a slot, then T.pull(\"" ..
            side .. "\", \"" .. name .. "\", " .. left .. "))", made
    end
    if done < need then
        return false, "made " .. made .. ", short of the " .. need * count .. " asked: " ..
            shortText(shortOf(cand, cells, need, stock)), made
    end
    return true, made
end

-- Where a chest to work from is, other than at hand: opts.chest as { x, y, z, side } (side "up", "down" or a heading
-- 0 to 3, as T.setJunkChest takes it), else the junk chest.  Nil if there is none.
local function chestSpot(opts)
    if type(opts.chest) == "table" then return opts.chest end
    if opts.chest == nil then return T.junkChest() end
    return nil
end

-- Go to the cell p: up or down first, else along the ground first (a way in is not always a way out).
local function walkTo(p, opts)
    local ok, why = T.moveTo(p.x, p.y, p.z, opts.move)
    if ok then return true end
    local move = copyOf(opts.move or {})
    move.order = "xzy"
    if T.moveTo(p.x, p.y, p.z, move) then return true end
    return false, why
end

-- Go to the chest at `spot`, run fn(side) there and come back facing as before.
local function atSpot(spot, opts, fn)
    local from, dir = T.here(), T.dir
    local ok, why = walkTo(spot, opts)
    if not ok then
        walkTo(from, opts); T.face(dir)
        return nil, "can't get to the chest at " .. T.posKey(spot) .. ": " .. tostring(why)
    end
    local side = spot.side == "up" and "top" or spot.side == "down" and "bottom" or "front"
    if side == "front" then T.face(spot.side) end
    if not T.containerOn(side) then
        walkTo(from, opts); T.face(dir)
        return nil, "no chest at " .. T.posKey(spot) .. " (on its " .. side .. ")"
    end
    local a, b, c = fn(side)
    local back, backWhy = walkTo(from, opts)
    T.face(dir)
    if not back then return false, "crafted, but can't get back: " .. tostring(backWhy), c end
    return a, b, c
end

-- Craft n of an item from a chest (stash the inventory, fill the grid, craft, put it all back): true and how many, or
-- false/nil and why.
--
-- It works from a chest: the container in front, above or below, or opts.chest (a side, or { x, y, z, side } to walk
-- to), else the junk chest.  The chest needs room for the whole inventory; that is checked first, and so are the
-- ingredients (inventory plus chest) and a crafting table (on board, equipped or in the chest).  Then the table goes on
-- (a chunk controller stays on), everything is stashed in the chest, the grid is filled from it and crafted, round after
-- round, and the inventory comes back with the product.  n is rounded up to whole crafts.  opts: chest, partial (craft
-- what the ingredients allow), move (for T.moveTo).
--
-- Returns true, made; or false, why, made (it made some, or could not carry them); or nil, why (nothing was touched):
-- no recipe, short of an ingredient (the third value is the list from T.canCraft), no chest, no room in the chest, no
-- crafting table.  What it made is marked as crafted, so T.isJunk never says it is junk.  A chest T.addChest knows is
-- read again after (T.recount), so the chests' list says what the craft took and left.
function T.craft(name, n, opts)
    local badOpts = T.checkOpts("craft", opts, { "chest", "move", "partial" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    if type(name) ~= "string" then return nil, "T.craft wants an item name, like minecraft:chest" end
    n = n == nil and 1 or n
    if not isCount(n) then return nil, "how many to make is a whole number of 1 or more" end
    name = full(name)
    local cands = candidatesFor(name)
    if #cands == 0 then return nil, "no recipe for " .. name .. " (T.addRecipe adds one)" end
    local side = chestSide(opts)
    if side then return craftAt(side, name, n, cands, opts) end
    local spot = chestSpot(opts)
    if not spot then
        return nil, "no chest to craft from: put one in front, above or below the turtle, or give opts.chest, or set a junk chest"
    end
    return atSpot(spot, opts, function(there) return craftAt(there, name, n, cands, opts) end)
end

-- The grid's nine slots, for a block of nine.
local GRID = { 1, 2, 3, 5, 6, 7, 9, 10, 11 }

-- Crafts nine of an item 3x3 at a chest to find what block they make and whether it crafts back (adds both recipes).
--
-- For a modded ore's drop, say: the name of its block isn't known till it is made.  At the chest on opts.chest (a side; else in
-- front, above or below), with a crafting table to hand, as T.craft works: the chest needs nine of the item and room
-- for the inventory.  Two ways, both recipes are added (T.addRecipe) and it answers the block's name and true.  One
-- way (the block won't craft back, or crafts into something else), the block (or what it made) is left in the
-- chest, and it answers the name and false.  No 3x3 recipe: nil and why (the nine are back in the chest).  The recipes are kept in memory only.
function T.packNine(item, opts)
    local badOpts = T.checkOpts("packNine", opts, { "chest" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    if type(item) ~= "string" then return nil, "T.packNine wants an item name, like minecraft:raw_iron" end
    item = full(item)
    local side = chestSide(opts)
    if not side or not readable(side) then return nil, "no container I can read in front, above or below" end
    if (T.countContainer(side, item) or 0) < 9 then return nil, "the chest has fewer than 9 " .. shortName(item) end
    local block, back, why
    local ran, benchWhy = atBench(side, 2, "the block", function(bench)
        why = workWith(side, function()
            for _, s in ipairs(GRID) do T.takeInto(side, item, 1, s) end
            for _, s in ipairs(GRID) do
                if turtle.getItemCount(s) ~= 1 then why = "couldn't lay nine " .. shortName(item) .. " in the grid"; return end
            end
            turtle.select(16)
            local ok, res = pcall(bench.craft, 1)
            if ok and res then
                for s = 1, 16 do
                    local it = turtle.getItemDetail(s)
                    if it and it.name ~= item then block = it.name end
                end
            end
            if ok == false and res == "Terminated" then error(res, 0) end
            stashAll(side)
            if not block then why = "nine " .. shortName(item) .. " make nothing, 3 by 3"; return end
            T.takeInto(side, block, 1, 1)
            turtle.select(16)
            local before = T.countItem(item)
            local ok2, res2 = pcall(bench.craft, 1)
            if ok2 == false and res2 == "Terminated" then error(res2, 0) end
            back = ok2 and res2 and T.countItem(item) - before == 9 and T.countItem(block) == 0
            stashAll(side)
        end) or why
    end)
    if not ran then return nil, benchWhy end
    recount(side)
    if not block then return nil, why end
    if back then
        T.addRecipe({ out = block, count = 1, shape = { "AAA", "AAA", "AAA" }, key = { A = item } })
        T.addRecipe({ out = item, count = 9, shape = { "B" }, key = { B = block } })
    end
    return block, back and true or false
end

-- The entries of a batch, each { name, n }, from a list of { name, n } (or { name =, n = }, or a bare name for one), or
-- from a plan's steps; nil and why for one it can't read.
local function entriesOf(list)
    if type(list) ~= "table" then return nil, "T.craftBatch wants a list of { name, n }, or a plan from T.craftPlan" end
    local source = list.steps or list
    local out = {}
    for i, e in ipairs(source) do
        local name, n
        if type(e) == "string" then name, n = e, 1
        elseif type(e) == "table" then name, n = e.name or e[1], e.n or e[2] or 1 end
        if type(name) ~= "string" then return nil, "entry " .. i .. " of the batch is not { name, n }" end
        if not isCount(n) then return nil, "entry " .. i .. " (" .. name .. "): how many to make is a whole number of 1 or more" end
        out[#out + 1] = { name = full(name), n = n }
    end
    if #out == 0 then return nil, "nothing in the batch to craft" end
    return out
end

-- Which names of a batch come aboard at the end: opts.take true is the batch's targets (every entry, or a plan's
-- targets), a name, list or set is those.  A test on names, or nil for none.
local function takeTest(list, entries, take)
    if not take then return nil end
    if take ~= true then return T.nameTest(take) end
    local names = {}
    if list.targets then
        for name in pairs(list.targets) do names[#names + 1] = name end
    else
        for _, e in ipairs(entries) do names[#names + 1] = e.name end
    end
    return T.nameTest(names)
end

-- Craft a batch with the chest on `side`: all of it but the walking.  See T.craftBatch.
local function batchAt(side, list, entries, opts)
    if not readable(side) then return nil, "no container I can read on the " .. side end
    -- (ADR-0027) a plan counts what the chests nearby hold (its base): crafting before it is fetched here comes up
    -- short a step in, so say what isn't here, and how to bring it
    if list.steps and type(list.base) == "table" and not opts.partial then
        local stock, missing = stockOf(side), {}
        for _, name in ipairs(tables.sortedKeys(list.base)) do
            local have = stock[name] or 0
            if have < list.base[name] then missing[#missing + 1] = shortName(name) .. " " .. list.base[name] .. " (have " .. have .. ")" end
        end
        if #missing > 0 then
            return nil, "the plan's base isn't all here: " .. table.concat(missing, ", ") .. "; T.prepare{ need = plan.base } " ..
                "brings it from the chests first (opts.partial crafts what it can)"
        end
    end
    -- (every product stays in the chest till the end, a stack or more each: all of them need room, not the biggest)
    local products = 0
    for _, e in ipairs(entries) do products = products + math.ceil(e.n / stackOf(e.name)) end
    local info = { crafted = {}, failed = {}, taken = {}, left = {}, used = {}, spare = {} }
    local take = takeTest(list, entries, opts.take)
    local function failed(e, why) info.failed[#info.failed + 1] = { name = e.name, n = e.n, why = why } end
    local stashWhy, before
    local leftWhy = {}                                   -- (why each that stayed did: pull's own words)
    local ran, benchWhy = atBench(side, products, "the products", function(bench)
        before = T.containerCounts(side) or {}           -- (what the chest had of each before: not the batch's to take)
        stashWhy = workWith(side, function()
            for i, e in ipairs(entries) do
                if T.freeSlots() < 16 then                -- (a stash that didn't all go in: the chest is full)
                    for j = i, #entries do failed(entries[j], "not tried: the chest filled up") end
                    return
                end
                local cands = candidatesFor(e.name)
                local cand, cells, rounds, need
                if #cands > 0 then cand, cells, rounds, need = choose(cands, e.n, stockOf(side), opts.partial) end
                if #cands == 0 then
                    failed(e, "no recipe for " .. e.name .. " (T.addRecipe adds one)")
                elseif not cand then
                    failed(e, cells)
                else
                    local made, why = runRounds(bench, side, e.name, rounds)
                    info.crafted[e.name] = (info.crafted[e.name] or 0) + made
                    if made > 0 then T.markCrafted(e.name) end
                    local asked = need * cand.row.count
                    if why then failed(e, why .. " (made " .. made .. " of " .. asked .. ")")
                    elseif made < asked then failed(e, "made " .. made .. " of the " .. asked .. " asked: the rest is short") end
                end
            end
        end, function()
            -- (an intermediate a later recipe used is not owed: only what the batch added to the chest, the inventory
            -- back aboard, comes aboard; what isn't taken is spare, in the chest)
            local after = T.containerCounts(side) or {}
            for _, name in ipairs(tables.sortedKeys(info.crafted)) do
                local made = info.crafted[name]
                local owed = math.max(0, math.min(made, (after[name] or 0) - (before[name] or 0)))
                if owed < made then info.used[name] = made - owed end
                if owed > 0 and not (take and take(name)) then info.spare[name] = owed end
                if owed > 0 and take and take(name) then
                    local got, why = T.pull(side, name, owed)
                    info.taken[name] = got
                    if got < owed then info.left[name], leftWhy[name] = owed - got, why end
                end
            end
        end)
    end)
    if not ran then return nil, benchWhy end
    recount(side)
    if stashWhy then return false, stashWhy .. " (nothing crafted)", info end
    if #info.failed > 0 then
        local first = info.failed[1]
        return false, #info.failed .. " of " .. #entries .. " failed, the first " .. shortName(first.name) .. ": " .. first.why, info
    end
    local stayed = tables.sortedKeys(info.left)
    if #stayed > 0 then
        return false, info.left[stayed[1]] .. " " .. shortName(stayed[1]) .. " stayed in the chest: " .. tostring(leftWhy[stayed[1]]), info
    end
    return true, info
end

-- Craft a list { { name, n }, ... } (only what it names) or a T.craftPlan plan (sticks for torches too) with one stash,
-- the products left in the chest (opts.take: aboard): true, info; false, why, info if some failed; nil, why.
--
-- The list is in the order to make them, each as T.craft takes it (n rounded up to whole crafts); a plan is its steps
-- (one that is short is refused unless opts.partial, as is one whose base isn't at the chest yet, saying what isn't:
-- T.prepare{ need = plan.base } brings it).  It works from a chest as T.craft does (the same opts.chest, and the junk
-- chest by default), but stashes the inventory only once: the tools go in too, the crafting table goes on, and each
-- recipe's ingredients come from the chest into the grid, are crafted, and the product goes back in the chest, where
-- the next recipe can use it (planks, then sticks, then torches).  At the end the inventory comes back as it was;
-- the products stay in the chest unless opts.take (true: what was asked for, a plan's targets; or a name, list or
-- set of names) brings them aboard.  A recipe that can't be made is noted and the rest go on.  opts: chest, take,
-- partial (craft what the ingredients allow), move.  Info is { crafted = { name = n }, failed = { { name, n, why } },
-- taken = { name = n }, left = { name = n } (made, but it stayed in the chest: the why says why), used = { name = n }
-- (made, then used by a later recipe: not owed to opts.take), spare = { name = n } (made and not taken: in the chest,
-- like the planks and sticks a plan made more of than it used) }.  A chest T.addChest knows is read again after
-- (T.recount).
function T.craftBatch(list, opts)
    local badOpts = T.checkOpts("craftBatch", opts, { "chest", "move", "partial", "take" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    local entries, why = entriesOf(list)
    if not entries then return nil, why end
    if list.steps and list.ok == false and not opts.partial then
        return nil, "the plan is short of " .. countsText(list.short or {}) .. " (opts.partial crafts what it can)"
    end
    local side = chestSide(opts)
    if side then return batchAt(side, list, entries, opts) end
    local spot = chestSpot(opts)
    if not spot then
        return nil, "no chest to craft from: put one in front, above or below the turtle, or give opts.chest, or set a junk chest"
    end
    return atSpot(spot, opts, function(there) return batchAt(there, list, entries, opts) end)
end

--------------------------------------------------------------------------
-- Fuel and smelting
--------------------------------------------------------------------------

-- How many ticks a furnace burns the item for (20 a second; it smelts an item in 200), or nil if it is not a fuel.
--
-- Coal and charcoal 1600, a block of coal 16000, a lava bucket 20000, planks, logs and wooden things 300 or less. The
-- nether's woods (crimson and warped stems, planks and the rest) do not burn.  The table is T.FURNACE_FUEL.
function T.fuelTicks(name)
    return FURNACE_FUEL[full(name)]
end

-- What the item smelts into in a furnace, or nil if it does not smelt.
--
-- Ores and raw metals to ingots, cobblestone to stone, sand to glass, clay to bricks, logs to charcoal (not the nether's
-- stems), raw food to cooked.  The table is T.SMELTS.
function T.smeltsTo(name)
    return SMELTS[full(name)]
end

-- The fuel on board to smelt n items with when none is named: the first of FUEL_PREFER there is enough of, not the item.
local function chooseFuel(item, n)
    for _, spec in ipairs(FUEL_PREFER) do
        local test = matcher(spec)
        local have = {}
        for s = 1, 16 do
            local it = turtle.getItemDetail(s)
            if it and it.name ~= item and test(it.name) and FURNACE_FUEL[it.name] then
                have[it.name] = (have[it.name] or 0) + it.count
            end
        end
        for _, name in ipairs(tables.sortedKeys(have)) do
            if have[name] * FURNACE_FUEL[name] >= n * SMELT_TICKS then return name end
        end
    end
    return nil
end

-- Why an item does not burn, in words.
local function noFuelWhy(name)
    for _, wood in ipairs(STEM_WOODS) do
        if text.contains(name, wood) then return name .. " is nether wood, which does not burn in a furnace" end
    end
    return name .. " is not a furnace fuel (T.FURNACE_FUEL lists them)"
end

-- The fuel to smelt n of the item with, and how many of it: `fuel` is a name, or nil for the first of FUEL_PREFER there
-- is enough of.  Nil and why if there is none, it doesn't burn, or there is too little of it.
local function fuelToBurn(item, n, fuel)
    if fuel == nil then
        fuel = chooseFuel(item, n)
        if not fuel then return nil, "no fuel on the turtle to smelt " .. n .. " with (charcoal, coal, planks or logs)" end
    else
        fuel = full(fuel)
    end
    local ticks = FURNACE_FUEL[fuel]
    if not ticks then return nil, noFuelWhy(fuel) end
    local fuelCount = math.ceil(n * SMELT_TICKS / ticks)
    local haveFuel = T.countItem(fuel) - (fuel == item and n or 0)
    if haveFuel < fuelCount then
        return nil, "short of " .. fuel .. " to burn: " .. n .. " items need " .. fuelCount .. ", have " .. math.max(haveFuel, 0)
    end
    return fuel, fuelCount
end

-- Drop `count` of the item `name` with how(n) (turtle.drop, dropDown, dropUp), from every slot that holds it, as far as
-- it takes: a stack split over slots goes in whole.  Returns how many went.
local function dropAll(name, count, how)
    local before = T.countItem(name)
    for slot = 1, 16 do
        local gone = before - T.countItem(name)
        if gone >= count then break end
        local it = turtle.getItemDetail(slot)
        if it and it.name == name then
            turtle.select(slot)
            if not how(math.min(count - gone, it.count)) then break end
        end
    end
    return before - T.countItem(name)
end

-- Take the results out of the furnace above as they cook, until n have come or the time is up (ten seconds an item and
-- thirty over).  Returns how many came, and the seconds waited.
local function collect(result, n)
    local got, waited = 0, 0
    local limit = n * (SMELT_TICKS / 20) + 30
    while got < n and waited <= limit do
        local before = T.countItem(result)
        turtle.suckUp()
        got = got + T.countItem(result) - before
        if got >= n then break end
        sleep(5)
        waited = waited + 5
    end
    return got, waited
end

-- Smelt n of an item in a furnace the turtle carries, set up in front of it: true and how many came out, or false/nil and
-- why.
--
-- The furnace goes up in front of the turtle, one block above it, so the cell under it is free to stand in.  Five
-- cells must be free: the two over the turtle, the one in front of it, and the two over that (where the furnace stands
-- and above it); opts.move = { dig = true } lets it dig them (opts.move is for T.moveTo).  Fuel goes in from beside,
-- the item from above, and the results are sucked from below as they cook (ten seconds an item, at most 64 at a time);
-- then the furnace is taken back (in a protected area too: it is the turtle's own) and the turtle comes home, facing as before.  fuel is an item name (default: charcoal, coal,
-- then planks or logs, whichever there is enough of).  What it makes is marked as crafted.
--
-- Returns true, got; false, why, got (it did not all come out in time); or nil, why (nothing started): not smeltable,
-- short of the item or the fuel, not a fuel, no furnace on board.
function T.smelt(item, n, fuel, opts)
    local badOpts = T.checkOpts("smelt", opts, { "move" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    if type(item) ~= "string" then return nil, "T.smelt wants an item name, like minecraft:cobblestone" end
    item = full(item)
    n = n == nil and 1 or n
    if not (isCount(n) and n <= STACK) then return nil, "how many to smelt is a whole number from 1 to " .. STACK end
    local result = SMELTS[item]
    if not result then return nil, item .. " does not smelt into anything (T.SMELTS lists what does)" end
    if T.countItem(item) < n then return nil, "short of " .. item .. ": need " .. n .. ", have " .. T.countItem(item) end
    if T.countItem(FURNACE) < 1 then return nil, "no furnace on the turtle (T.craft makes one from 8 cobblestone)" end
    local fuelCount
    fuel, fuelCount = fuelToBurn(item, n, fuel)
    if not fuel then return nil, fuelCount end
    local start, heading = T.here(), T.dir
    local v = T.DELTA[heading]
    local stand = { x = start.x, y = start.y + 1, z = start.z }                           -- beside the furnace
    local furnace = { x = stand.x + v[1], y = stand.y, z = stand.z + v[3] }
    local over = { x = furnace.x, y = furnace.y + 1, z = furnace.z }                      -- above it, to drop the item
    local clear = { x = stand.x, y = stand.y + 1, z = stand.z }                           -- the way over to it
    local under = { x = furnace.x, y = furnace.y - 1, z = furnace.z }                     -- under it, to take the results
    local routes = {                                                                      -- from where the turtle is to under
        stand = { start, under }, over = { clear, stand, start, under }, under = {},
    }
    local where, placed = "start", false
    local function go(cell)
        return T.moveTo(cell.x, cell.y, cell.z, opts.move)
    end
    local function visit(cells)
        for _, cell in ipairs(cells) do
            local ok, why = go(cell)
            if not ok then return false, why end
        end
        return true
    end
    -- dig the furnace with `dig` (turtle.digUp or turtle.dig): it is the turtle's own, so a protected area round it doesn't
    -- stop that (other areas still do)
    local function digOwn(dig)
        local area = T.guarded(furnace.x, furnace.y, furnace.z)
        if area then return T.inside(area, dig) end
        return dig()
    end
    -- the furnace back and the turtle home; returns an extra sentence if something stayed behind
    local function cleanUp()
        local note = ""
        if placed then
            local ok, why = visit(routes[where] or {})
            if ok then
                ok, why = digOwn(turtle.digUp)
            else                                          -- (the way under is shut: take it from the side)
                local side = T.moveTo(stand.x, stand.y, stand.z, { order = "xzy", dig = opts.move and opts.move.dig })
                if side then
                    T.face(heading)
                    ok, why = digOwn(turtle.dig)
                end
            end
            if not ok then
                note = " (and the furnace is still up at " .. T.posKey(furnace) .. ": " .. tostring(why) .. ")"
            end
        end
        local home, homeWhy = go(start)
        T.face(heading)
        if not home then note = note .. " (and can't get home: " .. tostring(homeWhy) .. ")" end
        return note
    end
    -- the steps, each returning nil and why when it cannot go on
    local function steps()
        local ok, why = go(stand)
        if not ok then return nil, "no room to set the furnace up: " .. tostring(why) end
        where = "stand"
        T.face(heading)
        T.selectItem(FURNACE)
        local put, putWhy = turtle.place()
        if not put then return nil, "couldn't put the furnace down in front: " .. tostring(putWhy) end
        placed = true
        local took = dropAll(fuel, fuelCount, turtle.drop)
        if took < fuelCount then return nil, "the furnace took only " .. took .. " of the " .. fuelCount .. " " .. fuel end
        ok, why = visit({ clear, over })
        if not ok then return nil, "can't get above the furnace: " .. tostring(why) end
        where = "over"
        took = dropAll(item, n, turtle.dropDown)
        if took < n then return nil, "the furnace took only " .. took .. " of the " .. n .. " " .. item end
        ok, why = visit(routes.over)
        if not ok then return nil, "can't get under the furnace: " .. tostring(why) end
        where = "under"
        return true
    end
    local ok, why = steps()
    local got, waited = 0, 0
    if ok then got, waited = collect(result, n) end
    local note = cleanUp()
    if got > 0 then T.markCrafted(result) end
    if not ok then return nil, tostring(why) .. note end
    if got < n then
        return false, "got " .. got .. " of " .. n .. " " .. result .. " in " .. waited .. " seconds (out of fuel, or the furnace was slow)" .. note, got
    end
    if note ~= "" then return false, "smelted " .. got .. " but" .. note, got end
    return true, got
end

-- What a furnace standing in the world may be (they all take fuel through the sides and the underside, the item through
-- the top, and give the result through the underside)
local FURNACES = T.nameTest({ FURNACE, "minecraft:blast_furnace", "minecraft:smoker" })
local AIRS = { ["minecraft:air"] = true, ["minecraft:cave_air"] = true, ["minecraft:void_air"] = true }
local WALK = { path = true, scan = false }

-- A cell from { x, y, z } or { x =, y =, z = }, or nil.
local function cellOf(c)
    if type(c) ~= "table" then return nil end
    local x, y, z = c.x or c[1], c.y or c[2], c.z or c[3]
    if not (isWhole(x) and isWhole(y) and isWhole(z)) then return nil end
    return { x = x, y = y, z = z }
end

-- Go to the cell p, and the other way round the axes if that is blocked.  True, or false and why.
local function goTo(p, move)
    local ok, why = T.moveTo(p.x, p.y, p.z, move)
    if ok then return true end
    local other = copyOf(move)
    other.order = "xzy"
    if T.moveTo(p.x, p.y, p.z, other) then return true end
    return false, why
end

-- Is it a furnace the turtle faces in direction d?  True, or false and what is there instead.
local function furnaceThere(d)
    local seen, data = T.look(d)
    local name = seen and type(data) == "table" and data.name or "nothing"
    if seen and FURNACES(name) then return true end
    return false, name
end

-- The cells beside the furnace to drop the fuel in from, as the map knows them: air first, then never seen (not a
-- block it has seen), the nearest first.
local function sideStands(cell)
    local out = {}
    for d = 0, 3 do
        local v = T.DELTA[d]
        local s = { x = cell.x - v[1], y = cell.y, z = cell.z - v[3], d = d }        -- (from there the furnace is in direction d)
        local name = T.map.get(s.x, s.y, s.z)
        s.rank = name == nil and 2 or AIRS[name] and 1 or nil
        if s.rank then
            s.dist = T.dist(T.pos, s)
            out[#out + 1] = s
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.d < b.d
    end)
    return out
end

-- Smelt n at a furnace standing at cell {x, y, z}: fuel in from a side, the item from the top, the results from below.
-- True, got (true, 0, info with opts.wait = false: n = 0 fetches them later); false, why, got; nil, why.
--
-- `cell` is the furnace's { x, y, z }.  The fuel goes in from a side (from below if no side can be reached), the item
-- from the top, and the results are taken from below, so the cells over and under it must be free.  n is how many (1
-- to 64), or 0 to only take out what has cooked.  It waits for them (ten seconds an item) unless opts.wait = false: then
-- it loads the furnace and returns at once (info.ready is the seconds it takes), and T.smeltAt(cell, item, 0) fetches
-- them later.  opts: fuel (a name, as T.smelt's; false: put none in, it has some), stay (don't go back to where it
-- began), move (for T.moveTo; default { path = true, scan = false }).  What comes out is marked as crafted.
function T.smeltAt(cell, item, n, opts)
    local badOpts = T.checkOpts("smeltAt", opts, { "fuel", "move", "stay", "wait" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    local at = cellOf(cell)
    if not at then return nil, "T.smeltAt wants the furnace's cell: { x, y, z }, whole numbers" end
    if type(item) ~= "string" then return nil, "T.smeltAt wants an item name, like minecraft:raw_iron" end
    item = full(item)
    n = n == nil and 1 or n
    if not (isWhole(n) and n >= 0 and n <= STACK) then return nil, "how many to smelt is a whole number from 0 to " .. STACK end
    local result = SMELTS[item]
    if not result then return nil, item .. " does not smelt into anything (T.SMELTS lists what does)" end
    if T.countItem(item) < n then return nil, "short of " .. item .. ": need " .. n .. ", have " .. T.countItem(item) end
    local fuel, fuelCount
    if n > 0 and opts.fuel ~= false then
        fuel, fuelCount = fuelToBurn(item, n, opts.fuel)
        if not fuel then return nil, fuelCount end
    end
    local over, under = { x = at.x, y = at.y + 1, z = at.z }, { x = at.x, y = at.y - 1, z = at.z }
    local below = T.map.get(under.x, under.y, under.z)
    if below and not AIRS[below] then
        return nil, "the furnace at " .. T.posKey(at) .. " has " .. below .. " under it: the results come out only from below, " ..
            "so that cell must be free"
    end
    local move = opts.move or WALK
    local start, heading = T.here(), T.dir
    local checked = false
    -- the steps, each returning nil (nothing went in) or false (something did) and why when it cannot go on; true once
    -- the turtle is under the furnace with it loaded
    local function load()
        if fuel then
            for _, s in ipairs(sideStands(at)) do
                if goTo(s, move) then
                    local isFurnace, found = furnaceThere(s.d)
                    if not isFurnace then return nil, "no furnace at " .. T.posKey(at) .. " (" .. found .. " is there)" end
                    checked = true
                    local took = dropAll(fuel, fuelCount, turtle.drop)
                    if took < fuelCount then return false, "the furnace took only " .. took .. " of the " .. fuelCount .. " " .. fuel end
                    fuel = nil
                    break
                end
            end
        end
        if n > 0 then
            local ok, why = goTo(over, move)
            if not ok then return false, "can't get above the furnace at " .. T.posKey(at) .. ": " .. tostring(why) end
            local isFurnace, found = furnaceThere("down")
            if not isFurnace then return nil, "no furnace at " .. T.posKey(at) .. " (" .. found .. " is there)" end
            checked = true
            local took = dropAll(item, n, turtle.dropDown)
            if took < n then return false, "the furnace took only " .. took .. " of the " .. n .. " " .. item .. " (is something else in it?)" end
        end
        local ok, why = goTo(under, move)
        if not ok then return false, "can't get under the furnace at " .. T.posKey(at) .. " for the results: " .. tostring(why) end
        if not checked then
            local isFurnace, found = furnaceThere("up")
            if not isFurnace then return nil, "no furnace at " .. T.posKey(at) .. " (" .. found .. " is there)" end
        end
        if fuel then                                    -- (no side to reach: the underside takes fuel too)
            local took = dropAll(fuel, fuelCount, turtle.dropUp)
            if took < fuelCount then return false, "the furnace took only " .. took .. " of the " .. fuelCount .. " " .. fuel end
        end
        return true
    end
    local ok, why = load()
    local got, waited, info = 0, 0, nil
    if ok then
        if n == 0 then
            local before = T.countItem(result)
            while turtle.suckUp() do end
            got = T.countItem(result) - before
        elseif opts.wait == false then
            info = { put = n, ready = n * SMELT_TICKS / 20 }
        else
            got, waited = collect(result, n)
        end
    end
    local note = ""
    if not opts.stay then
        local home, homeWhy = goTo(start, move)
        T.face(heading)
        if not home then note = " (and can't get back to " .. T.posKey(start) .. ": " .. tostring(homeWhy) .. ")" end
    end
    if got > 0 then T.markCrafted(result) end
    if not ok then return ok, tostring(why) .. note, got end
    if info then return true, 0, info end
    if got < n then
        return false, "got " .. got .. " of " .. n .. " " .. result .. " in " .. waited .. " seconds (out of fuel, or the furnace " ..
            "was slow): T.smeltAt(cell, item, 0) takes out the rest later" .. note, got
    end
    if note ~= "" then return false, "smelted " .. got .. " but" .. note, got end
    return true, got
end

return T
