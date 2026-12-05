import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()

def sub(old, new):
    global s
    assert s.count(old) == 1, old[:60]
    s = s.replace(old, new)

sub("""--    back (`sysctl mine.lava=false`: only the lava its way touches).
""", """--    back (`sysctl mine.lava=false`: only the lava its way touches).
--    A second shaft in a segment, near its far end (its scans clear of the
--    first's): `sysctl mine.lavaFront=true` digs one for lava when the fuel
--    at hand runs down (under LAVA_FRONT_AHEAD segments' worth past the
--    walk to the start, with a bucket and room in the tank), before the
--    homes' fuel or a walk back is needed; LAVA_FRONT_DRY of them in a row
--    with no lava, and it waits SPUR_RETRY segments before the next.
--    `sysctl mine.seaShafts=true` digs one in every segment open water was
--    worked in, for the lava and the deep ore under the sea.  Both off by
--    default.
""")

sub("""spursOn = false ~= T.setting("mine.spurs",""", """lavaFrontOn = true == T.setting("mine.lavaFront", false, "With mine.shaft and a bucket: a second shaft in the segment, for lava, when the fuel at hand runs down (before the homes' fuel or a walk back)")
seaShaftsOn = true == T.setting("mine.seaShafts", false, "With mine.shaft: a second shaft in each segment open water was worked in, for the lava and the deep ore under the sea")
spursOn = false ~= T.setting("mine.spurs",""")

sub("""-- trip goes up the shaft first (`via`), never across at depth.  It stops going down when the fuel to come back up
-- and get home runs short.
function digShaft(z1, z2)
    local R = SCAN_RADIUS
    local sx, sz = X1, math.floor((z1 + z2) / 2)""", """-- trip from the shaft goes up the shaft first (`via`), never across at depth.  It stops going down when the fuel to come back up
-- and get home runs short.  `at`: the z to dig it at instead (a second shaft, see extraShaft).
function digShaft(z1, z2, at)
    local R = SCAN_RADIUS
    local sx, sz = X1, at or math.floor((z1 + z2) / 2)""")

sub("""--------------------------------------------------------------------------
-- Spurs (ADR-0033, the owner): bulk blocks and fuel from the rock beside the tunnel
""", """-- (experiment, the owner 2026-12-04: lava at the front, and shafts below the sea) A second shaft in the segment z1..z2,
-- two blocks short of its far end (clear of the next home and its grown chest; its scans clear of the middle shaft's):
--  * for lava at the front (mine.lavaFront): the fuel at hand (aboard and the home's stock) under LAVA_FRONT_AHEAD
--    segments' fuel past the walk to the start, with a bucket and room in the tank.  Before the homes' fuel or a walk
--    back is wanted: low enough for that, the fuel aboard is down to the walk to the start, and a shaft (about
--    200 moves and its fetch) would eat into it.  LAVA_FRONT_DRY lava shafts in a row that gave no lava, and the next
--    waits SPUR_RETRY segments (the lava layer there is thin).
--  * below the sea (mine.seaShafts): open water was worked in the segment, so the tunnel there gave little; the rock
--    under the sea still has the deep ore and the lava down by bedrock.
LAVA_FRONT_AHEAD = 8     -- segments' fuel (fuelGoal) at hand, past the walk to the start, under which a lava shaft is dug
LAVA_FRONT_DRY = 3       -- lava shafts in a row that gave no lava, before it waits
lavaDry, lavaWait = 0, 0 -- lava shafts in a row with no lava; the home k before which none is dug
EXTRA_SHAFT_WHY = {
    { why = "below the sea", wants = function() return seaShaftsOn and wetSeg[home.k] end },
    { why = "for lava at the front", lava = true, wants = function()
        return lavaFrontOn and lavaOn and lavaRoom() and home.k >= lavaWait
            and fuelAtHand(home) < home.z + T.cfg.fuelMargin + LAVA_FRONT_AHEAD * fuelGoal
    end },
}
function extraShaft(z1, z2)
    local sz = z2 - 2
    if sz - math.floor((z1 + z2) / 2) < SCAN_RADIUS or shaftsDug[sz] then return end
    local reason
    for _, r in ipairs(EXTRA_SHAFT_WHY) do
        if r.wants() then reason = r; break end
    end
    if not reason then return end
    local lava0 = stats.lava
    print(string.format("A second shaft at z=%d, %s (fuel %s).", sz, reason.why, tostring(turtle.getFuelLevel())))
    digShaft(z1, z2, sz)
    if not reason.lava then return end
    if stats.lava > lava0 then lavaDry = 0; return end
    lavaDry = lavaDry + 1
    if lavaDry >= LAVA_FRONT_DRY then
        lavaDry, lavaWait = 0, home.k + SPUR_RETRY
        print(string.format("%d lava shafts in a row found no lava: none again before home %d.", LAVA_FRONT_DRY, lavaWait))
    end
end

--------------------------------------------------------------------------
-- Spurs (ADR-0033, the owner): bulk blocks and fuel from the rock beside the tunnel
""")

sub("""    if hasScanner and SHAFT_DEPTH > 0 then digShaft(z1, z2) end
""", """    if hasScanner and SHAFT_DEPTH > 0 then digShaft(z1, z2); extraShaft(z1, z2) end
""")
open(p, "w", encoding="utf-8", newline="").write(s)
