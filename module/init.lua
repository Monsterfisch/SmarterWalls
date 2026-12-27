--[[
  Smarter Walls

  1. Walls at any angle. The game walks a dragged wall diagonally until it lines up with the
     end point and then straight on, so every wall is made of 45 and 90 degree pieces. Here
     the wall follows the straight line between the two points instead.
  2. Walls flow around what is in the way. When the line runs into a building, a tree, rocks
     or anything else a wall cannot stand on, the wall goes around it, hugging its outline,
     and comes back to the line. Crenellations follow the wall they are dragged along.
     The game draws, checks and builds a dragged wall in three functions
     (renderWallDragPreview, validateWallBuildPath, placeWalls), each with its own copy of
     the step to the next tile. The route is worked out once per drag (in lua, cached while
     the drag stays the same) and each of the three steps reads the next tile from it, so
     the preview, the cost, the red/green check and the wall that is built always agree.
     placeWalls always works the route out afresh from the map as it is at that moment, so
     every machine in a multiplayer game builds the same wall.
  3. Building a wall over damaged stairs puts the stairs back at the height they had. The
     game reset them to wall height instead. The height before the first hit is remembered
     when stairs are damaged; for stairs damaged before the game was loaded it is worked out
     from the damage counter and the stairs next to them.
     A low (wood) wall, mapper 0x2E, repairs damaged stairs the same way (stairsLowWalls).
  4. Building a wall over a damaged crenellation repairs the crenellation. Only an intact
     crenellation is turned into wall, as before.
  5. The raised part of a crenellation (tile flag 0x400000). The game's path link builder
     keeps those tiles out of every route in two tests. With crenellationAttached both are
     hooked and a raised part keeps its links only while it touches a walkable wall (a wall,
     stairs or crenellation tile, not raised, whose damage byte is still within the game's own
     walking limit of 0x14); one hanging off a destroyed or worn-down wall is closed again, and
     a changed wall relinks the raised parts around it. In a crenellation three or more rows deep
     every tile past the row beside the wall is raised, so a raised part also counts when up to
     6 straight steps over raised parts lead to one that touches a walkable wall, and a changed
     tile relinks the raised parts that far away. Without it both tests are switched off, so troops on
     ladders and siege towers, assassins and everyone else may cross them (the game rebuilds
     every link on load). No unit is ever sent to stand on one: setDestinationForUnit moves a
     target on a raised part to the wall tile beside it - one place for every order, formation,
     idle unit and patrol. A group spreading out on a wall skips
     them too (pathFindingResultBased, then any tile). A unit that still stops on one is moved
     to the
     nearest wall tile (never another crenellation: with only those in reach it stays),
     checked once every 16 ticks per unit from updateUnits; one waiting
     for a ladder or still walking gets ladderWait seconds first and is then sent on to where
     it was going. Whatever it remembered of the raised tile (destination, the place it goes
     back to after a fight, its place in the formation) is moved to the new tile, so it does
     not walk back. Ladders may be
     leant against them (UpdateLadderman's wall test) and siege towers and ladders sent at a
     wall may pick them (the wall/free-tile pair search); a siege tower's own wall search
     already takes any wall tile, and its links now meet links coming back.
  6. Ladders take on diagonal walls. Troops sent at a wall look for a free tile next to it in
     all eight directions instead of four (a ladder already leans and climbs diagonally).
     Siege tower docking belongs to Improved Siegeengines.
  8. Crenellation heights. The game makes a crenellation 0x62 above the ground, or 0x44 (and
     flag 0x10000) when its straight neighbours are only low walls - so it is 8 above a stone
     or wood wall on flat ground and wrong on any other. Here it is 8 above the tallest wall
     beside it; next to stairs only, by the step directly beside it - tall for steps 1-3,
     low from 4 on; next to crenellations only, as tall as they are. Repairing a crenellation uses the same rule.
  10. Crenellations and towers. The link builder links a crenellation tile like any wall tile,
     so crenellations lead into towers, keeps and gatehouses; stairs never do into a tower. The
     builder's final store now takes away every link between a crenellation tile (0x200) and a
     tower, keep, gatehouse or other building tile (0x10000000 or a building id), both ways.
     A docked siege tower (building type 0x45, flagged 0x10000000 on its 3x3) is left out of
     this and of rule 11: the game re-adds only its four straight links each tick,
     so corner docks and its other front tiles had no way onto a crenellated wall.
  9. A game bug: two walls of walkable height touching diagonally, ground-level stairs in one
     corner, ground in the other. The path link builder decides a diagonal squeeze between two
     walls by two rules - from ground only when neither wall can be stepped onto, from a wall
     or stairs tile whenever both are walls - so the ground links onto the stairs and the
     stairs not back. The route search plans the step, the step is refused, and the unit
     searches again every tick (stuck, and a heavy frame cost). The wall/stairs rule now also
     keeps the diagonal when either wall is linked, so links always go both ways.
  11. A wall stroke that starts on a damaged wall tile only repairs (repairOnly): the route is
     the damaged wall tiles within repairRadius tiles of the line (0: only those on it) and
     nothing else, so no new wall is built beside the repair. They are repaired nearest the
     start of the stroke first, so when the stone runs out the tiles closest to where the
     player started are the ones paid for. Holding Alt while placing (repairAlt) skips this
     and the wall is drawn as usual. Every machine of a multiplayer game must build the same
     wall, so the Alt state goes with the place-wall command: the drag handler sets bit 0x80
     of the mapper (one byte in the command, every wall mapper is below 0x80) and placeWalls'
     entry takes it off again before the game reads it. The check of the wall that placeWalls
     runs first (validateWallBuildPath, called from placeWalls) uses the same answer.
     Walls flow round trees as well (flowTrees); the game builds straight through them.
  7. Assassins. With 5 on they climb onto raised crenellation parts too - the route search and
     the step that carries the climb out are opened together - so an outer row that is raised all
     along (a diagonal crenellation) no longer keeps them off. Diagonal climbs stay as the game
     has them: its walk back from the goal refuses them. With crenellationSiege the raised parts
     stay closed for everyone else and assassins get their own way across (SIEGE.trace).
  Stairs and crenellations are routed too: crenellations around undamaged walls like walls,
  stairs only in straight steps (the game's stairs never step diagonally) and around every
  wall, since the game ends stairs at the first wall they meet. Each route step also lowers
  the stairs by 16, as the game's own step does.

  Every address is found by pattern scan or read out of the instruction that uses it, so the
  module runs on Stronghold Crusader.exe and Stronghold_Crusader_Extreme.exe alike.
]]

local templates = require("templates")

local MODULE_NAME = "smarter-walls"

local DEFAULTS = { anyAngle = false, flow = false, aroundWalls = false, stairs = false,
  crenellations = false, walkableCrenellations = false, diagonalSiege = false, ladderWait = 10,
  crenellationHeights = false, diagonalStuck = false, crenellationAttached = false,
  crenellationSiege = true,
  crenellationTowers = false, stairsLowWalls = false, repairOnly = false, flowTrees = false,
  lowTowerTiles = false, repairAlt = false, repairRadius = 0 }

---------------------------------------------------------------------------------------
-- What the game's code looks like where this module touches it
---------------------------------------------------------------------------------------

-- The click handler's Shift test (cmp [shift], edi / je); Alt is the dword after shift in the
-- game's ModifierKeyState. Bytes +0x0C..+0x11 are wildcarded: Attack Move hooks them.
local AOB_SHIFT_TEST = "39 3D ? ? ? ? 0F 84 ? ? ? ? ? ? ? ? ? ? 3B CF A1 ? ? ? ? 74 4B 83 F8 0A "
  .. "89 6C 24 2C 0F 8D"
local SHIFT_TO_ALT = 4
-- The drag handler queuing the place-wall command (GCT 0x19): parameters x1, y1, x2, y2,
-- mapper (sent as one byte), budget; +0x1C = mov [mapper parameter], ecx.
local AOB_PLACE_COMMAND = "8B 0D ? ? ? ? A3 ? ? ? ? A1 ? ? ? ? 89 15 ? ? ? ? 8B 15 ? ? ? ? "
  .. "89 0D ? ? ? ? 6A 19 B9"
local PLACE_COMMAND_MAPPER = 0x1C
local PLACE_VALIDATE_SEARCH = 0x60  -- placeWalls calls validateWallBuildPath within its first bytes

-- The three functions that walk a dragged wall, with their first instructions (replayed by
-- the entry hook) and, as offsets from the start, the step to the next tile, the top of the
-- tile loop and the code after it.
local FUNCTIONS = {
  validate = {
    aob = "83 EC 20 33 C0 39 05 ? ? ? ? 8B D1 89 14 24",
    original = "sub esp, 0x20\nxor eax, eax", size = 5,
    step = 0x3A3, stepBytes = { 0x8B, 0x6C, 0x24, 0x40, 0x3B, 0xFD }, stepSize = 6,
    loop = 0x195, loopBytes = { 0x8B, 0x54, 0x24, 0x10 },
    done = 0x4A5, doneBytes = { 0x8B, 0x54, 0x24, 0x10, 0xC7, 0x82 },
    template = "validateStep", fresh = 0,
  },
  preview = {
    aob = "83 EC 14 8B 54 24 1C 57 33 FF 81 FA 8F 01 00 00",
    original = "sub esp, 0x14\nmov edx, [esp + 0x1C]", size = 7,
    step = 0x299, stepBytes = { 0x8B, 0x5C, 0x24, 0x1C, 0x3B, 0x5C, 0x24, 0x34 }, stepSize = 8,
    loop = 0x100, loopBytes = { 0x66, 0x8B, 0x54, 0x24, 0x3C },
    done = 0x3BC, doneBytes = { 0x66, 0x8B, 0x54, 0x24, 0x3C },
    template = "previewStep", fresh = 0,
  },
  place = {
    aob = "83 EC 28 8B 54 24 2C 53 8B 5C 24 40 55",
    original = "sub esp, 0x28\nmov edx, [esp + 0x2C]", size = 7,
    step = 0x3CA, stepBytes = { 0x8B, 0x74, 0x24, 0x20, 0x8B, 0x6C, 0x24, 0x48 }, stepSize = 8,
    loop = 0xD0, loopBytes = { 0x8B, 0x44, 0x24, 0x50 },
    done = 0x4F6, doneBytes = { 0x8B, 0x44, 0x24, 0x50 },
    template = "placeStep", fresh = 1,
  },
}

-- validateWallBuildPath: operands of the instructions that name the map tables.
local VALIDATE_VALID = { 0x77, { 0x80, 0xBC, 0x38 } }      -- cmp byte [eax+edi+validTiles], 0
local VALIDATE_ROWS = { 0xCE, { 0x8D, 0x2C, 0x85 } }       -- lea ebp, [eax*4+rows]
local VALIDATE_TREES = { 0x1F4, { 0x0F, 0xBF, 0x80 } }     -- movsx eax, word [eax+treeType]
local VALIDATE_ENCLOSED = 0x176                            -- call isTileEnclosedByWalls

-- placeWalls, a tile being (re)built: cmp byte [esi+edi+damage], 0 / jne +4. Offsets from
-- the start of placeWalls of where the game goes on from there.
local PLACE_RESTORE = { at = 0x18F, size = 10,
  bytes = { 0x80, 0xBC, 0x3E, 0xA0, 0x90, 0x32, 0x00, 0x00, 0x75, 0x04 } }
local PLACE_UNDAMAGED = { 0x199, { 0x85, 0xED, 0x74, 0x32 } }
local PLACE_DAMAGED = { 0x19D, { 0x85, 0xED, 0x8A, 0x8C } }
local PLACE_COUNTED = { 0x2AC, { 0x8B, 0x84, 0xB7, 0x60, 0x51, 0x16, 0x00 } }
local PLACE_FREE = { 0x398, { 0x8B, 0x4C, 0x24, 0x44, 0x56, 0x51 } }
-- placeWalls, a new crenellation: call hasOnlyTowerNeighborsNoWalls(tile, y), the game's whole
-- height rule (low, +0x44 and flag 0x10000, when its straight neighbours are only wood walls
-- or low crenellations; tall, +0x62, otherwise). The seven bytes at the parity entry
-- can be a Map Editor Improvements redirect. Both height paths enter at that address.
local AOB_CRENEL_HEIGHT = "E8 ? ? ? ? 85 C0 74 12 80 84 3E ? ? ? ? 44 C7 44 24 34 01 00 00 00 EB 08 80 84 3E ? ? ? ? 62 ? ? ? ? ? ? ? 74 14 F6 44 24 44 01 75 0D"
local PLACE_CRENEL_CALL = 0x20E
local CRENEL_PARITY_FROM_CALL = 0x23
local TOWERS_ONLY_CODE = { 0x8B, 0x44, 0x24, 0x08, 0xC1, 0xE0, 0x05 }
local CRENEL_ABOVE_WALL = 8        -- a crenellation stands this much above its wall
local CRENEL_TALL = 0x62           -- the game's two crenellation heights above the ground
local CRENEL_LOW = 0x44
local STONE_WALL = 0x5A            -- a stone wall's height above the ground
local STAIR_STEP = 16
local STAIRS_TALL_UP_TO = 3        -- stairs steps 1-3 get tall crenellations, 4-6 low ones

-- processDamageToBuilding, wall branch: mov edx, [global] before the first hit takes the
-- top off, and the line that clears the wall bits once the wall is gone.
local AOB_DAMAGE_RECORD = "8B 15 ? ? ? ? 83 05 ? ? ? ? 01 3B C5"
local DAMAGE_RECORD_SIZE = 6
local AOB_DAMAGE_FORGET = "81 A4 9F 60 51 16 00 FF F4 BE FF"
local DAMAGE_FORGET_SIZE = 11

-- The path link builder (updatePathLinkageLayerBasedOnBuildingsUnk): the tile's own test and
-- the neighbours' test that keep a crenellation's raised part (flag 0x400000) out of every
-- route. Their 0x400000 immediates are set to 0, so any route may cross a raised part.
local AOB_LINK_SELF = "F7 C3 00 00 40 00 0F 85 ? ? ? ?"           -- test ebx, 0x400000 / jne
local LINK_SELF_IMM = 2
local AOB_LINK_NEIGHBOUR = "A9 00 00 40 00 74 0B 02 96 ? ? ? ?"   -- test eax, 0x400000 / je
local LINK_NEIGHBOUR_IMM = 1
-- ... or, with crenellationAttached, both tests are hooked and keep a raised part closed unless
-- it touches a walkable wall. The tests are 12 and 7 bytes; the builder starts 0xE0 before the
-- first.
local LINK_SELF_SIZE = 12
local LINK_NEIGHBOUR_SIZE = 7
local LINK_BUILDER_FROM_SELF = 0xE0
local LINK_SELF_JUMP = 8            -- the rel32 of the jne after the first test
local LINK_NEIGHBOUR_JUMP = 6       -- the rel8 of the je after the second
-- PathFindingState::updatePathLinkagesInAllEightDirections(y, tile), its start (7 bytes).
local AOB_RELINK = "51 8B 44 24 0C 53 55 8B 6C 24 10"
local RELINK_SIZE = 7
-- placeWalls' end marks the areas for an update: mov [a], eax / mov [b], eax (eax = 1).
local PLACE_DIRTY = { 0x533, { 0xA3 } }
local PLACE_DIRTY_2 = { 0x538, { 0xA3 } }
-- ... but no unit is ever sent to stand on one: setDestinationForUnit, after its first checks,
-- movzx eax, word [esi+0x6D8] with ebp = target x, edi = target y (its start is patched by
-- other modules; this is 0x8B in).
local AOB_DESTINATION = "0F B7 86 D8 06 00 00 0F BF C8"
local DESTINATION_SIZE = 7
local DESTINATION_STEPS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 },
  { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }

-- Ladders: getOrientationThatIsWallTowerOrGatehouse (UpdateLadderman's choice of the wall tile
-- to lean on) skips a neighbour with 0x400002 (raised part or stockpile); 0x2 is kept.
local AOB_LADDER_WALL = "F7 C2 02 00 40 00 74 10"              -- test edx, 0x400002 / je
local LADDER_WALL_IMM = 2
-- Siege towers and ladders sent at a wall (giveTribeAnInstruction ->
-- populateDestinationsArrayWithWallTileAndFreeTilePairInSameArea): the free tile beside an
-- enemy wall or crenellation, which skips raised parts.
local AOB_WALL_PAIR = "F7 C2 00 00 40 00 75 13"                -- test edx, 0x400000 / jne
local WALL_PAIR_IMM = 2

-- Diagonal walls. The free tile beside a wall that troops sent at it look for (same search as
-- AOB_WALL_PAIR) only looks straight up, down, left and right, through a 4-entry direction
-- table: mov ecx, table / ... / cmp ecx, table end. Pointed at an 8-entry one instead.
local AOB_PAIR_TABLE = "B9 ? ? ? ? 8B 41 04 03 C7"
local AOB_PAIR_TABLE_END = "81 F9 ? ? ? ? 7C B8"
local PAIR_DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
  { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
-- UnitsState::findFreeTileNearby(unit, wallTile): only read here, for the tile rows and the
-- path finder. Found past its first nine bytes, which Improved Siegeengines (where siege tower
-- docking lives now) hooks.
local AOB_FREE_TILE = "56 69 ED 90 04 00 00 8B 85 ? ? ? ? 0F BF 1C 45"
local FREE_TILE_START = -9
local FREE_TILE_Y = { 0x2A, { 0x0F, 0xBF, 0x34, 0x7D } }        -- movsx esi, [edi*2+tileY]
local FREE_TILE_PF = { 0x5A, { 0xB9 } }                         -- mov ecx, PathFindingState
local FREE_TILE_TYPES = { 0x21A, { 0x66, 0x83, 0xB8 } }         -- cmp word [eax+buildingTypes], 0x43
local SIEGE_BLOCKED = 0x4A5014B1
local U_OWNER = 0x96

-- Assassins climb onto a wall only onto a tile without any of 0x4A5014B1, which includes a
-- crenellation's raised part. The rule is applied three times: the route search
-- (pathFindingWithBuildingsIncluded, four unrolled blocks), the walk back from the goal
-- (traceAndCommitPathPlan mode 3 - no such test) and the step that carries a climb out
-- (doMoveFromTileToTile, unit type 0x49). Search and step are opened together; one without the
-- other plans climbs the unit then refuses (1.0.5-1.0.9).
local AOB_ASSASSIN_SEARCH = "51 53 8B 5C 24 0C 81 FB 8F 01 00 00 56 57"
local ASSASSIN_TARGET = { 0x203, 0x307, 0x409, 0x50E }       -- test edi, 0x4A5014B1
local ASSASSIN_TARGET_BYTES = { 0xF7, 0xC7, 0xB1, 0x14, 0x50, 0x4A, 0x0F, 0x85 }
local AOB_ASSASSIN_STEP = "F7 C7 B1 14 50 4A 75 23"          -- test edi, 0x4A5014B1 / jne

-- The link builder's diagonal rule for wall-family tiles: and byte [esp+0x13], mask - the
-- diagonal link and the two straight neighbours beside it.
local DIAGONAL_CUTS = {
  { aob = "80 64 24 13 FD 85 C0 8B 7C 24 48", mask = 0xFD, sides = 0x05 },   -- north-east: N, E
  { aob = "80 64 24 13 7F 8B 74 24 40", mask = 0x7F, sides = 0x41 },        -- north-west: N, W
  { aob = "80 64 24 13 F7 85 C9 74 2C", mask = 0xF7, sides = 0x14 },        -- south-east: S, E
  { aob = "80 64 24 13 DF 8A 44 24 13", mask = 0xDF, sides = 0x50 },        -- south-west: S, W
}
local DIAGONAL_CUT_SIZE = 5

-- The link builder's final store: mov edx, [esp+0x58] / mov [edx+links], al (10 bytes).
local AOB_LINK_STORE = "8B 54 24 58 88 82 ? ? ? ?"
local LINK_STORE_SIZE = 10

-- Spreading a group out on a wall: the pick of wall tiles (test [esi*4+flags], 0x10000100,
-- two movsx, je skip) and its any-tile fallback (cmp ebp, 0xFA0 / jl take).
local AOB_SPREAD_WALL = "F7 04 B5 ? ? ? ? 00 01 00 10 0F BF 3C 75 ? ? ? ? 0F BF 2C 75 ? ? ? ? 74 4A"
local SPREAD_WALL_SIZE = 11
local AOB_SPREAD_ANY = "81 FD A0 0F 00 00 7C 1E"
local SPREAD_ANY_SIZE = 8

-- updateUnits, a live unit about to be updated: add edx, 1 / mov [esi], edx. Found past those
-- five bytes, which Custom Projectiles may redirect to its own handler.
local AOB_UNIT_TICK = "8B 15 ? ? ? ? 69 D2 90 04 00 00 33 C9 66 89 8C 32 AE 09 00 00"
local UNIT_TICK_SIZE = 5
-- The game tick counter: mov ecx, [edi+0x998] / mov edx, [ticks] in updateUnits. The mask load
-- before it is patched by other modules.
local AOB_TICKS = "8B 8F 98 09 00 00 8B 15 ? ? ? ?"
-- UnitsState::setPositionOfUnit(unit, x, y, height).
local AOB_SET_POSITION = "53 8B 5C 24 0C 81 FB 8F 01 00 00 55 8B E9 0F 87"
-- The tile flags (one dword per tile), the first array of TileMapState that has a global.
local AOB_TILE_FLAGS = "F7 04 9D ? ? ? ? 00 01 00 00"
local TILE_FLAGS_OPERAND = 3

-- Unit layout.
local UNIT_SIZE = 0x490
local UNITS_FROM_STATE = 0x614
local U_X = 0xC4
local U_Y = 0xC6
local U_GOAL_X = 0xC8
local U_GOAL_Y = 0xCA
local U_TILE = 0xD4
local U_GOAL_TILE = 0xD8
local U_DEST_X = 0xEC
local U_DEST_Y = 0xEE
local U_RESUME_X = 0xF0       -- where a unit goes back to after a fight
local U_RESUME_Y = 0xF2
local U_PLANNED_X = 0x2DC     -- its place in its group's formation
local U_PLANNED_Y = 0x2DE
local PUSH_RADIUS = 4
-- A raised crenellation part is attached through up to this many straight steps over other
-- raised parts (a crenellation up to ATTACH_DEPTH + 2 rows deep); a changed tile relinks the
-- raised parts that far away (at most RELINK_QUEUE of them).
local ATTACH_DEPTH = 6
local RELINK_QUEUE = 256
local ATTACH_QUEUE = 256
-- With crenellationSiege a crenellation can be crossed only within this many steps of a ladder or
-- a docked siege tower (enough for one ATTACH_DEPTH + 2 rows deep).
local SIEGE = { reach = 8, list = 8192,
  -- updateSeparateAreaTileMap: mov eax, [ticks until the next update] / sub eax, ebx / cmp eax, ecx
  areaWait = "A1 ? ? ? ? 2B C3 3B C1 A3 ? ? ? ? 7E 0A",
  climbs = 0x1084,             -- the path finder's climb records, 200 of 0x204 bytes
  -- Assassins cross raised parts anywhere. In the search each climb test (12 bytes) jumps 0xBF on
  -- to refuse and goes on 0x4E after its start when the step is fine; 0x17 after it the building map.
  buildings = { 0x203 + 0x17, { 0x66, 0x83, 0x3C, 0x4D } },
  -- traceAndCommitPathPlan mode 3: test [flags], edi / je / jmp / test [flags], edi / jne
  trace = "85 3C 95 ? ? ? ? 74 4C EB 09 85 3C 95 ? ? ? ? 75 41",
  -- doMoveFromTileToTile, 0x102 after the climb test: a step with a path link
  walk = { 0x102, { 0x39, 0x2D } } }
local MAX_UNITS = 4096
local TICKS_PER_SECOND = 40   -- at the default game speed
local CHECK_TICKS = 16        -- each unit is looked at once in this many ticks
-- UnitsState::setDestinationForUnit(unit, x, y, flag); its first bytes are patched by other
-- modules, so the pattern starts 0x11 in.
local AOB_SET_DESTINATION = "8B 6C 24 18 56 8D 34 0A 0F BF 96 A2 06 00 00"
local SET_DESTINATION_START = 0x11

-- TileMapState layout (OpenSHC, the same in both exes).
local TMS_FLAGS = 0x165160
local TMS_TREES = 0x1DB590
local TMS_BUILDINGS = 0x2029B0
local TMS_LIVE = 0x29FA30
local TMS_BASE = 0x2B3440
local TMS_DAMAGE = 0x3290A0
local TMS_AREAS = 0x363ED0
local TMS_LINKS = 0x38B2F0

-- Tile flags.
local F_STOCKPILE = 0x2
local F_WALL = 0x100
local F_CRENEL = 0x200
local F_STAIRS = 0x800
local F_LOW = 0x10000
local F_RAISED = 0x400000    -- the raised part of a crenellation
local F_TREE = 0x3000
-- What validateWallBuildPath refuses outright.
local F_BLOCKED = { 0x14, 0x70000401, 0x300000, 0x80 }

local M_WALL = 0x19
local M_CRENEL = 0x1A
local M_STAIRS = 0x1B
local M_WOODWALL = 0x2E

local MAP_SIZE = 400
local MAP_TILES = 80400
local TILES = MAP_SIZE * MAP_SIZE
local MAX_PATH = 2048
local MAX_AGE = 60            -- calls (two a frame) before a drag's route is checked again
local MAX_NODES = 60000

-- DATA block: the request, the cached key, the route and the restore exchange.
local D_REQUEST = 0x00        -- x1, y1, x2, y2, mapper, player, TileMapState, fresh
local D_VALID = 0x38
local D_COUNT = 0x40
local D_IDX = { validate = 0x44, place = 0x48, preview = 0x4C }
local D_ON = { validate = 0x50, place = 0x54, preview = 0x58 }
local D_R_TILE = 0x60
local D_R_TMS = 0x64
local D_R_RESULT = 0x68
local D_R_HEIGHT = 0x6C
local D_R_X = 0x70
local D_R_Y = 0x74
local D_LAST = 0x78            -- the crenellation repaired last in this placeWalls call
local D_STAIRS = 0x7C          -- the drag is stairs
local D_UNIT = 0x80            -- the unit to push off a crenellation, and UnitsState
local D_UNITS_STATE = 0x84
local D_LOW_STAIRS = 0xB0      -- 1: a low (wood) wall repairs damaged stairs too
local D_PLACE_ALT = 0xB4       -- 0x100: the placeWalls call in progress was placed with Alt held
local ALT_IN_REQUEST = 0x100   -- in the request's mapper dword: Alt held
local ALT_IN_COMMAND = 0x80    -- in the place-wall command's mapper byte: Alt held
local D_PATIENCE = 0x94        -- 1: the unit simply stopped there; more: ladder or walking
local D_CREN_TILE = 0x98       -- a new crenellation: tile, TileMapState, x, y; lua's height, low
local D_CREN_TMS = 0x9C
local D_CREN_X = 0xA0
local D_CREN_Y = 0xA4
local D_CREN_HEIGHT = 0xA8
local D_CREN_LOW = 0xAC
local D_PATH = 0x100
local DATA_SIZE = D_PATH + 4 * MAX_PATH

---------------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------------

local function expectBytes(address, bytes, purpose)
  for index, byte in ipairs(bytes) do
    if (core.readByte(address + index - 1) & 0xFF) ~= byte then
      error(string.format("%s: %s at 0x%X is not the code this module knows", MODULE_NAME,
        purpose, address))
    end
  end
end

local function readOperand(base, site, purpose)
  expectBytes(base + site[1], site[2], purpose)
  return core.readInteger(base + site[1] + #site[2])
end

local function checked(base, site, purpose)
  expectBytes(base + site[1], site[2], purpose)
  return base + site[1]
end

-- FASM gets a fixed 64 KB for source, symbols and output: only pass what a script uses.
local function assemble(script, values)
  local used = {}
  for name, value in pairs(values) do
    if script:find("%f[%w_]" .. name .. "%f[^%w_]") then
      used[name] = value
    end
  end
  return core.allocateAssembly(script, used)
end

-- The handler another extension redirected this entry to with a jump, or nil. That handler
-- runs the replaced instructions itself; a jump into the game image is not one.
local function redirectedTo(address)
  if (core.readByte(address) & 0xFF) ~= 0xE9 then return nil end
  local target = (address + 5 + core.readInteger(address + 1)) & 0xFFFFFFFF
  local imageFirst, imageLast = ucp.internal.getMainImageRange()
  if target >= imageFirst and target <= imageLast then return nil end
  return target
end

local function jumpCode(address, target, size)
  local code = { 0xE9, core.itob(core.getRelativeAddress(address, target, -5)) }
  for _ = 6, size do
    code[#code + 1] = 0x90
  end
  return code
end

local function setting(config, name)
  if type(config) == "table" and config[name] ~= nil then
    if type(config[name]) == "boolean" then return config[name] end
    log(ERROR, "Smarter Walls: " .. name .. " must be on or off. Using the default.")
  end
  return DEFAULTS[name]
end

local function byte(address)
  return core.readByte(address) & 0xFF
end

local function number(config, name, low, high)
  if type(config) ~= "table" then return DEFAULTS[name] end
  local value = config[name]
  if value == nil then return DEFAULTS[name] end
  if type(value) ~= "number" then
    log(ERROR, "Smarter Walls: " .. name .. " must be a number. Using the default.")
  elseif value >= low and value <= high and value % 1 == 0 then
    return value
  else
    log(WARNING, "Smarter Walls: " .. name .. " is outside the allowed values. Using the default.")
  end
  return DEFAULTS[name]
end

local function word(address)
  return core.readSmallInteger(address) & 0xFFFF
end

local function signedWord(address)
  local value = word(address)
  if value >= 0x8000 then value = value - 0x10000 end
  return value
end

-- A cdecl function with no arguments that runs `callback` in lua.
local function luaFunction(purpose, callback)
  local pad = core.allocateCode({ 0x90, 0x90, 0x90, 0x90, 0x90, 0xC3 })
  local reported = false
  core.detourCode(function(registers)
    local ok, message = pcall(callback)
    if not ok and not reported then
      reported = true
      log(WARNING, string.format("%s: %s failed: %s", MODULE_NAME, purpose, tostring(message)))
    end
    return registers
  end, pad, 5)
  return pad
end

---------------------------------------------------------------------------------------
-- The route of a dragged wall
---------------------------------------------------------------------------------------

-- A straight line of tiles from (x1, y1) to (x2, y2), one tile per step (Bresenham).
local function straightLine(x1, y1, x2, y2)
  local tiles = {}
  local dx, dy = math.abs(x2 - x1), -math.abs(y2 - y1)
  local sx = x1 < x2 and 1 or -1
  local sy = y1 < y2 and 1 or -1
  local err = dx + dy
  local x, y = x1, y1
  while true do
    tiles[#tiles + 1] = { x, y }
    if x == x2 and y == y2 then break end
    local e2 = 2 * err
    if e2 >= dy then err = err + dy; x = x + sx end
    if e2 <= dx then err = err + dx; y = y + sy end
  end
  return tiles
end

-- The game's own walk: diagonally until one axis lines up, then straight on.
local function gameLine(x1, y1, x2, y2)
  local tiles = {}
  local x, y = x1, y1
  while true do
    tiles[#tiles + 1] = { x, y }
    if x == x2 and y == y2 then break end
    if x ~= x2 then x = x + (x < x2 and 1 or -1) end
    if y ~= y2 then y = y + (y < y2 and 1 or -1) end
  end
  return tiles
end

-- A small binary heap of { cost, tie, id }.
local function heapPush(heap, item)
  heap[#heap + 1] = item
  local i = #heap
  while i > 1 do
    local p = i // 2
    local a, b = heap[p], heap[i]
    if a[1] < b[1] or (a[1] == b[1] and (a[2] < b[2] or (a[2] == b[2] and a[3] <= b[3]))) then
      break
    end
    heap[p], heap[i] = b, a
    i = p
  end
end

local function heapPop(heap)
  local top = heap[1]
  local last = heap[#heap]
  heap[#heap] = nil
  if #heap > 0 then
    heap[1] = last
    local i, n = 1, #heap
    while true do
      local l, r, s = 2 * i, 2 * i + 1, i
      local function less(a, b)
        return a[1] < b[1] or (a[1] == b[1] and (a[2] < b[2] or (a[2] == b[2] and a[3] < b[3])))
      end
      if l <= n and less(heap[l], heap[s]) then s = l end
      if r <= n and less(heap[r], heap[s]) then s = r end
      if s == i then break end
      heap[i], heap[s] = heap[s], heap[i]
      i = s
    end
  end
  return top
end

local NEIGHBOURS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
-- Stairs only ever step straight, never diagonally.
local NEIGHBOURS4 = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- A straight line of tiles that only steps along x or y, for stairs: each step takes the axis
-- that keeps the tile closer to the line.
local function straightLine4(x1, y1, x2, y2)
  local tiles = { { x1, y1 } }
  local dx, dy = x2 - x1, y2 - y1
  local sx, sy = dx < 0 and -1 or 1, dy < 0 and -1 or 1
  local x, y = x1, y1
  while x ~= x2 or y ~= y2 do
    local ex = math.abs(dx * (y - y1) - dy * (x + sx - x1))
    local ey = math.abs(dx * (y + sy - y1) - dy * (x - x1))
    if y == y2 or (x ~= x2 and (ex < ey or (ex == ey and math.abs(x2 - x) >= math.abs(y2 - y)))) then
      x = x + sx
    else
      y = y + sy
    end
    tiles[#tiles + 1] = { x, y }
  end
  return tiles
end

-- The game's own stairs walk: along x while x is further off, then along y.
local function gameLine4(x1, y1, x2, y2)
  local tiles = { { x1, y1 } }
  local x, y = x1, y1
  while x ~= x2 or y ~= y2 do
    if math.abs(x2 - x) > math.abs(y2 - y) then
      x = x + (x < x2 and 1 or -1)
    else
      y = y + (y < y2 and 1 or -1)
    end
    tiles[#tiles + 1] = { x, y }
  end
  return tiles
end

local function makeRouter(m, options)
  local enclosed = core.exposeCode(m.enclosed, 3, 1)

  local function tileOf(x, y)
    return core.readInteger(m.rows + 12 * y) + x
  end

  -- Can a wall of this kind go on (x, y)? Only what stays put counts - units, enemy range
  -- and the like are left to the game's own check, so the route does not jump about.
  -- Returns the step cost, or nil if not.
  -- An undamaged wall, stairs or crenellation: a new wall goes around it. Damaged ones are
  -- walked over, so the new wall repairs them.
  local function intactWall(tms, x, y)
    if x < 0 or y < 0 or x >= MAP_SIZE or y >= MAP_SIZE then return false end
    if byte(m.valid + y * MAP_SIZE + x) == 0 then return false end
    local tile = tileOf(x, y)
    local flags = core.readInteger(tms + TMS_FLAGS + 4 * tile)
    return flags & F_WALL ~= 0 and flags & F_STOCKPILE == 0 and byte(tms + TMS_DAMAGE + tile) == 0
  end

  local function avoidsWalls(mapper)
    return options.aroundWalls and mapper ~= M_STAIRS
  end

  -- A diagonal step squeezing between two undamaged wall tiles would cross that wall.
  local function crossesWall(tms, mapper, x, y, nx, ny)
    return avoidsWalls(mapper) and nx ~= x and ny ~= y
      and intactWall(tms, nx, y) and intactWall(tms, x, ny)
  end

  -- isEnd: the first or last tile, which may join an existing wall.
  local function cost(tms, mapper, x, y, isEnd)
    if x < 0 or y < 0 or x >= MAP_SIZE or y >= MAP_SIZE then return nil end
    if byte(m.valid + y * MAP_SIZE + x) == 0 then return nil end
    local tile = tileOf(x, y)
    local flags = core.readInteger(tms + TMS_FLAGS + 4 * tile)
    for _, mask in ipairs(F_BLOCKED) do
      if flags & mask ~= 0 then return nil end
    end
    if word(tms + TMS_BUILDINGS + 2 * tile) ~= 0 then return nil end
    if flags & F_TREE ~= 0 then
      local tree = signedWord(tms + TMS_TREES + 2 * tile)
      if tree > 0 and tree < 2000 then
        -- the game builds a wall straight through trees (and clears them); with flowTrees the
        -- wall goes round them like round any other obstacle - but the two ends a player picks
        -- stay as asked
        if options.flowTrees and not isEnd then return nil end
        local kind = signedWord(m.treeTypes + tree * 0x9C) - 5
        if kind < 0 or kind > 14 or kind == 10 then return nil end
      end
    end
    if mapper == M_STAIRS then
      -- the game's stairs end at the first wall they meet, so they go around every wall
      if not isEnd and flags & F_WALL ~= 0 then return nil end
    elseif not isEnd and avoidsWalls(mapper) and flags & F_WALL ~= 0
        and byte(tms + TMS_DAMAGE + tile) == 0 then
      return nil
    end
    if mapper == M_CRENEL then
      if enclosed(tms, tile, y) == 0 then return nil end
      -- along the wall, not over it
      if flags & F_WALL ~= 0 then return 3 end
    end
    return 1
  end

  local function allFree(tms, mapper, tiles)
    for i, t in ipairs(tiles) do
      if cost(tms, mapper, t[1], t[2], i == 1 or i == #tiles) == nil then return false end
      local p = tiles[i - 1]
      if p and crossesWall(tms, mapper, p[1], p[2], t[1], t[2]) then return false end
    end
    return true
  end

  -- A* from start to goal over tiles a wall can take, kept close to the straight line:
  -- every step costs 4 * length, every tile its distance from the line (times the line's
  -- length, so everything stays in whole numbers and every machine gets the same route).
  local function around(tms, mapper, x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.max(math.abs(dx), math.abs(dy))
    local margin = 12 + length // 2
    local minX, maxX = math.max(0, math.min(x1, x2) - margin), math.min(MAP_SIZE - 1, math.max(x1, x2) + margin)
    local minY, maxY = math.max(0, math.min(y1, y2) - margin), math.min(MAP_SIZE - 1, math.max(y1, y2) + margin)
    local step = 4 * length
    local function h(x, y)
      return step * math.max(math.abs(x2 - x), math.abs(y2 - y))
    end
    local start, goal = y1 * MAP_SIZE + x1, y2 * MAP_SIZE + x2
    local best, from, closed = { [start] = 0 }, {}, {}
    local heap = {}
    heapPush(heap, { h(x1, y1), h(x1, y1), start })
    local expanded = 0
    while #heap > 0 do
      local item = heapPop(heap)
      local id = item[3]
      if id == goal then
        local tiles = {}
        while id ~= nil do
          table.insert(tiles, 1, { id % MAP_SIZE, id // MAP_SIZE })
          id = from[id]
        end
        return tiles
      end
      if not closed[id] then
        closed[id] = true
        expanded = expanded + 1
        if expanded > MAX_NODES then return nil end
        local x, y = id % MAP_SIZE, id // MAP_SIZE
        for _, n in ipairs(mapper == M_STAIRS and NEIGHBOURS4 or NEIGHBOURS) do
          local nx, ny = x + n[1], y + n[2]
          if nx >= minX and nx <= maxX and ny >= minY and ny <= maxY then
            local nid = ny * MAP_SIZE + nx
            if not closed[nid] then
              local c = (nid == goal) and 1 or cost(tms, mapper, nx, ny)
              if c ~= nil and crossesWall(tms, mapper, x, y, nx, ny) then c = nil end
              if c ~= nil then
                local off = math.abs(dx * (ny - y1) - dy * (nx - x1))
                local g = best[id] + step * c + off
                if best[nid] == nil or g < best[nid] then
                  best[nid] = g
                  from[nid] = id
                  local hn = h(nx, ny)
                  heapPush(heap, { g + hn, hn, nid })
                end
              end
            end
          end
        end
      end
    end
    return nil
  end

  -- A wall, stairs or crenellation tile the game would repair: wear on it, no building or stockpile.
  local function damagedWall(tms, x, y)
    if x < 0 or y < 0 or x >= MAP_SIZE or y >= MAP_SIZE then return false end
    if byte(m.valid + y * MAP_SIZE + x) == 0 then return false end
    local tile = tileOf(x, y)
    local flags = core.readInteger(tms + TMS_FLAGS + 4 * tile)
    return flags & F_WALL ~= 0 and flags & F_STOCKPILE == 0
      and word(tms + TMS_BUILDINGS + 2 * tile) == 0 and byte(tms + TMS_DAMAGE + tile) ~= 0
  end

  local function route(r)
    local x1, y1, x2, y2 = r.x1, r.y1, r.x2, r.y2
    -- A wall stroke that starts on a damaged wall tile only repairs: just the damaged wall
    -- tiles along the line are part of it, nothing new is built and nothing is charged for it.
    -- Damaged wall tiles within repairRadius of the line count too, nearest the start first,
    -- so the stone is spent from where the player started. Alt held: drawn as usual.
    if options.repairOnly and not r.alt and (r.mapper == M_WALL or r.mapper == M_WOODWALL)
        and damagedWall(r.tms, x1, y1) then
      local radius = options.repairRadius or 0
      local repair, seen = {}, {}
      for _, t in ipairs(options.anyAngle and straightLine(x1, y1, x2, y2) or gameLine(x1, y1, x2, y2)) do
        for dy = -radius, radius do
          for dx = -radius, radius do
            local x, y = t[1] + dx, t[2] + dy
            local id = y * MAP_SIZE + x
            if x >= 0 and y >= 0 and x < MAP_SIZE and y < MAP_SIZE
                and dx * dx + dy * dy <= radius * radius + radius and not seen[id] then
              seen[id] = true
              if damagedWall(r.tms, x, y) then
                local ox, oy = x - x1, y - y1
                repair[#repair + 1] = { x, y, ox * ox + oy * oy, id }
              end
            end
          end
        end
      end
      table.sort(repair, function(a, b)
        if a[3] ~= b[3] then return a[3] < b[3] end
        return a[4] < b[4]
      end)
      while #repair > MAX_PATH do repair[#repair] = nil end
      return repair
    end
    local line
    if r.mapper == M_STAIRS then
      line = options.anyAngle and straightLine4(x1, y1, x2, y2) or gameLine4(x1, y1, x2, y2)
    else
      line = options.anyAngle and straightLine(x1, y1, x2, y2) or gameLine(x1, y1, x2, y2)
    end
    if not options.flow or allFree(r.tms, r.mapper, line) then
      return options.anyAngle and line or nil
    end
    return around(r.tms, r.mapper, x1, y1, x2, y2) or (options.anyAngle and line or nil)
  end

  return function()
    core.writeInteger(m.data + D_VALID, 0)
    local function at(offset) return core.readInteger(m.data + D_REQUEST + offset) end
    local r = { x1 = at(0), y1 = at(4), x2 = at(8), y2 = at(0xC), mapper = at(0x10) & 0xFF,
      alt = at(0x10) & ALT_IN_REQUEST ~= 0, tms = at(0x18) }
    for _, v in ipairs({ r.x1, r.y1, r.x2, r.y2 }) do
      if v < 0 or v >= MAP_SIZE then return end
    end
    if r.mapper ~= M_WALL and r.mapper ~= M_WOODWALL and r.mapper ~= M_CRENEL
        and r.mapper ~= M_STAIRS then return end
    local tiles = route(r)
    if tiles == nil or #tiles == 0 or #tiles > MAX_PATH then return end
    for i, t in ipairs(tiles) do
      core.writeInteger(m.data + D_PATH + 4 * (i - 1), t[1] | (t[2] << 16))
    end
    core.writeInteger(m.data + D_COUNT, #tiles)
    core.writeInteger(m.data + D_VALID, 1)
  end
end

---------------------------------------------------------------------------------------
-- How tall a crenellation is
---------------------------------------------------------------------------------------

-- A crenellation's height from what it stands next to:
--   walls first (all eight neighbours): the tallest wall beside it (its height before any
--   damage) plus 8, low (flag 0x10000) when that wall is a low one, such as a wood wall;
--   else stairs: the step directly beside it (straight neighbours; diagonal ones only when
--   there is none), the lowest one when it touches several - steps 1 to 3 counted down from
--   the wall give a tall crenellation, 4 and lower a low one. A crenellation beside step 4 also touches step 3 diagonally, which is
--   why only the straight neighbour counts;
--   else crenellations: as tall as the tallest one beside it.
-- Towers and gatehouses do not count. Nothing to go by: nil, and the game decides.
local STRAIGHT = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
local DIAGONAL_ONLY = { { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }

local function makeCrenelHeight(m)
  local function tileAt(x, y)
    if x < 0 or y < 0 or x >= MAP_SIZE or y >= MAP_SIZE then return nil end
    if byte(m.valid + y * MAP_SIZE + x) == 0 then return nil end
    return core.readInteger(m.rows + 12 * y) + x
  end

  -- A wall-family tile that counts (not a stockpile, tower or gatehouse): its flags and its
  -- height before damage.
  local function piece(tms, x, y)
    local tile = tileAt(x, y)
    if tile == nil then return nil end
    local flags = core.readInteger(tms + TMS_FLAGS + 4 * tile)
    if flags & F_WALL == 0 or flags & F_STOCKPILE ~= 0 then return nil end
    if word(tms + TMS_BUILDINGS + 2 * tile) ~= 0 then return nil end
    return flags, byte(tms + TMS_LIVE + tile) + byte(tms + TMS_DAMAGE + tile)
  end

  -- Which step a stairs tile is, counted from the top: climb to the neighbouring stairs one
  -- step (16) higher until there is none.
  local function step(tms, x, y, height)
    local n = 1
    for _ = 1, 8 do
      local up
      for _, d in ipairs(STRAIGHT) do
        local flags, h = piece(tms, x + d[1], y + d[2])
        if flags ~= nil and flags & F_STAIRS ~= 0 and math.abs(h - height - STAIR_STEP) <= 2 then
          up = { x + d[1], y + d[2], h }
          break
        end
      end
      if up == nil then return n end
      n = n + 1
      x, y, height = up[1], up[2], up[3]
    end
    return n
  end

  return function(tms, x, y)
    local here = tileAt(x, y)
    if here == nil then return nil end
    local base = byte(tms + TMS_BASE + here)
    local wall, wallLow, crenel, crenelLow
    for _, d in ipairs(NEIGHBOURS) do
      local flags, height = piece(tms, x + d[1], y + d[2])
      if flags ~= nil and flags & F_STAIRS == 0 then
        if flags & F_CRENEL ~= 0 then
          if crenel == nil or height > crenel then crenel, crenelLow = height, flags & F_LOW ~= 0 end
        elseif wall == nil or height > wall then
          wall, wallLow = height, flags & F_LOW ~= 0
        end
      end
    end
    if wall ~= nil then
      return math.min(255, wall + CRENEL_ABOVE_WALL), wallLow
    end
    for _, ring in ipairs({ STRAIGHT, DIAGONAL_ONLY }) do
      local best, bestHeight
      for _, d in ipairs(ring) do
        local flags, height = piece(tms, x + d[1], y + d[2])
        if flags ~= nil and flags & F_STAIRS ~= 0 and (best == nil or height < bestHeight) then
          best, bestHeight = d, height
        end
      end
      if best ~= nil then
        if step(tms, x + best[1], y + best[2], bestHeight) <= STAIRS_TALL_UP_TO then
          return math.min(255, base + CRENEL_TALL), false
        end
        return math.min(255, base + CRENEL_LOW), true
      end
    end
    if crenel ~= nil then
      return crenel, crenelLow
    end
    return nil
  end
end

---------------------------------------------------------------------------------------
-- Putting damaged stairs and crenellations back
---------------------------------------------------------------------------------------

local function makeRestore(m, options)
  local crenelHeight = options.crenellationHeights and makeCrenelHeight(m) or nil
  -- The stairs' height before they were damaged, for stairs damaged before this module
  -- saw them: the damage counter gives back what was knocked off one point at a time; the
  -- first hit on tall stairs also took 20 off without counting it. Stairs step by 16, so a
  -- neighbour that is intact says which of the two it was when the numbers allow both.
  local function guessStairs(tms, x, y, flags, live, damage, base)
    local v = live + damage
    if flags & F_LOW ~= 0 or v - base <= 40 then return v end
    if v - base > 60 then return v + 20 end
    local matchLow, matchHigh = false, false
    for _, n in ipairs(NEIGHBOURS) do
      local nx, ny = x + n[1], y + n[2]
      if nx >= 0 and ny >= 0 and nx < MAP_SIZE and ny < MAP_SIZE
          and byte(m.valid + ny * MAP_SIZE + nx) ~= 0 then
        local nt = core.readInteger(m.rows + 12 * ny) + nx
        local nf = core.readInteger(tms + TMS_FLAGS + 4 * nt)
        if nf & F_WALL ~= 0 and nf & F_STOCKPILE == 0 and byte(tms + TMS_DAMAGE + nt) == 0 then
          local nh = byte(tms + TMS_LIVE + nt)
          if math.abs(nh - v) == 16 then matchLow = true end
          if math.abs(nh - (v + 20)) == 16 then matchHigh = true end
        end
      end
    end
    if matchHigh and not matchLow then return v + 20 end
    return v
  end

  return function()
    local tile = core.readInteger(m.data + D_R_TILE)
    local tms = core.readInteger(m.data + D_R_TMS)
    core.writeInteger(m.data + D_R_RESULT, 0)
    if tile < 0 or tile >= TILES then return end
    local flags = core.readInteger(tms + TMS_FLAGS + 4 * tile)
    if flags & F_WALL == 0 or flags & F_STOCKPILE ~= 0 then return end
    local live = byte(tms + TMS_LIVE + tile)
    local base = byte(tms + TMS_BASE + tile)
    local damage = byte(tms + TMS_DAMAGE + tile)
    local height, result
    if flags & F_CRENEL ~= 0 then
      if not options.crenellations then return end
      -- the game's own crenellation heights: low next to low walls, tall otherwise - or, with
      -- crenellationHeights on, the height its neighbours give it
      height = base + ((flags & F_LOW ~= 0) and CRENEL_LOW or CRENEL_TALL)
      if crenelHeight ~= nil then
        height = crenelHeight(tms, core.readInteger(m.data + D_R_X),
          core.readInteger(m.data + D_R_Y)) or height
      end
      if damage == 0 and live >= height then
        -- intact: turned into wall, unless it was repaired a moment ago in this same wall
        if core.readInteger(m.data + D_LAST) == tile then
          core.writeInteger(m.data + D_R_RESULT, 3)
        end
        return
      end
      result = 2
      core.writeInteger(m.data + D_LAST, tile)
    elseif flags & F_STAIRS ~= 0 then
      if not options.stairs or damage == 0 then return end
      local v = live + damage
      local record = byte(m.record + tile)
      if record ~= 0 and record >= v and record <= v + 60 then
        height = record
      else
        height = guessStairs(tms, core.readInteger(m.data + D_R_X), core.readInteger(m.data + D_R_Y),
          flags, live, damage, base)
      end
      result = 1
    else
      return
    end
    core.writeInteger(m.data + D_R_HEIGHT, math.min(height, 255))
    core.writeInteger(m.data + D_R_RESULT, result)
  end
end

---------------------------------------------------------------------------------------
-- Nobody stays on the raised part of a crenellation
---------------------------------------------------------------------------------------

-- Offsets around a tile, nearest first.
local function nearestFirst(radius)
  local offsets = {}
  for dy = -radius, radius do
    for dx = -radius, radius do
      if dx ~= 0 or dy ~= 0 then
        offsets[#offsets + 1] = { dx, dy, dx * dx + dy * dy }
      end
    end
  end
  table.sort(offsets, function(a, b)
    if a[3] ~= b[3] then return a[3] < b[3] end
    if a[2] ~= b[2] then return a[2] < b[2] end
    return a[1] < b[1]
  end)
  return offsets
end

local function makePushOff(m)
  local setPosition = core.exposeCode(m.setPosition, 5, 1)
  local setDestination = core.exposeCode(m.setDestination, 5, 1)
  local offsets = nearestFirst(PUSH_RADIUS)
  local tms = m.tms

  local function tileAt(x, y)
    if x < 0 or y < 0 or x >= MAP_SIZE or y >= MAP_SIZE then return nil end
    if byte(m.valid + y * MAP_SIZE + x) == 0 then return nil end
    return core.readInteger(m.rows + 12 * y) + x
  end

  local function raised(x, y)
    local tile = tileAt(x, y)
    return tile ~= nil and core.readInteger(tms + TMS_FLAGS + 4 * tile) & F_RAISED ~= 0
  end

  -- A wall tile a unit can stand on: wall or stairs, no crenellation of any kind, not a
  -- stockpile, linked to the map. With none in reach the unit stays where it is.
  local function safe(x, y, area)
    local tile = tileAt(x, y)
    if tile == nil then return nil end
    local flags = core.readInteger(tms + TMS_FLAGS + 4 * tile)
    if flags & F_WALL == 0 or flags & (F_CRENEL | F_RAISED | F_STOCKPILE) ~= 0 then return nil end
    if byte(tms + TMS_LINKS + tile) == 0 then return nil end
    if area ~= nil and word(tms + TMS_AREAS + 2 * tile) ~= area then return nil end
    return tile
  end

  -- Every remembered place that is the raised tile now points at the new one, so nothing
  -- the game does on its own sends the unit back.
  local function forget(base, x, y, nx, ny)
    for _, pair in ipairs({ { U_GOAL_X, U_GOAL_Y }, { U_DEST_X, U_DEST_Y },
        { U_RESUME_X, U_RESUME_Y }, { U_PLANNED_X, U_PLANNED_Y } }) do
      if signedWord(base + pair[1]) == x and signedWord(base + pair[2]) == y then
        core.writeSmallInteger(base + pair[1], nx)
        core.writeSmallInteger(base + pair[2], ny)
      end
    end
  end

  return function()
    local unit = core.readInteger(m.data + D_UNIT)
    local state = core.readInteger(m.data + D_UNITS_STATE)
    local base = state + UNITS_FROM_STATE + unit * UNIT_SIZE
    local x, y = signedWord(base + U_X), signedWord(base + U_Y)
    local here = core.readInteger(base + U_TILE)
    if here < 0 or here >= TILES then return end
    -- where it was going, if that is somewhere else it can still get to
    local goalX, goalY = signedWord(base + U_GOAL_X), signedWord(base + U_GOAL_Y)
    local onward = core.readInteger(m.data + D_PATIENCE) > 1
      and (goalX ~= x or goalY ~= y) and tileAt(goalX, goalY) ~= nil and not raised(goalX, goalY)
    local area = word(tms + TMS_AREAS + 2 * here)
    for _, sameArea in ipairs(area ~= 0 and { true, false } or { false }) do
      for _, o in ipairs(offsets) do
        local nx, ny = x + o[1], y + o[2]
        local tile = safe(nx, ny, sameArea and area or nil)
        if tile ~= nil then
          setPosition(state, unit, nx, ny, byte(tms + TMS_LIVE + tile))
          if onward then
            -- on its way down a ladder or somewhere else: carry on from the new tile
            forget(base, x, y, nx, ny)
            setDestination(state, unit, goalX, goalY, 0)
          else
            -- it has arrived there, so it does not walk back
            forget(base, x, y, nx, ny)
            forget(base, goalX, goalY, nx, ny)
            core.writeSmallInteger(base + U_GOAL_X, nx)
            core.writeSmallInteger(base + U_GOAL_Y, ny)
            core.writeSmallInteger(base + U_DEST_X, nx)
            core.writeSmallInteger(base + U_DEST_Y, ny)
            core.writeInteger(base + U_GOAL_TILE, tile)
          end
          return
        end
      end
    end
  end
end

---------------------------------------------------------------------------------------
-- Enable
---------------------------------------------------------------------------------------

local function enable(self, config)
  local options = {}
  for name, default in pairs(DEFAULTS) do
    if type(default) == "boolean" then options[name] = setting(config, name) end
  end
  options.repairRadius = number(config, "repairRadius", 0, 10)
  local routing = options.anyAngle or options.flow or options.repairOnly
  local restoring = options.stairs or options.crenellations
  if not routing and not restoring and not options.walkableCrenellations
      and not options.diagonalSiege and not options.crenellationHeights
      and not options.diagonalStuck and not options.crenellationTowers
      and not options.lowTowerTiles then return end

  local bindings = {}
  local function scan(pattern, purpose)
    local binding = bindings[pattern]
    if not binding then
      local found, address = pcall(core.AOBScan, pattern)
      binding = {address = found and address or nil}
      bindings[pattern] = binding
    end
    if not binding.address then error(purpose .. " not found", 0) end
    return binding.address
  end
  local function install(feature, prepare)
    local patches = {}
    local function write(address, code)
      patches[#patches + 1] = {address, code}
    end
    local function jumpTo(address, target, size)
      write(address, jumpCode(address, target, size))
    end
    local ok, reason = pcall(prepare, write, jumpTo)
    if not ok then
      log(ERROR, feature .. " is off. " .. tostring(reason))
      return false
    end
    for _, patch in ipairs(patches) do core.writeCode(patch[1], patch[2]) end
    return true
  end
  local function drag(name)
    return scan(FUNCTIONS[name].aob, "the wall drag " .. name .. " routine")
  end

  local data = core.allocate(DATA_SIZE, true)
  local record = core.allocate(TILES + 16, true)
  local counts
  local function resetWorldState()
    core.setMemory(data, 0, DATA_SIZE)
    core.setMemory(record, 0, TILES + 16)
    if counts then core.setMemory(counts, 0, MAX_UNITS * 5) end
    -- the next look at the crenellations under siege starts over
    if SIEGE.last then core.writeInteger(SIEGE.last, 0x7FFFFFFF) end
    core.writeInteger(data + D_LOW_STAIRS, (options.stairs and options.stairsLowWalls) and 1 or 0)
  end
  resetWorldState()
  modules["map-extensions"]:registerSection(MODULE_NAME, {
    initialize = resetWorldState,
    deserialize = resetWorldState,
    serialize = function() end,
  })
  local function mapTiles()
    local validate = drag("validate")
    return {
      data = data,
      record = record,
      valid = readOperand(validate, VALIDATE_VALID, "the map's valid tiles"),
      rows = readOperand(validate, VALIDATE_ROWS, "the map rows"),
    }, validate
  end
  local function tileMap()
    return core.readInteger(scan(AOB_TILE_FLAGS, "the tile flags") + TILE_FLAGS_OPERAND) - TMS_FLAGS
  end
  local function freeTile()
    return scan(AOB_FREE_TILE, "the siege tower dock search") + FREE_TILE_START
  end

  -- 5. The raised part of a crenellation: any route may cross it, nobody is sent to stand on it.
  if options.walkableCrenellations then
    install("Walkable crenellations", function(write, jumpTo)
      local ticks = core.readInteger(scan(AOB_TICKS, "the game tick counter") + 8)
      local m = mapTiles()
      m.tms = tileMap()
      local linkSelf = scan(AOB_LINK_SELF, "the tile's link test")
      local neighbour = scan(AOB_LINK_NEIGHBOUR, "the neighboring tile's link test")
      local siegeScan, siegeLast = 0, 0
      if not options.crenellationAttached and not options.crenellationSiege then
        write(linkSelf + LINK_SELF_IMM, { 0, 0, 0, 0 })
        write(neighbour + LINK_NEIGHBOUR_IMM, { 0, 0, 0, 0 })
      else
        local relinkAt = scan(AOB_RELINK, "the tile relink routine")
        local builder = linkSelf - LINK_BUILDER_FROM_SELF
        expectBytes(builder, { 0x83, 0xEC, 0x40 }, "the path link builder")
        local place = drag("place")
        local dirtyA = readOperand(place, PLACE_DIRTY, "the area update flag")
        local dirtyB = readOperand(place, PLACE_DIRTY_2, "the area update flag")
        local freeTileSite = freeTile()
        local tileY = readOperand(freeTileSite, FREE_TILE_Y, "the tile rows")
        local paths = readOperand(freeTileSite, FREE_TILE_PF, "the path finder")
        local attachQueue = core.allocate(8 * ATTACH_QUEUE + 12, true)
        local attachStamp = core.allocate(4 * TILES, true)
        local attachCache = core.allocate(5 * TILES, true)
        local siege = core.allocate(28 + 10 * SIEGE.list, true)
        local siegeOpen = core.allocate(4 * TILES, true)
        core.writeInteger(siege, 1)
        local attached = assemble(templates.attached, {
          SIEGE = options.crenellationSiege and 1 or 0, SIEGE_GEN = siege, SIEGE_OPEN = siegeOpen,
          TILE_Y = tileY, TMS = m.tms, FLAGS = m.tms + TMS_FLAGS, DAMAGE = m.tms + TMS_DAMAGE,
          TILE_LIMIT = MAP_TILES, DEPTH = ATTACH_DEPTH, AQ = attachQueue, AD = attachQueue + 4 * ATTACH_QUEUE,
          AQ_MAX = ATTACH_QUEUE, GEN = attachQueue + 8 * ATTACH_QUEUE, STAMP = attachStamp,
          CACHE_ON = attachQueue + 8 * ATTACH_QUEUE + 4, CACHE_GEN = attachQueue + 8 * ATTACH_QUEUE + 8,
          CACHE_STAMP = attachCache, CACHE_VAL = attachCache + 4 * TILES,
        })
        jumpTo(linkSelf, assemble(templates.linkSelf, {
          ATTACHED = attached, CONTINUE = linkSelf + LINK_SELF_SIZE,
          NO_LINKS = linkSelf + LINK_SELF_SIZE + core.readInteger(linkSelf + LINK_SELF_JUMP),
        }), LINK_SELF_SIZE)
        jumpTo(neighbour, assemble(templates.linkNeighbour, {
          ATTACHED = attached, RAISED = neighbour + LINK_NEIGHBOUR_SIZE,
          WALL = neighbour + LINK_NEIGHBOUR_SIZE + (core.readByte(neighbour + LINK_NEIGHBOUR_JUMP) & 0xFF),
        }), LINK_NEIGHBOUR_SIZE)
        -- a wall going down or coming up relinks the raised parts around it too
        local relinkQueue = core.allocate(8 * RELINK_QUEUE + 8, true)
        local relinkStamps = core.allocate(8 * TILES, true)
        local relinkGame = assemble(templates.relinkGame, { RESUME = relinkAt + RELINK_SIZE })
        jumpTo(relinkAt, assemble(templates.relink, {
          GAME_RELINK = relinkGame, TILE_Y = tileY, TMS = m.tms, FLAGS = m.tms + TMS_FLAGS, TILE_LIMIT = MAP_TILES,
          PATHS = paths, BUILD_LINKS = builder, REACH = ATTACH_DEPTH + 1,
          QUEUE = relinkQueue, QDIST = relinkQueue + 4 * RELINK_QUEUE, QCOUNT = relinkQueue + 8 * RELINK_QUEUE,
          QUEUE_MAX = RELINK_QUEUE, RGEN = relinkQueue + 8 * RELINK_QUEUE + 4,
          SEEN = relinkStamps, BUILT = relinkStamps + 4 * TILES,
          CACHE_ON = attachQueue + 8 * ATTACH_QUEUE + 4, CACHE_GEN = attachQueue + 8 * ATTACH_QUEUE + 8,
          DIRTY_A = dirtyA, DIRTY_B = dirtyB,
        }), RELINK_SIZE)
        if options.crenellationSiege then
          siegeLast = siege + 4
          SIEGE.last = siegeLast
          core.writeInteger(siegeLast, 0x7FFFFFFF)
          siegeScan = assemble(templates.siegeScan, {
            SIEGE_GEN = siege, SIEGE_LAST = siegeLast, CHANGED = siege + 8, FRESH = siege + 12,
            COUNT = siege + 16, DIST = siege + 20, OLD_COUNT = siege + 24,
            LIST = siege + 28, OLD = siege + 28 + 4 * SIEGE.list, LDIST = siege + 28 + 8 * SIEGE.list,
            LNEW = siege + 28 + 9 * SIEGE.list, LIST_MAX = SIEGE.list, SIEGE_REACH = SIEGE.reach,
            SIEGE_OPEN = siegeOpen, CLIMBS = paths + SIEGE.climbs, ROWS = m.rows,
            TYPES = readOperand(freeTileSite, FREE_TILE_TYPES, "the building types"),
            TILE_Y = tileY, TMS = m.tms, FLAGS = m.tms + TMS_FLAGS, TILE_LIMIT = MAP_TILES,
            PATHS = paths, BUILD_LINKS = builder,
            RGEN = relinkQueue + 8 * RELINK_QUEUE + 4, BUILT = relinkStamps + 4 * TILES,
            CACHE_ON = attachQueue + 8 * ATTACH_QUEUE + 4, CACHE_GEN = attachQueue + 8 * ATTACH_QUEUE + 8,
            DIRTY_A = dirtyA, DIRTY_B = dirtyB,
            AREA_WAIT = core.readInteger(scan(SIEGE.areaWait, "the area update") + 1),
          })
        end
      end

      -- assassins may climb onto them as well, so a crenellation of any thickness or direction
      -- is no obstacle (the raised parts are crossable now, so they can walk on from there)
      local search = scan(AOB_ASSASSIN_SEARCH, "the assassins' route search")
      for _, at in ipairs(ASSASSIN_TARGET) do
        expectBytes(search + at, ASSASSIN_TARGET_BYTES, "the assassins' climb test")
      end
      local climb = scan(AOB_ASSASSIN_STEP, "the assassins' climbing step")
      local open = { core.itob(SIEGE_BLOCKED & ~F_RAISED) }
      if options.crenellationSiege then
        -- closed raised parts have no path links: assassins get their own way across them
        local flags, refused = m.tms + TMS_FLAGS, SIEGE_BLOCKED & ~F_RAISED
        local buildings = readOperand(search, SIEGE.buildings, "the assassins' building test")
        for _, at in ipairs(ASSASSIN_TARGET) do
          local site = search + at
          expectBytes(site + 8, { 0xBF, 0, 0, 0 }, "the assassins' climb test")
          jumpTo(site, assemble(templates.assassinSearch, {
            REFUSED = refused, BUILDINGS = buildings, RESUME = site + 12, SKIP = site + 12 + 0xBF,
            ACCEPT = site + 0x4E,
          }), 12)
        end
        local trace = scan(SIEGE.trace, "the assassins' walk back")
        jumpTo(trace + 11, assemble(templates.assassinTrace, {
          FLAGS = flags, ACCEPT = trace + 20, REJECT = trace + 20 + 0x41,
        }), 9)
        expectBytes(climb + SIEGE.walk[1], SIEGE.walk[2], "a step along a path link")
        jumpTo(climb, assemble(templates.assassinStep, {
          REFUSED = refused, FLAGS = flags, RESUME = climb + 8, REFUSE = climb + 8 + 0x23,
          WALK = climb + SIEGE.walk[1],
        }), 8)
      else
        for _, at in ipairs(ASSASSIN_TARGET) do
          write(search + at + 2, open)
        end
        write(climb + 2, open)
      end

      local destination = scan(AOB_DESTINATION, "where a unit is given a destination")
      local steps = core.allocate(8 * #DESTINATION_STEPS, true)
      for i, d in ipairs(DESTINATION_STEPS) do
        core.writeInteger(steps + 8 * (i - 1), d[1])
        core.writeInteger(steps + 8 * (i - 1) + 4, d[2])
      end
      jumpTo(destination, assemble(templates.destination, {
        ROWS = m.rows, VALID = m.valid, FLAGS = m.tms + TMS_FLAGS, LINKS = m.tms + TMS_LINKS,
        DIRECTIONS = steps, RESUME = destination + DESTINATION_SIZE,
      }), DESTINATION_SIZE)

      -- a group spreading out on a wall is never given one as its place
      local spreadWall = scan(AOB_SPREAD_WALL, "where a group spreads out on a wall")
      local spreadAny = scan(AOB_SPREAD_ANY, "where a group spreads out")
      jumpTo(spreadWall, assemble(templates.spreadWall, {
        FLAGS = m.tms + TMS_FLAGS, RESUME = spreadWall + SPREAD_WALL_SIZE,
      }), SPREAD_WALL_SIZE)
      jumpTo(spreadAny, assemble(templates.spreadAny, {
        FLAGS = m.tms + TMS_FLAGS, TAKE = spreadAny + SPREAD_ANY_SIZE + 0x1E,
        NEXT = spreadAny + SPREAD_ANY_SIZE,
      }), SPREAD_ANY_SIZE)
      -- ladders and siege towers may set up against them too
      write(scan(AOB_LADDER_WALL, "where a ladder is leant against a wall") + LADDER_WALL_IMM,
        { 0x02, 0, 0, 0 })
      write(scan(AOB_WALL_PAIR, "where troops are sent to a wall") + WALL_PAIR_IMM, { 0, 0, 0, 0 })

      m.setPosition = scan(AOB_SET_POSITION, "where a unit is put down")
      m.setDestination = scan(AOB_SET_DESTINATION, "the unit route search") - SET_DESTINATION_START
      local tick = scan(AOB_UNIT_TICK, "the unit update loop") - UNIT_TICK_SIZE
      local chain = redirectedTo(tick)
      if not chain then expectBytes(tick, { 0x83, 0xC2, 0x01, 0x89, 0x16 }, "the unit update loop") end
      local pushOff = luaFunction("moving a unit off a crenellation", makePushOff(m))
      counts = core.allocate(MAX_UNITS * 5, true)
      local long = math.min(255, math.max(1,
        (number(config, "ladderWait", 1, 60) * TICKS_PER_SECOND + CHECK_TICKS - 1) // CHECK_TICKS))
      jumpTo(tick, assemble(templates.unitTick, {
        STATE = data, TICKS = ticks, SIEGE_SCAN = siegeScan, SIEGE_LAST = siegeLast,
        UNITS_OFF = UNITS_FROM_STATE, TILES = TILES, FLAGS = m.tms + TMS_FLAGS, PUSH_OFF = pushOff,
        MAX_UNITS = MAX_UNITS, COUNTS = counts, LAST = counts + MAX_UNITS, LONG = long,
        RESUME = tick + UNIT_TICK_SIZE, CHAIN = chain or 0,
      }), UNIT_TICK_SIZE)
    end)
  end

  -- 6. Ladders take on diagonal walls (siege tower docking is Improved Siegeengines' now).
  if options.diagonalSiege then
    install("Diagonal ladder placement", function(write)
      local tableStart = scan(AOB_PAIR_TABLE, "the directions troops look for a wall in")
      local tableEnd = scan(AOB_PAIR_TABLE_END, "the directions troops look for a wall in")
      local directions = core.allocate(8 * #PAIR_DIRECTIONS, true)
      for i, d in ipairs(PAIR_DIRECTIONS) do
        core.writeInteger(directions + 8 * (i - 1), d[1])
        core.writeInteger(directions + 8 * (i - 1) + 4, d[2])
      end
      write(tableStart + 1, { core.itob(directions) })
      write(tableEnd + 2, { core.itob(directions + 8 * #PAIR_DIRECTIONS) })
    end)
  end

  -- 10. A crenellation never leads into a tower, keep or gatehouse (only walls and stairs do).
  -- 11. A tower-flagged tile at ground height (killing pits beside a tower) gets no links out
  --     to plain ground: the game never links back into it, and such one-way links made routes
  --     fail and the game rebuild every path link on the map, many times a second.
  if options.crenellationTowers or options.lowTowerTiles then
    install("Tower and crenellation access", function(_, jumpTo)
      local tms = tileMap()
      local freeTileSite = freeTile()
      local tileY = readOperand(freeTileSite, FREE_TILE_Y, "the tile rows")
      local store = scan(AOB_LINK_STORE, "the path link builder's store")
      jumpTo(store, assemble(templates.towerAccess, {
        FLAGS = tms + TMS_FLAGS, BUILDINGS = tms + TMS_BUILDINGS, LINKS = tms + TMS_LINKS,
        TILE_Y = tileY, TMS = tms, RESUME = store + LINK_STORE_SIZE,
        TYPES = readOperand(freeTileSite, FREE_TILE_TYPES, "the building types"),
        CRENEL = options.crenellationTowers and 1 or 0, LOW_TOWER = options.lowTowerTiles and 1 or 0,
      }), LINK_STORE_SIZE)
    end)
  end

  -- 9. Units stuck at two low walls touching diagonally (a game bug).
  if options.diagonalStuck then
    install("The diagonal wall path fix", function(_, jumpTo)
      for _, cut in ipairs(DIAGONAL_CUTS) do
        local at = scan(cut.aob, "the path link builder's diagonal rule")
        jumpTo(at, assemble(templates.diagonalCut, {
          SIDES = cut.sides, MASK = cut.mask, RESUME = at + DIAGONAL_CUT_SIZE,
        }), DIAGONAL_CUT_SIZE)
      end
    end)
  end

  -- 8. A new crenellation is as tall as the wall (or stairs) it is attached to.
  if options.crenellationHeights then
    install("Custom crenellation heights", function(_, jumpTo)
      local m = mapTiles()
      local crenelSite = scan(AOB_CRENEL_HEIGHT, "the crenellation height test")
      if crenelSite ~= drag("place") + PLACE_CRENEL_CALL then
        error("The height test is outside the expected wall placement routine.", 0)
      end
      local towersOnly = crenelSite + 5 + core.readInteger(crenelSite + 1)
      expectBytes(towersOnly, TOWERS_ONLY_CODE, "the crenellation height test")
      local rule = makeCrenelHeight(m)
      local height = luaFunction("working out a crenellation's height", function()
        local h, low = rule(core.readInteger(m.data + D_CREN_TMS), core.readInteger(m.data + D_CREN_X),
          core.readInteger(m.data + D_CREN_Y))
        if h ~= nil and h > 0 then
          core.writeInteger(m.data + D_CREN_HEIGHT, h)
          core.writeInteger(m.data + D_CREN_LOW, low and 1 or 0)
        end
      end)
      jumpTo(crenelSite, assemble(templates.crenelHeight, {
        STATE = data, HEIGHT = height, LIVE_OFF = TMS_LIVE, TOWERS_ONLY = towersOnly,
        AFTER_CALL = crenelSite + 5, PARITY = crenelSite + CRENEL_PARITY_FROM_CALL,
      }), 5)
    end)
  end

  -- 1 and 2. The route of a dragged wall.
  if routing then
    routing = install("Wall drag routing", function(_, jumpTo)
      local m, validate = mapTiles()
      m.treeTypes = readOperand(validate, VALIDATE_TREES, "the tree types")
      expectBytes(validate + VALIDATE_ENCLOSED, { 0xE8 }, "the crenellation test")
      m.enclosed = validate + VALIDATE_ENCLOSED + 5 + core.readInteger(validate + VALIDATE_ENCLOSED + 1)
      expectBytes(m.enclosed, { 0x8B, 0x44, 0x24, 0x08, 0x56, 0xC1, 0xE0, 0x05 }, "the crenellation test")
      local starts = {validate = validate, preview = drag("preview"), place = drag("place")}
      -- Alt held while placing (repairAlt): the drag handler puts it into the place-wall
      -- command; the preview and the check while dragging read the key itself.
      local altKey, placeReturn, commandSite = core.allocate(4, true), 0, nil
      if options.repairOnly and options.repairAlt then
        local found, shift = pcall(core.AOBScan, AOB_SHIFT_TEST)
        local foundCommand, command = pcall(core.AOBScan, AOB_PLACE_COMMAND)
        for i = 0, PLACE_VALIDATE_SEARCH do
          local at = starts.place + i
          if core.readByte(at) & 0xFF == 0xE8 and at + 5 + core.readInteger(at + 1) == validate then
            placeReturn = at + 5
            break
          end
        end
        if not found or not foundCommand or placeReturn == 0 then
          log(ERROR, "Smarter Walls: Alt does not switch the repair-only stroke off (the Alt key, "
            .. "the place-wall command or placeWalls' wall check was not found)")
          placeReturn = 0
        else
          expectBytes(command + PLACE_COMMAND_MAPPER, { 0x89, 0x0D }, "the place-wall command")
          altKey = core.readInteger(shift + 2) + SHIFT_TO_ALT
          commandSite = command + PLACE_COMMAND_MAPPER
        end
      end
      local route = luaFunction("working out a wall's route", makeRouter(m, options))
      local prepare = assemble(templates.prepare, { STATE = data, ROUTE = route, MAX_AGE = MAX_AGE })
      for name, f in pairs(FUNCTIONS) do
        local start = starts[name]
        local step = checked(start, { f.step, f.stepBytes }, "the step to the next wall tile")
        local loop = checked(start, { f.loop, f.loopBytes }, "the wall tile loop")
        local done = checked(start, { f.done, f.doneBytes }, "the end of the wall tile loop")
        jumpTo(step, assemble(templates[f.template], {
          STATE = data, ACTIVE = D_ON[name], IDX = D_IDX[name], COUNT = D_COUNT, PATH = D_PATH,
          ROWS = m.rows, TOP = loop, DONE = done, RESUME = step + f.stepSize,
        }), f.stepSize)
      end
      for name, f in pairs(FUNCTIONS) do
        local start = starts[name]
        local script = templates.entry:gsub("ORIGINAL", f.original)
        jumpTo(start, assemble(script, {
          STATE = data, ACTIVE = D_ON[name], IDX = D_IDX[name], FRESH = f.fresh, PREPARE = prepare,
          RESUME = start + f.size, PLACE_ALT = D_PLACE_ALT, ALT_KEY = altKey,
          PLACE_RETURN = placeReturn, ALT_REQUEST = ALT_IN_REQUEST, ALT_COMMAND = ALT_IN_COMMAND,
        }), f.size)
      end
      if commandSite ~= nil then
        jumpTo(commandSite, assemble(templates.altCommand, {
          ALT_KEY = altKey, ALT_COMMAND = ALT_IN_COMMAND,
          MAPPER_PARAM = core.readInteger(commandSite + 2), RESUME = commandSite + 6,
        }), 6)
      end
    end)
  end

  -- 3 and 4. Damaged stairs and crenellations.
  if restoring then
    install("Stair and crenellation repair", function(_, jumpTo)
      local m = mapTiles()
      local place = drag("place")
      local site = checked(place, { PLACE_RESTORE.at, PLACE_RESTORE.bytes }, "the wall repair test")
      local restore = luaFunction("repairing stairs or crenellations", makeRestore(m, options))
      jumpTo(site, assemble(templates.restore, {
        STATE = data, REPAIR = restore, RECORD = record,
        FLAGS_OFF = TMS_FLAGS, LIVE_OFF = TMS_LIVE, DAMAGE_OFF = TMS_DAMAGE,
        UNDAMAGED = checked(place, PLACE_UNDAMAGED, "the wall repair test"),
        DAMAGED = checked(place, PLACE_DAMAGED, "the wall repair test"),
        STAIRS_BUILT = checked(place, PLACE_COUNTED, "the new wall tile code"),
        SKIP = place + FUNCTIONS.place.step,
        FREE_BUILT = checked(place, PLACE_FREE, "the wall path update"),
      }), PLACE_RESTORE.size)

      if not routing then
        local f = FUNCTIONS.place
        jumpTo(place, assemble(templates.placeEntry:gsub("ORIGINAL", f.original), {
          STATE = data, RESUME = place + f.size,
        }), f.size)
      end

      if options.stairs then
        local recordSite = scan(AOB_DAMAGE_RECORD, "the wall damage code")
        jumpTo(recordSite, assemble(templates.record, {
          RECORD = record, FLAGS_OFF = TMS_FLAGS, LIVE_OFF = TMS_LIVE, DAMAGE_OFF = TMS_DAMAGE,
          SCRATCH = core.readInteger(recordSite + 2), RESUME = recordSite + DAMAGE_RECORD_SIZE,
        }), DAMAGE_RECORD_SIZE)
        local forgetSite = scan(AOB_DAMAGE_FORGET, "the wall removal code")
        jumpTo(forgetSite, assemble(templates.forget, {
          RECORD = record, FLAGS_OFF = TMS_FLAGS, RESUME = forgetSite + DAMAGE_FORGET_SIZE,
        }), DAMAGE_FORGET_SIZE)
      end
    end)
  end
end

return {
  enable = enable,
  disable = function(self, config) end,
}
