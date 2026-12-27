-- FASM sources. Upper-case names are filled in by init.lua.
local templates = {}

-- At the start of validateWallBuildPath, renderWallDragPreview and placeWalls (all thiscall,
-- args: player, x1, y1, x2, y2, mapper[, budget]). Hands the drag to PREPARE and switches
-- this function's own path walk on when a route is ready.
templates.entry = [[
  pushad
  mov ebx, STATE
  mov dword [ebx + 0x78], -1
  xor eax, eax
  mov [ebx + ACTIVE], eax
  mov [ebx + IDX], eax
  mov [ebx + 0x7C], eax
  ; edx = ALT_REQUEST when the wall is placed / checked / shown with Alt held
  xor edx, edx
if FRESH = 1
  test byte [esp + 0x38], ALT_COMMAND
  jz alt_stored
  and byte [esp + 0x38], 0x7F
  mov edx, ALT_REQUEST
alt_stored:
  mov [ebx + PLACE_ALT], edx
else
  mov eax, [esp + 0x20]
  test eax, eax
  jz alt_key
  cmp eax, PLACE_RETURN
  jne alt_key
  mov edx, [ebx + PLACE_ALT]
  jmp alt_done
alt_key:
  cmp dword [ALT_KEY], 0
  je alt_done
  mov edx, ALT_REQUEST
alt_done:
end if
  movzx eax, word [esp + 0x38]
  cmp eax, 0x19
  je wanted
  cmp eax, 0x2E
  je wanted
  cmp eax, 0x1A
  je wanted
  cmp eax, 0x1B
  jne skip
  mov dword [ebx + 0x7C], 1
wanted:
  or eax, edx
  mov [ebx + 0x10], eax
  mov eax, [esp + 0x24]
  mov [ebx + 0x14], eax
  mov eax, [esp + 0x28]
  mov [ebx], eax
  mov eax, [esp + 0x2C]
  mov [ebx + 4], eax
  mov eax, [esp + 0x30]
  mov [ebx + 8], eax
  mov eax, [esp + 0x34]
  mov [ebx + 0xC], eax
  mov [ebx + 0x18], ecx
  mov dword [ebx + 0x1C], FRESH
  call PREPARE
  mov ebx, STATE
  mov [ebx + ACTIVE], eax
skip:
  popad
  ORIGINAL
  jmp RESUME
]]

-- The drag handler, as it puts the mapper into the place-wall command (in place of
-- mov [MAPPER_PARAM], ecx): a wall mapper gets bit ALT_COMMAND while Alt is held.
templates.altCommand = [[
  cmp dword [ALT_KEY], 0
  je put_mapper
  cmp ecx, 0x19
  je mark_alt
  cmp ecx, 0x2E
  jne put_mapper
mark_alt:
  or ecx, ALT_COMMAND
put_mapper:
  mov [MAPPER_PARAM], ecx
  jmp RESUME
]]

-- placeWalls' start when only the repairs are switched on: forget the last repaired tile.
templates.placeEntry = [[
  mov dword [STATE + 0x78], -1
  ORIGINAL
  jmp RESUME
]]

-- Reuses the last route while the drag has not changed (and is not too old), else asks lua.
-- in: ebx = STATE. out: eax = 1 if a route is ready. Changes everything but esp.
templates.prepare = [[
  cmp dword [ebx + 0x1C], 0
  jne compute
  mov eax, [ebx]
  cmp eax, [ebx + 0x20]
  jne compute
  mov eax, [ebx + 4]
  cmp eax, [ebx + 0x24]
  jne compute
  mov eax, [ebx + 8]
  cmp eax, [ebx + 0x28]
  jne compute
  mov eax, [ebx + 0xC]
  cmp eax, [ebx + 0x2C]
  jne compute
  mov eax, [ebx + 0x10]
  cmp eax, [ebx + 0x30]
  jne compute
  mov eax, [ebx + 0x14]
  cmp eax, [ebx + 0x34]
  jne compute
  inc dword [ebx + 0x3C]
  cmp dword [ebx + 0x3C], MAX_AGE
  ja compute
  mov eax, [ebx + 0x38]
  ret
compute:
  mov eax, [ebx]
  mov [ebx + 0x20], eax
  mov eax, [ebx + 4]
  mov [ebx + 0x24], eax
  mov eax, [ebx + 8]
  mov [ebx + 0x28], eax
  mov eax, [ebx + 0xC]
  mov [ebx + 0x2C], eax
  mov eax, [ebx + 0x10]
  mov [ebx + 0x30], eax
  mov eax, [ebx + 0x14]
  mov [ebx + 0x34], eax
  mov dword [ebx + 0x3C], 0
  mov dword [ebx + 0x38], 0
  call ROUTE
  mov ebx, STATE
  mov eax, [ebx + 0x38]
  ret
]]

