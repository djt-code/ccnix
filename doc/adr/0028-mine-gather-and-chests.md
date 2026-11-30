# ADR-0028: mine gathers wood for its chests, keeps a ledger of its homes, and takes back the chests it no longer needs

**Status:** Accepted (2026-11-30). The owner gave the design. D1 to D4 are the lead's calls on the details; the owner
can reverse them.
**Date:** 2026-11-30
**Deciders:** Dan Theisen

## Context

On 2026-11-30 the owner's 10x10 miner (turtle 23) ran out of chests for the next home, for the first time rather than
running out of fuel. It walked back to the start, collecting valuables and taking 4,240 fuel from the homes on the
way, and waited for "1 more chests". The server restart restarted it, and the owner gave it 64 chests.

Two things the owner saw:

1. **Wood it passed.** At one place the tunnel's wall has planks in it, and a smaller tunnel leads off into a
   naturally generated mineshaft, full of wood and rails. Wood makes chests, and `mine` already crafts chests from
   wood at its newest home (with a crafting table). But it only takes wood it touches, or that a scan shows, while it
   is digging. Once it has passed a place, it never goes back.
2. **Chests it reads.** On the walk back out it turns to every home's valuables chest and reads it. Most of those
   chests hold only the home's fuel stock (8 items), or nothing.

The owner's design:
- A "gather" mode. The miner remembers which segments it found wood in, or an opening into a mineshaft. When it needs
  chests it goes back to scout them for wood, rails and fuel, to build more chests with.
  - Without a Geo Scanner it goes for the wood blocks and nothing else.
  - With one, it prefers wood, then rails, then coal, then valuables such as diamonds.
- Take the empty valuables chests back, and keep a map of what every remaining valuables chest holds. That saves
  chests, and readings.

## Decision

### 1. The finds (what the miner remembers)

Each wood block (log or planks) or rail it sees outside the tunnel, by hand or in a scan, is noted against its
segment in `mine.finds`. So is each opening, an empty cell beyond a wall it looks at. A line is "segment kind x y z",
at most 16 lines a segment; a segment it has gathered from is marked "done". `--new` clears the file.

### 2. Gather mode

When it needs chests (D1), it gathers before it walks back to the start to wait:
- **Where:** the segments with wood finds not done yet, nearest the working home first, up to 3 a gather.
- **The walk:** for each, along the tunnel to the tunnel cell nearest the find, out to it, back the same way, then
  to the working home.
- **Without a Geo Scanner:** it explores from the find through open cells only, within 24 blocks of it. It looks
  round each cell, digs the wood it sees (and a rail or cobweb in its way), and steps into the open cells and the
  cells of wood it dug.
- **With one:** it scans from the find, and takes what the scan shows in the order wood, rails, coal, valuables,
  tunnelling to each as a scan's fetch does. Then it moves to the open cell of the scan farthest from the tunnel and
  scans again, three times at most.
- **Limits:** each find gets a fuel budget (400) and stops while the turtle still has two free slots. It ends early
  once there's wood enough for 8 homes' chests. It never goes past the start, into a protected area, or through
  fluid.
- **Afterwards:** at the working home it unloads, crafts (`craftSupplies`), and tries the next home again. With no
  wood, or nothing found, it walks back to the start and waits, as before.
- **`mine gather`:** runs it by hand, from the start or a home, and takes what it got to the last home.
  `--at x,y,z` names a world cell to gather from first. A tunnel dug before this release has no finds, and the owner
  knows where its mineshaft is. It needs the world origin (GPS, or `--origin`).

### 3. The ledger

`mine.ledger` holds what each home's valuables chest held when the turtle last read it, or "gone" when it took the
chest back. It is written each time the turtle reads or fills a chest. A walk passes a home without turning to its
chest when the ledger says there's nothing there for it:
- on the way out, no supplies beyond the fuel stock;
- on the way back, no valuables, and no fuel needed.

`mine where` lists the homes and what the ledger says each holds. `sysctl mine.ledger=false` reads every chest, as
before. It shouldn't be needed: the ledger is the miner's own record, and a chest a player stocks by hand is seen
the next time the turtle reads it.

### 4. Taking back empty valuables chests

On the walk back to the start, the valuables chest of a home that isn't the working home or the last one is taken
back once its valuables are collected. The chest may hold only fuel, at most the home's fuel stock. That fuel comes
along, the wall cell is filled, and the chest goes to the start with the valuables. The bulk chest stays: bulk stays
where it was mined.

A trip that needs a taken chest there again (a walk out's water work unloading at that home) puts one back from the
chests it carries. With none aboard it stops, as a missing chest always did. `sysctl mine.takeBack=false` leaves the
chests where they are.

### D1 (the lead's call): when it gathers by itself

Only when it is out of chests for the next home, and only with a crafting table at hand (on board, equipped, or in
the working home), since wood is only worth carrying back as chests. `sysctl mine.gather=false` turns it off, and
`mine gather` runs it by hand. It doesn't gather earlier, as supplies run low: a gather is a walk back along the
tunnel, and the miner should spend that only when it must.

### D2 (the lead's call): rails and cobwebs without a scanner

The owner said wood and nothing else. A rail or cobweb in an open cell's way is dug, though: a mineshaft's floor is
covered in rails, and the explorer couldn't move otherwise. The rails are valuables and go to the start.

### D3 (the lead's call): the fuel stock goes with the chest

A taken-back chest's fuel stock comes aboard. That home has no fuel stock afterwards, so a later walk back takes its
fuel from the other homes, and from the start's top chest as a last resort, which it already does.

### D4 (the lead's call): the ledger's default is on

It saves turns, and the walk reads the chests it stops at anyway. Off reads every chest as before.

## Consequences

- A miner out of chests in a tunnel that passed wood carries on by itself, unless there's no crafting table.
- A long tunnel holds one chest per home behind the working one (the bulk chest), not two, once a haul has emptied
  them.
- `mine where` shows what's where.
- Gathering costs fuel on the way back to the finds. The budget per find and the 3-find limit bound it.
- **To watch in game:** whether the no-scanner explorer comes back with enough wood from a real mineshaft, and how
  much fuel a gather really costs.
