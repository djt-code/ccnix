-- sim/lib/mineworld.lua -- rock for mine.lua to tunnel through, as the
-- simulators see it: a world of mixed stone that's rock wherever nothing
-- else is set (and open space behind the start), chests, ore, lava,
-- gravel that falls, water that flows (roughly as Minecraft runs it), a
-- Geo Scanner, and the checks the scenarios make on what's left.
--
--     local Mine = require("mineworld")
--     Mine.setup(Mine.stock(4, 64)); Mine.features(); Mine.remember()
--     Mine.startAt(); Mine.inv, Mine.files = {}, {}
--     FUEL = 1000
--     Mine.run("3", "3", "12")
--
-- The turtle starts at (0,0,0) facing +z with chests above (valuables and
-- supplies) and below (bulk).  State the scenarios read and set: Mine.inv,
-- Mine.files, Mine.P, Mine.moves, Mine.turns, blocks through Mine.get/set.
-- Knobs and counters, as globals: FUEL/LOWEST/DRY, EQ, SCANNER, SCANS,
-- SCAN_TURN (a scanner whose idea of forward is turned), WORLD_COORDS (one
-- that gives world coordinates), WATERY (water flows) and BOX {x0,x1,y0,y1}
-- (the tunnel, for INGRESS: water flowing into it where it's open, past
-- the block just dug), NEED_TOOL (a dig with no pickaxe on fails "No tool
-- to dig with", as CC's does), WASHED (torches water took), PLACED, DIGS, SPLIT,
-- SPILLED, TRAVEL_DIGS (digging on a trip home and back), STOP_AT_DIG (a
-- Ctrl+T after so many digs), POWER_OFF_AT_CRAFT (the computer down at the
-- nth craft, nothing tidied up; Mine.powerOn() after), ONMOVE(ox, oy, oz, nx, ny, nz), ONPRINT(line)
-- (each line the program prints, as it prints it).  Minecarts:
-- Mine.ENTITIES[key] = { item = name, inv = {...} } (a chest minecart has
-- an inv); what they spill lies in Mine.GROUND[key].  BURNT[name]: what
-- refuelling burnt; CRAFTED[name]: what a crafting table made.  Chests
-- face the turtle that placed them and pair up into double chests
-- (Mine.sizeOf); dug, they spill (CHEST_SPILLED); dropped into nothing,
-- items lie on the ground (THROWN).  A modded world: a block's drop
-- (b.drop, b.dropCount), its items' tags (Mine.itemTags[name], told with
-- details) and its blocks of nine (Mine.NINE[item] = { block, back }).

local M = require("mock")
local Mine = M.state()

--------------------------------------------------------------------------
-- World: W[key] = block, false = air; unset = the default rock
--------------------------------------------------------------------------
local W = {}
local k = M.key
local ROCK = { "minecraft:stone", "minecraft:stone", "minecraft:deepslate", "minecraft:andesite",
               "minecraft:diorite", "minecraft:granite", "minecraft:tuff" }
-- MIXED_ROCK: patches of other ground, as the field has it (a cavern of
-- dripstone ran the turtle out of filler): every few blocks along the
-- tunnel a patch of one of these, a few blocks across.
local OTHER = { "minecraft:dripstone_block", "minecraft:calcite", "minecraft:clay", "minecraft:moss_block",
                "minecraft:mud", "minecraft:dirt", "minecraft:gravel" }