-- The three steps below also lower the stairs' height by 16 a tile, as the game's own steps
-- do, when the drag is stairs ([STATE+0x7C] set by the entry hook).

-- validateWallBuildPath's step to the next tile: edi = x, esi = y, [esp+0x14] = row pointer,
-- [esp+0x24] = the stairs' height.
templates.validateStep = [[
  cmp dword [STATE + ACTIVE], 0
  je vanilla
  mov eax, [STATE + IDX]
  inc eax
  mov [STATE + IDX], eax
  cmp eax, [STATE + COUNT]
  jge finished
  movzx edi, word [STATE + PATH + eax*4]
  movzx esi, word [STATE + PATH + eax*4 + 2]
  lea eax, [esi + esi*2]
  lea eax, [ROWS + eax*4]
  mov [esp + 0x14], eax
  cmp dword [STATE + 0x7C], 0
  je go
  cmp dword [esp + 0x24], 0x10
  jle go
  sub dword [esp + 0x24], 0x10
go:
  jmp TOP
finished:
  jmp DONE
vanilla:
  mov ebp, [esp + 0x40]
  cmp edi, ebp
  jmp RESUME
]]

-- placeWalls' step: [esp+0x20] = x (also esi), [esp+0x44] = y, [esp+0x14] = row pointer,
-- [esp+0x24] = the stairs' height.
templates.placeStep = [[
  cmp dword [STATE + ACTIVE], 0
  je vanilla
  mov eax, [STATE + IDX]
  inc eax
  mov [STATE + IDX], eax
  cmp eax, [STATE + COUNT]
  jge finished
  movzx esi, word [STATE + PATH + eax*4]
  mov [esp + 0x20], esi
  movzx ecx, word [STATE + PATH + eax*4 + 2]
  mov [esp + 0x44], ecx
  lea ecx, [ecx + ecx*2]
  lea ecx, [ROWS + ecx*4]
  mov [esp + 0x14], ecx
  cmp dword [STATE + 0x7C], 0
  je go
  cmp dword [esp + 0x24], 0x10
  jl go
  sub dword [esp + 0x24], 0x10
go:
  jmp TOP
finished:
  jmp DONE
vanilla:
  mov esi, [esp + 0x20]
  mov ebp, [esp + 0x48]
  jmp RESUME
]]

-- renderWallDragPreview's step: ebx = [esp+0x1C] = x, edi = y, [esp+0x10] = row pointer,
-- [esp+0x20] = the stairs' height, ecx = TileMapState and must survive.
templates.previewStep = [[
  cmp dword [STATE + ACTIVE], 0
  je vanilla
  mov eax, [STATE + IDX]
  inc eax
  mov [STATE + IDX], eax
  cmp eax, [STATE + COUNT]
  jge finished
  movzx ebx, word [STATE + PATH + eax*4]
  mov [esp + 0x1C], ebx
  movzx edi, word [STATE + PATH + eax*4 + 2]
  lea eax, [edi + edi*2]
  lea eax, [ROWS + eax*4]
  mov [esp + 0x10], eax
  cmp dword [STATE + 0x7C], 0
  je go
  cmp dword [esp + 0x20], 0x10
  jle go
  sub dword [esp + 0x20], 0x10
go:
  jmp TOP
finished:
  jmp DONE
vanilla:
  mov ebx, [esp + 0x1C]
  cmp ebx, [esp + 0x34]
  jmp RESUME
]]

