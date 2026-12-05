-- world.lua -- the map and the frames: what the turtle has seen, dug and placed, and where that is in the world
--
-- Loaded by turtlelib the first time one of these is used (T.scan, T.map, T.setOrigin, ...), and
-- from the start on a turtle that already has a map on disk, so that digs and moves made by any
-- program keep it right.  Coordinates in the calls are the turtle's own (the frame it counts in:
-- (0,0,0) where its job started, facing +z, +x to its right).
--
-- Frames.  The turtle's frame isn't fixed: `--here`, T.setHomeHere, T.clearPos and a run with no saved
-- position make wherever it stands (0,0,0) again.  So the map keeps a frame of its own, the one it
-- was started in, and the transform (a shift and quarter turns) from the turtle's current frame to
-- it.  Whenever turtlelib re-zeroes it tells this module where that spot was, and the transform is
-- updated, so what the map holds stays where it is.  If the frame was lost without that (the saved
-- position was deleted) the map is kept but marked unaligned: it answers nothing and takes nothing
-- new until T.alignMap says how the frames sit, or T.map.clear starts a new map.  The world is one
-- more transform: T.setOrigin gives the turtle's place in the world and the way it faces (from GPS
-- and a scan if it isn't told), and T.toWorld and T.toLocal convert.  They are kept beside the map
-- (.map/<dimension>/frame).  With GPS (ADR-0018), T.checkedPos checks the saved position against a fix when a job
-- starts: the first fix sets the origin (or anchors a player's to GPS), later ones correct the count
-- within T.GPS_REACH blocks, and a lost position is found again, so the map stays aligned.
--
-- A map for each dimension (ADR-0023 D2): the data folder's .map/overworld/, .map/nether/ and .map/end/ each hold a
-- map with its own frames and world origin (GPS is per dimension), and the map is the one of the dimension the turtle
-- is in (T.dimension; with auto, the look next to the turtle decides it first, the map being in question).  When that
-- changes the map changes with it, and says so; a re-zero moves every map's frame.  A map from before, its cubes
-- straight in .map/, is moved into the folder of the dimension found when it is first read, a file at a time.
--
-- The map.  One file per 16 by 16 by 16 cube of space in the dimension's folder: a text header (when it
-- was seen, the names of the blocks the cube holds, and the block states that were inspected) and
-- then one byte a cell (4096 of them, written in binary mode): 0 for a cell never seen, 1 for air,
-- 2 and up for a name of the palette.  A cube is loaded when it's used and written when it
-- changed, in batches (not for every cell).  The map is capped at the smaller of 512 KB (the setting
-- map.maxBytes) and a quarter of the disk, and the cubes unseen longest are dropped first, except those
-- the cap keeps: the cubes a protected area or a pinned box (T.map.pin, kept in the folder's pins in the map's
-- frame) overlaps, and those holding home or the map's own origin; when only those are left the map says
-- it is over its cap (T.map.stats().over, printed once) rather than growing without a word.  What the
-- turtle dug, placed and moved through (T.onChange) goes in as it happens; a scan fills in the cells
-- it covered, air where it lists no block.
--
-- A cell's "when" is the time its cube was last seen, in seconds (os.epoch "utc").

local T = require("turtlelib")
local text = require("text")
local scan = require("scan")
local convert = require("convert")
local fileio = require("fileio")
local realtime = require("realtime")

local CUBE, CELLS = 16, 4096                  -- a cube is 16 cells each way
local FORMAT = "ccnix-cube 1"                 -- the first line of a cube's file
local FRAME_FILE = "frame"                    -- the frames, in the map's folder
local PINS_FILE = "pins"                      -- the pinned boxes, in the map's folder
local SCANNER = "advancedperipherals:geo_scanner"
local MAX_RADIUS = 8                          -- the most a scan may be, unless forced (D3)
local MAX_TILES = 27                          -- the most scans a scanBox makes, unless forced
local SCAN_TRIES = 5                          -- asks of a scanner that is still cooling down
local MAX_PALETTE = 254                       -- codes 2 to 255 name blocks
local MAX_STATES = 256                        -- inspected states kept for a cube
local CACHE_KEEP = 8                          -- cubes kept loaded when nothing is changing
local FLUSH_CELLS, FLUSH_SECONDS = 64, 10     -- changes (or seconds) before they are written
local MAX_FOUND = 20000                       -- the most map.find holds before it cuts to the limit
local MAX_SIDE = 64                           -- the widest a heights or slice may be
local AIR, AIR_CODE = "minecraft:air", 1
local SYMBOLS = "#%&=+*@$ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
local NEIGHBOURS = { 0, 1, 2, 3, "up", "down" }
local FRAMED_JOBS = { "mine.job", ".build" }          -- jobs kept in the turtle's frame, which a re-zero doesn't move
local INSPECT_MOVE = { path = true, scan = false }    -- how T.inspectAt gets next to a cell, unless told

-- Names that are air, and names that aren't a surface to stand on or build on
local AIRS = { [AIR] = true, ["minecraft:cave_air"] = true, ["minecraft:void_air"] = true }
local FLUIDS = { ["minecraft:water"] = true, ["minecraft:flowing_water"] = true, ["minecraft:lava"] = true,
                 ["minecraft:flowing_lava"] = true }
local NONSOLID = { ["minecraft:bubble_column"] = true, ["minecraft:fire"] = true, ["minecraft:soul_fire"] = true,
                   ["minecraft:light"] = true }
for name in pairs(AIRS) do NONSOLID[name] = true end
for name in pairs(FLUIDS) do NONSOLID[name] = true end

-- A slice's symbols for what is common to every map
local FIXED_SYMBOLS = { [AIR] = ".", ["minecraft:water"] = "~", ["minecraft:flowing_water"] = "~",
                        ["minecraft:lava"] = "^", ["minecraft:flowing_lava"] = "^" }

-- What an item becomes where it's placed, when that isn't its own name
local PLACED_AS = { ["minecraft:water_bucket"] = "minecraft:water", ["minecraft:lava_bucket"] = "minecraft:lava",
                    ["minecraft:bucket"] = AIR }

-- A quarter turn k about the vertical: x' = a*x + b*z, z' = c*x + d*z as {a, b, c, d}
-- (k turns take heading 0 (+z) to heading k, with 1 being +x)
local ROT = { [0] = { 1, 0, 0, 1 }, { 0, 1, -1, 0 }, { -1, 0, 0, -1 }, { 0, -1, 1, 0 } }