local function get(x, y, z)
    local b = W[k(x, y, z)]
    if b ~= nil then return b or nil end
    if z < 1 then return nil end                    -- open space behind the tunnel face
    for _, s in ipairs(STRIP or {}) do              -- strips of a real world, read as they're reached (Mine.strip)
        if x >= s.x0 and x <= s.x1 and y >= s.y0 and y <= s.y1 and z <= s.z1 then
            local i = string.byte(s.bytes, ((z - 1) * s.ny + (y - s.y0)) * s.nx + (x - s.x0) + 1)
            local p = s.blocks[i]
            return p and { name = p.name, level = p.level, waterlogged = p.waterlogged } or nil
        end
    end
    if MIXED_ROCK then
        local px, py, pz = math.floor(x / 3), math.floor(y / 3), math.floor(z / 4)
        local h = (px * 73 + py * 37 + pz * 19) % 11
        if h < #OTHER then return { name = OTHER[h + 1] } end
    end
    return { name = ROCK[(x * 31 + y * 17 + z * 13) % #ROCK + 1] }
end
local function set(x, y, z, b) W[k(x, y, z)] = b or false end
Mine.get, Mine.set = get, set
Mine.print = M.realPrint

function Mine.chest(items) return { name = "minecraft:chest", inv = items or {} } end
function Mine.ore(name) return { name = name } end
local ORE_TAGS = { ["c:ores"] = true }
local DROP = {
    ["minecraft:stone"] = "minecraft:cobblestone", ["minecraft:deepslate"] = "minecraft:cobbled_deepslate",
    ["minecraft:iron_ore"] = "minecraft:raw_iron", ["minecraft:diamond_ore"] = "minecraft:diamond",
    ["minecraft:coal_ore"] = "minecraft:coal", ["minecraft:deepslate_gold_ore"] = "minecraft:raw_gold",
    ["minecraft:emerald_ore"] = "minecraft:emerald", ["modded:tin_vein"] = "modded:raw_tin",
    ["minecraft:wall_torch"] = "minecraft:torch",
    -- what mow.lua cuts: a seed from every tile (in game one in eight), a stick from a dead bush
    ["minecraft:short_grass"] = "minecraft:wheat_seeds", ["minecraft:tall_grass"] = "minecraft:wheat_seeds",
    ["minecraft:fern"] = "minecraft:wheat_seeds", ["minecraft:large_fern"] = "minecraft:wheat_seeds",
    ["minecraft:dead_bush"] = "minecraft:stick",
    -- as the game drops them with a plain pickaxe (counts below)
    ["minecraft:clay"] = "minecraft:clay_ball", ["minecraft:copper_ore"] = "minecraft:raw_copper",
    ["minecraft:lapis_ore"] = "minecraft:lapis_lazuli", ["minecraft:redstone_ore"] = "minecraft:redstone",
}
-- How many a block drops, where it's more than one: clay 4; copper 2-5,
-- lapis 4-9 and redstone 4-5 taken at their middle (the sim has no luck)
local DROP_COUNT = { ["minecraft:clay"] = 4, ["minecraft:copper_ore"] = 3, ["minecraft:lapis_ore"] = 6,
                     ["minecraft:redstone_ore"] = 4 }
DROP["minecraft:gold_ore"] = "minecraft:raw_gold"
-- What a pickaxe digs and gets nothing for: lichen needs shears, a cobweb shears or a sword
local NO_DROP = { ["minecraft:glow_lichen"] = true, ["minecraft:cobweb"] = true, ["minecraft:budding_amethyst"] = true }
local FALLS = { ["minecraft:gravel"] = true, ["minecraft:sand"] = true, ["minecraft:red_sand"] = true,
                ["minecraft:suspicious_sand"] = true, ["minecraft:suspicious_gravel"] = true }
-- A torch block: standing (minecraft:torch) or, hung on a wall, as the
-- game names it then, minecraft:wall_torch.
local TORCH_BLOCK = { ["minecraft:torch"] = true, ["minecraft:wall_torch"] = true }
local function isTorch(b) return type(b) == "table" and TORCH_BLOCK[b.name] == true end
Mine.isTorch = isTorch
local WATER_NAME = "minecraft:water"
local SIZE = 27                -- a chest's slots
Mine.SIZE = SIZE

-- The start (chests above and below), with the top one stocked.
function Mine.setup(stock)
    for key in pairs(W) do W[key] = nil end
    STRIP = nil
    -- a new start of the computer for the map (tl.world): what it kept in
    -- memory and who was listening go, as the disk does with Mine.files = {}
    -- (its folders too)
    Mine.dirs = {}
    turtle._ccnixWorld = nil
    if turtle._ccnixWrap then turtle._ccnixWrap.listeners = {} end
    Mine.ENTITIES, Mine.GROUND, Mine.MOBS, BURNT, CRAFTED = {}, {}, {}, {}, {}
    OBSTRUCTED, HITS = 0, 0
    THROWN, CHEST_SPILLED, SLEPT, ONSLEEP, LAST_SCAN_AT, COOLED = 0, 0, 0, nil, nil, 0
    -- as in the field: a chunk controller on the left, the pickaxe on the
    -- right (a scenario sets EQ after this for anything else)
    EQ = { left = "advancedperipherals:chunk_controller", right = "minecraft:diamond_pickaxe" }
    set(0, 1, 0, Mine.chest(stock))                 -- valuables and supplies
    set(0, -1, 0, Mine.chest())                     -- bulk
end

-- Ore, lava and gravel for the first tunnel (3x3, x 0..2, y 0..2).
function Mine.features()
    local ore = Mine.ore
    -- vein A: iron out of the left wall at y=1, z=4, running to x=-5
    -- (x=-5 is 5 out: beyond the reach of 4, must stay)
    for x = -1, -5, -1 do set(x, 1, 4, ore("minecraft:iron_ore")) end
    set(-2, 2, 4, ore("minecraft:iron_ore"))
    -- vein B: diamond in the ceiling, going up
    set(1, 3, 8, ore("minecraft:diamond_ore")); set(1, 4, 8, ore("minecraft:diamond_ore"))
    -- coal inside the tunnel (middle column, middle row), on its own
    set(1, 1, 6, ore("minecraft:coal_ore"))
    -- gold in the floor, two deep
    set(2, -1, 10, ore("minecraft:deepslate_gold_ore")); set(2, -2, 10, ore("minecraft:deepslate_gold_ore"))
    -- a modded ore known only by its tag, in the far end's face
    set(0, 0, 13, { name = "modded:tin_vein", tags = ORE_TAGS })
    -- lava: a source in the right wall, and one inside the tunnel
    set(3, 0, 3, { name = "minecraft:lava", level = 0 })
    set(1, 2, 9, { name = "minecraft:lava", level = 0 })
    -- gravel in the tunnel with more above the ceiling, which falls in
    for y = 1, 5 do set(2, y, 7, { name = "minecraft:gravel" }) end
end

local ORES = {}                -- where ore was, for checking
local function isOreBlock(b)
    return b and (b.name:find("_ore$") or (b.tags and b.tags["c:ores"])) and true or false
end
Mine.isOreBlock = isOreBlock
-- Real terrain over the box a fixture covers (sim/terrain.py writes them:
-- a box of a Minecraft world in the tunnel's coordinates), after
-- Mine.setup.  Returns how many blocks of water and lava, and of ore, it
-- holds.
function Mine.terrain(path)
    local t = dofile(path)
    local x0, _, y0, _, z0 = table.unpack(t.box)
    local blocks = {}
    for i, entry in pairs(t.palette) do
        local parts = {}
        for part in entry:gmatch("[^:]+") do parts[#parts + 1] = part end
        local b = { name = parts[1] .. ":" .. parts[2] }
        if parts[3] == "w" then b.waterlogged = true
        elseif parts[3] then b.level = tonumber(parts[3]) end
        blocks[i] = b
    end
    local wet, ores = 0, 0
    for iy, rows in ipairs(t.cells) do
        for iz, row in ipairs(rows) do
            for ix = 1, #row do
                local i = t.codes:find(row:sub(ix, ix), 1, true) - 1
                local b = blocks[i]
                local copy = b and { name = b.name, level = b.level, waterlogged = b.waterlogged } or nil
                set(x0 + ix - 1, y0 + iy - 1, z0 + iz - 1, copy)
                if b and (b.name == WATER_NAME or b.name == "minecraft:lava") then wet = wet + 1 end
                if b and isOreBlock(b) then ores = ores + 1 end
            end
        end
    end
    return wet, ores
end

-- A long strip of a real world (a script outside the repo writes it: one byte a block, z outermost, then y, then
-- x, over the box `meta.box` = { x0, x1, y0, y1, 1, z1 }, `meta.palette` naming each byte, 0 air), read as the
-- turtle reaches it rather than set block by block: the cells it changes go into the world as ever.  After
-- Mine.setup, which forgets it.  `more`: another strip of the same world, read where the first ones don't reach (a
-- wide band at the tunnel's height beside a tall narrow one: spurs go out further than shafts).
function Mine.strip(metaPath, binPath, more)
    local meta = dofile(metaPath)
    local f = assert(io.open(binPath, "rb"))
    local bytes = f:read("a")
    f:close()
    local x0, x1, y0, y1, _, z1 = table.unpack(meta.box)
    local blocks = {}
    for i, entry in pairs(meta.palette) do
        local parts = {}
        for part in entry:gmatch("[^:]+") do parts[#parts + 1] = part end
        local b = { name = parts[1] .. ":" .. parts[2] }
        if parts[3] == "w" then b.waterlogged = true
        elseif parts[3] then b.level = tonumber(parts[3]) end
        blocks[i] = b
    end
    local s = { bytes = bytes, blocks = blocks, x0 = x0, x1 = x1, y0 = y0, y1 = y1, z1 = z1,
                nx = x1 - x0 + 1, ny = y1 - y0 + 1 }
    if more and STRIP then STRIP[#STRIP + 1] = s else STRIP = { s } end
end

-- Every chest in the world, once each (a double chest's halves share one): { x, y, z, inv } by where it is.
function Mine.chests()
    local out, seen = {}, {}
    for key, b in pairs(W) do
        if b and b.inv and not seen[b.inv] then
            seen[b.inv] = true
            local x, y, z = key:match("(-?%d+),(-?%d+),(-?%d+)")
            out[#out + 1] = { x = tonumber(x), y = tonumber(y), z = tonumber(z), inv = b.inv }
        end
    end
    table.sort(out, function(a, b) return a.z < b.z or (a.z == b.z and (a.y < b.y or (a.y == b.y and a.x < b.x))) end)
    return out
end

function Mine.remember()
    ORES = {}
    for key, b in pairs(W) do
        if b and isOreBlock(b) then
            local x, y, z = key:match("(-?%d+),(-?%d+),(-?%d+)")
            ORES[#ORES + 1] = { x = tonumber(x), y = tonumber(y), z = tonumber(z) }
        end
    end
end

local function passable(b) return b == nil or b.name == "minecraft:lava" or b.name == WATER_NAME end
local function inspectAt(x, y, z)
    local b = get(x, y, z)
    if not b then return false, "No block to inspect" end
    local tags = {}
    if b.tags then for t in pairs(b.tags) do tags[t] = true end end
    if b.name:find("_ore$") then tags["c:ores"] = true end
    local state = { level = b.level, waterlogged = b.waterlogged }
    if b.inv and b.name == "minecraft:chest" then state.type = b.type or "single" end
    return true, { name = b.name, state = state, tags = tags }
end
Mine.inspectAt = inspectAt

-- Gravel and sand above (x,y,z) fall into it once it's empty.
local function gravity(x, y, z)
    while not get(x, y, z) do
        local above = get(x, y + 1, z)
        if not (above and FALLS[above.name]) then return end
        set(x, y, z, above); set(x, y + 1, z, nil); y = y + 1
    end
end

--------------------------------------------------------------------------
-- Water, as Minecraft runs it: it spreads down first, and sideways only
-- toward the nearest drop within 4 blocks (see spread); a block it
-- spreads to becomes a source if two sources sit beside it on something
-- solid or a source, falling water under water, flowing water beside
-- water that isn't spent; flowing water nothing feeds drains away.
-- It takes time: water reacts to a change next to it 5 ticks on, and each
-- turtle move, turn, dig or place takes 8.  A turtle moving into flowing
-- water pushes it out; one moving into a source is waterlogged and leaves
-- the source behind when it moves on.  Torches the water reaches are
-- washed away.  Only with WATERY set.
--------------------------------------------------------------------------
local P = Mine.P
local function isWater(b) return b and b.name == WATER_NAME end
Mine.isWater = isWater
-- Water a block holds, as a level: 0 for a source (a waterlogged block is
-- one), nil for none.
local function wlevel(b)
    if not b then return nil end
    if b.waterlogged then return 0 end
    if b.name == WATER_NAME then return b.level end
end
local function waterFor(x, y, z)
    local sources, feed = 0, nil
    for _, d in ipairs(M.SIDES4) do
        local lv = wlevel(get(x + d[1], y, z + d[2]))
        if lv then
            if lv == 0 then sources = sources + 1 end
            local l = lv >= 8 and 0 or lv
            if l < 7 then feed = math.min(feed or 99, l + 1) end
        end
    end
    local below = get(x, y - 1, z)
    if sources >= 2 and below and (below.name ~= WATER_NAME or below.level == 0)
            and below.name ~= "minecraft:lava" then
        return { name = WATER_NAME, level = 0 }
    end
    if wlevel(get(x, y + 1, z)) then return { name = WATER_NAME, level = 8 } end
    if feed then return { name = WATER_NAME, level = feed } end
    return nil
end
local pending = {}             -- key -> { due tick, x, y, z }: water blocks due a tick
local clock = 0                -- ticks
local function due(a, b, c, t)
    if not wlevel(get(a, b, c)) then return end
    local key = k(a, b, c)
    local q = pending[key]
    if not q or q[1] > t then pending[key] = { t, a, b, c } end
end
-- Something changed at (x,y,z) now: the water there and next to it ticks
-- 5 ticks on.
local lavaWake                  -- (set below, with the lava)
local function flow(x, y, z)
    due(x, y, z, clock + 5)
    for _, d in ipairs(M.SIDES6) do due(x + d[1], y + d[2], z + d[3], clock + 5) end
    if LAVA_FLOWS and lavaWake then lavaWake(x, y, z) end
end
Mine.flow = flow
-- The open block (not the turtle's) at (a,b,c) gets the water due it.
local function fillAt(a, b, c, t)
    local cur = get(a, b, c)
    local torch = isTorch(cur)
    if c < 1 or (a == P.x and b == P.y and c == P.z) or not (cur == nil or torch) then return end
    local new = waterFor(a, b, c)
    if not new then return end
    if torch then WASHED = (WASHED or 0) + 1 end    -- water washes a torch away
    -- INGRESS: water getting into the tunnel (BOX) where it's open, past
    -- the block just dug (which the turtle moves into, pushing it out)
    if BOX and a >= BOX[1] and a <= BOX[2] and b >= BOX[3] and b <= BOX[4]
            and k(a, b, c) ~= LAST_DUG then
        INGRESS = (INGRESS or 0) + 1
    end
    set(a, b, c, new)
    due(a, b, c, t + 5)
end
-- Where water goes from a block of it, as Minecraft's FlowingFluid.spread
-- has it: down, if the block under it is open (and then nowhere else);
-- otherwise, if it's a source or isn't over falling water, sideways, but
-- only the way (or ways) to the nearest drop within 4 blocks (the slope
-- search), or every way if there's none.  Never up.
local function wateryOpen(x, y, z)              -- water may pass through: open, or flowing water
    if z < 1 or (x == P.x and y == P.y and z == P.z) then return false end
    local b = get(x, y, z)
    return b == nil or isTorch(b) or (isWater(b) and b.level ~= 0)
end
local function opposite(i)
    local d = M.SIDES4[i]
    for j, e in ipairs(M.SIDES4) do if e[1] == -d[1] and e[2] == -d[2] then return j end end
end
-- How far from (x,y,z) the nearest drop is, going through cells open(),
-- up to `reach` blocks (1000: none), not back the way it came.
local function slopeFrom(open, reach, x, y, z, depth, back)
    local best = 1000
    for i, d in ipairs(M.SIDES4) do
        if i ~= back then
            local nx, nz = x + d[1], z + d[2]
            if open(nx, y, nz) then
                if open(nx, y - 1, nz) then return depth end
                if depth < reach then best = math.min(best, slopeFrom(open, reach, nx, y, nz, depth + 1, opposite(i))) end
            end
        end
    end
    return best
end
-- The sides a fluid at (a,b,c) spreads to: those toward the nearest drop.
local function sidesToward(open, reach, a, b, c)
    local dist, best = {}, 1000
    for i, d in ipairs(M.SIDES4) do
        local nx, nz = a + d[1], c + d[2]
        if open(nx, b, nz) then
            dist[i] = open(nx, b - 1, nz) and 0 or slopeFrom(open, reach, nx, b, nz, 1, opposite(i))
            best = math.min(best, dist[i])
        end
    end
    local out = {}
    for i, d in ipairs(M.SIDES4) do
        if dist[i] and dist[i] == best then out[#out + 1] = d end
    end
    return out
end
local function spread(a, b, c, t)
    if wateryOpen(a, b - 1, c) then fillAt(a, b - 1, c, t); return end
    for _, d in ipairs(sidesToward(wateryOpen, 4, a, b, c)) do fillAt(a + d[1], b, c + d[2], t) end
end

--------------------------------------------------------------------------
-- Lava, as the overworld has it (LAVA_FLOWS; it ticks with the water):
-- every 30 ticks it falls if it can, else spreads sideways toward the
-- nearest drop within 2 blocks, 2 levels a block (3 blocks from a source),
-- and makes no new sources.  Touching water it hardens, a source into
-- obsidian and flowing lava into cobblestone; falling onto water it makes
-- stone.  A torch it reaches burns.
--------------------------------------------------------------------------
local LAVA_NAME = "minecraft:lava"
local function llevel(b) if b and b.name == LAVA_NAME then return b.level or 0 end end
local lavaPending = {}
local function lavaDue(a, b, c, t)
    if not llevel(get(a, b, c)) then return end
    local key = k(a, b, c)
    local q = lavaPending[key]
    if not q or q[1] > t then lavaPending[key] = { t, a, b, c } end
end
local function lavaOpen(x, y, z)
    if z < 1 or (x == P.x and y == P.y and z == P.z) then return false end
    local b = get(x, y, z)
    return b == nil or isTorch(b) or (llevel(b) ~= nil and b.level ~= 0)
end
local function lavaFor(x, y, z)
    if llevel(get(x, y + 1, z)) then return { name = LAVA_NAME, level = 8 } end
    local feed
    for _, d in ipairs(M.SIDES4) do
        local lv = llevel(get(x + d[1], y, z + d[2]))
        if lv then
            local l = lv >= 8 and 0 or lv
            if l + 2 <= 6 then feed = math.min(feed or 99, l + 2) end
        end
    end
    return feed and { name = LAVA_NAME, level = feed } or nil
end
local function hardens(a, b, c)
    local lv = llevel(get(a, b, c))
    if not lv then return false end
    for _, d in ipairs(M.SIDES6) do
        if d[2] ~= -1 and isWater(get(a + d[1], b + d[2], c + d[3])) then
            set(a, b, c, { name = lv == 0 and "minecraft:obsidian" or "minecraft:cobblestone" })
            return true
        end
    end
    return false
end
local function lavaFill(a, b, c, t)
    local cur = get(a, b, c)
    if c < 1 or (a == P.x and b == P.y and c == P.z) or not (cur == nil or isTorch(cur)) then return end
    local new = lavaFor(a, b, c)
    if not new then return end
    if isTorch(cur) then BURNT_TORCHES = (BURNT_TORCHES or 0) + 1 end
    if BOX and a >= BOX[1] and a <= BOX[2] and b >= BOX[3] and b <= BOX[4] and k(a, b, c) ~= LAST_DUG then
        LAVA_IN = (LAVA_IN or 0) + 1
    end
    set(a, b, c, new)
    lavaDue(a, b, c, t + 30)
end
local function lavaSpread(a, b, c, t)
    if isWater(get(a, b - 1, c)) then set(a, b - 1, c, { name = "minecraft:stone" }); return end
    if lavaOpen(a, b - 1, c) then lavaFill(a, b - 1, c, t); return end
    for _, d in ipairs(sidesToward(lavaOpen, 2, a, b, c)) do lavaFill(a + d[1], b, c + d[2], t) end
end
local function lavaTicks()
    for _ = 1, 100000 do
        local first
        for key, q in pairs(lavaPending) do
            if q[1] <= clock and (not first or q[1] < first[1] or (q[1] == first[1] and key < first[5])) then
                first = q
                q[5] = key
            end
        end
        if not first then return end
        local t, a, b, c = first[1], first[2], first[3], first[4]
        lavaPending[k(a, b, c)] = nil
        local cur = get(a, b, c)
        if llevel(cur) and not (a == P.x and b == P.y and c == P.z) and not hardens(a, b, c) then
            if cur.level ~= 0 then
                local new = lavaFor(a, b, c)
                if (new and new.level) ~= cur.level then
                    set(a, b, c, new)
                    for _, d in ipairs(M.SIDES6) do lavaDue(a + d[1], b + d[2], c + d[3], t + 30) end
                end
            end
            if llevel(get(a, b, c)) then lavaSpread(a, b, c, t) end
        end
    end
end

-- Let `ticks` pass (a turtle action's 8 by default).  A water block that
-- ticks drains if nothing feeds it (or changes level), and spreads into
-- the open blocks next to it, which tick 5 ticks later.
lavaWake = function(x, y, z)
    lavaDue(x, y, z, clock + 30)
    for _, d in ipairs(M.SIDES6) do lavaDue(x + d[1], y + d[2], z + d[3], clock + 30) end
end
local function waterStep(ticks)
    clock = clock + (ticks or 8)
    if LAVA_FLOWS then lavaTicks() end
    for _ = 1, 100000 do
        local first
        for key, q in pairs(pending) do      -- the earliest; ties by place, so runs repeat
            if q[1] <= clock and (not first or q[1] < first[1] or (q[1] == first[1] and key < first[5])) then
                first = q
                q[5] = key
            end
        end
        if not first then return end
        local t, a, b, c = first[1], first[2], first[3], first[4]
        pending[k(a, b, c)] = nil
        local cur = get(a, b, c)
        if wlevel(cur) and not (a == P.x and b == P.y and c == P.z) then
            if wlevel(cur) ~= 0 then
                local new = waterFor(a, b, c)
                if (new and new.level) ~= cur.level then
                    set(a, b, c, new)
                    for _, d in ipairs(M.SIDES6) do due(a + d[1], b + d[2], c + d[3], t + 5) end
                end
            end
            if wlevel(get(a, b, c)) then spread(a, b, c, t) end
        end
    end
end
-- Let the water settle (at the end of a run).
function Mine.settleWater()
    for _ = 1, 2000 do
        if next(pending) == nil and (not LAVA_FLOWS or next(lavaPending) == nil) then return end
        waterStep(5)
    end
end

--------------------------------------------------------------------------
-- The turtle
--------------------------------------------------------------------------
local function chestAt(x, y, z)
    local b = get(x, y, z)
    return b and b.inv
end
Mine.chestAt = chestAt

-- Chests as the game has them.  One a turtle places faces the turtle (the
-- way it faces, turned round; placing up or down keeps its yaw), and joins
-- a single chest beside it, left or right of that facing, that faces the
-- same way: a double chest, 54 slots (CC's turtle player never sneaks).
-- The two halves share one inv, SIZES[inv] = 54.  Each half keeps its own
-- 27 slots (half 1: 1-27, half 2: 28-54): dug, a chest spills its own onto
-- the ground (CHEST_SPILLED counts them) and the turtle gets the chest.
local SIZES = setmetatable({}, { __mode = "k" })
-- (CHEST_SLOTS: every chest that big, so none fills: a run that leaves full chests in place and carries on; or a
-- function(inv) giving the size of each, nil for its usual size)
local function sizeOf(c)
    local n = CHEST_SLOTS
    if type(n) == "function" then n = n(c) end
    return n or SIZES[c] or SIZE
end
Mine.sizeOf = sizeOf
-- A chest of 54 slots, as a double chest a player put there (at the start, say).
function Mine.bigChest(items)
    local b = Mine.chest(items)
    SIZES[b.inv] = 2 * SIZE
    return b
end

-- Which half comes first is the game's rule (ChestBlock, DoubleBlockCombiner): a chest placed with its partner
-- clockwise of its facing (a turtle's right turn, d + 1) is the "left" one, the partner "right"; the "right" half's
-- slots are 1-27.  A single chest that becomes the second half has its stacks in 28-54 from then on.
local function placeChestBlock(x, y, z)
    local f = (P.d + 2) % 4
    local c = { name = "minecraft:chest", inv = {}, facing = f }
    for i, side in ipairs({ (f + 1) % 4, (f + 3) % 4 }) do
        local px, pz = x + M.DX[side], z + M.DZ[side]
        local b = get(px, y, pz)
        if b and b.name == "minecraft:chest" and b.inv and b.facing == f and not b.pair then
            c.inv, c.pair, b.pair = b.inv, { px, y, pz }, { x, y, z }
            if i == 1 then
                c.half, c.type, b.half, b.type = 2, "left", 1, "right"
            else
                c.half, c.type, b.half, b.type = 1, "right", 2, "left"
                for s = SIZE, 1, -1 do b.inv[s + SIZE], b.inv[s] = b.inv[s], nil end
            end
            SIZES[b.inv] = 2 * SIZE
            break
        end
    end
    set(x, y, z, c)
end

local function digChest(x, y, z, b)
    local c = b.inv
    local lo = b.half == 2 and SIZE + 1 or 1
    local key = k(x, y, z)
    for s = lo, lo + SIZE - 1 do
        if c[s] then
            Mine.GROUND[key] = Mine.GROUND[key] or {}
            table.insert(Mine.GROUND[key], c[s])
            CHEST_SPILLED = (CHEST_SPILLED or 0) + c[s].count
            c[s] = nil
        end
    end
    if b.pair then
        local other = get(b.pair[1], b.pair[2], b.pair[3])
        if b.half == 1 then                  -- the other half's slots are its own now
            for s = 1, SIZE do c[s], c[s + SIZE] = c[s + SIZE], nil end
        end
        other.half, other.pair, other.type = nil, nil, nil
        SIZES[c] = nil
    end
    set(x, y, z, nil)
    LAST_DUG = key
    DIGS = (DIGS or 0) + 1
    M.addItem(Mine, "minecraft:chest", 1)
    return true
end

local function dig(x, y, z)
    if STOP_AT_DIG and (DIGS or 0) >= STOP_AT_DIG then    -- as if Ctrl+T
        STOP_AT_DIG = nil
        STOPPED_HERE = true
        error("Terminated", 0)
    end
    if NEED_TOOL and not ((EQ.left or ""):find("pickaxe", 1, true) or (EQ.right or ""):find("pickaxe", 1, true)) then
        return false, "No tool to dig with"
    end
    local b = get(x, y, z)
    if b and b.inv and not passable(b) then return digChest(x, y, z, b) end
    if not b or passable(b) or b.inv or b.name == "minecraft:bedrock" then return false end
    set(x, y, z, b.waterlogged and { name = WATER_NAME, level = 0 } or nil)
    if isTorch(b) then TORCHES_DUG = (TORCHES_DUG or 0) + 1 end
    -- a torch hanging on this block, or standing on it, drops off (onto
    -- the ground: the turtle doesn't get it)
    for _, d in ipairs(M.SIDES6) do
        local t = get(x + d[1], y + d[2], z + d[3])
        if isTorch(t) and t.on == k(x, y, z) then
            set(x + d[1], y + d[2], z + d[3], nil)
            TORCHES_DROPPED = (TORCHES_DROPPED or 0) + 1
        end
    end
    LAST_DUG = k(x, y, z)
    if TRAVELLING then TRAVEL_DIGS = (TRAVEL_DIGS or 0) + 1 end
    DIGS = (DIGS or 0) + 1
    if not NO_DROP[b.name] then
        -- (a deepslate ore drops what its stone one does)
        local as = DROP[b.name] and b.name or b.name:gsub("^minecraft:deepslate_(.+_ore)$", "minecraft:%1")
        local item, count = b.drop or DROP[as] or b.name, b.dropCount or DROP_COUNT[as] or 1   -- (b.drop: a modded ore's)
        M.addItem(Mine, item, count)
        if DUG then DUG[item] = (DUG[item] or 0) + count end
    end
    gravity(x, y, z)
    if WATERY or LAVA_FLOWS then flow(x, y, z); waterStep() end
    return true
end

local function solid(b) return b and not passable(b) and not isTorch(b) end
-- What a torch can stand on or hang on: solid, and not a chest (its top
-- and sides aren't full faces).
local function holdsTorch(b) return solid(b) and not b.inv end
-- A torch needs something under it or, in front, the block beyond to
-- hang on.  Ore drops, fuel and gems aren't blocks.
local function place(x, y, z, dir)
    local it = Mine.inv[Mine.sel]
    if not it then return false end
    if Mine.ENTITIES[k(x, y, z)] then return true end   -- as in game: right-clicks the minecart
    if it.name == "minecraft:bucket" then           -- an empty bucket takes up a source
        local b = get(x, y, z)
        if not (b and b.name == "minecraft:lava" and b.level == 0) then return false end
        set(x, y, z, nil)
        M.useSel(Mine)
        M.addItem(Mine, "minecraft:lava_bucket", 1)
        return true
    end
    if not passable(get(x, y, z)) then return false end
    local on, hangsOn                      -- what a torch hangs on or stands on; hung on a wall
    if it.name == "minecraft:torch" then
        if isWater(get(x, y, z)) then return false end           -- (a torch won't go in water)
        local bx, bz = x + M.DX[P.d], z + M.DZ[P.d]
        local hangs = dir == "front" and holdsTorch(get(bx, y, bz))
        hangsOn = hangs
        if hangs then on = k(bx, y, bz)
        elseif holdsTorch(get(x, y - 1, z)) then on = k(x, y - 1, z)
        else return false end
    end
    if it.name:find("raw_") or M.FUEL_VALUE[it.name] or it.name == "minecraft:diamond"
        or it.name == "minecraft:emerald" then return false end
    if it.name == "minecraft:chest" then placeChestBlock(x, y, z)
    elseif it.name == "minecraft:torch" and hangsOn then set(x, y, z, { name = "minecraft:wall_torch", on = on })
    else set(x, y, z, { name = it.name, on = on }) end
    M.useSel(Mine)
    PLACED = (PLACED or 0) + 1
    if WATERY or LAVA_FLOWS then flow(x, y, z); waterStep() end
    return true
end

local function drop(x, y, z, _, n)
    local c = chestAt(x, y, z)
    local e = Mine.ENTITIES[k(x, y, z)]
    if not c and e and e.inv then c = e.inv end     -- a turtle drops into a chest minecart too
    if not c then
        -- nothing to drop into: thrown out as an item, as in game (onto
        -- the turtle's own cell when a block is in the way); THROWN counts
        local it = Mine.inv[Mine.sel]
        if not it then return false end
        local m = math.min(n or it.count, it.count)
        local key = passable(get(x, y, z)) and k(x, y, z) or k(P.x, P.y, P.z)
        Mine.GROUND[key] = Mine.GROUND[key] or {}
        table.insert(Mine.GROUND[key], { name = it.name, count = m })
        THROWN = (THROWN or 0) + m
        M.useSel(Mine, m)
        return true
    end
    return M.dropInto(Mine, c, sizeOf(c), n)
end

local function suck(x, y, z, _, n)
    local c = chestAt(x, y, z)
    local e = Mine.ENTITIES[k(x, y, z)]
    if not c and e and e.inv then c = e.inv end
    if c then return M.suckFrom(Mine, c, sizeOf(c), n) end
    local items = Mine.GROUND[k(x, y, z)]          -- items lying there: one stack
    if not (items and items[1]) then return false end
    local it = table.remove(items, 1)
    M.addItem(Mine, it.name, it.count)
    return true
end

-- Hitting a minecart breaks it: the turtle gets the minecart, and what
-- was in it falls on the ground.
local function attack(x, y, z)
    local key = k(x, y, z)
    local mob = Mine.MOBS and Mine.MOBS[key]
    if mob then                                    -- a mob or player hit: one that can be, goes in so many
        HITS = (HITS or 0) + 1
        mob.hit = (mob.hit or 0) + 1
        if mob.hits then
            mob.hits = mob.hits - 1
            if mob.hits <= 0 then Mine.MOBS[key] = nil end
        end
        return true
    end
    local e = Mine.ENTITIES[key]
    if not e then return false end
    Mine.ENTITIES[key] = nil
    M.addItem(Mine, e.item, 1)
    Mine.GROUND[key] = Mine.GROUND[key] or {}
    for _, it in pairs(e.inv or {}) do table.insert(Mine.GROUND[key], it) end
    return true
end

-- A crafting table equipped: the 3x3 at one of the four corners of the
-- inventory, every other slot empty, as CC:Tweaked has it.  The recipes
-- mine.lua uses: a log -> 4 planks; planks over planks -> 4 sticks; coal
-- over a stick -> 4 torches; 8 planks round an empty middle -> a chest;
-- nine of an ore's drop -> its block, and the block -> the nine.
local function isPlanksItem(n) return n:find("_planks$") ~= nil end
-- Blocks of nine (what mine.pack crafts): nine of the item fill the grid for a block, a block alone gives the nine.
local NINE_BLOCK = {
    ["minecraft:coal"] = "minecraft:coal_block", ["minecraft:raw_copper"] = "minecraft:raw_copper_block",
    ["minecraft:raw_iron"] = "minecraft:raw_iron_block", ["minecraft:raw_gold"] = "minecraft:raw_gold_block",
    ["minecraft:redstone"] = "minecraft:redstone_block", ["minecraft:lapis_lazuli"] = "minecraft:lapis_block",
    ["minecraft:diamond"] = "minecraft:diamond_block", ["minecraft:emerald"] = "minecraft:emerald_block",
}
-- POWER_OFF_AT_CRAFT: the computer goes down at this craft (the nth from now), before it is made, with no time to
-- tidy up, as a chunk unloading or the server stopping does it (a Ctrl+T lets the program put things back: see
-- STOP_AT_DIG).  From then on every call of the turtle and of a peripheral fails, so what the program does as the
-- error passes changes nothing: the world stays as it was at that instant.  Mine.powerOn() brings it back, for
-- the next run.
local live
local function powerOff()
    live = { turtle = {}, peripheral = {} }
    local function down() error("Terminated", 0) end
    for api, kept in pairs({ [turtle] = live.turtle, [peripheral] = live.peripheral }) do
        for name, f in pairs(api) do
            if type(f) == "function" then kept[name], api[name] = f, down end
        end
    end
    STOPPED_HERE = true
    error("Terminated", 0)
end
function Mine.powerOn()
    if not live then return end
    for name, f in pairs(live.turtle) do turtle[name] = f end
    for name, f in pairs(live.peripheral) do peripheral[name] = f end
    live = nil
end
local function craft(limit)
    if live then error("Terminated", 0) end          -- (a crafting table wrapped before the power went)
    if POWER_OFF_AT_CRAFT then
        POWER_OFF_AT_CRAFT = POWER_OFF_AT_CRAFT - 1
        if POWER_OFF_AT_CRAFT <= 0 then
            POWER_OFF_AT_CRAFT = nil
            powerOff()
        end
    end
    local inv = Mine.inv
    local cells
    for r0 = 0, 1 do for c0 = 0, 1 do
        if not cells then
            local ok, got = true, {}
            for s = 1, 16 do
                local r, c = math.floor((s - 1) / 4), (s - 1) % 4
                local inside = r >= r0 and r < r0 + 3 and c >= c0 and c < c0 + 3
                if inv[s] and not inside then ok = false end
                if inv[s] and inside then got[#got + 1] = { s = s, r = r, c = c, name = inv[s].name } end
            end
            if ok and #got > 0 then cells = got end
        end
    end end
    if not cells then return false, "No matching recipes" end
    local r1, c1, r2, c2 = 9, 9, -1, -1
    for _, cl in ipairs(cells) do
        r1, c1, r2, c2 = math.min(r1, cl.r), math.min(c1, cl.c), math.max(r2, cl.r), math.max(c2, cl.c)
    end
    local function name(r, c)
        for _, cl in ipairs(cells) do if cl.r == r1 + r and cl.c == c1 + c then return cl.name end end
    end
    local out, per
    if #cells == 1 and (cells[1].name:find("_log$") or cells[1].name:find("_wood$")) then
        out, per = cells[1].name:gsub("_log$", "_planks"):gsub("_wood$", "_planks"), 4
    elseif #cells == 2 and c1 == c2 and r2 == r1 + 1 then
        local top, bottom = name(0, 0), name(1, 0)
        if isPlanksItem(top) and isPlanksItem(bottom) then out, per = "minecraft:stick", 4
        elseif (top == "minecraft:coal" or top == "minecraft:charcoal") and bottom == "minecraft:stick" then
            out, per = "minecraft:torch", 4
        end
    elseif #cells == 8 and r2 - r1 == 2 and c2 - c1 == 2 and not name(1, 1) then
        local all = true
        for _, cl in ipairs(cells) do if not isPlanksItem(cl.name) then all = false end end
        if all then out, per = "minecraft:chest", 1 end
    end
    -- a block of nine, each way.  Mine.NINE: a world's own (modded), item = { block, back = false when the block
    -- doesn't craft back into the nine }
    local nine, nineItem = {}, {}
    for item, block in pairs(NINE_BLOCK) do nine[item], nineItem[block] = block, item end
    for item, e in pairs(Mine.NINE or {}) do
        nine[item] = e.block
        if e.back ~= false then nineItem[e.block] = item end
    end
    if not out and #cells == 9 and r2 - r1 == 2 and c2 - c1 == 2 then
        local all = true
        for _, cl in ipairs(cells) do if cl.name ~= cells[1].name then all = false end end
        if all and nine[cells[1].name] then out, per = nine[cells[1].name], 1 end
    elseif not out and #cells == 1 and nineItem[cells[1].name] then
        out, per = nineItem[cells[1].name], 9
    end
    if not out then return false, "No matching recipes" end
    local steps = math.min(limit or 64, 64)
    for _, cl in ipairs(cells) do steps = math.min(steps, inv[cl.s].count) end
    for _, cl in ipairs(cells) do
        inv[cl.s].count = inv[cl.s].count - steps
        if inv[cl.s].count == 0 then inv[cl.s] = nil end
    end
    M.addItem(Mine, out, steps * per)
    CRAFTED[out] = (CRAFTED[out] or 0) + steps * per
    return true
end
Mine.TABLE = "minecraft:crafting_table"

local function moved(ox, oy, oz)
    -- REBOOT_AFTER: the computer goes down right after this many moves, the
    -- move made but not yet saved (a chunk unload can't be held back as a
    -- Ctrl+T is, see T.run): the saved position is a block behind
    if REBOOT_AFTER then
        REBOOT_AFTER = REBOOT_AFTER - 1
        if REBOOT_AFTER <= 0 then
            REBOOT_AFTER = nil
            STOPPED_HERE = true
            error("Terminated", 0)
        end
    end
    if WATERY or LAVA_FLOWS then
        local b = get(P.x, P.y, P.z)
        if isWater(b) and b.level ~= 0 then set(P.x, P.y, P.z, nil) end   -- pushed out
        flow(ox, oy, oz)
        waterStep()
    end
    if TRAVELLING then                  -- a trip ends back where it started
        if P.x ~= BACK[1] or P.y ~= BACK[2] or P.z ~= BACK[3] then LEFT_SPOT = true
        elseif LEFT_SPOT then TRAVELLING = false end
    end
end

-- What burns, as in game: coal and the rest, and wood (logs, planks,
-- sticks, chests, crafting tables: a furnace takes them all), which
-- mine.lua must never burn.  BURNT counts what was.
BURNS = setmetatable({}, { __index = function(_, name)
    if M.FUEL_VALUE[name] then return M.FUEL_VALUE[name] end
    if name:find("_log$") or name:find("_planks$") or name == "minecraft:chest"
        or name == "minecraft:crafting_table" then return 15 end
    if name == "minecraft:stick" then return 5 end
end })
local fuelApi = M.fuelApi
function M.fuelApi(S, values)
    local api = fuelApi(S, values)
    local refuel = api.refuel
    api.refuel = function(n)
        local it = S.inv[S.sel]
        local name, before = it and it.name, it and it.count or 0
        local ok = refuel(n)
        local now = S.inv[S.sel]
        local used = before - ((now and now.name == name) and now.count or 0)
        if ok and name and used > 0 then BURNT[name] = (BURNT[name] or 0) + used end
        return ok
    end
    return api
end

-- Upgrades on each side; equipping swaps the selected slot with one.
EQ = { right = "minecraft:diamond_pickaxe" }
SCANNER = "advancedperipherals:geo_scanner"
SCAN_TURN = 0
SCANS = 0

turtle = M.merge(
    M.movementApi(Mine, passable, {
        onMove = function(...) if ONMOVE then ONMOVE(...) end end,
        -- a minecart (Mine.ENTITIES) or a mob or player (Mine.MOBS[key] =
        -- { stay = seconds a player stays in the way, from the first
        -- bump; hits = hits a mob takes; hit: hits it got }) in the way
        blocked = function(x, y, z)
            local key = k(x, y, z)
            if Mine.ENTITIES[key] then OBSTRUCTED = (OBSTRUCTED or 0) + 1; return true end
            local mob = Mine.MOBS and Mine.MOBS[key]
            if not mob then return false end
            if mob.stay then
                mob.from = mob.from or (SLEPT or 0)
                if (SLEPT or 0) - mob.from >= mob.stay then         -- (it has stepped aside)
                    Mine.MOBS[key] = nil
                    return false
                end
            end
            OBSTRUCTED = (OBSTRUCTED or 0) + 1
            return true
        end,
        moved = moved,
        turned = function() if WATERY or LAVA_FLOWS then waterStep() end end,
    }),
    M.lookingApi(Mine, inspectAt, function(b) return not passable(b) end),
    M.actingApi(Mine, "dig", dig),
    M.actingApi(Mine, "place", place),
    M.actingApi(Mine, "drop", drop),
    M.actingApi(Mine, "suck", suck),
    M.actingApi(Mine, "attack", attack),
    M.inventoryApi(Mine),
    -- (as in game, a freshly equipped scanner may not show up as a
    -- peripheral at once: here not until it's been asked for once)
    M.equipmentApi(Mine, function(side) if EQ[side] == SCANNER then ATTACHING = side end end),
    M.fuelApi(Mine, BURNS)
)

--------------------------------------------------------------------------
-- The Geo Scanner: every block that isn't air within the radius (the
-- turtle itself included), at offsets along the WORLD's axes.  The sim's
-- world is turned so the tunnel's +z runs east: world x = the tunnel's z,
-- world z = its x.
--------------------------------------------------------------------------
local function geoScanner()
    return {
        scanBlocks = function(r)                -- `scan` in AP's docs; this on the user's server
            -- SCAN_COOLDOWN: seconds before it scans again (time passes in
            -- the sim only by sleeping); sooner, it says so and scans nothing
            if SCAN_COOLDOWN and LAST_SCAN_AT and (SLEPT or 0) - LAST_SCAN_AT < SCAN_COOLDOWN then
                COOLED = (COOLED or 0) + 1
                return nil, "scanBlocks is on cooldown"
            end
            LAST_SCAN_AT = SLEPT or 0
            SCANS = SCANS + 1
            if SCAN_AT then SCAN_AT[#SCAN_AT + 1] = P.x .. "," .. P.y .. "," .. P.z end   -- (where from, if asked)
            local out = {}
            for tx = -r, r do for ty = -r, r do for tz = -r, r do
                local b = (tx == 0 and ty == 0 and tz == 0) and { name = "computercraft:turtle_normal" }
                    or get(P.x + tx, P.y + ty, P.z + tz)
                if b then
                    local tags = {}
                    if b.tags then for t in pairs(b.tags) do tags[#tags + 1] = t end end
                    if b.name:find("_ore$") then tags[#tags + 1] = "c:ores" end
                    -- as AP 0.8.2a gives them: offsets along the world's axes, as
                    -- decimals, and right/up/forward from the turtle's real facing;
                    -- the variant gives world coordinates and no r/u/f
                    if WORLD_COORDS then
                        out[#out + 1] = { x = tz + 1000, y = ty + 1000, z = tx + 1000, name = b.name, tags = tags }
                    else
                        local f, rt = (P.d + SCAN_TURN) % 4, (P.d + SCAN_TURN + 1) % 4
                        -- (no block state: AP's scan gives none, ADR-0012)
                        out[#out + 1] = { x = tz + 0.0, y = ty + 0.0, z = tx + 0.0, name = b.name, tags = tags,
                            -- SCAN_TURN: a scanner whose idea of forward is turned
                            f = tx * M.DX[f] + tz * M.DZ[f] + 0.0, u = ty + 0.0,
                            r = tx * M.DX[rt] + tz * M.DZ[rt] + 0.0 }
                    end
                end
            end end end
            return out
        end,
        cost = function() return 0 end,
    }
end

peripheral = {
    wrap = function(side)
        if side == "left" or side == "right" then
            if ATTACHING == side then ATTACHING = nil; return nil end
            if EQ[side] == Mine.TABLE then return { craft = craft } end
            return EQ[side] == SCANNER and geoScanner() or nil
        end
        local c
        if side == "front" then c = chestAt(M.front(Mine))
        elseif side == "top" then c = chestAt(M.above(Mine))
        elseif side == "bottom" then c = chestAt(M.below(Mine)) end
        if not c then return nil end
        return M.containerPeripheral(c, sizeOf(c), side)
    end,
    getName = function(p) return p._name end,
    getType = function(side)
        if not (side == "left" or side == "right") then return nil end
        if EQ[side] == Mine.TABLE then return "workbench" end
        return EQ[side] == SCANNER and "geo_scanner" or nil
    end,
}
-- methods by name, as CC has them: through wrap, as the scanner shows up
peripheral.getMethods = function(side)
    local p = peripheral.wrap(side)
    if not p then return nil end
    local m = {}
    for name, f in pairs(p) do if type(f) == "function" then m[#m + 1] = name end end
    return m
end
-- the sides with something on them: an upgrade with a peripheral, a chest
peripheral.getNames = function()
    local out = {}
    for _, side in ipairs({ "bottom", "front", "left", "right", "top" }) do
        if peripheral.getType(side) or ((side == "front" or side == "top" or side == "bottom") and peripheral.wrap(side)) then
            out[#out + 1] = side
        end
    end
    return out
end
peripheral.call = function(side, name, ...)
    local p = peripheral.wrap(side)
    if not (p and p[name]) then error("No such method " .. name, 0) end
    return p[name](...)
end

fs = M.fsApi(Mine)
textutils = textutils or M.textutilsApi()   -- (lib/fileio, under turtlelib, reads JSON with it)
shell = M.shellApi("mine.lua")
-- Time doesn't pass, but a wait does: SLEPT adds up the seconds, ONSLEEP(n)
-- runs at each (a scenario restocking the start while mine waits), and a
-- wait of over a day stops the run as Ctrl+T would (a wait that never ends).
sleep = function(n)
    if (n or 0) == 0 then return end              -- (a yield, as turtlelib's breathe(): no wait)
    SLEPT = (SLEPT or 0) + (n or 0)
    if ONSLEEP then ONSLEEP(n) end
    if SLEPT > 86400 then error("Terminated", 0) end
end
os.startTimer = function() return 1 end
os.getComputerID = function() return 7 end
os.getComputerLabel = function() return nil end
-- (an event it queued itself comes straight back: mine's breathe(), a yield that doesn't wait)
local queued = {}
os.queueEvent = function(name) queued[#queued + 1] = name end
os.pullEvent = function(filter)
    local name = table.remove(queued, 1)
    if name and (filter == nil or name == filter) then
        BREATHS = (BREATHS or 0) + 1
        return name
    end
    error("waited for an event: the turtle should never wait here")
end

-- what watchsim.lua draws: the world and the turtle, and the slices of a
-- mine to show (x and y take in the tunnels and their veins; z runs along
-- them, the view following the turtle)
SIM_WORLD = { W = { get = get }, P = P, moves = function() return Mine.moves end,
              view = { x = { -5, 7 }, y = { -5, 7 }, z = { -1, 70 } } }

-- The program's output; a trip home ("... at (x,y,z): back to home") is
-- noted, to count what's dug on it (TRAVEL_DIGS)
M.capturePrint(Mine, function(line)
    if ONPRINT then ONPRINT(line) end
    if line:find("for the supplies.", 1, true) and not SUPPLIES_FROM then SUPPLIES_FROM = Mine.moves end
    local bx, by, bz = line:match("at %((-?%d+),(-?%d+),(-?%d+)%): back to home")
    if bx then TRAVELLING, LEFT_SPOT, BACK = true, false, { tonumber(bx), tonumber(by), tonumber(bz) } end
end)

--------------------------------------------------------------------------
-- Running and checking
--------------------------------------------------------------------------
Mine.check = M.check
function Mine.logHas(pat) return M.logHas(Mine, pat) end
-- The moves of the run before it went for the supplies at the end (a
-- finished tunnel's last home's supplies come back to the start).
function Mine.workMoves() return SUPPLIES_FROM or Mine.moves end

function Mine.contents(c) return M.contents(c, c and sizeOf(c) or SIZE) end

-- Run mine.lua with these arguments (see mock.runner): the water settles
-- afterwards; the "Segment ..." lines are left out of the report.
function Mine.runner(proj)
    local stoppedHere
    local inner
    return M.runner(Mine, proj .. "/turtle/mine.lua", {
        before = function()
            SPLIT, DIGS, SUPPLIES_FROM = 0, 0, nil
            -- MINE_DEFAULTS: a sim's own defaults for settings, where the scenario's settings (if any) give the
            -- program's default (sims written before ADR-0029 keep a bulk chest at every home: mine.bulkEvery = 1)
            inner = settings
            if MINE_DEFAULTS then
                local defs = {}
                settings = {
                    define = function(n, o) defs[n] = o.default; if inner then inner.define(n, o) end end,
                    get = function(n)
                        local v
                        if inner then v = inner.get(n) else v = defs[n] end
                        if v == defs[n] and MINE_DEFAULTS[n] ~= nil then return MINE_DEFAULTS[n] end
                        return v
                    end,
                    set = function(...) if inner then inner.set(...) end end,
                    save = function() if inner then inner.save() end end,
                }
            end
        end,
        after = function()
            settings = inner
            if WATERY or LAVA_FLOWS then Mine.settleWater() end
            stoppedHere, STOPPED_HERE = STOPPED_HERE, nil
        end,
        stats = function()
            return "moves: " .. Mine.moves .. ", turns: " .. Mine.turns .. ", digs: " .. DIGS .. ", split stacks: " .. SPLIT
        end,
        keep = function(l) return not l:find("^Segment ") end,
        stopped = function(err)
            if stoppedHere and err == "Terminated" then return "(stopped, as if by Ctrl+T)" end
        end,
    })
end

local BULKY = { cobblestone = true, cobbled_deepslate = true, andesite = true, diorite = true,
                granite = true, tuff = true, gravel = true }
local SUPPLY = { chest = true, coal = true, torch = true, crafting_table = true, oak_log = true,
                 oak_planks = true, stick = true }

function Mine.startAt() P.x, P.y, P.z, P.d = 0, 0, 0, 0 end
function Mine.atStart() return P.x == 0 and P.y == 0 and P.z == 0 and P.d == 0 end

-- Supplies for the start chest: so many chests and coal, and torches.
function Mine.stock(chests, coal, torches)
    local t = {}
    if torches then t[#t + 1] = { name = "minecraft:torch", count = torches } end
    for _ = 1, math.floor(chests / 64) do t[#t + 1] = { name = "minecraft:chest", count = 64 } end
    if chests % 64 > 0 then t[#t + 1] = { name = "minecraft:chest", count = chests % 64 } end
    while coal > 0 do t[#t + 1] = { name = "minecraft:coal", count = math.min(64, coal) }; coal = coal - 64 end
    return t
end

function Mine.jobState() return (Mine.files["mine.job"] or ""):match("(%a+)$") end

-- How many blocks are left in the tunnel x0..x1, y0..y1, z1..z2.
function Mine.leftIn(x0, x1, y0, y1, z1, z2)
    local n = 0
    for x = x0, x1 do for y = y0, y1 do for z = z1, z2 do
        if get(x, y, z) then n = n + 1 end
    end end end
    return n
end

-- Holes in the floor y = fy under x0..x1, z1..z2: blocks a player can't
-- stand on (air, fluid).
local function floorHoles(x0, x1, fy, z1, z2)
    local holes = {}
    for x = x0, x1 do for z = z1, z2 do
        local b = get(x, fy, z)
        if not b or passable(b) then holes[#holes + 1] = k(x, fy, z) end
    end end
    return holes
end
function Mine.checkFloor(x0, x1, fy, z1, z2)
    local holes = floorHoles(x0, x1, fy, z1, z2)
    M.check("floor solid all along", #holes == 0, #holes .. " holes" .. (#holes > 0 and (": " .. table.concat(holes, " ", 1, math.min(#holes, 6))) or ""))
end

-- Block light on the tunnel's floor-level blocks x0..x1, y = fy + 1,
-- z1..z2: flood from every torch through open space (14 at the torch, one
-- less each block).  Mobs spawn at 0; the darkest is reported.
function Mine.checkLight(x0, x1, fy, z1, z2)
    local light, queue, head = {}, {}, 1
    for key, b in pairs(W) do
        if isTorch(b) then
            light[key] = 14
            local x, y, z = key:match("(-?%d+),(-?%d+),(-?%d+)")
            queue[#queue + 1] = { tonumber(x), tonumber(y), tonumber(z) }
        end
    end
    while queue[head] do
        local c = queue[head]; head = head + 1
        local l = light[k(c[1], c[2], c[3])]
        if l > 1 then
            for _, d in ipairs(M.SIDES6) do
                local x, y, z = c[1] + d[1], c[2] + d[2], c[3] + d[3]
                local key = k(x, y, z)
                if not get(x, y, z) and (light[key] or 0) < l - 1 then
                    light[key] = l - 1
                    queue[#queue + 1] = { x, y, z }
                end
            end
        end
    end
    local darkest, where = 99, ""
    for x = x0, x1 do for z = z1, z2 do
        local l = light[k(x, fy + 1, z)] or 0
        if l < darkest then darkest, where = l, k(x, fy + 1, z) end
    end end
    M.check("no floor block dark enough for mobs", darkest >= 1, "darkest " .. darkest .. " at " .. where)
    return darkest
end

-- Ore within 4 of the first tunnel mined, ore beyond left.
-- (ADR-0029: a vein that has a block within reach is followed to its end; ore on its own beyond reach stays)
function Mine.checkOres()
    local mined, kept, wrong = 0, 0, {}
    local at, inVein = {}, {}
    for i, o in ipairs(ORES) do at[k(o.x, o.y, o.z)] = i end
    for _, o in ipairs(ORES) do
        if math.max(-o.x, o.x - 2, 0) <= 4 and math.max(-o.y, o.y - 2, 0) <= 4 and not inVein[k(o.x, o.y, o.z)] then
            local queue = { o }
            inVein[k(o.x, o.y, o.z)] = true
            while #queue > 0 do
                local p = table.remove(queue)
                for _, d in ipairs(M.SIDES6) do
                    local nk = k(p.x + d[1], p.y + d[2], p.z + d[3])
                    if at[nk] and not inVein[nk] then inVein[nk] = true; queue[#queue + 1] = ORES[at[nk]] end
                end
            end
        end
    end
    for _, o in ipairs(ORES) do
        local reach = inVein[k(o.x, o.y, o.z)]
        local gone = not isOreBlock(get(o.x, o.y, o.z))
        if reach and gone then mined = mined + 1
        elseif not reach and not gone then kept = kept + 1
        else wrong[#wrong + 1] = k(o.x, o.y, o.z) .. (gone and " mined" or " left") end
    end
    M.check("ore in reach mined, with its whole vein; beyond reach left", #wrong == 0,
        mined .. " mined, " .. kept .. " left beyond reach" .. (#wrong > 0 and ("; wrong: " .. table.concat(wrong, " ")) or ""))
end

function Mine.checkLava(L)
    local hot = 0
    for x = -6, 8 do for y = -6, 8 do for z = 1, L + 5 do
        local b = get(x, y, z)
        if b and b.name == "minecraft:lava" then
            for _, d in ipairs(M.SIDES6) do
                if not get(x + d[1], y + d[2], z + d[3]) then hot = hot + 1 end
            end
        end
    end end end
    M.check("no lava touching open space", hot == 0, hot .. " open faces")
end

-- The start chests: valuables on top (and supplies), bulk below.
function Mine.checkStart()
    local top, tn = Mine.contents(chestAt(0, 1, 0))
    local bottom, bn = Mine.contents(chestAt(0, -1, 0))
    M.realPrint("   start top:    " .. top)
    M.realPrint("   start bottom: " .. bottom)
    local misplaced = {}
    for name in pairs(tn) do if BULKY[name:gsub("^%a+:", "")] then misplaced[#misplaced + 1] = name .. " on top" end end
    for name in pairs(bn) do if not BULKY[name:gsub("^%a+:", "")] then misplaced[#misplaced + 1] = name .. " below" end end
    M.check("valuables on top, bulk below at the start", #misplaced == 0, table.concat(misplaced, ", "))
    return tn
end

-- Homes every `sp` blocks, for a tunnel up and right: a wall chest at
-- x=-1 and a floor chest at y=-1.  Supplies only in the last home, apart
-- from a small stock of coal (1 to FUEL_STOCK) in each earlier one; no
-- valuables left in any, only bulk in the floor chests.
Mine.FUEL_STOCK = 8
function Mine.checkHomes(sp, count)
    local bad = {}
    -- (ADR-0028) the homes whose valuables chest mine took back, by its ledger: the bulk chest stays, the wall is filled
    local gone = {}
    for line in (Mine.files["mine.ledger"] or ""):gmatch("[^\n]+") do
        local k = line:match("^(%d+) gone$")
        if k then gone[tonumber(k)] = true end
    end
    -- (ADR-0029) a bulk chest only at every Nth home (mine.bulkEvery's default: about every 128 blocks)
    local every = (MINE_DEFAULTS and MINE_DEFAULTS["mine.bulkEvery"]) or math.max(1, math.floor(128 / sp + 0.5))
    for h = 1, count do
        local z = h * sp
        local store = h % every == 0
        local wall, floor = chestAt(-1, 0, z), chestAt(0, -1, z)
        if gone[h] and h < count and (floor or not store) and not wall then
            if get(-1, 0, z) == nil then bad[#bad + 1] = "home " .. h .. "'s wall left open where its chest was" end
        elseif not wall or (store and not floor) then bad[#bad + 1] = "home " .. h .. " missing a chest"
        elseif floor and not store then bad[#bad + 1] = "home " .. h .. " has a bulk chest (only every " .. every .. "th)"
        else
            local _, wn = Mine.contents(wall)
            for name, n in pairs(wn) do
                local short = name:gsub("^%a+:", "")
                if h < count and SUPPLY[short] and not (short == "coal" and n <= Mine.FUEL_STOCK) then
                    bad[#bad + 1] = short .. " left in home " .. h
                end
                if not SUPPLY[short] then bad[#bad + 1] = short .. " not brought back from home " .. h end
            end
            if h < count and not wn["minecraft:coal"] then bad[#bad + 1] = "no fuel stock in home " .. h end
            local _, fn = Mine.contents(floor)
            for name in pairs(floor and fn or {}) do
                if not BULKY[name:gsub("^%a+:", "")] then bad[#bad + 1] = name .. " in home " .. h .. "'s bulk chest" end
            end
        end
    end
    if chestAt(-1, 0, (count + 1) * sp) then bad[#bad + 1] = "a home past the last one" end
    M.check(count .. " homes, supplies only in the last, valuables brought back", #bad == 0, table.concat(bad, "; "))
    if count > 0 then M.realPrint("   last home: " .. (Mine.contents(chestAt(-1, 0, count * sp)))) end
end

-- Water in the tunnel x0..x1, y0..y1, z1..z2, and faces of water anywhere
-- in the area round it (x0-3..x1+3 and so on) open to air.
function Mine.wetFaces(x0, x1, y0, y1, z1, z2)
    local wetIn, wetOpen = 0, 0
    for x = x0 - 3, x1 + 3 do for y = y0 - 3, y1 + 4 do for z = 1, z2 + 1 do
        local b = get(x, y, z)
        if isWater(b) then
            if x >= x0 and x <= x1 and y >= y0 and y <= y1 and z >= z1 then wetIn = wetIn + 1 end
            for _, d in ipairs(M.SIDES6) do
                if not get(x + d[1], y + d[2], z + d[3]) then wetOpen = wetOpen + 1 end
            end
        end
    end end end
    return wetIn, wetOpen
end

-- Water blocks in the tunnel x0..x1, y0..y1, z1..z2.
function Mine.wetIn(x0, x1, y0, y1, z1, z2)
    local n = 0
    for x = x0, x1 do for y = y0, y1 do for z = z1, z2 do
        if isWater(get(x, y, z)) then n = n + 1 end
    end end end
    return n
end

-- Torches standing at floor level, x0..x1, z1..z2.
function Mine.torchesIn(x0, x1, y, z1, z2)
    local n = 0
    for x = x0, x1 do for z = z1, z2 do
        if isTorch(get(x, y, z)) then n = n + 1 end
    end end
    return n
end

-- CC stops a program that runs about 7 s without yielding ("Too long without yielding"); the sims don't time it, so
-- Mine.watchYields() counts the Lua instructions run between the calls that yield in the game (turtle.* but those
-- CC answers at once, peripheral calls, sleep, os.pullEvent).  It returns a function giving the longest stretch so
-- far, the call that ended it and the traceback there; Mine.watchYields(false) stops counting.
local watching
function Mine.watchYields(on)
    if watching then
        debug.sethook()
        turtle, peripheral, sleep, os.pullEvent, coroutine.create = table.unpack(watching)
        watching = nil
    end
    if on == false then return end
    local STEP, since, worst, during = 1000, 0, { n = 0 }, nil
    -- (CC:T answers these on the computer's thread, with no yield; getItemDetail too, unless asked for details)
    local DIRECT = { getFuelLevel = true, getFuelLimit = true, getItemCount = true, getItemSpace = true,
                     getSelectedSlot = true, select = true, getType = true, isPresent = true, getNames = true,
                     hasType = true, getMethods = true, wrap = true, find = true }
    local function yielded(what)
        if since > worst.n then worst = { n = since, what = what, where = debug.traceback("", 3), during = during } end
        during = nil
        since = 0
    end
    -- (and where it was a million in: the work itself, which the call that ends the stretch may not show)
    local function hook()
        since = since + STEP
        if since == 1000000 then during = debug.traceback("", 2) end
    end
    watching = { turtle, peripheral, sleep, os.pullEvent, coroutine.create }
    local function wrapAll(api, prefix)
        local out = {}
        for name, f in pairs(api) do
            out[name] = f
            if type(f) == "function" and not DIRECT[name] then
                out[name] = function(...)
                    if name ~= "getItemDetail" or select(2, ...) then yielded(prefix .. name) end
                    return f(...)
                end
            end
        end
        return setmetatable(out, getmetatable(api))
    end
    turtle, peripheral = wrapAll(turtle, "turtle."), wrapAll(peripheral, "peripheral.")
    local realSleep, realPull, create = sleep, os.pullEvent, coroutine.create
    sleep = function(...) yielded("sleep"); return realSleep(...) end
    os.pullEvent = function(...) yielded("os.pullEvent"); return realPull(...) end
    coroutine.create = function(fn) return create(function(...) debug.sethook(hook, "", STEP); return fn(...) end) end
    debug.sethook(hook, "", STEP)
    return function() return worst.n, worst.what, worst.where, worst.during end
end

return Mine
