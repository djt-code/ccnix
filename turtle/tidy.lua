-- tidy.lua -- tidy a chest: merge its part stacks and sort it
--
-- `tidy` tidies the chest (or any container) in front of the turtle; `tidy top`, `tidy bottom`, `tidy left`,
-- `tidy right` or `tidy back` the one on that side.  Part stacks of the same item are merged, so each item has one at
-- most, and the stacks are laid out from the first slot: like items side by side (by the last word of the id, then
-- by item), full stacks first, the free slots after them.  A stack already in its place stays.  A full container
-- needs an empty slot in the turtle, which holds a stack meanwhile.  It says how many slots were in use before and
-- after.  `mine` and `farm` tidy their chests the same way after each unload (T.compactContainer).

package.path = (ccnix and ccnix.lib or "") .. package.path    -- (ccnix's turtlelib, the updates' first)
local T = require("turtlelib")

local SIDES = { front = true, back = true, top = true, bottom = true, left = true, right = true }

local side = ... or "front"
if not SIDES[side] then
    printError("Usage: tidy [front|top|bottom|left|right|back]")
    return
end
local ok, why, info = T.compactContainer(side)
if ok == nil then
    printError(why)
    return
end
info = ok and why or info
local words = info.before .. " slots in use before, " .. info.after .. " after, of " .. info.size
if ok then
    print("Tidied the container on the " .. side .. " side: " .. words .. ".")
else
    printError("Merged the part stacks in the container on the " .. side .. " side (" .. words .. "), but " .. why)
end