-- placeWalls, a tile that is a wall or damaged and about to be (re)built:
-- esi = tile, edi = TileMapState, dx = mapper, [esp+0x20] = x, [esp+0x44] = y,
-- ebx/ebp = the game's "new tile" and
-- "crenellation turns into wall" flags. Lua decides whether a damaged staircase or
-- crenellation is put back as it was instead.
-- R_RESULT: 0 = as the game does it, 1 = stairs put back (costs a tile), 2 = crenellation
-- put back (free, like the game's own crenellation-to-wall change), 3 = leave the tile alone
-- (the game walks a one-tile wall twice; the second time must not undo the repair).
templates.restore = [[
  cmp dx, 0x19
  je known
  cmp dx, 0x2E
  jne vanilla
  cmp dword [STATE + 0xB0], 0
  je vanilla
  test dword [edi + esi*4 + FLAGS_OFF], 0x800
  jz vanilla
known:
  test dword [edi + esi*4 + FLAGS_OFF], 0xA00
  jz vanilla
  push eax
  mov eax, [esp + 0x24]
  mov [STATE + 0x70], eax
  mov eax, [esp + 0x48]
  mov [STATE + 0x74], eax
  push ecx
  push edx
  mov [STATE + 0x60], esi
  mov [STATE + 0x64], edi
  mov dword [STATE + 0x68], 0
  call REPAIR
  pop edx
  pop ecx
  pop eax
  mov ecx, [STATE + 0x68]
  test ecx, ecx
  jz vanilla
  cmp ecx, 3
  je alone
  mov al, [STATE + 0x6C]
  mov [esi + edi + LIVE_OFF], al
  mov byte [esi + edi + DAMAGE_OFF], 0
  mov byte [esi + RECORD], 0
  cmp ecx, 1
  jne crenel
  test dword [edi + esi*4 + FLAGS_OFF], 0x10000
  jz counted
  mov dword [esp + 0x34], 1
counted:
  mov ebx, 1
  xor ebp, ebp
  jmp STAIRS_BUILT
crenel:
  jmp FREE_BUILT
alone:
  jmp SKIP
vanilla:
  mov byte [esi + RECORD], 0
  cmp byte [esi + edi + DAMAGE_OFF], 0
  jne DAMAGED
  jmp UNDAMAGED
]]

-- processDamageToBuilding, wall branch, before the first hit knocks the top off:
-- ebx = tile, edi = TileMapState, eax is live. Remembers a staircase's height before damage.
templates.record = [[
  cmp byte [ebx + edi + DAMAGE_OFF], 0
  jne done
  test dword [edi + ebx*4 + FLAGS_OFF], 0x800
  jz done
  push eax
  mov al, [ebx + edi + LIVE_OFF]
  cmp al, [ebx + RECORD]
  jbe keep
  mov [ebx + RECORD], al
keep:
  pop eax
done:
  mov edx, [SCRATCH]
  jmp RESUME
]]

-- processDamageToBuilding, the wall tile is gone: forget its height.
templates.forget = [[
  mov byte [ebx + RECORD], 0
  and dword [edi + ebx*4 + FLAGS_OFF], 0xFFBEF4FF
  jmp RESUME
]]

-- updateUnits, every live unit before its update: edx = unit id, esi = UnitsState.
-- Every 16 ticks per unit: a unit on the raised part of a crenellation has its checks on that
-- tile counted (COUNTS / LAST per unit id). A unit standing still (move status +0xF6 = 0)
-- with no climb on its route (+0x294) is handed to lua at the first check; one using a
-- ladder or still walking only after LONG checks, so troops queueing for a ladder down get
-- time. Replays add edx, 1 / mov [esi], edx.
-- Assassins only (crenellationSiege): raised parts stay closed for everyone else, so they have no
-- path links. For an assassin a straight step between two wall tiles is allowed when one of them
-- is a raised part, in all three places that judge a climb. ecx = the tile ahead, edi = its flags.
templates.assassinSearch = [[
  test edi, REFUSED
  jnz SKIP
  test edi, 0x100
  jz RESUME
  mov edx, [esp + 0x1C]
  test edx, 0x100
  jz RESUME
  or edx, edi
  test edx, 0x400000
  jz RESUME
  cmp dword [esp + 0x18], 0
  jne SKIP
  cmp word [ecx*2 + BUILDINGS], 0
  jne SKIP
  jmp ACCEPT
]]

-- The walk back from the goal: esi = the tile, edx = the one before it (rebuilt at ACCEPT).
templates.assassinTrace = [[
  mov edx, [edx*4 + FLAGS]
  test edx, 0x100
  jz ACCEPT
  or edx, [esi*4 + FLAGS]
  test edx, 0x400000
  jnz ACCEPT
  jmp REJECT
]]

-- The step itself: edx = the tile, ecx = the next one, edi = its flags. A step along the wall
-- goes on as one with a path link does (WALK: eax = direction, edi popped).
templates.assassinStep = [[
  test edi, REFUSED
  jnz REFUSE
  test edi, 0x100
  jz RESUME
  mov esi, [edx*4 + FLAGS]
  test esi, 0x100
  jz RESUME
  or esi, edi
  test esi, 0x400000
  jz RESUME
  pop edi
  mov eax, [esp + 0x18]
  jmp WALK
]]

templates.unitTick = [[
  pushad
if SIEGE_SCAN > 0
  mov eax, [TICKS]
  shr eax, 4
  cmp eax, [SIEGE_LAST]
  je siege_scanned
  call SIEGE_SCAN
siege_scanned:
end if
  cmp edx, MAX_UNITS
  jae done
  mov eax, [TICKS]
  add eax, edx
  test eax, 15
  jnz done
  imul eax, edx, 0x490
  lea edi, [esi + eax + UNITS_OFF]
  mov ecx, [edi + 0xD4]
  cmp ecx, TILES
  jae off
  mov eax, [FLAGS + ecx*4]
  and eax, 0x400100
  cmp eax, 0x400100
  je raised
off:
  mov byte [COUNTS + edx], 0
  jmp done
raised:
  cmp [LAST + edx*4], ecx
  je same
  mov [LAST + edx*4], ecx
  mov byte [COUNTS + edx], 0
same:
  movzx eax, byte [COUNTS + edx]
  cmp eax, 255
  jae counted
  inc eax
  mov [COUNTS + edx], al
counted:
  mov ebx, 1
  cmp word [edi + 0x294], 0
  jne slow
  cmp word [edi + 0xF6], 0
  je limit
slow:
  mov ebx, LONG
limit:
  cmp eax, ebx
  jb done
  mov byte [COUNTS + edx], 0
  mov [STATE + 0x94], ebx
  mov [STATE + 0x80], edx
  mov [STATE + 0x84], esi
  call PUSH_OFF
done:
  popad
if CHAIN = 0
  add edx, 1
  mov [esi], edx
  jmp RESUME
else
  jmp CHAIN
end if
]]

-- placeWalls, a new crenellation: replaces call hasOnlyTowerNeighborsNoWalls(tile, y), whose two
-- arguments are already pushed. esi = tile, edi = TileMapState, [esp+0x20] = x, [esp+0x44] = y
-- once the arguments are dropped. Lua works out the height; 0 = the game's own choice.
templates.crenelHeight = [[
  add esp, 8
  push eax
  push ecx
  push edx
  mov [STATE + 0x98], esi
  mov [STATE + 0x9C], edi
  mov eax, [esp + 0x2C]
  mov [STATE + 0xA0], eax
  mov eax, [esp + 0x50]
  mov [STATE + 0xA4], eax
  mov dword [STATE + 0xA8], 0
  mov dword [STATE + 0xAC], 0
  call HEIGHT
  pop edx
  pop ecx
  pop eax
  mov eax, [STATE + 0xA8]
  test eax, eax
  jz vanilla
  mov [esi + edi + LIVE_OFF], al
  cmp dword [STATE + 0xAC], 0
  je tall
  mov dword [esp + 0x34], 1
tall:
  jmp PARITY
vanilla:
  push dword [STATE + 0xA4]
  push esi
  mov ecx, edi
  call TOWERS_ONLY
  jmp AFTER_CALL
]]

-- A group ordered onto a wall spreads out over the tiles its search found: pathFindingResultBased
-- takes wall tiles (test [tile flags], 0x10000100 / je skip). esi = tile. A raised crenellation
-- part answers "not a wall" so nobody is sent to stand on one. edx is free here.
templates.spreadWall = [[
  mov edx, [esi*4 + FLAGS]
  test edx, 0x400000
  jnz raised
  test edx, 0x10000100
  jmp RESUME
raised:
  xor edx, edx
  jmp RESUME
]]

-- Its fallback when no wall tile is left (findNextTileInExistingSearchThatIsModuloDistanceAway)
-- takes any tile: cmp ebp, 0xFA0 / jl take. edi = tile. Raised parts are skipped there too.
templates.spreadAny = [[
  test dword [edi*4 + FLAGS], 0x400000
  jnz skip
  cmp ebp, 0xFA0
  jl TAKE
skip:
  jmp NEXT
]]

-- setDestinationForUnit, once the target has passed the game's first checks: ebp = x, edi = y,
-- esi = the unit (UnitsState-relative). A target on the raised part of a crenellation is moved
-- to the nearest wall tile beside it (straight neighbours first; a plain wall tile before a
-- plain crenellation tile), so nothing - an order, a
-- formation, an idle unit making room, a patrol, the AI - ever sends a unit to stand there.
-- Passing over one on the way stays allowed. Replays movzx eax, word [esi+0x6D8].
--
-- Only a fresh route search (mode 0, [esp+0x28] here, below the function's four pushes and
-- its 8 byte frame) is redirected. Any other mode lays the path back from a search that has
-- already run - a tunnel dug in, for one - and that path exists only to the tile the search
-- found: moved off it, the trace starts where the search never reached, the game refuses
-- the path and tears the tunnel down.
templates.destination = [[
  cmp dword [esp + 0x28], 0
  jne keep
  cmp ebp, 400
  jae keep
  cmp edi, 400
  jae keep
  lea eax, [edi + edi*2]
  mov eax, [ROWS + eax*4]
  add eax, ebp
  test dword [FLAGS + eax*4], 0x400000
  jz keep
  push ebx
  push ecx
  push edx
  push 0x400202
  jmp pass
second:
  mov dword [esp], 0x400002
pass:
  xor ebx, ebx
next:
  mov ecx, ebp
  add ecx, [DIRECTIONS + ebx*8]
  mov edx, edi
  add edx, [DIRECTIONS + ebx*8 + 4]
  cmp ecx, 400
  jae skip
  cmp edx, 400
  jae skip
  imul eax, edx, 400
  cmp byte [VALID + eax + ecx], 0
  je skip
  lea eax, [edx + edx*2]
  mov eax, [ROWS + eax*4]
  add eax, ecx
  test dword [FLAGS + eax*4], 0x100
  jz skip
  push edx
  mov edx, [FLAGS + eax*4]
  test edx, [esp + 4]
  pop edx
  jnz skip
  cmp byte [LINKS + eax], 0
  je skip
  mov ebp, ecx
  mov edi, edx
  jmp found
skip:
  inc ebx
  cmp ebx, 8
  jb next
  cmp dword [esp], 0x400002
  jne second
found:
  add esp, 4
  pop edx
  pop ecx
  pop ebx
keep:
  movzx eax, word [esi + 0x6D8]
  jmp RESUME
]]

-- The link builder, a wall, stairs or tower tile: it takes its diagonal link away when the two
-- straight neighbours beside the diagonal are walls (and byte [esp+0x13], MASK). A ground tile
-- does that only when it cannot step onto either of them. With two low walls touching
-- diagonally and ground-level stairs in the corner, the ground gets a link onto the stairs but
-- not back: the route search plans the step, the step itself is refused, and the unit asks for
-- a new route every tick. Here the diagonal is taken away only when neither straight neighbour
-- is linked either, as for ground.
templates.diagonalCut = [[
  test byte [esp + 0x13], SIDES
  jnz keep
  and byte [esp + 0x13], MASK
keep:
  jmp RESUME
]]

templates.attached = [[
; eax = a raised crenellation tile -> eax = 1 when it is attached: it touches a walkable wall
; (0x100, not raised, no stockpile, damage <= 0x14), or up to DEPTH straight steps over raised
; crenellation parts lead to one that does - in a crenellation several rows deep every tile past
; the row beside the wall is raised. Breadth first: AQ/AD hold the tiles and their distance,
; STAMP marks the tiles seen in this call (GEN).
  cmp eax, TILE_LIMIT
  jb attached_valid
  xor eax, eax
  ret
attached_valid:
if SIEGE = 1
; only round a ladder or a docked siege tower (siegeScan stamps the tiles)
  push edx
  mov edx, [SIEGE_GEN]
  cmp [SIEGE_OPEN + eax*4], edx
  pop edx
  je attached_siege
  xor eax, eax
  ret
attached_siege:
end if
  push ebx
  push ecx
  push edx
  push esi
  push edi
  push ebp
  cmp dword [CACHE_ON], 0
  je compute
  mov edx, [CACHE_GEN]
  cmp [CACHE_STAMP + eax*4], edx
  jne compute
  movzx eax, byte [CACHE_VAL + eax]
  jmp finish
compute:
  inc dword [GEN]
  mov edx, [GEN]
  mov [STAMP + eax*4], edx
  mov [AQ], eax
  mov dword [AD], 0
  xor ebx, ebx
  mov ecx, 1
item:
  cmp ebx, ecx
  jae isno
  mov esi, [AQ + ebx*4]
  movzx edi, word [TILE_Y + esi*2]
  shl edi, 5
  add edi, TMS
  xor ebp, ebp
direct:
  mov eax, [edi + ebp*4]
  add eax, esi
  cmp eax, TILE_LIMIT
  jae dnext
  mov edx, [FLAGS + eax*4]
  test edx, 0x100
  jz dnext
  test edx, 0x400002
  jnz dnext
  cmp byte [DAMAGE + eax], 0x14
  jle isyes
dnext:
  inc ebp
  cmp ebp, 8
  jb direct
  cmp dword [AD + ebx*4], DEPTH
  jae advance
  xor ebp, ebp
straight:
  mov eax, [edi + ebp*4]
  add eax, esi
  cmp eax, TILE_LIMIT
  jae snext
  mov edx, [FLAGS + eax*4]
  and edx, 0x400302
  cmp edx, 0x400300
  jne snext
  cmp byte [DAMAGE + eax], 0x14
  jg snext
  mov edx, [GEN]
  cmp [STAMP + eax*4], edx
  je snext
  mov [STAMP + eax*4], edx
  cmp ecx, AQ_MAX
  jae snext
  mov [AQ + ecx*4], eax
  mov edx, [AD + ebx*4]
  inc edx
  mov [AD + ecx*4], edx
  inc ecx
snext:
  add ebp, 2
  cmp ebp, 8
  jb straight
advance:
  inc ebx
  jmp item
isno:
  xor eax, eax
  jmp remember
isyes:
  mov eax, 1
remember:
  cmp dword [CACHE_ON], 0
  je finish
  mov esi, [AQ]
  mov edx, [CACHE_GEN]
  mov [CACHE_STAMP + esi*4], edx
  mov [CACHE_VAL + esi], al
finish:
  pop ebp
  pop edi
  pop esi
  pop edx
  pop ecx
  pop ebx
  ret
]]

-- Every 16 ticks (eax = ticks / 16): which crenellations are under siege. From every ladder in
-- use (the path finder's climb records of type 1, their top tile) and every docked siege tower
-- (building type 0x45, the ring round its 3x3) the crenellation tiles up to SIEGE_REACH steps
-- away are stamped with SIEGE_GEN. Where a tile was opened or closed since the last time, its
-- links and its neighbours' are rebuilt, and the area map is updated on the next tick instead of
-- up to 200 ticks later. A jump in the ticks is another game (or a save): then every raised part
-- on the map is rebuilt once, since the save's links may come from another setting.
templates.siegeScan = [[
  pushad
  mov edx, eax
  sub edx, [SIEGE_LAST]
  mov [SIEGE_LAST], eax
  mov dword [CHANGED], 0
  mov dword [FRESH], 0
  mov dword [COUNT], 0
  mov dword [DIST], 0
  inc dword [SIEGE_GEN]
  cmp edx, 1
  je ladders
  mov dword [FRESH], 1
  mov dword [OLD_COUNT], 0
  inc dword [SIEGE_GEN]
ladders:
  mov ebx, CLIMBS + 0x204
ladder:
  cmp dword [ebx], 0
  je ladder_next
  cmp dword [ebx + 4], 1
  jne ladder_next
  mov esi, [ebx + 0x30]
  mov eax, esi
  call seed
  call around
ladder_next:
  add ebx, 0x204
  cmp ebx, CLIMBS + 200*0x204
  jb ladder
  mov ebx, TYPES + 0x32C
tower:
  cmp word [ebx], 0x45
  jne tower_next
  cmp word [ebx - 2], 0
  je tower_next
  cmp word [ebx - 2], 3
  je tower_next
  xor ecx, ecx
tower_tile:
  push ecx
  movsx esi, word [ebx + 0x1E]
tower_row:
  cmp ecx, 3
  jb tower_column
  sub ecx, 3
  inc esi
  jmp tower_row
tower_column:
  movsx eax, word [ebx + 0x1C]
  add eax, ecx
  cmp esi, 400
  jae tower_off
  cmp eax, 400
  jae tower_off
  lea esi, [esi + esi*2]
  mov esi, [ROWS + esi*4]
  add esi, eax
  call around
tower_off:
  pop ecx
  inc ecx
  cmp ecx, 9
  jb tower_tile
tower_next:
  add ebx, 0x32C
  cmp ebx, TYPES + 2000*0x32C
  jb tower
  xor ebx, ebx
flood:
  cmp ebx, [COUNT]
  jae flooded
  movzx eax, byte [LDIST + ebx]
  cmp eax, SIEGE_REACH
  jae flooded
  inc eax
  mov [DIST], eax
  mov esi, [LIST + ebx*4]
  call around
  inc ebx
  jmp flood
flooded:
  inc dword [RGEN]
  inc dword [CACHE_GEN]
  mov dword [CACHE_ON], 1
  cmp dword [FRESH], 0
  je closing
  xor ebx, ebx
fresh:
  test dword [FLAGS + ebx*4], 0x400000
  jz fresh_next
  mov esi, ebx
  call relinked
fresh_next:
  inc ebx
  cmp ebx, TILE_LIMIT
  jb fresh
closing:
  xor ebx, ebx
closed:
  cmp ebx, [OLD_COUNT]
  jae opening
  mov esi, [OLD + ebx*4]
  mov eax, [SIEGE_GEN]
  cmp [SIEGE_OPEN + esi*4], eax
  je closed_next
  call relinked
closed_next:
  inc ebx
  jmp closed
opening:
  xor ebx, ebx
opened:
  cmp ebx, [COUNT]
  jae settled
  mov esi, [LIST + ebx*4]
  mov [OLD + ebx*4], esi
  cmp byte [LNEW + ebx], 0
  je opened_next
  call relinked
opened_next:
  inc ebx
  jmp opened
settled:
  mov [OLD_COUNT], ebx
  mov dword [CACHE_ON], 0
  cmp dword [CHANGED], 0
  je over
  mov dword [DIRTY_A], 1
  mov dword [DIRTY_B], 1
  mov dword [AREA_WAIT], 1
over:
  popad
  ret
; the eight tiles round esi; keeps ebx/esi
around:
  cmp esi, TILE_LIMIT
  jae around_done
  movzx edi, word [TILE_Y + esi*2]
  shl edi, 5
  add edi, TMS
  xor ebp, ebp
around_next:
  mov eax, [edi + ebp*4]
  add eax, esi
  call seed
  inc ebp
  cmp ebp, 8
  jb around_next
around_done:
  ret
; eax = a tile: listed when it is a crenellation not seen in this scan; keeps ebx/esi/edi/ebp
seed:
  cmp eax, TILE_LIMIT
  jae seeded
  mov edx, [FLAGS + eax*4]
  and edx, 0x300
  cmp edx, 0x300
  jne seeded
  mov edx, [SIEGE_GEN]
  mov ecx, [SIEGE_OPEN + eax*4]
  cmp ecx, edx
  je seeded
  cmp dword [COUNT], LIST_MAX
  jae seeded
  mov [SIEGE_OPEN + eax*4], edx
  dec edx
  cmp ecx, edx
  mov ecx, [COUNT]
  setne byte [LNEW + ecx]
  mov [LIST + ecx*4], eax
  mov edx, [DIST]
  mov [LDIST + ecx], dl
  inc dword [COUNT]
seeded:
  ret
; esi = a tile whose state changed: rebuilds its links and its neighbours'; keeps ebx/esi
relinked:
  mov dword [CHANGED], 1
  mov eax, esi
  call rebuild
  movzx edi, word [TILE_Y + esi*2]
  shl edi, 5
  add edi, TMS
  xor ebp, ebp
relinked_next:
  mov eax, [edi + ebp*4]
  add eax, esi
  call rebuild
  inc ebp
  cmp ebp, 8
  jb relinked_next
  ret
rebuild:
  cmp eax, TILE_LIMIT
  jae rebuilt
  mov edx, [RGEN]
  cmp [BUILT + eax*4], edx
  je rebuilt
  mov [BUILT + eax*4], edx
  movzx ecx, word [TILE_Y + eax*2]
  push eax
  push ecx
  mov ecx, PATHS
  call BUILD_LINKS
rebuilt:
  ret
]]

-- The link builder, the tile itself (ebx = flags, ecx = tile): the game gives a raised part no
-- links; here it keeps them unless it hangs off nothing walkable.
templates.linkSelf = [[
  test ebx, 0x400000
  jz plain
  push eax
  mov eax, ecx
  call ATTACHED
  test eax, eax
  pop eax
  jz closed
plain:
  jmp CONTINUE
closed:
  jmp NO_LINKS
]]

-- The link builder, a neighbour (eax = its flags, ecx = its tile): a raised part is no step to
-- take (the game's own branch) unless it is attached to a walkable wall.
templates.linkNeighbour = [[
  test eax, 0x400000
  jz plain
  push eax
  mov eax, ecx
  call ATTACHED
  test eax, eax
  pop eax
  jnz plain
  jmp RAISED
plain:
  jmp WALL
]]

-- updatePathLinkagesInAllEightDirections(y, tile): the game relinks the tile and its eight
-- neighbours. A neighbour that is a raised part also gets its own neighbours relinked, so a wall
-- going down or being repaired next to it opens or closes the ways onto it on both sides.
templates.relink = [[
; After the game relinked a tile: every raised crenellation part reached from it in up to
; REACH straight steps over raised parts (their attachment may hang on this tile) is collected
; (QUEUE/QDIST, QUEUE_MAX tiles, SEEN stamps), then those tiles and their neighbours are rebuilt,
; each once (BUILT stamps). Meanwhile the attachment test remembers its answers (CACHE_ON).
  push dword [esp + 8]
  push dword [esp + 8]
  call GAME_RELINK
  pushad
  mov esi, [esp + 0x28]
  cmp esi, TILE_LIMIT
  jae done
  inc dword [RGEN]
  mov edx, [RGEN]
  mov [SEEN + esi*4], edx
  xor ecx, ecx
  movzx edi, word [TILE_Y + esi*2]
  shl edi, 5
  add edi, TMS
  xor ebp, ebp
seed:
  mov eax, [edi + ebp*4]
  add eax, esi
  cmp eax, TILE_LIMIT
  jae seednext
  test dword [FLAGS + eax*4], 0x400000
  jz seednext
  mov [SEEN + eax*4], edx
  mov [QUEUE + ecx*4], eax
  mov dword [QDIST + ecx*4], 1
  inc ecx
seednext:
  inc ebp
  cmp ebp, 8
  jb seed
  test ecx, ecx
  jz done
  xor ebx, ebx
grow:
  mov esi, [QUEUE + ebx*4]
  cmp dword [QDIST + ebx*4], REACH
  jae grownext
  movzx edi, word [TILE_Y + esi*2]
  shl edi, 5
  add edi, TMS
  xor ebp, ebp
step:
  mov eax, [edi + ebp*4]
  add eax, esi
  cmp eax, TILE_LIMIT
  jae stepnext
  mov edx, [FLAGS + eax*4]
  and edx, 0x400300
  cmp edx, 0x400300
  jne stepnext
  mov edx, [RGEN]
  cmp [SEEN + eax*4], edx
  je stepnext
  mov [SEEN + eax*4], edx
  cmp ecx, QUEUE_MAX
  jae stepnext
  mov [QUEUE + ecx*4], eax
  mov edx, [QDIST + ebx*4]
  inc edx
  mov [QDIST + ecx*4], edx
  inc ecx
stepnext:
  add ebp, 2
  cmp ebp, 8
  jb step
grownext:
  inc ebx
  cmp ebx, ecx
  jb grow
  mov [QCOUNT], ecx
  inc dword [CACHE_GEN]
  mov dword [CACHE_ON], 1
  xor ebx, ebx
item:
  mov esi, [QUEUE + ebx*4]
  movzx edi, word [TILE_Y + esi*2]
  shl edi, 5
  add edi, TMS
  mov eax, esi
  call rebuild
  xor ebp, ebp
inner:
  mov eax, [edi + ebp*4]
  add eax, esi
  call rebuild
  inc ebp
  cmp ebp, 8
  jb inner
  inc ebx
  cmp ebx, [QCOUNT]
  jb item
  mov dword [CACHE_ON], 0
  mov dword [DIRTY_A], 1
  mov dword [DIRTY_B], 1
done:
  popad
  ret 8
; rebuild(eax = tile) once per relink; keeps ebx/esi/edi/ebp
rebuild:
  cmp eax, TILE_LIMIT
  jae rebuilt
  mov edx, [RGEN]
  cmp [BUILT + eax*4], edx
  je rebuilt
  mov [BUILT + eax*4], edx
  movzx ecx, word [TILE_Y + eax*2]
  push eax
  push ecx
  mov ecx, PATHS
  call BUILD_LINKS
rebuilt:
  ret
]]

-- updatePathLinkagesInAllEightDirections, its first 7 bytes replayed.
templates.relinkGame = [[
  push ecx
  mov eax, [esp + 0xC]
  push ebx
  push ebp
  jmp RESUME
]]

-- The link builder's final store (al = the tile's links, [esp+0x58] = the tile): any link
-- between a crenellation tile (flag 0x200) and a tower, keep, gatehouse or other building tile
-- (flag 0x10000000 or a building id) is taken away, in both directions - the builder runs for
-- both tiles - so a crenellation never leads into one, as stairs do not into a tower.
-- Replays mov edx, [esp+0x58] / mov [edx+links], al.
templates.towerAccess = [[
  mov edx, [esp + 0x58]
  test al, al
  jz put
  push ebx
  push ecx
  push esi
  push edi
  push ebp
  mov esi, edx
  mov edi, [FLAGS + esi*4]
; A docked siege tower (building type 0x45) carries the tower flag on its 3x3 and a building id,
; but it is the way onto the wall: neither rule touches its links.
  movzx ebp, word [BUILDINGS + esi*2]
  test ebp, ebp
  jz curok
  imul ebp, ebp, 0x32C
  cmp word [TYPES + ebp], 0x45
  je finish
curok:
  movzx ecx, word [TILE_Y + esi*2]
  shl ecx, 5
  add ecx, TMS
  xor ebx, ebx
dir:
  bt eax, ebx
  jnc nextdir
  mov edx, [ecx + ebx*4]
  add edx, esi
  push eax
  movzx ebp, word [BUILDINGS + edx*2]
  test ebp, ebp
  jz nbok
  imul ebp, ebp, 0x32C
  cmp word [TYPES + ebp], 0x45
  je keep
nbok:
  mov eax, [FLAGS + edx*4]
; A tower-flagged tile at ground height (killing pits next to a tower) links out to plain
; ground, but the game never links ground into a tower-flagged tile: a one-way link that makes
; routes fail and the whole map's links be rebuilt. Only towers and walls link back into it.
if LOW_TOWER
  test edi, 0x10000000
  jz lowdone
  test eax, 0x10000100
  jz cut
lowdone:
end if
if CRENEL
  test edi, 0x200
  jz curnot
  test eax, 0x10000000
  jnz cut
  cmp word [BUILDINGS + edx*2], 0
  jne cut
curnot:
  test eax, 0x200
  jz keep
  test edi, 0x10000000
  jnz cut
  cmp word [BUILDINGS + esi*2], 0
  jne cut
end if
keep:
  pop eax
  jmp nextdir
cut:
  pop eax
  btr eax, ebx
nextdir:
  inc ebx
  cmp ebx, 8
  jb dir
finish:
  mov edx, esi
  pop ebp
  pop edi
  pop esi
  pop ecx
  pop ebx
put:
  mov [edx + LINKS], al
  jmp RESUME
]]

return templates
