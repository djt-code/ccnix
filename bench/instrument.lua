-- The full trace of a bench run (passive: it reads the run and changes nothing in it), so any stat can be worked out
-- afterwards.  run_trace.lua loads it before the run:
--   local inst = dofile(TRACE .. "instrument.lua")(ctx)   ctx = { out, Mine, frontier(), trip(), T_(bin), bin(z), start = {top, bottom} }
--   inst.msg(line) for every printed line; inst.finish() after the run gives the metrics' extra fields.
-- It writes into the run's folder:
--   trace.tsv        every call that moves the turtle, changes the world, the inventory or the tank, and every printed
--                    line, in order.  Columns: moves fuel x y z d frontier op ok a b c e
--                    (moves = fuel burned so far; x y z d = where the turtle was and its facing as the call began; for
--                    "mv" the first of a run of moves, b = how many, all successful, the same way).  Ops:
--                      mv  a=f|b|u|d b=count            mvx a=dir b=why (a move that failed)
--                      tn  a=l|r                        dig a=f|u|d b=block there c=why (when not ok)
--                      pl  a=side b=item c=block there before (a bucket on lava is how lava is taken) e=why
--                      dr  a=side b=item c=count e=into (chest@x,y,z, or the block there)
--                      sk  a=side b=items got (name*n;...) c=count e=from
--                      rf  a=item b=items burnt c=fuel gained e=fuel wasted (the tank was full)
--                      eq  a=side b=item put on c=item taken off      cr  b=items made (name*n;...)
--                      pc  a=peripheral b=method c=result (a table's size, a number, ok) e=first argument
--                      call a=function (any other call that can change something)
--                      slp a=seconds                    msg a=the printed line
--   snapshots.jsonl  the whole state now and then: at every home built, every trip to the start, every 250,000 moves
--                    and at the end: the inventory, the start's chests, what all the homes hold (summed), what has been
--                    swept out of the start (delivered), burnt, crafted, thrown away.
--   chests_end.jsonl every chest at the end: where, and what's in it.
-- In bins.jsonl each bin gains calls (every turtle call, reads too, by name), fuelAt (fuel gained, by item, at the
-- refuel's own z) and fuelFor (the same by the frontier's bin: which stretch of the job it fuelled).
local M = require("mock")
return function(ctx)
    local Mine, OUT, T_, bin, frontierOf, tripOf = ctx.Mine, ctx.out, ctx.T_, ctx.bin, ctx.frontier, ctx.trip
    local P = Mine.P
    local f = assert(io.open(OUT .. "trace.tsv", "w"))
    f:setvbuf("full", 1048576)
    f:write("moves\tfuel\tx\ty\tz\td\tfrontier\top\tok\ta\tb\tc\te\n")
    local snaps = assert(io.open(OUT .. "snapshots.jsonl", "w"))
    local function nm(s) return s and (tostring(s):gsub("^minecraft:", "")) or "" end
    local function clean(s) return (tostring(s or ""):gsub("[\t\r\n]", " ")) end

    -- a run of moves the same way is one line
    local run = nil
    local function flush()
        if not run then return end
        f:write(run[1], "\t", run[2], "\t", run[3], "\t", run[4], "\t", run[5], "\t", run[6], "\t", run[7], "\tmv\t1\t",
            run[8], "\t", run[9], "\t\t\n")
        run = nil
    end
    local function line(op, ok, a, b, c, e, at)
        flush()
        at = at or { Mine.moves, FUEL or -1, P.x, P.y, P.z, P.d, frontierOf() }
        f:write(at[1], "\t", at[2], "\t", at[3], "\t", at[4], "\t", at[5], "\t", at[6], "\t", at[7], "\t", op, "\t",
            ok == nil and "" or (ok and "1" or "0"), "\t", clean(a), "\t", clean(b), "\t", clean(c), "\t", clean(e), "\n")
    end
    local function here() return { Mine.moves, FUEL or -1, P.x, P.y, P.z, P.d, frontierOf() } end

    local function count(name)
        local t = T_(bin(frontierOf()))
        t.calls = t.calls or {}
        t.calls[name] = (t.calls[name] or 0) + 1
    end
    local function target(side)
        if side == "u" then return P.x, P.y + 1, P.z elseif side == "d" then return P.x, P.y - 1, P.z end
        return P.x + M.DX[P.d], P.y, P.z + M.DZ[P.d]
    end
    local function blockAt(x, y, z)
        local b = Mine.get(x, y, z)
        if not b then return "air" end
        if b.inv then return "chest@" .. x .. "," .. y .. "," .. z end
        local s = nm(b.name)
        if b.level then s = s .. ":" .. b.level end
        if b.waterlogged then s = s .. ":w" end
        return s
    end
    local function invTotals()
        local t = {}
        for s = 1, 16 do local it = Mine.inv[s]; if it then t[it.name] = (t[it.name] or 0) + it.count end end
        return t
    end
    local function gained(before, after)
        local parts, n = {}, 0
        for name, c in pairs(after) do
            local d = c - (before[name] or 0)
            if d > 0 then parts[#parts + 1] = nm(name) .. "*" .. d; n = n + d end
        end
        table.sort(parts)
        return table.concat(parts, ";"), n
    end
    local function selected()
        local s = Mine.sel or turtle.getSelectedSlot()
        return s, Mine.inv[s]
    end

    -- where a refuel happened
    local homesZ = {}
    local FUELK, WHERE = {}, {}
    local function whereNow()
        if P.z <= 0 then return "start" end
        if P.y < -1 or P.y > 6 then return "shaft" end
        if P.x < -1 or P.x > 6 then return "spur" end
        for i = #homesZ, math.max(1, #homesZ - 400), -1 do
            if math.abs(homesZ[i] - P.z) <= 3 then return "home" end
        end
        if P.z >= frontierOf() - 100 then return "face" end
        return "tunnel"
    end

    local SIDE = { forward = "f", back = "b", up = "u", down = "d", dig = "f", digUp = "u", digDown = "d",
                   place = "f", placeUp = "u", placeDown = "d", drop = "f", dropUp = "u", dropDown = "d",
                   suck = "f", suckUp = "u", suckDown = "d" }
    local READ = { inspect = true, inspectUp = true, inspectDown = true, detect = true, detectUp = true, detectDown = true,
                   compare = true, compareUp = true, compareDown = true, compareTo = true, getItemDetail = true,
                   getItemCount = true, getItemSpace = true, getSelectedSlot = true, getFuelLevel = true,
                   getFuelLimit = true, select = true, transferTo = true, getEquippedLeft = true,
                   getEquippedRight = true, attack = true, attackUp = true, attackDown = true }
    local wrap = {}
    for _, name in ipairs({ "forward", "back", "up", "down" }) do
        wrap[name] = function(real, ...)
            local at = here()
            local r = table.pack(real(...))
            if r[1] then
                if run and run[8] == SIDE[name] and run[10] == at[6] then run[9] = run[9] + 1
                else flush(); run = { at[1], at[2], at[3], at[4], at[5], at[6], at[7], SIDE[name], 1, at[6] } end
            else
                line("mvx", false, SIDE[name], r[2], nil, nil, at)
            end
            return table.unpack(r, 1, r.n)
        end
    end
    wrap.turnLeft = function(real, ...) line("tn", nil, "l"); return real(...) end
    wrap.turnRight = function(real, ...) line("tn", nil, "r"); return real(...) end
    for _, name in ipairs({ "dig", "digUp", "digDown" }) do
        wrap[name] = function(real, ...)
            local at, was = here(), blockAt(target(SIDE[name]))
            local r = table.pack(real(...))
            line("dig", r[1] and true or false, SIDE[name], was, (not r[1]) and r[2] or nil, nil, at)
            return table.unpack(r, 1, r.n)
        end
    end
    for _, name in ipairs({ "place", "placeUp", "placeDown" }) do
        wrap[name] = function(real, ...)
            local at, was = here(), blockAt(target(SIDE[name]))
            local _, it = selected()
            local item = it and it.name
            local r = table.pack(real(...))
            line("pl", r[1] and true or false, SIDE[name], nm(item), was, (not r[1]) and r[2] or nil, at)
            return table.unpack(r, 1, r.n)
        end
    end
    for _, name in ipairs({ "drop", "dropUp", "dropDown" }) do
        wrap[name] = function(real, ...)
            local at, into = here(), blockAt(target(SIDE[name]))
            local s, it = selected()
            local item, before = it and it.name, it and it.count or 0
            local r = table.pack(real(...))
            local now = Mine.inv[s]
            local moved = before - ((now and now.name == item) and now.count or 0)
            line("dr", r[1] and true or false, SIDE[name], nm(item), moved, into, at)
            return table.unpack(r, 1, r.n)
        end
    end
    for _, name in ipairs({ "suck", "suckUp", "suckDown" }) do
        wrap[name] = function(real, ...)
            local at, from = here(), blockAt(target(SIDE[name]))
            local before = invTotals()
            local r = table.pack(real(...))
            local got, n = gained(before, invTotals())
            line("sk", r[1] and true or false, SIDE[name], got, n, from, at)
            return table.unpack(r, 1, r.n)
        end
    end
    wrap.refuel = function(real, ...)
        local at = here()
        local s, it = selected()
        local item, before, f0 = it and it.name, it and it.count or 0, FUEL
        local r = table.pack(real(...))
        local now = Mine.inv[s]
        local used = before - ((now and now.name == item) and now.count or 0)
        if item and used > 0 and FUEL and f0 then
            local gain = FUEL - f0
            local worth = (M.FUEL_VALUE[item] or 0) * used
            local short = nm(item)
            line("rf", r[1] and true or false, short, used, gain, worth - gain, at)
            local k = FUELK[short] or { calls = 0, items = 0, gained = 0, wasted = 0 }
            FUELK[short] = k
            k.calls, k.items, k.gained, k.wasted = k.calls + 1, k.items + used, k.gained + gain, k.wasted + worth - gain
            local w = whereNow()
            WHERE[w] = WHERE[w] or {}
            WHERE[w][short] = (WHERE[w][short] or 0) + gain
            local ta, tf = T_(bin(P.z)), T_(bin(frontierOf()))
            ta.fuelAt = ta.fuelAt or {}; tf.fuelFor = tf.fuelFor or {}
            ta.fuelAt[short] = (ta.fuelAt[short] or 0) + gain
            tf.fuelFor[short] = (tf.fuelFor[short] or 0) + gain
        end
        return table.unpack(r, 1, r.n)
    end
    for _, name in ipairs({ "equipLeft", "equipRight" }) do
        wrap[name] = function(real, ...)
            local at = here()
            local s, it = selected()
            local on = it and it.name
            local r = table.pack(real(...))
            local off = Mine.inv[s]
            line("eq", r[1] and true or false, name == "equipLeft" and "left" or "right", nm(on), off and nm(off.name) or "", nil, at)
            return table.unpack(r, 1, r.n)
        end
    end
    wrap.craft = function(real, ...)
        local at, before = here(), {}
        for k, v in pairs(CRAFTED or {}) do before[k] = v end
        local r = table.pack(real(...))
        local made = gained(before, CRAFTED or {})
        line("cr", r[1] and true or false, nil, made, nil, nil, at)
        return table.unpack(r, 1, r.n)
    end

    for name, real in pairs(turtle) do
        if type(real) == "function" then
            local w = wrap[name]
            if w then
                turtle[name] = function(...) count(name); return w(real, ...) end
            elseif READ[name] then
                turtle[name] = function(...) count(name); return real(...) end
            else
                turtle[name] = function(...)
                    count(name)
                    local at = here()
                    local r = table.pack(real(...))
                    line("call", r[1] and true or false, name, nil, nil, nil, at)
                    return table.unpack(r, 1, r.n)
                end
            end
        end
    end

    -- peripherals: every method call on a wrapped one, and peripheral.call
    local function summary(v)
        if type(v) == "table" then local n = 0; for _ in pairs(v) do n = n + 1 end; return "n=" .. n end
        return tostring(v)
    end
    local wrapped = setmetatable({}, { __mode = "k" })
    local pwrap, pcall_ = peripheral.wrap, peripheral.call
    peripheral.wrap = function(side, ...)
        local o = pwrap(side, ...)
        if type(o) == "table" and not wrapped[o] then
            wrapped[o] = true
            local kind = (peripheral.getType and peripheral.getType(side)) or tostring(side)
            for m, fn in pairs(o) do
                if type(fn) == "function" then
                    o[m] = function(...)
                        count("p:" .. m)
                        local at = here()
                        local r = table.pack(fn(...))
                        local a1 = select(1, ...)
                        line("pc", r[1] ~= nil and r[1] ~= false, nm(kind), m, summary(r[1]),
                            type(a1) == "table" and "table" or a1, at)
                        return table.unpack(r, 1, r.n)
                    end
                end
            end
        end
        return o
    end
    peripheral.call = function(side, m, ...)
        count("p:" .. tostring(m))
        local at = here()
        local r = table.pack(pcall_(side, m, ...))
        local a1 = select(1, ...)
        line("pc", r[1] ~= nil and r[1] ~= false, nm(side), m, summary(r[1]), type(a1) == "table" and "table" or a1, at)
        return table.unpack(r, 1, r.n)
    end
    for _, holder in ipairs({ _G, os }) do
        local real = rawget(holder, "sleep")
        if type(real) == "function" then
            holder.sleep = function(s, ...) line("slp", nil, s); return real(s, ...) end
        end
    end

    -- snapshots
    local function jmap(t)
        local keys, parts = {}, {}
        for k in pairs(t or {}) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do parts[#parts + 1] = string.format("%q: %d", nm(k), t[k]) end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    local NEXT, EVERY, snapshotDue = 250000, 250000, false
    local function snapshot(why)
        flush()
        local start, homes, nHome = {}, {}, 0
        for _, c in ipairs(Mine.chests()) do
            local into = (c.z == 0) and start or homes
            if c.z ~= 0 then nHome = nHome + 1 end
            for _, it in pairs(c.inv) do
                if type(it) == "table" and it.name then into[it.name] = (into[it.name] or 0) + it.count end
            end
        end
        snaps:write(string.format('{"why": %q, "moves": %d, "fuel": %d, "x": %d, "y": %d, "z": %d, "frontier": %d, ' ..
            '"homes_built": %d, "home_chests": %d, "thrown": %d, "aboard": %s, "start": %s, "homes": %s, "swept": %s, ' ..
            '"burnt": %s, "crafted": %s}\n', why, Mine.moves, FUEL or -1, P.x, P.y, P.z, frontierOf(), #homesZ, nHome,
            THROWN or 0, jmap(invTotals()), jmap(start), jmap(homes), jmap(SWEPT), jmap(BURNT), jmap(CRAFTED)))
        snaps:flush()
    end
    local realOnMove = ONMOVE
    ONMOVE = function(...)
        realOnMove(...)
        if Mine.moves >= NEXT then NEXT = NEXT + EVERY; snapshotDue = true end
    end

    local inst = {}
    function inst.msg(text)
        line("msg", nil, text)
        local k, z = text:match("^Built home (%d+) at z=(%d+)")
        if z then homesZ[#homesZ + 1] = tonumber(z); snapshot("home " .. k) end
        if text:find("back to the start", 1, true) then snapshot("to the start") end
        if snapshotDue then snapshotDue = false; snapshot("every " .. EVERY) end
    end
    function inst.finish()
        flush()
        snapshot("end")
        f:close()
        snaps:close()
        local cf = assert(io.open(OUT .. "chests_end.jsonl", "w"))
        for _, c in ipairs(Mine.chests()) do
            local t = {}
            for _, it in pairs(c.inv) do if type(it) == "table" and it.name then t[it.name] = (t[it.name] or 0) + it.count end end
            cf:write(string.format('{"x": %d, "y": %d, "z": %d, "items": %s}\n', c.x, c.y, c.z, jmap(t)))
        end
        cf:close()
        local total = 0
        for _, k in pairs(FUELK) do total = total + k.gained end
        return { fuel_by_item = FUELK, fuel_by_where = WHERE, fuel_gained = total }
    end
    return inst
end
