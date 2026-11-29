-- sim/turtlelib_args.lua
--
-- What the turtle programs read from their command line and their files,
-- on the shared libraries: T.options (lib/getopt, with a negative size or
-- a goal's -x left a word: `mine -3 3 32`), the position and column keys
-- (lib/text and lib/convert), and mine's job file (lib/fileio), written
-- by mine and read by mine and autostart through turtlelib alone.
local PROJ = ...
package.path = PROJ .. "/turtle/?.lua;" .. PROJ .. "/lib/?.lua;" .. PROJ .. "/sim/lib/?.lua;" .. package.path
local M = require("mock")
local check = M.check

local S = { files = {} }               -- the computer's files, for M.fsApi
fs = M.fsApi(S)
textutils = M.textutilsApi()           -- (lib/fileio reads JSON with it)
shell = M.shellApi("ccnix/turtle/mine.lua")
local T = require("turtlelib")

local function words(list) return table.concat(list, " ") end

-- 1. options
local MINE = { here = true, resume = true, new = true, ["no-lights"] = true, spacing = "=", home = "=",
               ["to-start"] = true }
local opts, args = T.options({ "-3", "3", "32" }, MINE)
check("mine -3 3 32: a negative size is a size", opts and next(opts) == nil and words(args) == "-3 3 32", words(args))
opts, args = T.options({ "-3", "--spacing", "8", "-2", "--no-lights", "40", "--here" }, MINE)
check("options among the sizes, anywhere", opts and opts.spacing == "8" and opts["no-lights"] == true and opts.here == true
    and words(args) == "-3 -2 40", words(args))
opts, args = T.options({ "reset", "--home=2", "--to-start" }, MINE)
check("--name=word too", opts and opts.home == "2" and opts["to-start"] == true and words(args) == "reset", words(args))
opts, args = T.options({ "--spacing", "-8" }, MINE)
check("an option's word can start with a dash", opts and opts.spacing == "-8" and #args == 0)
opts, args = T.options({ "3", "3", "--spacing" }, MINE)
check("an option with no word after it is an error, getopt's", opts == nil and args == "option '--spacing' requires an argument", args)
opts, args = T.options({ "--foo", "3", "--", "-x", "--here=1" }, MINE)
check("a word that isn't one of the options stays a word (--foo, --, -x, a flag given a value)",
    opts and next(opts) == nil and words(args) == "--foo 3 -- -x --here=1", words(args))
opts, args = T.options({ "go", "-5", "blocks", "--model", "m", "--confirm", "-", "x" },
    { confirm = true, model = "=", effort = "=", steps = "=" })
check("claude's goal keeps its words", opts and opts.model == "m" and opts.confirm == true
    and words(args) == "go -5 blocks - x", words(args))

-- 2. keys
local x, y, z = T.keyPos(T.posKey({ x = -12, y = 3, z = 2950 }))
check("keyPos reads what posKey writes", x == -12 and y == 3 and z == 2950)
check("keyPos: not three whole numbers, nil", T.keyPos("1,2") == nil and T.keyPos("1,2,3,4") == nil
    and select(3, T.keyPos("1,2,x")) == nil)
-- ADR-0015: a list where a cell is wanted says so, and what to write (it was "attempt to perform arithmetic on a nil")
local okKey, keyErr = pcall(T.posKey, { 1, 2, 3 })
local okDist, distErr = pcall(T.dist, { x = 0, y = 0, z = 0 }, { 4, 5, 6 })
local okAt, atErr = pcall(T.at, nil)
check("T.posKey, T.dist and T.at given a list (or nothing): an error that says a cell is wanted, and how to write it",
    not okKey and tostring(keyErr):find("T.posKey wants a cell { x =, y =, z = }, not a list { 1, 2, 3 }: write { x = 1, y = 2, z = 3 }", 1, true)
        and not okDist and tostring(distErr):find("T.dist wants a cell", 1, true) and tostring(distErr):find("{ x = 4, y = 5, z = 6 }", 1, true)
        and not okAt and tostring(atErr):find("T.at wants a cell { x =, y =, z = }, not nil", 1, true),
    tostring(keyErr) .. " / " .. tostring(distErr) .. " / " .. tostring(atErr))
local cx, cz = T.keyXZ(T.ckey(-7, 0))
check("keyXZ reads what ckey writes", cx == -7 and cz == 0)
check("keyXZ: not two whole numbers, nil", T.keyXZ("1,2,3") == nil and T.keyXZ("") == nil and T.keyXZ("1.5,2") == nil)

-- 3. mine's job file
local JOB = "ccnix/turtle/mine.job"
check("no job file: no job", not T.hasMineJob() and T.loadMineJob() == nil)
T.saveMineJob({ width = -3, height = 3, length = nil, spacing = 16, homes = 2, state = "active" })
check("a job is saved as mine writes it, the frame it was made in before the state (length 0: no end)", S.files[JOB] == "-3 3 0 16 2 0 active",
    S.files[JOB])
local job = T.loadMineJob()
check("and read back", job and job.width == -3 and job.height == 3 and job.length == nil and job.spacing == 16
    and job.homes == 2 and job.frame == 0 and job.state == "active" and job.stale == nil)
S.files[JOB] = "3 3 40 16 2 done\n"
job = T.loadMineJob()
check("a length; a job from before frames (no frame word) still reads, with no frame", job and job.length == 40 and job.state == "done"
    and job.frame == nil and job.stale == nil)
S.files[JOB] = "3 x 40 16 2 done"
check("a job that isn't one: there, but nil", T.hasMineJob() and T.loadMineJob() == nil)

-- 4. the position
T.pos.x, T.pos.y, T.pos.z, T.dir, T.mode = 4, -2, 17, 3, "terrain"
T.savePos()
local saved = T.loadPos()
check("the position, saved and read back", saved and saved.x == 4 and saved.y == -2 and saved.z == 17 and saved.dir == 3
    and saved.mode == "terrain", S.files["ccnix/turtle/.turtlepos"])

local tables = require("tables")
local text = require("text")

-- 3. (ADR-0024 D1, #439) every T function with an opts table refuses an option it doesn't take, naming it and what
--    it takes, before it does anything (v7: T.stow{only = ...} on 0.55.0 did nothing and said nothing)
local OPTS_AT = {
    ["equipPeripheral"] = 2, ["moveTo"] = 4, ["digCell"] = 4, ["retrace"] = 2, ["goHome"] = 1,
    ["restockFrom"] = 4, ["takeInto"] = 5, ["pull"] = 4, ["pave"] = 3, ["clearBox"] = 2, ["sweep"] = 2,
    ["build"] = 2, ["verify"] = 2, ["replace"] = 4, ["canCraft"] = 3, ["craftPlan"] = 2, ["craft"] = 3,
    ["craftBatch"] = 2, ["smelt"] = 4, ["smeltAt"] = 4, ["harvest"] = 4, ["refuelFromLava"] = 2, ["fuelFor"] = 2,
    ["report.now"] = 2, ["report.try"] = 2, ["report.ask"] = 2, ["undo"] = 2, ["light"] = 2, ["darkCells"] = 2,
    ["planLights"] = 3, ["lint"] = 2, ["walkable"] = 3, ["path"] = 4, ["travel"] = 4, ["placeAt"] = 5,
    ["signFor"] = 3, ["ignite"] = 4, ["addChest"] = 6, ["chests"] = 1, ["catalogue"] = 2, ["fetch"] = 3,
    ["inventoryReport"] = 1, ["stow"] = 1, ["sortChests"] = 1, ["dimension"] = 1, ["scan"] = 2, ["mergeScan"] = 3,
    ["scanBox"] = 2, ["inspectAt"] = 4, ["inspectAll"] = 2,
}
-- (passes on what it's given: the refusal is the function it passes them to)
local REFUSER = { ["report.try"] = "report.now" }
local wrong = {}
for _, name in ipairs(tables.sortedKeys(OPTS_AT)) do
    local f = T
    for _, part in ipairs(text.split(name, ".")) do f = f and f[part] end
    local args = {}
    args[OPTS_AT[name]] = { zzzTypo = true }
    local res = table.pack(pcall(f, table.unpack(args, 1, OPTS_AT[name])))
    local why
    for i = 2, res.n do
        if type(res[i]) == "string" then why = res[i] end
    end
    local says = (REFUSER[name] or name) .. " has no option zzzTypo (it takes: "
    if not (res[1] and not (res[2] and res[2] ~= 0) and why and why:find(says, 1, true)) then
        wrong[#wrong + 1] = name .. ": " .. tostring(res[2]) .. ", " .. tostring(why)
    end
end
check("(#439) every T function with opts refuses one it doesn't take, naming it and what it takes (" .. #tables.sortedKeys(OPTS_AT)
    .. " functions)", #wrong == 0, table.concat(wrong, "\n"))
local stowed, stowWhy = T.stow({ onyl = { "minecraft:cobblestone" } })
check("(#439) ...T.stow{ onyl = ... }: nil, and the why names it and the options it takes",
    stowed == nil and stowWhy == "stow has no option onyl (it takes: all, box, far, keep, maxDistance, move, near, only, stay)",
    tostring(stowWhy))
local okChecked = T.checkOpts("myHelper", { depth = 3 }, { "depth", "width" })
local notChecked = T.checkOpts("myHelper", { dpeth = 3 }, { "depth", "width" })
check("(#439) T.checkOpts: nil for known options, why for another (a helper's own opts)",
    okChecked == nil and notChecked == "myHelper has no option dpeth (it takes: depth, width)", tostring(notChecked))