-- The compass, clockwise from north, as the world's x and z: north is -z, east +x
local COMPASS_VECTOR = { [0] = { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
local COMPASS_NAME = { [0] = "north", "east", "south", "west" }
local COMPASS_AT = { [0] = { [-1] = 0, [1] = 2 }, [1] = { [0] = 1 }, [-1] = { [0] = 3 } }  -- [x][z] of a unit vector
local COMPASS_WORDS = {
    north = 0, n = 0, ["-z"] = 0, east = 1, e = 1, ["+x"] = 1, south = 2, s = 2, ["+z"] = 2, west = 3, w = 3, ["-x"] = 3,
}

local UNALIGNED = "the map is unaligned: the turtle's position was lost, so how its frame sits in the map's isn't known "
    .. "(T.alignMap(dx, dy, dz, turns) says; T.map.clear() starts a new map)"

--------------------------------------------------------------------------
-- State shared by every copy of this module
--
-- Each program the shell runs loads its own turtlelib and its own copy of
-- this module, but there is one turtle: what's loaded of the map, and the
-- frames, live on the turtle table, so every copy works on the same cubes
-- and writes them once.
--------------------------------------------------------------------------
local holder = turtle or _G
local S = holder._ccnixWorld
if not S then
    S = { cache = {}, index = {}, bytes = 0, count = 0, ndirty = 0, cells = 0, tick = 0, now = 0 }
    holder._ccnixWorld = S
end

local function whole(n) return type(n) == "number" and n == math.floor(n) end

-- The time, in seconds.
local function clock()
    if os.epoch then return math.floor(os.epoch("utc") / 1000) end
    return math.floor(os.time())
end

-- Give the rest of the computer a turn when this has run for a while
-- (CC stops code that goes seven seconds without yielding): after 0.4 s of
-- the game's clock, or BREATHE_WORK cells of work (`work`, default 1), so a
-- busy server whose clock lags still gets its yields (turtle 40 stopped
-- "Too long without yielding" after a shaft's scans).
local BREATHE_WORK = 5000
local function breathe(work)
    S.work = (S.work or 0) + (work or 1)
    local t = os.clock()
    if S.work >= BREATHE_WORK or t - (S.lastYield or 0) > 0.4 then
        S.lastYield, S.work = t, 0
        if os.queueEvent then os.queueEvent("tl_breathe"); os.pullEvent("tl_breathe") else sleep(0) end  -- (no tick; sleep(0) takes one)
    end
end

--------------------------------------------------------------------------
-- Frames: the turtle's, the map's and the world's
--------------------------------------------------------------------------

-- Rotate (x, z) by k quarter turns.
local function rot(k, x, z)
    local m = ROT[k % 4]
    return m[1] * x + m[2] * z, m[3] * x + m[4] * z
end

-- A point in the turtle's frame, in the map's.
local function toMap(x, y, z)
    local f = S.frame
    local rx, rz = rot(f.t, x, z)
    return rx + f.dx, y + f.dy, rz + f.dz
end

-- A point in the map's frame, in the turtle's.
local function fromMap(mx, my, mz)
    local f = S.frame
    local x, z = rot(-f.t, mx - f.dx, mz - f.dz)
    return x, my - f.dy, z
end

-- A point in the map's frame, in the world's (the map is a turtle's frame:
-- its +x is to the right of its +z, which the world's is not, so it's mirrored).
local function toWorldPoint(mx, my, mz)
    local w = S.world
    local fx, fz = COMPASS_VECTOR[w.s][1], COMPASS_VECTOR[w.s][2]
    return w.ox - fz * mx + fx * mz, w.oy + my, w.oz + fx * mx + fz * mz
end

-- A point in the world, in the map's frame.
local function fromWorldPoint(wx, wy, wz)
    local w = S.world
    local fx, fz = COMPASS_VECTOR[w.s][1], COMPASS_VECTOR[w.s][2]
    local a, b = wx - w.ox, wz - w.oz
    return -fz * a + fx * b, wy - w.oy, fx * a + fz * b
end

-- Make a map's folder, and the data folder's .map it is in.
local function makeDirs(dir)
    local parent = fs.getDir(dir)
    if parent ~= "" and parent ~= ".." and not fs.exists(parent) then fs.makeDir(parent) end
    if not fs.exists(dir) then fs.makeDir(dir) end
end

-- The frames as their file has them.
local function frameText(f, w)
    local lines = { string.format("frame %d %d %d %d %d", f.t, f.dx, f.dy, f.dz, f.aligned and 1 or 0) }
    if w then lines[2] = string.format("world %d %d %d %d", w.s, w.ox, w.oy, w.oz) end
    if w and w.src == "gps" then lines[3] = "source gps" end   -- (from GPS, or anchored to it: ADR-0018 D5)
    return table.concat(lines, "\n") .. "\n"
end

-- The frames from their file's text (nil: none): the map's and the world's (nil if none).  The turtle's own and the
-- map's are the same until they're told otherwise.
local function parseFrame(data)
    local frame, world = { t = 0, dx = 0, dy = 0, dz = 0, aligned = true }, nil
    for _, line in ipairs(data and text.lines(data) or {}) do
        local w = text.words(line)
        local nums = {}
        for i = 2, #w do
            if not scan.isInteger(w[i]) then nums = nil; break end
            nums[#nums + 1] = tonumber(w[i])
        end
        if nums and w[1] == "frame" and #nums == 5 then
            frame = { t = nums[1] % 4, dx = nums[2], dy = nums[3], dz = nums[4], aligned = nums[5] == 1 }
        elseif nums and w[1] == "world" and #nums == 4 then
            world = { s = nums[1] % 4, ox = nums[2], oy = nums[3], oz = nums[4] }
        elseif w[1] == "source" and w[2] == "gps" and world then
            world.src = "gps"
        end
    end
    return frame, world
end

-- Write the frames.  True, or nil and why.
local function saveFrame()
    makeDirs(S.dir)
    S.onDisk = true
    return fileio.write(fs.combine(S.dir, FRAME_FILE), frameText(S.frame, S.world))
end

-- Read the frames.  True if the map has a frame file.
local function loadFrame()
    local data = fileio.read(fs.combine(S.dir, FRAME_FILE))
    S.frame, S.world = parseFrame(data)
    return data ~= nil
end

-- Read the pinned boxes (T.map.pin): a list of { x1, y1, z1, x2, y2, z2 } in the map's frame, low corner first.  A
-- line of the file is the six numbers.
local function loadPins()
    S.pins = {}
    local data = fileio.read(fs.combine(S.dir, PINS_FILE))
    for _, line in ipairs(data and text.lines(data) or {}) do
        local w = text.words(line)
        local box, good = {}, #w == 6
        for i = 1, 6 do
            if good and scan.isInteger(w[i]) then box[i] = tonumber(w[i]) else good = false end
        end
        if good then S.pins[#S.pins + 1] = box end
    end
end

-- Write the pinned boxes (or delete the file when there are none).  True, or nil and why.
local function savePins()
    local path = fs.combine(S.dir, PINS_FILE)
    if #S.pins == 0 then
        if fs.exists(path) then fs.delete(path) end
        return true
    end
    if not fs.exists(S.dir) then fs.makeDir(S.dir) end
    local lines = {}
    for _, b in ipairs(S.pins) do lines[#lines + 1] = string.format("%d %d %d %d %d %d", b[1], b[2], b[3], b[4], b[5], b[6]) end
    return fileio.write(path, table.concat(lines, "\n") .. "\n")
end

--------------------------------------------------------------------------
-- Cubes
--------------------------------------------------------------------------
local function cubeOf(v) return math.floor(v / CUBE) end
local function cubeName(cx, cy, cz) return cx .. "_" .. cy .. "_" .. cz end

-- The cube a file name stands for: cx, cy, cz; nil if it isn't one.
local function parseName(name)
    local part = text.split(name, "_", true)
    if #part ~= 3 then return nil end
    local cx, cy, cz = convert.toInteger(part[1]), convert.toInteger(part[2]), convert.toInteger(part[3])
    if not (cx and cy and cz) or cubeName(cx, cy, cz) ~= name then return nil end
    return cx, cy, cz
end

local function newCube(name, cx, cy, cz)
    return { name = name, cx = cx, cy = cy, cz = cz, data = string.rep("\0", CELLS), pal = {}, code = {},
             pend = {}, npend = 0, states = {}, sorder = {}, nstates = 0, seen = 0, dirty = false, used = 0 }
end

-- A state table as text ("facing=north,half=bottom": keys in order), or nil for none.
local function stateText(state)
    if type(state) ~= "table" then return nil end
    local keys = {}
    for k in pairs(state) do keys[#keys + 1] = tostring(k) end
    if #keys == 0 then return nil end
    table.sort(keys)
    local parts = {}
    for i, k in ipairs(keys) do parts[i] = k .. "=" .. tostring(state[k]) end
    return table.concat(parts, ",")
end

-- The state table a text stands for (true and false, whole numbers and words).
local function parseState(str)
    local state = {}
    for _, pair in ipairs(text.split(str, ",")) do
        local k, v = text.cut(pair, "=")
        if v == "true" then state[k] = true
        elseif v == "false" then state[k] = false
        elseif v and scan.isInteger(v) then state[k] = tonumber(v)
        elseif v then state[k] = v end
    end
    return state
end

-- A cube from its file's bytes; nil if they aren't one.
local function decode(whole_, name, cx, cy, cz)
    if #whole_ <= CELLS then return nil end
    local lines = text.lines(whole_:sub(1, #whole_ - CELLS))
    if lines[1] ~= FORMAT then return nil end
    local seen, np = convert.toInteger(lines[2]), convert.toInteger(lines[3])
    if not (seen and np) then return nil end
    local c = newCube(name, cx, cy, cz)
    c.data, c.seen = whole_:sub(-CELLS), seen
    for i = 1, np do
        local n = lines[3 + i]
        if not n then return nil end
        c.pal[i], c.code[n] = n, i + 1
    end
    local ns = convert.toInteger(lines[4 + np] or "0") or 0
    for i = 1, ns do
        local idx, st = text.cut(lines[4 + np + i] or "", " ")
        idx = convert.toInteger(idx)
        if idx and st then
            c.states[idx] = st
            c.nstates = c.nstates + 1
            c.sorder[#c.sorder + 1] = idx
        end
    end
    return c
end

-- A cube's file contents: header text, then its 4096 bytes.
local function encode(c)
    -- (the changes waiting go into the bytes first)
    if c.npend > 0 then
        local pieces, from = {}, 1
        for idx = 0, CELLS - 1 do
            local code = c.pend[idx]
            if code then
                if idx + 1 > from then pieces[#pieces + 1] = c.data:sub(from, idx) end
                pieces[#pieces + 1] = string.char(code)
                from = idx + 2
            end
        end
        pieces[#pieces + 1] = c.data:sub(from)
        c.data, c.pend, c.npend = table.concat(pieces), {}, 0
    end
    local lines = { FORMAT, tostring(c.seen), tostring(#c.pal) }
    for _, n in ipairs(c.pal) do lines[#lines + 1] = n end
    local kept, done = {}, {}
    for _, idx in ipairs(c.sorder) do
        if c.states[idx] and not done[idx] then
            done[idx] = true
            kept[#kept + 1] = idx .. " " .. c.states[idx]
        end
    end
    c.sorder = {}
    for _, line in ipairs(kept) do c.sorder[#c.sorder + 1] = convert.toInteger((text.cut(line, " "))) end
    lines[#lines + 1] = tostring(#kept)
    for _, line in ipairs(kept) do lines[#lines + 1] = line end
    return table.concat(lines, "\n") .. "\n" .. c.data
end

local function markDirty(c)
    -- (the map's first change starts it on disk: its folder and frame, so every program sees there is a map)
    if not S.onDisk then saveFrame() end
    if c.dirty then return end
    c.dirty = true
    S.ndirty = S.ndirty + 1
    if S.ndirty == 1 then S.firstDirty = os.clock() end
end

-- The cube at cx, cy, cz, loaded (from its file) or, with create, made; nil if there is none.
local function getCube(cx, cy, cz, create)
    local last = S.last
    if last and last.cx == cx and last.cy == cy and last.cz == cz and S.cache[last.name] == last then
        return last
    end
    local name = cubeName(cx, cy, cz)
    local c = S.cache[name]
    if not c then
        local e = S.index[name]
        if e and e.saved then
            local bytes = fileio.read(fs.combine(S.dir, name), true)
            c = bytes and decode(bytes, name, cx, cy, cz)
            if c then e.seen = c.seen end
        end
        if not c and create then c = newCube(name, cx, cy, cz) end
        if not c then return nil end
        S.cache[name] = c
        if not S.index[name] then
            S.index[name] = { cx = cx, cy = cy, cz = cz, size = 0 }
            S.count = S.count + 1
        end
    end
    S.tick = S.tick + 1
    c.used = S.tick
    S.last = c
    return c
end

-- A cell's place in its cube's bytes (0 to 4095).
local function cellIndex(lx, ly, lz) return (ly * CUBE + lz) * CUBE + lx end

-- A cell's code: 0 unseen, 1 air, 2 and up a palette entry.
local function codeOf(c, idx) return c.pend[idx] or c.data:byte(idx + 1) end

-- The code a name has in a cube, added to its palette if it's new (0, unseen, if the palette is full).
local function nameCode(c, name)
    if name == nil then return 0 end
    if AIRS[name] then return AIR_CODE end
    local code = c.code[name]
    if code then return code end
    if #c.pal >= MAX_PALETTE then return 0 end
    c.pal[#c.pal + 1] = name
    code = #c.pal + 1
    c.code[name] = code
    markDirty(c)
    return code
end

local function codeName(c, code)
    if code == AIR_CODE then return AIR end
    return c.pal[code - 1]
end

-- Put a code at idx.  True if it was another.
local function putCode(c, idx, code)
    if codeOf(c, idx) == code then return false end
    if c.pend[idx] == nil then c.npend = c.npend + 1 end
    c.pend[idx] = code
    if c.states[idx] then
        c.states[idx] = nil
        c.nstates = c.nstates - 1
    end
    markDirty(c)
    return true
end

-- Keep a state for idx (the oldest go when there are too many).
local function putState(c, idx, str)
    if c.states[idx] == str then return false end
    if not c.states[idx] then c.nstates = c.nstates + 1 end
    c.states[idx] = str
    c.sorder[#c.sorder + 1] = idx
    while c.nstates > MAX_STATES do
        local old = table.remove(c.sorder, 1)
        if not old then break end
        if c.states[old] and old ~= idx then
            c.states[old] = nil
            c.nstates = c.nstates - 1
        end
    end
    markDirty(c)
    return true
end

-- Set a cell of the map's frame: its name (nil: unseen), and the state if it was inspected
-- (an empty table says it has none).  fresh: it was seen just now, changed or not.  True if the
-- map changed.
local function setCell(mx, my, mz, name, state, fresh)
    local cx, cy, cz = cubeOf(mx), cubeOf(my), cubeOf(mz)
    local c = getCube(cx, cy, cz, true)
    local idx = cellIndex(mx - cx * CUBE, my - cy * CUBE, mz - cz * CUBE)
    local changed = putCode(c, idx, nameCode(c, name))
    if state ~= nil then
        local str = stateText(state)
        if str then
            changed = putState(c, idx, str) or changed
        elseif c.states[idx] then
            c.states[idx] = nil
            c.nstates = c.nstates - 1
            markDirty(c)
            changed = true
        end
    end
    if changed then S.cells = S.cells + 1 end
    if changed or fresh then
        c.seen = S.now
        markDirty(c)
    end
    return changed
end

-- The name, state text and time of a cell of the map's frame; nil if it's unseen.
local function getCell(mx, my, mz)
    local cx, cy, cz = cubeOf(mx), cubeOf(my), cubeOf(mz)
    local c = getCube(cx, cy, cz, false)
    if not c then return nil end
    local idx = cellIndex(mx - cx * CUBE, my - cy * CUBE, mz - cz * CUBE)
    local code = codeOf(c, idx)
    if code == 0 then return nil end
    return codeName(c, code), c.states[idx], c.seen
end

--------------------------------------------------------------------------
-- The disk: writing cubes, the cap, dropping the longest unseen
--------------------------------------------------------------------------

-- The most the map may take: the setting (512 KB) or a quarter of the disk, whichever is less.
local function capBytes()
    local cap = T.setting("map.maxBytes", 524288, "most bytes the turtle's map (.map) may take on disk; the cubes unseen longest go first")
    local ok, capacity = pcall(fs.getCapacity, S.dir)
    if not (ok and type(capacity) == "number") then
        local free
        ok, free = pcall(fs.getFreeSpace, S.dir)
        capacity = ok and type(free) == "number" and free + S.bytes or nil
    end
    if capacity then cap = math.min(cap, math.floor(capacity / 4)) end
    return cap
end

-- When a saved cube was last seen (read from its file if it isn't known yet).
local function seenOf(name)
    local e = S.index[name]
    local c = S.cache[name]
    if c then return c.seen end
    if e.seen then return e.seen end
    e.seen = 0
    local h = fs.open(fs.combine(S.dir, name), "rb")
    if h then
        if h.readLine() == FORMAT then e.seen = convert.toInteger(h.readLine() or "") or 0 end
        h.close()
    end
    return e.seen
end

-- Forget a cube, and delete its file.
local function dropCube(name)
    local e = S.index[name]
    if not e then return end
    if e.saved then fs.delete(fs.combine(S.dir, name)) end
    local c = S.cache[name]
    if c and c.dirty then S.ndirty = S.ndirty - 1 end
    if c and S.last == c then S.last = nil end
    S.cache[name] = nil
    S.bytes = S.bytes - (e.size or 0)
    S.count = S.count - 1
    S.index[name] = nil
end

-- The cubes the cap keeps, by name, and how many: those a protected area or a pinned box overlaps, and those holding
-- home (0,0,0 of the turtle's frame) or the map's own origin.
local function keptCubes()
    local boxes = { { 0, 0, 0, 0, 0, 0 } }
    for _, p in ipairs(S.pins or {}) do boxes[#boxes + 1] = p end
    if S.frame.aligned then
        local hx, hy, hz = toMap(0, 0, 0)
        boxes[#boxes + 1] = { hx, hy, hz, hx, hy, hz }
        for _, a in ipairs(T.protections()) do
            local ax, ay, az = toMap(a.x1, a.y1, a.z1)
            local bx, by, bz = toMap(a.x2, a.y2, a.z2)
            boxes[#boxes + 1] = { math.min(ax, bx), math.min(ay, by), math.min(az, bz), math.max(ax, bx), math.max(ay, by), math.max(az, bz) }
        end
    end
    local kept, n = {}, 0
    for name, e in pairs(S.index) do
        local x0, y0, z0 = e.cx * CUBE, e.cy * CUBE, e.cz * CUBE
        for _, b in ipairs(boxes) do
            if b[1] < x0 + CUBE and b[4] >= x0 and b[2] < y0 + CUBE and b[5] >= y0 and b[3] < z0 + CUBE and b[6] >= z0 then
                kept[name] = true
                n = n + 1
                break
            end
        end
    end
    return kept, n
end

-- Delete the saved cube that was seen longest ago, except those in `keep`, those the cap keeps (keptCubes, or `kept`
-- when the caller worked it out already) and any not yet written.  True if there was one.
local function dropOldest(keep, kept)
    kept = kept or keptCubes()
    local best, bestSeen
    for name, e in pairs(S.index) do
        local c = S.cache[name]
        if e.saved and not (keep and keep[name]) and not kept[name] and not (c and c.dirty) then
            local seen = seenOf(name)
            if not best or seen < bestSeen or (seen == bestSeen and name < best) then best, bestSeen = name, seen end
        end
    end
    if not best then return false end
    dropCube(best)
    return true
end

-- Write one cube.  True, or false and why.
local function writeCube(c, keep)
    local payload = encode(c)
    local path = fs.combine(S.dir, c.name)
    local ok, wrote, why = pcall(fileio.write, path, payload, true)
    if not (ok and wrote) then
        -- the disk is full: let the longest unseen go and try again
        if dropOldest(keep) then
            ok, wrote, why = pcall(fileio.write, path, payload, true)
        end
        if not (ok and wrote) then return false, tostring(ok and why or wrote) end
    end
    local e = S.index[c.name]
    S.bytes = S.bytes - (e.size or 0) + #payload
    e.size, e.saved, e.seen = #payload, true, c.seen
    c.dirty = false
    S.ndirty = S.ndirty - 1
    return true
end

-- Write every cube that changed, then drop the longest unseen cubes if the map is over its cap.
-- True, or false and why.
local function flush()
    if not S.dir then return true end
    local keep, failed = {}, nil
    for name, c in pairs(S.cache) do
        if c.dirty then
            keep[name] = true
            local ok, why = writeCube(c, keep)
            if not ok then failed = why end
            breathe(CUBE * CUBE * CUBE)
        end
    end
    S.cells = 0
    if S.ndirty <= 0 then S.ndirty, S.firstDirty = 0, nil end
    local cap = capBytes()
    if S.bytes > cap then
        -- (the kept cubes worked out once, not for every cube dropped: with hundreds of protected areas that ran a
        -- computer past CC's limit without yielding)
        local kept = keptCubes()
        while S.bytes > cap and dropOldest(keep, kept) do breathe() end
    end
    if S.bytes > cap then
        local _, n = keptCubes()
        local over = "the map is over its cap (" .. S.bytes .. " bytes of " .. cap .. "), and the " .. n .. " cubes left are kept "
            .. "(protected areas, pinned boxes, home): T.map.unpin, or raise the setting map.maxBytes"
        if not S.over then print(over) end
        S.over = over
    else
        S.over = nil
    end
    if failed then return false, failed end
    return true
end

-- Let go of cubes not changed, the longest unused first, beyond the few kept.
local function trim()
    local list = {}
    for _, c in pairs(S.cache) do
        if not c.dirty then list[#list + 1] = c end
    end
    if #list <= CACHE_KEEP then return end
    table.sort(list, function(a, b) return a.used < b.used end)
    for i = 1, #list - CACHE_KEEP do
        local c = list[i]
        S.cache[c.name] = nil
        if S.last == c then S.last = nil end
        if not S.index[c.name].saved then
            S.index[c.name] = nil
            S.count = S.count - 1
        end
    end
end

-- After changes: write them if enough piled up or long enough has passed (or if forced), and let
-- go of cubes not needed.
local function settle(force)
    if force or S.cells >= FLUSH_CELLS or (S.firstDirty and os.clock() - S.firstDirty >= FLUSH_SECONDS) then flush() end
    trim()
end

-- Open the map in the folder dir (what was open before is written first): read its frames, its pins and the list of
-- its cubes.
local function openDir(dir)
    if S.dir == dir then return end
    if S.dir then flush() end
    S.dir, S.cache, S.index, S.bytes, S.count, S.ndirty, S.cells, S.last = dir, {}, {}, 0, 0, 0, 0, nil
    S.firstDirty, S.over = nil, nil
    -- (nothing is made on disk until something is written: asking makes no map)
    S.onDisk = fs.exists(dir)
    loadFrame()
    loadPins()
    for _, name in ipairs(S.onDisk and fs.list(dir) or {}) do
        local cx, cy, cz = parseName(name)
        if cx then
            local size = fs.getSize(fs.combine(dir, name))
            S.index[name] = { cx = cx, cy = cy, cz = cz, size = size, saved = true }
            S.bytes = S.bytes + size
            S.count = S.count + 1
        end
    end
end

-- A map for each dimension (ADR-0023 D2): .map/<dimension>/ holds its cubes, frames and pins, and .map/dimension
-- names the one in use last: "nether", or "overworld unsure" when that map was filed under its dimension while the
-- turtle wasn't sure of it (moved from the old .map/, or begun then), so a sure answer later can move it.
local DIMENSION_FILE = "dimension"
local MAP_DIMENSIONS = { "overworld", "nether", "end" }
local mapDimension, switchedTo, holderDimension   -- (with the dimension, below)

-- The dimension .map/dimension names (the map in use last), or nil; and true if it was filed there unsure.
local function lastDimension(base)
    local w = text.words(fileio.read(fs.combine(base, DIMENSION_FILE)) or "")
    local name = w[1]
    if not (name == "overworld" or name == "nether" or name == "end") then return nil, false end
    return name, w[2] == "unsure"
end

-- Write .map/dimension: the map in use, and whether it was filed under it unsure.
local function recordDimension(base, dim, unsure)
    fileio.write(fs.combine(base, DIMENSION_FILE), dim .. (unsure and " unsure" or "") .. "\n")
end

-- The map from before there was one a dimension (its cubes, frames and pins straight in .map/) moved into
-- .map/<dim>/: the dimension .map/dimension names if a move was under way, else `dim`.  True if there was one.
--
-- .map/dimension is written first (with "unsure" when `unsure`: the dimension isn't sure, so a sure answer later moves
-- the map again), and each file is moved on its own, the frames last: a stop part way loses nothing, and the next start
-- moves the rest to the same place.  A file the dimension's folder already has is kept, and the old one deleted.
local function migrate(base, dim, unsure)
    local listed, names = pcall(fs.list, base)
    if not listed then return false end
    local files = {}
    for _, name in ipairs(names) do
        if parseName(name) or name == FRAME_FILE or name == PINS_FILE then files[#files + 1] = name end
    end
    if #files == 0 then return false end
    local last, lastUnsure = lastDimension(base)
    local into = last or dim
    if last then unsure = lastUnsure end
    recordDimension(base, into, unsure)
    local dir = fs.combine(base, into)
    makeDirs(dir)
    table.sort(files, function(a, b) return a ~= FRAME_FILE and (b == FRAME_FILE or a < b) end)
    for _, name in ipairs(files) do
        local from, to = fs.combine(base, name), fs.combine(dir, name)
        if fs.exists(to) then fs.delete(from) else fs.move(from, to) end
        breathe()
    end
    print("The map is the " .. into .. "'s now, in " .. dir .. " (a map for each dimension: ADR-0023).")
    return true
end

-- Get ready: find the map's folder (for the program running now, and the dimension the turtle is in), read the frames
-- and the list of cubes.  The clock's reading for this call is taken too.
--
-- When the dimension changes (the setting, or a decision it wasn't sure of made again), the map changes with it, and it
-- says so.
local function ensure()
    S.now = clock()
    if S.choosing then return end              -- (deciding which map: the one open is read as it is)
    local prog = shell and shell.getRunningProgram and shell.getRunningProgram() or ""
    local same = S.dir and S.prog == prog and S.dim
    local base = same and S.base or T.dataPath(T.MAP_DIR)
    if S.base ~= base then                     -- (another program's data folder)
        if S.dir then flush() end
        S.dir, S.dim, S.base = nil, nil, base
    end
    local was = S.dim or lastDimension(base)
    S.choosing = true
    local ok, dim, sure = pcall(mapDimension, base)
    S.choosing = false
    if not ok then error(dim, 0) end
    if same and dim == S.dim then
        if sure and S.unsure then                -- (a sure answer agrees: the map is that dimension's for good)
            S.unsure = nil
            recordDimension(base, dim, false)
        end
        return
    end
    if S.dim ~= dim or S.dir ~= fs.combine(base, dim) then
        local dir = fs.combine(base, dim)
        -- (a map filed under a dimension while it wasn't sure of it, this boot or before, holds the blocks that now say
        -- otherwise: it is the new dimension's, unless that one has a map of its own)
        local last, lastUnsure = lastDimension(base)
        local from = S.dim or last
        local fromUnsure = S.dim and S.unsure == S.dim or (not S.dim and lastUnsure)
        local fromDir = from and fs.combine(base, from)
        if sure and from and from ~= dim and fromUnsure and not fs.exists(dir) then
            if S.dir then flush() end
            if fs.exists(fromDir) then
                makeDirs(dir)
                for _, name in ipairs(fs.list(fromDir)) do fs.move(fs.combine(fromDir, name), fs.combine(dir, name)) end
                fs.delete(fromDir)
                print("The map was taken for the " .. from .. "'s (it wasn't sure of the dimension); the blocks "
                    .. "say the " .. dim .. ": it is the " .. dim .. "'s now.")
            end
            S.dir, S.dim, S.unsure, was = nil, nil, nil, nil
            if fs.exists(base) then recordDimension(base, dim, false) end
        end
        local moved = migrate(base, dim, not sure)
        local existed = fs.exists(dir)
        openDir(dir)
        S.dim = dim
        last, lastUnsure = lastDimension(base)
        if sure then S.unsure = nil
        elseif moved or not existed then S.unsure = dim
        else S.unsure = last == dim and lastUnsure and dim or nil end
        if fs.exists(base) and (last ~= dim or lastUnsure ~= (S.unsure ~= nil)) then
            recordDimension(base, dim, S.unsure ~= nil)
        end
        if was and was ~= dim then switchedTo(was, dim) end
    end
    S.prog = prog
end

--------------------------------------------------------------------------
-- Keeping up with what the turtle does
--------------------------------------------------------------------------

-- Set a cell of the turtle's frame in the map.  No-op if the map is unaligned.
local function setLocal(x, y, z, name, state, fresh)
    local mx, my, mz = toMap(x, y, z)
    return setCell(mx, my, mz, name, state, fresh)
end

-- Hear a dig, placement or move (T.onChange) and note it.
--
-- Only a map on disk is kept up: until a scan, T.map.set or the like starts one, nothing is noted.
local function heard(e)
    ensure()
    if not (S.onDisk and S.frame.aligned) then return end
    if e.kind == "dig" then
        setLocal(e.x, e.y, e.z, AIR)
    elseif e.kind == "change" then
        setLocal(e.x, e.y, e.z, e.block, e.state)
    elseif e.kind == "place" then
        -- what the cell holds now if it was looked at (a wall torch, a crop), else what the item makes
        local name = e.block or e.item and (PLACED_AS[e.item] or e.item) or nil
        setLocal(e.x, e.y, e.z, name, e.block and e.state or nil)
    elseif e.kind == "move" then
        -- the turtle is in the cell it went into, and was in the one it left: not solid (water and lava it may swim through)
        for _, p in ipairs({ { e.x, e.y, e.z }, { e.from.x, e.from.y, e.from.z } }) do
            local mx, my, mz = toMap(p[1], p[2], p[3])
            local name = getCell(mx, my, mz)
            if not (name and FLUIDS[name]) then setCell(mx, my, mz, AIR) end
        end
    end
    settle(false)
end

S.heard = heard
if not S.listening then
    S.listening = true
    T.onChange(function(e) return S.heard(e) end)
end

--------------------------------------------------------------------------
-- Frames and the world
--------------------------------------------------------------------------

-- A point from either way of giving it: a table with x, y, z, or three numbers.
local function pointOf(a, b, c)
    if type(a) == "table" then return a.x, a.y, a.z end
    return a, b, c
end

-- Move a map's frame f so that what it holds stays put when the turtle's spot `old` becomes `new`.
local function moveFrame(f, old, new)
    new = new or { x = 0, y = 0, z = 0, dir = 0 }
    local turns = (old.dir - new.dir) % 4
    local t2 = (f.t + turns) % 4
    -- the new frame's point q is the old frame's O + R(turns) (q - P), and the map's is R(t) of that + d
    local ox, oz = rot(f.t, old.x, old.z)
    local px, pz = rot(t2, new.x, new.z)
    f.dx, f.dy, f.dz = f.dx + ox - px, f.dy + old.y - new.y, f.dz + oz - pz
    f.t = t2
end

-- The other dimensions' maps on disk: fn(frame, hasCubes) for each, its frame written again when fn says true.  (Each
-- map's frame is how the turtle's frame sits in it, so a re-zero moves every one of them.)
local function reframeOthers(fn)
    if not S.base then return end
    for _, d in ipairs(MAP_DIMENSIONS) do
        local dir = fs.combine(S.base, d)
        if d ~= S.dim and fs.exists(dir) then
            local path = fs.combine(dir, FRAME_FILE)
            local frame, world = parseFrame(fileio.read(path))
            local cubes = false
            for _, name in ipairs(fs.list(dir)) do
                if parseName(name) then cubes = true; break end
            end
            if fn(frame, cubes) then fileio.write(path, frameText(frame, world)) end
        end
    end
end

-- Tell the map the turtle's frame changed: the spot that was `old` ({x, y, z, dir}) is now `new` (default 0,0,0 facing 0).
-- turtlelib calls it; returns true, or false and why.
--
-- turtlelib calls it when a program re-zeroes (T.setHomeHere, --here, T.clearPos then a start) or corrects the
-- heading (T.setDir), so what the map holds stays where it is.  With old nil, nobody knows where the spot was: a
-- map holding cubes is marked unaligned.  False and why if the map is unaligned now or was already.  The other
-- dimensions' maps move (or are marked unaligned) with it.
function T.frameChanged(old, new)
    ensure()
    reframeOthers(function(of, cubes)
        if not of.aligned then return false end
        if old then moveFrame(of, old, new); return true end
        if not cubes then return false end
        of.aligned = false
        return true
    end)
    local f = S.frame
    if not f.aligned then return false, UNALIGNED end
    if not old then
        if S.count == 0 then return true end
        f.aligned = false
        saveFrame()
        return false, UNALIGNED
    end
    moveFrame(f, old, new)
    saveFrame()
    return true
end

-- Say how the turtle's frame sits in the map's, and mark the map aligned. Returns true, or nil and why.
--
-- A point (x, y, z) of the turtle's frame is the map's after turning `turns` quarter turns to the right (about
-- the vertical axis, from (0,0,0)) and then adding (dx, dy, dz).  Use it after a lost position, when you know where the
-- turtle is relative to something in the map.
function T.alignMap(dx, dy, dz, turns)
    if not (whole(dx) and whole(dy) and whole(dz) and whole(turns)) then
        return nil, "alignMap wants whole numbers: dx, dy, dz and quarter turns"
    end
    ensure()
    S.frame = { t = turns % 4, dx = dx, dy = dy, dz = dz, aligned = true }
    local ok, why = saveFrame()
    if not ok then return nil, why end
    return true
end

-- The turtle's frame in the world: { x, y, z, facing, aligned }, the world cell of its (0,0,0) and the compass
-- way its +z points.  Nil and why if T.setOrigin hasn't been told.
--
-- facing is "north", "east", "south" or "west".
function T.origin()
    ensure()
    if not S.world then return nil, "no origin set: T.setOrigin(x, y, z, facing)" end
    if not S.frame.aligned then return nil, UNALIGNED end
    local x, y, z = toWorldPoint(toMap(0, 0, 0))
    return { x = x, y = y, z = z, facing = COMPASS_NAME[(S.world.s + S.frame.t) % 4], aligned = true }
end

-- How far from a whole number a GPS fix may be and still count (ADR-0018 D2): a turtle's fix is its block, exactly
-- (its modem is at the block's corner), so one that isn't is wrong somehow.
local GPS_TOLERANCE = 0.1

-- The turtle's cell by GPS: x, y, z; nil and why if there is no fix, and true third when there was one but it
-- wasn't a block's (so it's worth saying).
local function gpsCell()
    if not (gps and gps.locate) then return nil, "no GPS API on this computer" end
    local ok, x, y, z = pcall(gps.locate, 2)
    if not ok and x == "Terminated" then error(x, 0) end
    if not (ok and type(x) == "number" and type(y) == "number" and type(z) == "number") then
        return nil, "no GPS fix (it needs a wireless modem and GPS hosts in range)"
    end
    local rx, ry, rz = math.floor(x + 0.5), math.floor(y + 0.5), math.floor(z + 0.5)
    if math.abs(x - rx) > GPS_TOLERANCE or math.abs(y - ry) > GPS_TOLERANCE or math.abs(z - rz) > GPS_TOLERANCE then
        return nil, string.format("a GPS fix of %.2f, %.2f, %.2f isn't a block (a turtle's is, exactly): set aside", x, y, z), true
    end
    return rx, ry, rz
end

-- Ask the geo scanner for a scan of radius `radius`, putting it on for the time it takes and
-- asking again while it cools down.  The scanner's entries, or nil and why.
local function rawScan(radius)
    local res = table.pack(T.withPeripheral(SCANNER, function(p)
        local method = p.scanBlocks or p.scan
        if not method then return nil, "the scanner has no scanBlocks method" end
        local why
        for try = 1, SCAN_TRIES do
            local ok, entries, err = pcall(method, radius)
            if ok and entries then return entries end
            if not ok and entries == "Terminated" then error(entries, 0) end
            why = ok and err or entries
            if try < SCAN_TRIES then realtime.sleep(1) end       -- (its cooldown is in real time)
        end
        return nil, "the scan didn't come back: " .. tostring(why)
    end))
    if not res[1] then return nil, res[2] end
    return res[2], res[3]
end

-- A whole number from a scan's decimal.
local function round(v) return v and math.floor(v + 0.5) end

-- The world compass way (0 to 3) the turtle faces now, worked out from scans: a block's world x and z
-- against its r and f, which are the same offset in the turtle's own terms.  The index of "north"...;
-- nil and why if no block gave one.
local function compassFromScan()
    local why = "no block near enough to line a scan up with"
    for _, radius in ipairs({ 2, 5, MAX_RADIUS }) do
        local entries, err = rawScan(radius)
        if not entries then return nil, err end
        -- (world coordinates, if that's what the scan gives, less the turtle's own)
        local me
        for _, e in ipairs(entries) do
            if type(e.name) == "string" and text.startsWith(e.name, "computercraft:turtle") then
                if me == nil then me = e else me = false end
            end
        end
        local far = false
        for _, e in ipairs(entries) do
            if math.abs(e.x or 0) > radius or math.abs(e.z or 0) > radius then far = true; break end
        end
        if far and not me then
            why = "the scan gives world coordinates and the turtle can't tell which block is itself"
        else
            local best, bestD
            for _, e in ipairs(entries) do
                local r, f = round(e.r), round(e.f)
                if r and f and e.x and e.z and (r ~= 0 or f ~= 0) then
                    local d = r * r + f * f
                    if not bestD or d > bestD then best, bestD = { r = r, f = f, x = round(e.x - (far and me.x or 0)), z = round(e.z - (far and me.z or 0)) }, d end
                end
            end
            if best then
                -- (x, z) = f * F + r * right(F) for the unit vector F the turtle faces
                local fx = (best.f * best.x + best.r * best.z) / bestD
                local fz = (best.f * best.z - best.r * best.x) / bestD
                local ix, iz = math.floor(fx + 0.5), math.floor(fz + 0.5)
                local c = COMPASS_AT[ix] and COMPASS_AT[ix][iz]
                if c and math.abs(fx - ix) < 1e-6 and math.abs(fz - iz) < 1e-6 then return c end
                why = "the scan's blocks don't line up with the turtle's directions (r, f against x, z)"
            end
        end
    end
    return nil, why
end

local setOriginFrom   -- (below: T.setOrigin, and ADR-0018 with where the origin came from)

-- Say where the turtle stands in the world: world cell (x, y, z), facing "north", "east", "south" or "west". Returns
-- true and T.origin()'s table, or nil and why.
--
-- Also n/e/s/w, or -z/+x/+z/-x.  Called with no arguments it asks GPS for the cell and works out the facing
-- from a geo scan; with x, y, z only, it finds the facing from a scan.  A third result is a note when jobs saved in the
-- turtle's frame are on disk (mine.job, an unfinished T.build's .build): they are in the frame as it was when they were
-- made, so if that has moved since (a re-zero, --here) their cells are wrong.
function T.setOrigin(x, y, z, facing)
    return setOriginFrom(x == nil and y == nil and z == nil and "gps" or nil, x, y, z, facing)
end
-- (src: "gps" when the cell is GPS's, nil when the player gave it: ADR-0018 D5)
function setOriginFrom(src, x, y, z, facing)
    ensure()
    if not S.frame.aligned then return nil, UNALIGNED end
    if x == nil and y == nil and z == nil then
        local why
        x, y, z = gpsCell()
        if not x then why = y; return nil, tostring(why) .. "; give x, y, z" end
    end
    if not (whole(x) and whole(y) and whole(z)) then return nil, "setOrigin wants whole numbers: x, y, z" end
    local c
    if facing == nil then
        local why
        c, why = compassFromScan()
        if not c then return nil, why end
    else
        c = COMPASS_WORDS[type(facing) == "string" and facing:lower() or facing]
        if not c then return nil, "the facing is north, east, south or west" end
    end
    local mx, my, mz = toMap(T.pos.x, T.pos.y, T.pos.z)
    local heading = (T.dir + S.frame.t) % 4                -- the way it faces, in the map's frame
    S.world = { s = (c - heading) % 4, ox = 0, oy = 0, oz = 0, src = src }
    local ax, ay, az = toWorldPoint(mx, my, mz)
    S.world.ox, S.world.oy, S.world.oz = x - ax, y - ay, z - az
    local ok, why = saveFrame()
    if not ok then return nil, why end
    local saved = {}
    for _, file in ipairs(FRAMED_JOBS) do
        if fs.exists(T.dataPath(file)) then saved[#saved + 1] = file end
    end
    if #saved == 0 then return true, T.origin() end
    return true, T.origin(), "saved jobs are in the turtle's frame as it was when they were made (" .. table.concat(saved, ", ")
        .. "): if it has moved since (a re-zero, --here), finish or clear them"
end

-- Convert a point of the turtle's frame (a table with x, y, z, or three numbers) to the world's: a table
-- { x, y, z }; nil and why if there's no origin or the map is unaligned.
function T.toWorld(a, b, c)
    ensure()
    if not S.world then return nil, "no origin set: T.setOrigin(x, y, z, facing)" end
    if not S.frame.aligned then return nil, UNALIGNED end
    local x, y, z = pointOf(a, b, c)
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return nil, "toWorld wants a point: x, y, z" end
    local wx, wy, wz = toWorldPoint(toMap(x, y, z))
    return { x = wx, y = wy, z = wz }
end

-- Convert a world point (a table with x, y, z, or three numbers) to the turtle's frame: a table { x, y, z };
-- nil and why if there's no origin or the map is unaligned.
function T.toLocal(a, b, c)
    ensure()
    if not S.world then return nil, "no origin set: T.setOrigin(x, y, z, facing)" end
    if not S.frame.aligned then return nil, UNALIGNED end
    local x, y, z = pointOf(a, b, c)
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return nil, "toLocal wants a point: x, y, z" end
    local lx, ly, lz = fromMap(fromWorldPoint(x, y, z))
    return { x = lx, y = ly, z = lz }
end

--------------------------------------------------------------------------
-- The position from GPS (ADR-0018)
--
-- turtlelib's T.checkedPos asks this at a job's start, `reset` and `home`,
-- and claude's goals, when the turtle has a wireless modem: the dead-reckoned
-- position against a GPS fix.  GPS gives the cell but no facing; the facing,
-- when it's needed, comes from a scan, else a step.
--------------------------------------------------------------------------

-- How far (blocks) a correction may move the saved position (D3): farther, the turtle was carried off, and nothing is
-- corrected.  GPS is per dimension, and so are the map and its world origin (ADR-0023 D2): a fix is read against the
-- origin of the dimension the turtle is in (T.dimension), and the first fix in a dimension sets that dimension's.
T.GPS_REACH = 16

local function cellText(x, y, z)
    if type(x) == "table" then x, y, z = x.x, x.y, x.z end
    return string.format("%d,%d,%d", x, y, z)
end

-- The compass way the turtle faces, from a step: forward (or back) into a free cell, a fix, and back.  Digs nothing.
-- c and the cell it ends in by GPS (a step back that's blocked leaves it a cell over); nil and why.
local function compassFromStep(x0, y0, z0)
    local fuel = turtle.getFuelLevel()
    if fuel ~= "unlimited" and fuel < 2 then return nil, "no fuel for a step" end
    local sign = 1
    if not turtle.forward() then
        if not turtle.back() then return nil, "nothing free ahead or behind to step into" end
        sign = -1
    end
    local x1, y1, z1 = gpsCell()
    local back
    if sign == 1 then back = turtle.back() else back = turtle.forward() end
    if not x1 then return nil, "no GPS fix after the step" end
    local row = COMPASS_AT[(x1 - x0) * sign]
    local c = row and row[(z1 - z0) * sign]
    if not c or y1 ~= y0 then return nil, "the step didn't come out one block across" end
    if back then return c, x0, y0, z0 end
    return c, x1, y1, z1
end

-- The compass way the turtle faces now: from a scan, else a step.  c, how, and the cell it ends in; nil and why.
local function compassNow(x, y, z)
    local c, why = compassFromScan()
    if c then return c, "a scan", x, y, z end
    local c2, x2, y2, z2 = compassFromStep(x, y, z)
    if c2 then return c2, "a step", x2, y2, z2 end
    return nil, "no scan (" .. tostring(why) .. "), no step (" .. tostring(x2) .. ")"
end

-- The turtle's heading in its frame, given the compass way it faces.
local function headingOf(c) return (c - S.world.s - S.frame.t) % 4 end
-- ...and the compass way of heading d.
local function compassOf(d) return (S.world.s + d + S.frame.t) % 4 end

-- Check a saved position (T.loadPos's, or nil) against a GPS fix: T.checkedPos's work (ADR-0018).
--
-- Returns the position to use (saved, corrected and saved again, or found when it was lost), a line saying what
-- happened (nil when nothing did), true third when GPS puts the turtle beyond T.GPS_REACH (nothing corrected: the
-- caller stops), and true fourth when there's no origin and no saved position to set one from.
function T.gpsCheck(saved)
    ensure()
    local x, y, z = gpsCell()
    if not x then return saved, z and y or nil end
    if not S.frame.aligned then return saved, "GPS: " .. UNALIGNED end
    local here = saved and { x = saved.x, y = saved.y, z = saved.z, dir = saved.dir, mode = saved.mode }
    -- no origin: the first fix sets it (D5), where the turtle is by its count
    if not S.world then
        if not here then return saved, nil, false, true end    -- (startAtHome asks again once it's re-zeroed)
        T.pos.x, T.pos.y, T.pos.z, T.dir = here.x, here.y, here.z, here.dir
        local c, how, fx, fy, fz = compassNow(x, y, z)
        if not c then
            return saved, "GPS puts the turtle at " .. cellText(x, y, z) .. ", but which way it faces isn't known (" .. how
                .. "): no world origin set"
        end
        local ok, why = setOriginFrom("gps", fx, fy, fz, COMPASS_NAME[c])
        if not ok then return saved, "GPS: the origin wasn't set (" .. tostring(why) .. ")" end
        return saved, string.format("World origin from GPS: the turtle is at %s, facing %s (from %s).", cellText(fx, fy, fz),
            COMPASS_NAME[c], how)
    end
    -- lost: the position from GPS, the facing from a scan or a step (D6)
    if not here then
        local loc = T.toLocal(x, y, z)
        T.pos.x, T.pos.y, T.pos.z = loc.x, loc.y, loc.z
        local c, how, fx, fy, fz = compassNow(x, y, z)
        if not c then
            return nil, "The saved position was lost; GPS puts the turtle at " .. cellText(x, y, z) .. ", but which way it faces"
                .. " isn't known (" .. how .. ")"
        end
        loc = T.toLocal(fx, fy, fz)
        T.pos.x, T.pos.y, T.pos.z, T.dir = loc.x, loc.y, loc.z, headingOf(c)
        T.savePos()
        return { x = loc.x, y = loc.y, z = loc.z, dir = T.dir, mode = T.mode },
            string.format("The saved position was lost: GPS puts the turtle at %s (%s in its frame), facing %s (from %s).",
                cellText(fx, fy, fz), cellText(loc), COMPASS_NAME[c], how)
    end
    -- a player's origin: the first fix anchors it to GPS, the position kept (the turtle hasn't moved since it was told)
    if S.world.src ~= "gps" then
        local w = T.toWorld(here)
        if w.x == x and w.y == y and w.z == z then
            S.world.src = "gps"
            saveFrame()
            return saved
        end
        T.pos.x, T.pos.y, T.pos.z, T.dir = here.x, here.y, here.z, here.dir
        local ok, why = setOriginFrom("gps", x, y, z, COMPASS_NAME[compassOf(here.dir)])
        if not ok then return saved, "GPS: the origin wasn't moved (" .. tostring(why) .. ")" end
        return saved, string.format("The world origin given put the turtle at %s, but GPS puts it at %s: the origin follows GPS"
            .. " now (if the GPS hosts' positions are wrong, T.setOrigin(x, y, z, facing) sets it again).", cellText(w),
            cellText(x, y, z))
    end
    -- an origin from GPS: the count is checked, and corrected within reach (D3)
    local loc = T.toLocal(x, y, z)
    if loc.x == here.x and loc.y == here.y and loc.z == here.z then return saved end
    local d = math.sqrt((loc.x - here.x) ^ 2 + (loc.y - here.y) ^ 2 + (loc.z - here.z) ^ 2)
    local blocks = d == math.floor(d) and string.format("%d", d) or string.format("%.1f", d)
    if d > T.GPS_REACH then
        return saved, string.format("GPS puts the turtle at %s (%s in its frame), %s blocks from where it was saved (%s):"
            .. " carried off, or in another dimension than its map, the %s's (T.dimension says how it knows). Not corrected:"
            .. " put it back, or start it with --here.", cellText(x, y, z), cellText(loc), blocks, cellText(here),
            S.dim or "overworld"), true
    end
    T.pos.x, T.pos.y, T.pos.z, T.dir = loc.x, loc.y, loc.z, here.dir
    local c, how, fx, fy, fz = compassNow(x, y, z)
    if c then
        loc = T.toLocal(fx, fy, fz)
        T.pos.x, T.pos.y, T.pos.z, T.dir = loc.x, loc.y, loc.z, headingOf(c)
    end
    T.savePos()
    return { x = T.pos.x, y = T.pos.y, z = T.pos.z, dir = T.dir, mode = here.mode },
        string.format("The saved position was %s block%s off: corrected from GPS to %s (%s in the world), %s.", blocks,
            d == 1 and "" or "s", cellText(T.pos), cellText(x, y, z),
            c and ("facing " .. COMPASS_NAME[c] .. " (from " .. how .. ")") or ("the heading kept (" .. how .. ")"))
end

-- Where the turtle stands by GPS (set as T.pos, not saved)
local function gpsHere()
    local x, y, z = gpsCell()
    if not x then return nil, y end
    local loc = T.toLocal(x, y, z)
    T.pos.x, T.pos.y, T.pos.z = loc.x, loc.y, loc.z
    local c, how, fx, fy, fz = compassNow(x, y, z)
    if not c then return nil, how end
    loc = T.toLocal(fx, fy, fz)
    return { x = loc.x, y = loc.y, z = loc.z, dir = headingOf(c) }, how
end

-- Where the turtle stands in its frame by GPS, and the way it faces: { x, y, z, dir } and how the facing was found ("a
-- scan" or "a step"), or nil and why.
--
-- A wireless modem in the inventory is swapped in for the fix when none is on, and back (T.withGps).  For a start
-- with --here when GPS puts the turtle far from where it was saved (T.startAtHome): the spot becomes home, and the
-- map and the world origin follow, so later checks agree.  The facing comes from a scan, else a step.
function T.gpsHere()
    ensure()
    if not (S.world and S.frame.aligned) then return nil, "no world origin to place it by" end
    local res = table.pack(T.withGps(gpsHere))
    if res.n == 1 and res[1] == nil then
        return nil, "no GPS to ask: no wireless modem on the turtle or in its inventory, or no side to swap one onto"
            .. " (or turtle.gps is false)"
    end
    return table.unpack(res, 1, res.n)
end

--------------------------------------------------------------------------
-- The map: the queries
--------------------------------------------------------------------------
T.map = {}

-- A box as six numbers {x1, y1, z1, x2, y2, z2} (or a table with those fields), the corners in any order:
-- x1, y1, z1, x2, y2, z2 with the low corner first; nil and why if it isn't one.
local function normBox(box)
    local v = box
    if type(box) == "table" and box.x1 ~= nil then v = { box.x1, box.y1, box.z1, box.x2, box.y2, box.z2 } end
    if type(v) ~= "table" then return nil, "a box is { x1, y1, z1, x2, y2, z2 }" end
    for i = 1, 6 do
        if not whole(v[i]) then return nil, "a box is { x1, y1, z1, x2, y2, z2 }, whole numbers" end
    end
    return math.min(v[1], v[4]), math.min(v[2], v[5]), math.min(v[3], v[6]),
           math.max(v[1], v[4]), math.max(v[2], v[5]), math.max(v[3], v[6])
end

-- A box of the turtle's frame as the box of the map's frame that holds it.
local function mapBox(x1, y1, z1, x2, y2, z2)
    local ax, ay, az = toMap(x1, y1, z1)
    local bx, by, bz = toMap(x2, y2, z2)
    return { math.min(ax, bx), math.min(ay, by), math.min(az, bz), math.max(ax, bx), math.max(ay, by), math.max(az, bz) }
end

-- Call fn(cube) for each cube there is that touches the box mb (the map's frame; nil for all), in name order.
local function eachCube(mb, fn)
    local names = {}
    local function inside(e)
        return e.cx >= cubeOf(mb[1]) and e.cx <= cubeOf(mb[4]) and e.cy >= cubeOf(mb[2]) and e.cy <= cubeOf(mb[5])
            and e.cz >= cubeOf(mb[3]) and e.cz <= cubeOf(mb[6])
    end
    if mb then
        local nx, ny, nz = cubeOf(mb[4]) - cubeOf(mb[1]) + 1, cubeOf(mb[5]) - cubeOf(mb[2]) + 1, cubeOf(mb[6]) - cubeOf(mb[3]) + 1
        if nx * ny * nz <= S.count then
            for cx = cubeOf(mb[1]), cubeOf(mb[4]) do
                for cy = cubeOf(mb[2]), cubeOf(mb[5]) do
                    for cz = cubeOf(mb[3]), cubeOf(mb[6]) do
                        local name = cubeName(cx, cy, cz)
                        if S.index[name] then names[#names + 1] = name end
                    end
                end
            end
        else
            for name, e in pairs(S.index) do
                if inside(e) then names[#names + 1] = name end
            end
        end
    else
        for name in pairs(S.index) do names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local e = S.index[name]
        local c = e and getCube(e.cx, e.cy, e.cz, false)
        if c then fn(c) end
        breathe()
        trim()
    end
end

-- A test on a block name from a glob (or a list or set of them); a pattern with no ":" also matches the name without
-- its namespace.  turtlelib's, as for every list of names.
local nameTest = T.nameTest

-- Call visit(code, mx, my, mz) for each cell of cube c inside the box mb (map frame; nil for all of it).
local function eachCell(c, mb, visit)
    local x0, y0, z0 = c.cx * CUBE, c.cy * CUBE, c.cz * CUBE
    local lx1, lx2 = mb and math.max(mb[1] - x0, 0) or 0, mb and math.min(mb[4] - x0, CUBE - 1) or CUBE - 1
    local ly1, ly2 = mb and math.max(mb[2] - y0, 0) or 0, mb and math.min(mb[5] - y0, CUBE - 1) or CUBE - 1
    local lz1, lz2 = mb and math.max(mb[3] - z0, 0) or 0, mb and math.min(mb[6] - z0, CUBE - 1) or CUBE - 1
    for lz = lz1, lz2 do
        for ly = ly1, ly2 do
            for lx = lx1, lx2 do
                visit(codeOf(c, cellIndex(lx, ly, lz)), x0 + lx, y0 + ly, z0 + lz)
            end
        end
    end
end

-- Make the map ready for a query: nil and why if it's unaligned.
local function ready()
    ensure()
    if not S.frame.aligned then return nil, UNALIGNED end
    return true
end

-- What the map holds at x, y, z (turtle frame): the block's name, its state table if inspected, and when it was last
-- seen (seconds); nil and why if never seen.
--
-- Air is "minecraft:air".  An unaligned map gives nil and why too.
function T.map.get(x, y, z)
    local ok, why = ready()
    if not ok then return nil, why end
    local name, st, when = getCell(toMap(x, y, z))
    if not name then return nil, "not in the map" end
    return name, st and parseState(st) or nil, when
end

-- Note a cell in the map by hand: the block `name` (nil: forget it) at x, y, z of the turtle's frame, with
-- its state table if it's known.  True, or nil and why.  (Digs, placements, moves and scans note themselves.)
--
-- A nil state keeps the state the cell had, even under a new name: a level or a facing a look read stays.  An empty
-- table clears it: T.map.set(x, y, z, "minecraft:lava", {}) notes lava with no known state (a cell once seen flowing,
-- now a source, say), and T.map.get gives no state for it until a look reads one.
function T.map.set(x, y, z, name, state)
    local ok, why = ready()
    if not ok then return nil, why end
    if not (whole(x) and whole(y) and whole(z)) then return nil, "map.set wants a cell of whole numbers" end
    setLocal(x, y, z, name, state, true)
    settle(false)
    return true
end

-- The cubes that hold something, grouped by column: "cx,cz" -> their cy, highest first.
local function columnsOf()
    local columns = {}
    for _, e in pairs(S.index) do
        local key = e.cx .. "," .. e.cz
        columns[key] = columns[key] or {}
        table.insert(columns[key], e.cy)
    end
    for _, list in pairs(columns) do table.sort(list, function(a, b) return a > b end) end
    return columns
end

-- The highest solid cell of the column mx, mz (map frame) between my-heights lo and hi: its y and name.
local function columnTop(columns, mx, mz, lo, hi)
    local cx, cz = cubeOf(mx), cubeOf(mz)
    for _, cy in ipairs(columns[cx .. "," .. cz] or {}) do
        if cy * CUBE + CUBE - 1 >= lo and cy * CUBE <= hi then
            local c = getCube(cx, cy, cz, false)
            if c then
                local top = math.min(hi, cy * CUBE + CUBE - 1) - cy * CUBE
                local bottom = math.max(lo, cy * CUBE) - cy * CUBE
                for ly = top, bottom, -1 do
                    local code = codeOf(c, cellIndex(mx - cx * CUBE, ly, mz - cz * CUBE))
                    if code > AIR_CODE and not NONSOLID[codeName(c, code)] then return cy * CUBE + ly, codeName(c, code) end
                end
            end
        end
    end
    return nil
end

-- The y of the highest solid cell known in the column x, z (not air, water, lava or fire), and its name;
-- nil and why if the map knows none.  lo and hi (optional) keep to the cells from y lo up to y hi.
function T.map.top(x, z, lo, hi)
    local ok, why = ready()
    if not ok then return nil, why end
    local mx, _, mz = toMap(x, 0, z)
    local dy = S.frame.dy
    local my, name = columnTop(columnsOf(), mx, mz, lo and lo + dy or -math.huge, hi and hi + dy or math.huge)
    trim()
    if not my then return nil, "no solid block known in that column" end
    return my - S.frame.dy, name
end

-- The cells in the box (whole map if none) whose block name matches the glob, nearest first: a list of {x, y, z, name}, and
-- true if cut to `limit` (default 500).
--
-- The glob may leave out the namespace ("*_stairs", "stone").  Nil and why if the map is unaligned.
function T.map.find(pattern, box, limit)
    local ok, why = ready()
    if not ok then return nil, why end
    local mb
    if box ~= nil then
        local x1, y1, z1, x2, y2, z2 = normBox(box)
        if not x1 then return nil, y1 end
        mb = mapBox(x1, y1, z1, x2, y2, z2)
    end
    local test = nameTest(pattern)
    local found, cut = {}, false
    eachCube(mb, function(c)
        local want = {}
        if test(AIR) then want[AIR_CODE] = true end
        for i, name in ipairs(c.pal) do
            if test(name) then want[i + 1] = true end
        end
        if next(want) == nil then return end
        eachCell(c, mb, function(code, mx, my, mz)
            if want[code] then
                if #found >= MAX_FOUND then cut = true; return end
                local x, y, z = fromMap(mx, my, mz)
                found[#found + 1] = { x = x, y = y, z = z, name = codeName(c, code) }
            end
        end)
    end)
    local px, py, pz = T.pos.x, T.pos.y, T.pos.z
    for _, f in ipairs(found) do f.d = math.abs(f.x - px) + math.abs(f.y - py) + math.abs(f.z - pz) end
    table.sort(found, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a.z < b.z
    end)
    limit = limit or 500
    if #found > limit then
        cut = true
        for i = #found, limit + 1, -1 do found[i] = nil end
    end
    for _, f in ipairs(found) do f.d = nil end
    return found, cut
end

-- How many cells inside the box (the whole map if none) hold a block whose name matches the glob (as in
-- T.map.find).  Nil and why if the map is unaligned.
function T.map.count(pattern, box)
    local ok, why = ready()
    if not ok then return nil, why end
    local mb
    if box ~= nil then
        local x1, y1, z1, x2, y2, z2 = normBox(box)
        if not x1 then return nil, y1 end
        mb = mapBox(x1, y1, z1, x2, y2, z2)
    end
    local test = nameTest(pattern)
    local n = 0
    eachCube(mb, function(c)
        local want = {}
        if test(AIR) then want[AIR_CODE] = true end
        for i, name in ipairs(c.pal) do
            if test(name) then want[i + 1] = true end
        end
        if next(want) == nil then return end
        eachCell(c, mb, function(code)
            if want[code] then n = n + 1 end
        end)
    end)
    return n
end

-- A box for heights and slice: the one given, or 17 by 17 about the turtle (and 64 up and down).
-- x1, y1, z1, x2, y2, z2, or nil and why.
local function viewBox(box)
    if box == nil then
        local p = T.pos
        return p.x - 8, p.y - 64, p.z - 8, p.x + 8, p.y + 64, p.z + 8
    end
    local x1, y1, z1, x2, y2, z2 = normBox(box)
    if not x1 then return nil, y1 end
    if x2 - x1 + 1 > MAX_SIDE or z2 - z1 + 1 > MAX_SIDE then
        return nil, "a view is at most " .. MAX_SIDE .. " by " .. MAX_SIDE .. " cells across"
    end
    return x1, y1, z1, x2, y2, z2
end

-- A height map of the box (17 by 17 about the turtle if none) as text: each column's highest solid y, "." where none is known.
--
-- Rows run from the box's high z down to its low z, columns from low x to high.  Nil and why if the map is unaligned.
function T.map.heights(box)
    local ok, why = ready()
    if not ok then return nil, why end
    local x1, y1, z1, x2, y2, z2 = viewBox(box)
    if not x1 then return nil, y1 end
    local columns = columnsOf()
    local rows, width = {}, 1
    for z = z2, z1, -1 do
        local row = {}
        for x = x1, x2 do
            local mx, _, mz = toMap(x, 0, z)
            local _, my1 = toMap(x, y1, z)
            local _, my2 = toMap(x, y2, z)
            local my = columnTop(columns, mx, mz, math.min(my1, my2), math.max(my1, my2))
            row[#row + 1] = my and tostring(my - S.frame.dy) or "."
            width = math.max(width, #row[#row])
        end
        rows[#rows + 1] = { z = z, cells = row }
        breathe()
        trim()
    end
    local zw = math.max(#tostring(z1), #tostring(z2))
    local out = { string.format("highest solid y; x %d to %d across, z %d down to %d (rows)", x1, x2, z2, z1) }
    for _, r in ipairs(rows) do
        local cells = {}
        for i, v in ipairs(r.cells) do cells[i] = text.padLeft(v, width) end
        out[#out + 1] = "z" .. text.padLeft(tostring(r.z), zw) .. " " .. table.concat(cells, " ")
    end
    return table.concat(out, "\n")
end

-- The layer at height y in the box (17 by 17 about the turtle if none) as text, a character a cell, with a legend of the symbols.
--
-- "." is air, "?" never seen, "~" water, "^" lava, any other symbol a block listed after.  Rows run from the box's high z
-- down to its low z, columns from low x to high.  Nil and why if the map is unaligned.
function T.map.slice(y, box)
    local ok, why = ready()
    if not ok then return nil, why end
    if not whole(y) then return nil, "slice wants a whole y" end
    local x1, _, z1, x2, _, z2 = viewBox(box)
    if not x1 then return nil, z1 end
    local symbols, legend, nextSymbol = {}, {}, 1
    local out = { string.format("y = %d; x %d to %d across, z %d down to %d (rows)", y, x1, x2, z2, z1) }
    local zw = math.max(#tostring(z1), #tostring(z2))
    for z = z2, z1, -1 do
        local row = {}
        for x = x1, x2 do
            local name = getCell(toMap(x, y, z))
            local ch
            if not name then
                ch = "?"
            elseif FIXED_SYMBOLS[name] then
                ch = FIXED_SYMBOLS[name]
            else
                ch = symbols[name]
                if not ch then
                    ch = nextSymbol <= #SYMBOLS and SYMBOLS:sub(nextSymbol, nextSymbol) or "*"
                    nextSymbol = nextSymbol + 1
                    symbols[name] = ch
                    legend[#legend + 1] = ch .. " " .. name
                end
            end
            row[#row + 1] = ch
        end
        out[#out + 1] = "z" .. text.padLeft(tostring(z), zw) .. " " .. table.concat(row)
        breathe()
        trim()
    end
    for _, l in ipairs(legend) do out[#out + 1] = l end
    return table.concat(out, "\n")
end

--------------------------------------------------------------------------
-- The map: keeping it
--------------------------------------------------------------------------

-- Write what has changed to disk now (it is written in batches as it goes).  True, or false and why.
--
-- When the map is over its cap with only the cubes it keeps left (see T.map.pin), it is true and that, said.
function T.map.flush()
    ensure()
    local ok, why = flush()
    trim()
    if ok and S.over then return true, S.over end
    return ok, why
end

-- What the map takes: { cubes, bytes, cap, unsaved, aligned, kept, pins, over, dimension }: how many cubes, how many bytes
-- they take on disk, the most it may take, how many cubes have changes not written, and whether it is aligned.
--
-- kept is how many cubes the cap never drops (protected areas, pinned boxes, home), pins how many boxes are pinned, and
-- over, when the map is over its cap with only kept cubes left to drop, says so (nil otherwise).  dimension is the
-- dimension whose map it is (each has its own, in .map/<dimension>/, capped on its own).
function T.map.stats()
    ensure()
    local _, kept = keptCubes()
    return { cubes = S.count, bytes = S.bytes, cap = capBytes(), unsaved = S.ndirty, aligned = S.frame.aligned, kept = kept,
             pins = #S.pins, over = S.over, dimension = S.dim }
end

-- Keep the cubes of a box (six numbers in the turtle's frame, or x1 to z2 fields) when the map is over its cap.  True,
-- or nil and why.
--
-- The cap drops the cubes unseen longest; it never drops a pinned box's, a protected area's or home's.  Pins are kept
-- beside the map (.map/<dimension>/pins) in its own frame, so a re-zero doesn't move them; T.map.unpin lets one go.
function T.map.pin(box)
    local ok, why = ready()
    if not ok then return nil, why end
    local x1, y1, z1, x2, y2, z2 = normBox(box)
    if not x1 then return nil, y1 end
    local mb = mapBox(x1, y1, z1, x2, y2, z2)
    for _, p in ipairs(S.pins) do
        if p[1] == mb[1] and p[2] == mb[2] and p[3] == mb[3] and p[4] == mb[4] and p[5] == mb[5] and p[6] == mb[6] then return true end
    end
    S.pins[#S.pins + 1] = mb
    local saved, err = savePins()
    if not saved then
        S.pins[#S.pins] = nil
        return nil, "couldn't save the pins: " .. tostring(err)
    end
    return true
end

-- Let a pinned box go (the same six numbers T.map.pin was given), or every pin with no box.  True, or false and why.
function T.map.unpin(box)
    local ok, why = ready()
    if not ok then return false, why end
    if box == nil then
        S.pins = {}
        if savePins() then return true end
        return false, "couldn't save the pins"
    end
    local x1, y1, z1, x2, y2, z2 = normBox(box)
    if not x1 then return false, y1 end
    local mb = mapBox(x1, y1, z1, x2, y2, z2)
    for i, p in ipairs(S.pins) do
        if p[1] == mb[1] and p[2] == mb[2] and p[3] == mb[3] and p[4] == mb[4] and p[5] == mb[5] and p[6] == mb[6] then
            table.remove(S.pins, i)
            savePins()
            return true
        end
    end
    return false, "no pinned box " .. table.concat({ x1, y1, z1, x2, y2, z2 }, ",")
end

-- Throw the map away (the dimension's the turtle is in): every cube (and every pin) is deleted.  An unaligned map becomes aligned again, with the turtle's
-- frame as its own (and the world origin is forgotten, as it was set against the old frame).
function T.map.clear()
    ensure()
    local names = {}
    for name in pairs(S.index) do names[#names + 1] = name end
    for _, name in ipairs(names) do dropCube(name) end
    S.cells, S.ndirty, S.firstDirty, S.over = 0, 0, nil, nil
    S.pins = {}
    savePins()
    if not S.frame.aligned then
        S.frame, S.world = { t = 0, dx = 0, dy = 0, dz = 0, aligned = true }, nil
        saveFrame()
    end
    return true
end

-- The frame the map is in relation to the turtle's: { turns, dx, dy, dz, aligned } (see T.alignMap).
function T.map.frame()
    ensure()
    local f = S.frame
    return { turns = f.t, dx = f.dx, dy = f.dy, dz = f.dz, aligned = f.aligned }
end

-- A point of the turtle's frame in the map's: mx, my, mz (T.map.frame says how they relate).
function T.map.toMap(x, y, z)
    ensure()
    return toMap(x, y, z)
end

-- A point of the map's frame in the turtle's: x, y, z.
function T.map.fromMap(mx, my, mz)
    ensure()
    return fromMap(mx, my, mz)
end

-- The cube at cx, cy, cz (map frame) as its 4096 bytes and its palette, for code that reads many cells at once; nil if there is none.
--
-- A cell's cube is its map coordinate divided by 16, rounded down.  string.byte(bytes, (ly * 16 + lz) * 16 + lx + 1) is
-- the cell at lx, ly, lz in the cube: 0 never seen, 1 air, 2 and up palette[code - 1].
function T.map.cube(cx, cy, cz)
    ensure()
    local c = getCube(cx, cy, cz, false)
    if not c then return nil end
    encode(c)                                  -- (the changes waiting go into the bytes)
    local pal = {}
    for i, n in ipairs(c.pal) do pal[i] = n end
    return c.data, pal
end

--------------------------------------------------------------------------
-- The dimension (ADR-0023 D1)
--
-- The setting turtle.dimension names it ("overworld", "nether", "end"), or
-- is "auto" (the default): then the mod says, when ccnix-mod gives Lua the
-- dimension (a global ccnixmod with a dimension function), else the blocks
-- round the turtle do.  Blocks that occur naturally in one dimension only
-- count for it: what the turtle sees next to it (up, down and ahead: no
-- fuel, no turning) and, when that isn't enough, what the map has within
-- 16 blocks.  A clear majority decides; too few, or a near tie, is the
-- overworld, not sure.  A decision is kept for the boot (the turtle can't
-- change dimension without being carried, which restarts it); one it isn't
-- sure of is made again once the turtle is 16 blocks from where it was.
--------------------------------------------------------------------------

local DIMENSION_SETTING = "turtle.dimension"
-- The dimensions by the names given for them (the game's too)
local DIMENSION_OF = { overworld = "overworld", nether = "nether", the_nether = "nether", ["end"] = "end", the_end = "end" }
-- ...and by the mod's resource names
local MOD_DIMENSION = { ["minecraft:overworld"] = "overworld", ["minecraft:the_nether"] = "nether", ["minecraft:the_end"] = "end" }
-- Blocks that occur naturally in one dimension only, and that dimension (water can't be placed in the nether)
local NATURAL = {}
for _, n in ipairs({ "netherrack", "basalt", "blackstone", "soul_sand", "soul_soil", "crimson_nylium", "warped_nylium",
                     "nether_quartz_ore", "nether_gold_ore" }) do
    NATURAL["minecraft:" .. n] = "nether"
end
NATURAL["minecraft:end_stone"] = "end"
for _, n in ipairs({ "stone", "deepslate", "tuff", "dirt", "grass_block", "granite", "diorite", "andesite", "water" }) do
    NATURAL["minecraft:" .. n] = "overworld"
end
local DIMENSION_ORDER = { "overworld", "nether", "end" }
local NEAR = 16                               -- how far round the turtle the map's blocks count, and how far it goes before
                                              -- a decision it wasn't sure of is made again
local LOOK_DECIDES = 2                        -- the look alone decides with this many for one dimension and none for another
local FEWEST, MAJORITY = 4, 2                 -- else: at least this many for one, and this many times the next

local wroteCfg                                -- the T.cfg.dimension this copy wrote (one a program set differs)

-- The dimension's name ("nether" for "minecraft:the_nether" too), or nil.
local function dimensionName(name)
    if type(name) ~= "string" then return nil end
    local _, after = text.cut(name, ":")
    return DIMENSION_OF[after or name]
end

-- The look next to the turtle: the counts by dimension and the names seen ({ up, down, ahead }).  Raw inspects: nothing
-- turns, nothing goes in the map.
local function lookNear()
    local counts, names = {}, {}
    for _, fn in ipairs({ "inspectUp", "inspectDown", "inspect" }) do
        local f = turtle and turtle[fn]
        local ok, seen, data = false, false, nil
        if type(f) == "function" then ok, seen, data = pcall(f) end
        local name = ok and seen and type(data) == "table" and data.name or nil
        names[#names + 1] = name or AIR
        local d = name and NATURAL[name]
        if d then counts[d] = (counts[d] or 0) + 1 end
    end
    return counts, names
end

-- The map's blocks within NEAR of the turtle that count for a dimension: the counts by dimension, or nil if the map
-- has none to give (unaligned, or no cubes).  The map loaded now is the one read: the caller has it ready.
local function mapNear()
    if not (S.frame and S.frame.aligned) or S.count == 0 then return nil end
    local p = T.pos
    local mb = mapBox(p.x - NEAR, p.y - NEAR, p.z - NEAR, p.x + NEAR, p.y + NEAR, p.z + NEAR)
    local counts = {}
    eachCube(mb, function(c)
        local want = {}
        for i, name in ipairs(c.pal) do
            if NATURAL[name] then want[i + 1] = NATURAL[name] end
        end
        if next(want) == nil then return end
        eachCell(c, mb, function(code)
            local d = want[code]
            if d then counts[d] = (counts[d] or 0) + 1 end
        end)
    end)
    return counts
end

-- The counts as text: "nether 5, overworld 1" (most first), or "none".
local function countsText(counts)
    local list = {}
    for _, d in ipairs(DIMENSION_ORDER) do
        if (counts[d] or 0) > 0 then list[#list + 1] = d end
    end
    table.sort(list, function(a, b) return counts[a] > counts[b] end)
    for i, d in ipairs(list) do list[i] = d .. " " .. counts[d] end
    return #list > 0 and table.concat(list, ", ") or "none"
end

-- The dimension the counts give: the most counted (nil: none), and whether that's sure.  `alone` is for the look's
-- three cells, which decide only when two or more agree and none disagrees.
local function byCounts(counts, alone)
    local best, top, second = nil, 0, 0
    for _, d in ipairs(DIMENSION_ORDER) do
        local n = counts[d] or 0
        if n > top then best, top, second = d, n, top
        elseif n > second then second = n end
    end
    if not best then return nil, false end
    if alone then return best, top >= LOOK_DECIDES and second == 0 end
    return best, top >= FEWEST and top >= MAJORITY * second
end

-- Decide the dimension by the mod or the blocks: dim and info (as T.dimension gives).  mapCounts() gives the map's
-- counts near the turtle (nil: none), asked only when the look doesn't decide; `fallback` is the dimension when it
-- isn't sure (the overworld unless told).
local function decideDimension(mapCounts, fallback)
    local api = rawget(_G, "ccnixmod")
    local info = {}
    if type(api) == "table" and type(api.dimension) == "function" then
        local ok, res = pcall(api.dimension)
        if ok and MOD_DIMENSION[res] then
            info.from, info.mod, info.sure = "the mod", res, true
            info.said = "in the " .. MOD_DIMENSION[res] .. ", from the mod"
            return MOD_DIMENSION[res], info
        end
        info.mod = ok and res or nil
        info.modWhy = ok and ("the mod says " .. tostring(res) .. ", which isn't the overworld, the nether or the end: "
            .. "going by the blocks") or ("the mod's dimension failed (" .. tostring(res) .. "): going by the blocks")
    end
    local look, names = lookNear()
    info.look, info.counts = names, look
    local dim, sure = byCounts(look, true)
    if sure then
        info.from, info.sure = "the blocks next to it", true
        info.said = "in the " .. dim .. ", from the blocks round it"
        return dim, info
    end
    local near = mapCounts and mapCounts() or nil
    local counts = {}
    for _, d in ipairs(DIMENSION_ORDER) do
        local n = (look[d] or 0) + (near and near[d] or 0)
        if n > 0 then counts[d] = n end
    end
    info.near, info.counts = near, counts
    dim, sure = byCounts(counts, false)
    if sure then
        info.from, info.sure = near and "the blocks round it and the map's near it" or "the blocks next to it", true
        info.said = "in the " .. dim .. ", from the blocks round it"
        return dim, info
    end
    fallback = fallback or "overworld"
    local why = (dim == nil or counts[dim] < FEWEST) and "too few blocks round it to tell" or "a near tie"
    info.sure, info.from = false, "the blocks round it"
    info.why = why .. " (" .. countsText(counts) .. "): taken as the " .. fallback .. "; the setting " .. DIMENSION_SETTING
        .. " names it"
    info.said = "in the " .. fallback .. "? not sure: " .. why .. " (" .. DIMENSION_SETTING .. " names it)"
    return fallback, info
end

-- The setting's dimension: the name, or nil for auto; and a note when it's neither a dimension nor auto.
local function settingDimension()
    local v = T.setting(DIMENSION_SETTING, "auto",
        "The dimension the turtle is in: overworld, nether, end, or auto (the mod says, else the blocks round it)")
    if v == nil or v == "auto" then return nil end
    local d = dimensionName(v)
    if d then return d end
    return nil, DIMENSION_SETTING .. " is " .. tostring(v) .. ", not overworld, nether, end or auto: going by the blocks"
end

-- The decision kept on the turtle table (for every copy of the library), or nil.
function holderDimension()
    return (turtle or _G)._ccnixDimension
end

-- The dimension now: dim, how ("set", "cfg" or "auto") and info.  The decision kept (on the turtle table, for every copy
-- of the library) is used unless `again`, or it wasn't sure and the turtle has gone NEAR blocks since.  A T.cfg.dimension
-- the program set itself is the answer, but not `forMap`: the map goes by the setting or the blocks, and the
-- program's T.cfg.dimension is left as it is.
local function dimensionNow(again, mapCounts, fallback, forMap)
    local named, bad = settingDimension()
    local own = T.cfg.dimension ~= nil and T.cfg.dimension ~= wroteCfg and dimensionName(T.cfg.dimension) or nil
    local dim, how, info
    if named then
        dim, how, info = named, "set", { said = "in the " .. named .. " (" .. DIMENSION_SETTING .. ")", sure = true }
    elseif own and not forMap then
        dim, how, info = own, "cfg", { said = "in the " .. own .. " (T.cfg.dimension)", sure = true }
    else
        local keeper = turtle or _G
        local kept = holderDimension()
        local p = T.pos
        local moved = kept and math.max(math.abs(p.x - kept.at.x), math.abs(p.y - kept.at.y), math.abs(p.z - kept.at.z))
        if kept and not again and (kept.info.sure or moved < NEAR) then
            dim, info = kept.dim, kept.info
        else
            dim, info = decideDimension(mapCounts, fallback)
            keeper._ccnixDimension = { dim = dim, info = info, at = { x = p.x, y = p.y, z = p.z } }
        end
        how = "auto"
        if bad then info.setting = bad end
    end
    if not own then
        wroteCfg = dim
        rawset(T.cfg, "dimension", dim)
    end
    return dim, how, info
end

-- The dimension whose map to open (ensure's): the dimension now.  When the look doesn't decide, the map in use is read
-- for the blocks near the turtle: the one open, else the one .map/dimension names, else the old one straight in .map/
-- (moved into its dimension's folder once that is decided).  Not sure, it is the dimension of the map in use, if any.
function mapDimension(base)
    local function evidence()
        if not S.dir then
            local last, lastUnsure = lastDimension(base)
            openDir(last and fs.combine(base, last) or base)
            S.dim, S.unsure = last, lastUnsure and last or nil
        end
        return mapNear()
    end
    local dim, _, info = dimensionNow(false, evidence, S.dim or lastDimension(base), true)
    return dim, info.sure ~= false
end

-- Say that the map changed with the dimension.
function switchedTo(from, to)
    local kept = holderDimension()
    local said = kept and kept.info and kept.info.said or ("in the " .. to)
    S.switched = "The turtle is " .. said .. ": the map is the " .. to .. "'s now (the " .. from .. "'s is kept)."
    print(S.switched)
end

-- The dimension the turtle is in: "overworld", "nether" or "end", how it was decided ("set": the setting turtle.dimension;
-- "auto": by the mod or the blocks round it; "cfg": T.cfg.dimension set by the program), and info.
--
-- The setting turtle.dimension (`sysctl turtle.dimension=nether`) names it; "auto" (the default) asks the mod when it
-- gives Lua the dimension, else goes by blocks that occur naturally in one dimension only: netherrack, basalt,
-- blackstone, soul sand and soil, the nylium and the nether ores for the nether; end stone for the end; stone,
-- deepslate, tuff, dirt, grass, granite, diorite, andesite and water for the overworld.  What the turtle sees next to it
-- (up, down, ahead: no fuel, no turning) decides when two or three agree; else the map's blocks within 16 count too, and
-- a clear majority decides.  Too few, or a near tie, is the overworld (or the dimension of the map in use), not sure
-- (info.sure false, info.why says).  Info is { said (a line: "in the nether, from the blocks round it"), sure, from,
-- counts, look (the names seen), near (the map's counts), why, map (the dimension whose map is in use) }.
-- T.cfg.dimension follows it, so T.darkCells and T.planLights use it.  A sure decision is kept for the boot; one it
-- wasn't sure of is made again at the next call, and 16 blocks on.  opts.again decides again.  The map is the
-- dimension's own (ADR-0023 D2): when the answer changes, the map changes with it, and it says so.  A build of nether
-- blocks in the overworld is what auto can get wrong: the setting is there for it.
function T.dimension(opts)
    local badOpts = T.checkOpts("dimension", opts, { "again" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    ensure()
    local kept = holderDimension()
    if opts.again or (kept and kept.info.sure == false) then
        dimensionNow(true, mapNear, S.dim)
        ensure()                                 -- (the map follows a new answer)
    end
    local dim, how, info = dimensionNow(false, mapNear, S.dim)
    info.map = S.dim
    return dim, how, info
end

--------------------------------------------------------------------------
-- Scans
--------------------------------------------------------------------------

-- Read a scanner's entries taken at the turtle's place px,py,pz facing dir with radius r: { ["x,y,z"] = name } in the
-- turtle's frame, the same names by their offset in the scan (for the map), and how many.  Nil and why if the
-- entries carry no r, u and f.
local function readEntries(entries, r, px, py, pz, dir)
    local ahead, right = T.DELTA[dir], T.DELTA[(dir + 1) % 4]
    local w = 2 * r + 1
    local cells, named, n = {}, {}, 0
    for i, e in ipairs(entries) do
        if i % 256 == 0 then breathe(256) end
        local er, eu, ef = round(e.r), round(e.u), round(e.f)
        if not (er and eu and ef) then
            return nil, "the scan's entries carry no r, u and f (right, up, forward): this scanner is too old for T.scan"
        end
        if (er ~= 0 or eu ~= 0 or ef ~= 0) and type(e.name) == "string" then
            local dx, dz = ef * ahead[1] + er * right[1], ef * ahead[3] + er * right[3]
            if math.abs(dx) <= r and math.abs(dz) <= r and math.abs(eu) <= r then
                cells[(px + dx) .. "," .. (py + eu) .. "," .. (pz + dz)] = e.name
                named[((eu + r) * w + (dz + r)) * w + (dx + r)] = e.name
                n = n + 1
            end
        end
    end
    return cells, named, n
end

-- Put a scan's blocks (by their offset, from readEntries) in the map: every cell of the cube of side 2r + 1 about
-- px,py,pz, the ones no block was listed for as air unless `air` is false.
local function mergeNamed(named, r, px, py, pz, air)
    local w = 2 * r + 1
    S.now = clock()
    for dz = -r, r do
        for dy = -r, r do
            for dx = -r, r do
                local name = named[((dy + r) * w + (dz + r)) * w + (dx + r)]
                if name then
                    setLocal(px + dx, py + dy, pz + dz, name, nil, true)
                elseif air then
                    setLocal(px + dx, py + dy, pz + dz, AIR, nil, true)
                end
            end
        end
        breathe(w * w)
    end
    settle(true)
end

-- Why a scan of radius r over 8 is refused: what it costs.
local function costly(r)
    return "a scan of radius " .. r .. " costs a lot of fuel (16 once cost about 5300; 8 or less is cheap); pass { force = true } to do it"
end

-- Geo-scan around the turtle (radius r, default 8; over 8 needs opts.force) into the map: { ["x,y,z"] = name } in the turtle's frame, and an info table.
--
-- opts: force; map = false (leave the map alone); air = false (don't note the cells the scan lists no block for as air).  The info
-- table is { radius, blocks, fuel (paid), merged, why (if not merged) }; nil and why if it can't scan.  The scanner is put on for the scan (T.withPeripheral: the chunk controller stays on) and asked again while it cools
-- down.  The cells come from each entry's r, u and f (right, up and forward of the turtle) and the turtle's heading.  A
-- radius over 8 costs a lot of fuel (16 once cost about 5300; 8 or less is cheap), so it's refused unless forced.
function T.scan(r, opts)
    local badOpts = T.checkOpts("scan", opts, { "air", "force", "map" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    r = r or MAX_RADIUS
    if not (whole(r) and r >= 1) then return nil, "the radius of a scan is a whole number from 1" end
    if r > MAX_RADIUS and not opts.force then
        return nil, costly(r)
    end
    ensure()
    local fuel0 = turtle.getFuelLevel and turtle.getFuelLevel()
    local px, py, pz, dir = T.pos.x, T.pos.y, T.pos.z, T.dir
    local entries, why = rawScan(r)
    if not entries then return nil, why end
    local cells, named, n = readEntries(entries, r, px, py, pz, dir)
    if not cells then return nil, named end
    local fuel1 = turtle.getFuelLevel and turtle.getFuelLevel()
    local info = { radius = r, blocks = n, merged = false }
    if type(fuel0) == "number" and type(fuel1) == "number" then info.fuel = fuel0 - fuel1 end
    if opts.map == false then
        info.why = "left out of the map (opts.map is false)"
    elseif not S.frame.aligned then
        info.why = UNALIGNED
    else
        mergeNamed(named, r, px, py, pz, opts.air ~= false)
        info.merged = true
    end
    return cells, info
end

-- Put a scan somebody else took, here, in the map: true and the number of blocks in it, or nil and why.
--
-- entries is the list a geo scanner gives (each with name, r, u and f: right, up and forward of the turtle), radius r
-- (default 8) the scan's, and it was taken where the turtle stands and faces now.  The cells it lists no block for are
-- noted as air unless opts.air is false.  For a program that does its own scanning (mine) and wants the map to know
-- what it saw; T.scan does the whole job when the entries don't matter.  An unaligned map takes nothing.
function T.mergeScan(entries, r, opts)
    local badOpts = T.checkOpts("mergeScan", opts, { "air" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    r = r or MAX_RADIUS
    if type(entries) ~= "table" then return nil, "mergeScan wants the list of entries a scanner gave" end
    if not (whole(r) and r >= 1) then return nil, "the radius of a scan is a whole number from 1" end
    ensure()
    if not S.frame.aligned then return nil, UNALIGNED end
    local cells, named, n = readEntries(entries, r, T.pos.x, T.pos.y, T.pos.z, T.dir)
    if not cells then return nil, named end
    mergeNamed(named, r, T.pos.x, T.pos.y, T.pos.z, opts.air ~= false)
    return true, n
end

-- The centres of the scans that tile [lo, hi] along one axis with scans of radius r.
local function centres(lo, hi, r)
    local len, step = hi - lo + 1, 2 * r + 1
    if len <= step then return { math.floor((lo + hi) / 2) } end
    local out = {}
    for i = 0, math.ceil(len / step) - 1 do out[#out + 1] = math.min(lo + r + i * step, hi - r) end
    return out
end

-- Scan a whole box ({x1, y1, z1, x2, y2, z2}, turtle frame) with radius-8 scans side by side, nearest next, going to
-- each with opts.move ({ path = true, dig = true } digs): { tiles, scanned, failed, partial }.
--
-- It goes to each scan's centre first (T.moveTo with opts.move, default { path = true, scan = false }: round what's in
-- the way; { path = true, dig = true } digs); a centre it can't get to (solid, or no way there) is scanned from where it
-- got to when the centre is within the scan from there, and listed in partial as { x, y, z, from, why }.  opts.radius
-- for less (over 8 is refused, as T.scan says why, unless opts.force: 8 or less is cheap).  Refuses a box that takes
-- over 27 scans unless opts.force.  failed lists { x, y, z, why } for the scans not made; nil and why if the box is no
-- good.
function T.scanBox(box, opts)
    local badOpts = T.checkOpts("scanBox", opts, { "force", "move", "radius" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    local x1, y1, z1, x2, y2, z2 = normBox(box)
    if not x1 then return nil, y1 end
    local r = opts.radius or MAX_RADIUS
    if not (whole(r) and r >= 1) then return nil, "the radius of a scan is a whole number from 1" end
    if r > MAX_RADIUS and not opts.force then
        return nil, costly(r)
    end
    local tiles = {}
    for _, cx in ipairs(centres(x1, x2, r)) do
        for _, cy in ipairs(centres(y1, y2, r)) do
            for _, cz in ipairs(centres(z1, z2, r)) do tiles[#tiles + 1] = { x = cx, y = cy, z = cz } end
        end
    end
    if #tiles > MAX_TILES and not opts.force then
        return nil, "that box takes " .. #tiles .. " scans (at most " .. MAX_TILES .. " unless forced): scan it in parts"
    end
    local report = { tiles = #tiles, scanned = 0, failed = {}, partial = {} }
    local move = opts.move or { path = true, scan = false }
    local here = T.here()
    while #tiles > 0 do
        local best = 1
        for i = 2, #tiles do
            if T.dist(here, tiles[i]) < T.dist(here, tiles[best]) then best = i end
        end
        local t = table.remove(tiles, best)
        local ok, why = T.moveTo(t.x, t.y, t.z, move)
        local at = T.here()
        local near = not ok and math.max(math.abs(at.x - t.x), math.abs(at.y - t.y), math.abs(at.z - t.z)) <= r
        if ok or near then
            local cells, info = T.scan(r, { force = opts.force })
            if cells then
                report.scanned = report.scanned + 1
                if near then
                    report.partial[#report.partial + 1] = { x = t.x, y = t.y, z = t.z, from = { x = at.x, y = at.y, z = at.z },
                                                            why = why }
                end
            else
                report.failed[#report.failed + 1] = { x = t.x, y = t.y, z = t.z, why = info }
                break
            end
        else
            report.failed[#report.failed + 1] = { x = t.x, y = t.y, z = t.z, why = why }
        end
        here = T.here()
    end
    for _, t in ipairs(tiles) do
        report.failed[#report.failed + 1] = { x = t.x, y = t.y, z = t.z, why = "not tried: the scans stopped" }
    end
    return report
end

--------------------------------------------------------------------------
-- Inspecting: block states
--------------------------------------------------------------------------

-- Look at the cell x, y, z in direction d from where the turtle is, and note what's there.  The name and state.
local function lookAt(x, y, z, d)
    local found, data = T.look(d)
    ensure()
    if found and type(data) == "table" and data.name then
        if S.frame.aligned then setLocal(x, y, z, data.name, data.state or {}, true) end
        return data.name, data.state
    end
    if S.frame.aligned then setLocal(x, y, z, AIR, nil, true) end
    return AIR, nil
end

-- Go next to the cell x, y, z, inspect it and note its block and state in the map: name, state table (nil if none), or nil and why.
--
-- The state (a stair's facing, a slab's half) is what a scan can't give.  opts.move is passed to T.moveTo (dig and so on);
-- without it the turtle goes round what is in the way with the path finder ({ path = true, scan = false }).
function T.inspectAt(x, y, z, opts)
    local badOpts = T.checkOpts("inspectAt", opts, { "move" })
    if badOpts then return nil, badOpts end
    opts = opts or {}
    local move = opts.move or INSPECT_MOVE
    if not (whole(x) and whole(y) and whole(z)) then return nil, "inspectAt wants a cell of whole numbers" end
    ensure()
    local mapped = S.frame.aligned
    local options = {}
    for _, d in ipairs(NEIGHBOURS) do
        local v = T.DELTA[d]
        local c = { x = x + v[1], y = y + v[2], z = z + v[3], d = T.OPP[d] }
        local known = mapped and getCell(toMap(c.x, c.y, c.z))
        -- where the turtle already is first; then cells known to be air, the unknown, and (to be tried last) water and lava
        c.rank = T.at(c) and 0 or (known and AIRS[known] and 1) or (not known and 2) or (FLUIDS[known] and 3) or nil
        if c.rank then
            c.dist = T.dist(T.pos, c)
            options[#options + 1] = c
        end
    end
    table.sort(options, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.dist ~= b.dist then return a.dist < b.dist end
        return tostring(a.d) < tostring(b.d)
    end)
    local why = "every neighbour of " .. x .. "," .. y .. "," .. z .. " is solid in the map"
    for _, c in ipairs(options) do
        local ok, reason, name, cell = true, nil, nil, nil
        if not T.at(c) then ok, reason, name, cell = T.moveTo(c.x, c.y, c.z, move) end
        if ok then
            local found, state = lookAt(x, y, z, c.d)
            settle(false)
            return found, state
        end
        why = reason
        if mapped and type(name) == "string" and cell then setLocal(cell.x, cell.y, cell.z, name) end
    end
    settle(false)
    return nil, "couldn't get next to " .. x .. "," .. y .. "," .. z .. ": " .. tostring(why)
end

-- A cell given as { x = , y = , z = }, { x, y, z } or "x,y,z": x, y, z; nil if it isn't one.
local function cellOf(item)
    if type(item) == "string" then return T.keyPos(item) end
    if type(item) ~= "table" then return nil end
    if item.x ~= nil then return item.x, item.y, item.z end
    return item[1], item[2], item[3]
end

-- T.inspectAt for each cell of a list ({x, y, z} tables or "x,y,z" keys), nearest next: { ["x,y,z"] = {name, state} } and a list of {x, y, z, why} that failed: the way to get block states over an area (T.scan gives names only).
--
-- Each time it goes next to the nearest one (greedy, not the shortest tour), and looks at any other cell beside it from there.
function T.inspectAll(list, opts)
    local badOpts = T.checkOpts("inspectAll", opts, { "move" })
    if badOpts then return nil, badOpts end
    local pending, seen = {}, {}
    for _, item in ipairs(list or {}) do
        local x, y, z = cellOf(item)
        if whole(x) and whole(y) and whole(z) and not seen[x .. "," .. y .. "," .. z] then
            seen[x .. "," .. y .. "," .. z] = true
            pending[#pending + 1] = { x = x, y = y, z = z }
        end
    end
    local results, failed = {}, {}
    while #pending > 0 do
        local best = 1
        for i = 2, #pending do
            if T.dist(T.pos, pending[i]) < T.dist(T.pos, pending[best]) then best = i end
        end
        local p = table.remove(pending, best)
        local name, state = T.inspectAt(p.x, p.y, p.z, opts)
        if name then
            results[p.x .. "," .. p.y .. "," .. p.z] = { name = name, state = state }
            -- anything else beside the turtle now is a look away
            for i = #pending, 1, -1 do
                local q = pending[i]
                if T.dist(T.pos, q) == 1 then
                    local qname, qstate = lookAt(q.x, q.y, q.z, T.dirTo(q))
                    results[q.x .. "," .. q.y .. "," .. q.z] = { name = qname, state = qstate }
                    table.remove(pending, i)
                end
            end
        else
            failed[#failed + 1] = { x = p.x, y = p.y, z = p.z, why = state }
        end
    end
    ensure()
    settle(true)
    return results, failed
end

return T
