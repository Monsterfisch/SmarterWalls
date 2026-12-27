# Smarter Walls

## UCP package

Drag walls around obstacles, repair stairs and crenellations without flattening them, and correct several one-way paths near walls and towers. Wall placement, ladder access and troop movement options can be configured separately.

- Module directory: `module/`
- Targets: Stronghold Crusader 1.41 and Stronghold Crusader Extreme 1.41
- Requires UCP framework 3.0.7 and frontend 1.0.2 or a compatible later version
- Requires Map Extensions 1.x for map and save load callbacks


A UCP3 module for Stronghold Crusader and Stronghold Crusader Extreme. Dragged walls go in a
straight line at any angle and flow around buildings, trees and rocks instead of turning red;
crenellations follow the wall they are dragged along. Building a wall over damaged stairs puts
the stairs back at their old height, and over a damaged crenellation repairs the
crenellation (only an intact one is turned into wall).

## What it does

Makes drawing walls easier and fixes how damaged stairs and crenellations are repaired.
Every part can be switched off in the settings.

### Walls at any angle

A wall you drag now goes in a straight line from where you start to where you let go, at
any angle. Before, walls could only run straight or at 45 degrees, with a bend in between.

### Walls flow around buildings

When something stands in the way of your wall - a building, a tree, rocks or anything else a
wall cannot go on - the wall goes around it, hugging its shape, and then carries on towards
where you let go. Before, the whole wall turned red and could not be placed.

### Walls flow around trees

A wall goes around trees instead of building straight through them and clearing them away.
The two ends you pick stay exactly where you put them.

### Starting on a damaged wall only repairs

When you start dragging a wall on a damaged wall tile, the drag only repairs the damaged wall
tiles along the way. Nothing new is built on empty ground between or beyond them, and you are
only charged for the repairs.

### Walls flow around other walls

A new wall or crenellation also goes around your undamaged walls, stairs and crenellations instead of
running over them. It can still start or end on one to join onto it, and it still goes over
damaged walls, so dragging a wall along a damaged one repairs it. This needs "Walls flow
around buildings" to be on.

Crenellations and stairs do the same: drag crenellations along a wall and they follow its
shape; stairs go around buildings and walls in straight steps, as stairs always do.

The preview, the cost and the wall that gets built always match.

### Crenellations match the wall they are on

A new crenellation is built a little taller than the tallest wall right next to it, so it
fits walls on hills, in dips and low walls alike. Other crenellations next to it are only
used when it touches nothing else. Next to stairs, the step right beside it decides (the
lower one if it touches two): the top three steps get tall crenellations, step 4 and lower
low ones. Repairing a crenellation uses the same rule.

### Troops can cross every crenellation

With "Only next to ladders and siege towers" on (the default) this holds only within 8 tiles of a
placed ladder or docked siege tower. Assassins can cross raised parts anywhere.

Troops can walk across the raised parts of crenellations: troops coming up a ladder or a
siege tower, assassins, and anyone else passing by. Ladders and siege towers can attach to
them too, and assassins can climb up onto them, so crenellations of any thickness or
direction never keep assassins off a wall. But nobody is ever sent to stand on one - an order, a group spreading out, an idle
unit making room or a patrol always picks the wall tile next to it instead. Anyone who still
ends up standing on one is moved to the nearest wall tile (never onto another crenellation;
with only those nearby they stay put). Troops waiting there for their turn on a ladder get
more time first. Presets can set `smarter-walls.ladderWait` in seconds, with a default of 10.

Ladders can also attack walls that run diagonally. Siege towers docking at diagonal walls used
to be part of this module too; that is in Improved Siegeengines now.

### Fix units stuck at low diagonal walls

Fixes an old bug in the game itself. Where two low walls touch diagonally and ground-level
stairs sit in one corner between them, units trying to step from the stairs to the ground in
the opposite corner got stuck there for good, asking for a new route every moment and
slowing the whole game down. They now step across like anywhere else.

### Only cross crenellations attached to walkable walls

Troops can cross the raised parts of a crenellation only while it touches a wall they can
still walk on. If the wall beside it is destroyed or damaged too badly to walk on, the raised
parts next to it close, so nobody walks across crenellations hanging in the air. Repairing the
wall opens them again.

### Crenellations do not lead into towers

Troops can no longer walk from a crenellation straight into a tower, keep or gatehouse. Only
the wall itself or stairs lead there, so a tower is not reached by a crenellation that happens
to touch it.

### No one-way paths out of low tower tiles

Some ground-level spots can carry a tower's mark - killing pits right beside a tower, for
example. Troops could step from them onto the ground but never back. Every route that tried
failed, and each failure made the game rebuild all paths on the whole map, many times a second.
Now those spots only lead to towers and walls, so the way out is the same as the way in.

### Repairing stairs keeps their height

Building a wall over damaged stairs puts the stairs back at the height they had. Before,
they turned into a block as tall as a wall.

### Low walls repair stairs too

Building a low wall over damaged stairs puts the stairs back at the height they had, exactly
like a normal wall does. Low walls leave damaged crenellations alone, as before.

### Repairing crenellations keeps them

Building a wall over a damaged crenellation repairs the crenellation. Only an undamaged
crenellation is turned into wall when you build a wall over it, just like before.

### Multiplayer

Everyone in the game needs this module, with the same settings, because the shape of a
wall is worked out on every player's machine.
## What is in here

| Folder | |
|---|---|
| `module/` | the module itself - this is the source of truth, edited in place |
| `bench/` | the emulator bench: the module's own Lua runs against the real exe image, its assembly is assembled with UCP's own fasm.dll and then executed together with the game's wall code |
| `tools/publish.py` | copies `module/` into the game's module folder under a new version |

## Working on it

1. Edit under `module/`.
2. Run the bench until it is green: `python bench/test_sw.py` (routes in an open field, around
   a building, preview = wall = cost, crenellations along a bent wall, the stairs and
   crenellation repairs, and the damage hooks), on both executables and five settings mixes.
3. `python tools/publish.py --bump` - raises the last version slot and copies the module to
   `ucp/modules/smarter-walls-<version>`.
4. In the UCP GUI press F5, then apply. `ucp-config.yml` is never edited by hand.
5. Commit and tag: `git commit -am "<version> - <what changed>" && git tag v<version>`.

The bench needs Python with `lupa`, `capstone`, `pefile` and `keystone-engine`, and a 32-bit
PowerShell for fasm.dll; it reads the executables from the game folder named in `shc.py`.

## Vanilla and Recommended

Every option of the module is off by default, so the module alone plays like the original
game. Two plugins in this repository form the Smarter Walls family in the launcher:
`smarter-walls-recommended` (offered first) switches on the recommended settings, `smarter-walls-vanilla`
keeps everything off. Plugins that build on the module set the options they need themselves.
