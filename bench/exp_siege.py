"""Raised crenellations open only round a ladder or a docked siege tower (crenellationSiege):
the game's own link builder with the module's hooks, before, during and after a siege."""
import sys, struct
from collections import deque
import test_sw as T, exp_stair6 as S, exp_tower_rows as R

blobs = {}
real = T.Bench.allocate_assembly
def keep(self, script, values):
    a = real(self, script, values); text = script.decode('latin-1')
    if 'tower_tile:' in text: blobs['scan'] = a; blobs['v'] = {k.decode(): int(v) for k, v in values.items()}
    return a
T.Bench.allocate_assembly = keep

class Fast:
    """The bench's memory and run(), moved into unicorn (native speed) once the module is enabled."""
    def __init__(self, old):
        from unicorn import Uc, UC_ARCH_X86, UC_MODE_32, UC_HOOK_MEM_UNMAPPED
        self.old, self.uc, self.have = old, Uc(UC_ARCH_X86, UC_MODE_32), set()
        self.uc.hook_add(UC_HOOK_MEM_UNMAPPED, lambda uc, access, address, size, value, user: self.need(address, size) or True)
        for n in list(old.pages): self.need(n << 12, 1)
    def need(self, address, size):
        for n in range(address >> 12, ((address + max(size, 1) - 1) >> 12) + 1):
            if n not in self.have:
                self.uc.mem_map(n << 12, 0x1000); self.uc.mem_write(n << 12, bytes(self.old.page(n))); self.have.add(n)
    def read(self, a, n): self.need(a, n); return bytes(self.uc.mem_read(a, n))
    def write(self, a, d): self.need(a, len(d)); self.uc.mem_write(a, bytes(d))
    def u32(self, a): return struct.unpack('<I', self.read(a, 4))[0]
    def s32(self, a): return struct.unpack('<i', self.read(a, 4))[0]
    def put32(self, a, v): self.write(a, struct.pack('<I', v & 0xFFFFFFFF))
    def run(self, start, until=None, regs=None, stack=(), limit=0):
        from unicorn import x86_const as X
        top, stop = 0x7E008000, 0x7F000000
        self.need(top - 0x4000, 0x8000); self.need(stop, 1)
        self.write(top, struct.pack('<%dI' % (len(stack) + 1), stop, *[int(v) & 0xFFFFFFFF for v in stack]))
        self.uc.reg_write(X.UC_X86_REG_ESP, top)
        for k, v in (regs or {}).items(): self.uc.reg_write(getattr(X, 'UC_X86_REG_' + k.upper()), int(v) & 0xFFFFFFFF)
        self.uc.emu_start(start, stop, timeout=20_000_000)
        assert self.uc.reg_read(X.UC_X86_REG_EIP) == stop, hex(self.uc.reg_read(X.UC_X86_REG_EIP))
        assert self.uc.reg_read(X.UC_X86_REG_ESP) == top + 4 + 4 * len(stack), 'stack'

started = T.Bench.__init__
def start(self, *a, **k):
    started(self, *a, **k)
    self.m = Fast(self.m); self.run = self.m.run
T.Bench.__init__ = start

def reach(H, start, box):
    L = lambda p: H.m.read(S.LINKS + S.tile(*p), 1)[0]
    seen, q = {start}, deque([start])
    while q:
        x, y = q.popleft()
        for k, (dx, dy) in enumerate(S.DIRS):
            n = (x + dx, y + dy)
            if L((x, y)) >> k & 1 and n not in seen and box[0] <= n[0] <= box[1] and box[2] <= n[1] <= box[3]:
                seen.add(n); q.append(n)
    return seen

def row(H, y): return ''.join('o' if H.m.read(S.LINKS + S.tile(x, y), 1)[0] else '.' for x in range(80, 121))
bad = 0
def check(name, ok, note=''):
    global bad; bad += not ok; print('ok ' if ok else 'BAD', name, note)

tick = [1000]
def scan(H, jump=1):
    tick[0] += jump; v = blobs['v']; H.put32(v['AREA_WAIT'], 150)
    H.run(blobs['scan'], regs=dict(eax=tick[0]), stack=[])
    return H.u32(v['AREA_WAIT']) == 1

part = sys.argv[2] if len(sys.argv) > 2 else 'all'      # exp_siege.py <rows> <ladder|tower|load>
for rows in [int(sys.argv[1]) if len(sys.argv) > 1 else 3]:
    print('---- rows', rows)
    sc = [((x, 100), 0x100, 98) for x in range(80, 121)]
    for r in range(1, rows + 1):
        sc += [((x, 100 - r), 0x400300 if r > 1 or (x + r) & 1 else 0x300, 106) for x in range(80, 121)]
    # a second crenellated wall, seven tiles inland
    sc += [((x, 108), 0x100, 98) for x in range(80, 121)] + [((x, 107), 0x400300 if x & 1 else 0x300, 106) for x in range(80, 121)]
    H, box = S.build_pre({}, sc, None); v = blobs['v']
    raised = [p[0] for p in sc if p[1] & 0x400000]
    L = lambda p: H.m.read(S.LINKS + S.tile(*p), 1)[0]
    openn = lambda: [p for p in raised if L(p)]
    check('built without a siege: all raised parts closed', not openn(), len(raised))
    scan(H)
    if part in ('ladder', 'all'):
        H.put8(S.LINKS + S.tile(*raised[0]), 0x54)       # a link left over from an older save
        scan(H, 5000); check('first look of a game clears a leftover link', not openn())
        check('nothing to do: the area map is left alone', not scan(H))
    # ladder on the outermost row
    rec = v['CLIMBS'] + 5 * 0x204; top = (101, 100 - rows)
    H.put32(rec, 1); H.put32(rec + 4, 1); H.put32(rec + 0x30, S.tile(*top))
    if part in ('ladder', 'all'):
        check('ladder: area map updated next tick', scan(H))
        o = openn(); xs = [p[0] for p in o]
        check('ladder: opens round it only', o and min(xs) >= 101 - 9 and max(xs) <= 101 + 9 and all(p[1] < 101 for p in o), (min(xs), max(xs)))
        for r in range(rows, 0, -1): print('     ', row(H, 100 - r))
        print('      inner', row(H, 107))
        w = [p for p in reach(H, top, box) if p[1] == 100]; check('ladder: the wall is reached from its top', len(w) > 5, len(w))
        check('ladder still there: nothing to do', not scan(H))
        H.put32(rec, 0); check('ladder gone: closed again', scan(H) and not openn())
        H.put32(rec, 1); H.put32(rec + 4, 3); scan(H); check('a gatehouse climb opens nothing', not openn()); H.put32(rec, 0)
    H.put32(rec, 0)
    if part in ('tower', 'all'):
        # docked tower
        front = 100 - rows - 1; bx, by, tid = 99, front - 2, 7
        ground = [(S.FLAGS + 4 * S.tile(x, y), 4) for y in range(by, by + 3) for x in range(bx, bx + 3)]
        ground += [(q + S.tile(x, y) * n, n) for q, n in ((S.LIVE, 1), (S.TMS + 0x2029B0, 2), (S.LINKS, 1)) for y in range(by, by + 3) for x in range(bx, bx + 3)]
        ground = [(q, H.m.read(q, n)) for q, n in ground]
        for y in range(by, by + 3):
            for x in range(bx, bx + 3):
                t = S.tile(x, y); H.put32(S.FLAGS + 4 * t, 0x10000000); H.put8(S.LIVE + t, 106); H.put16(S.TMS + 0x2029B0 + 2 * t, tid)
        b = v['TYPES'] + tid * 0x32C; H.put16(b, 0x45); H.put16(b - 2, 2); H.put16(b + 0x1C, bx); H.put16(b + 0x1E, by)
        check('tower: opened', scan(H) and len(openn()) > 0)
        builder = H.E.find('F7 C3 00 00 40 00 0F 85 ? ? ? ?')[0] - 0xE0
        for y in range(by, by + 3):
            for x in range(bx, bx + 3): H.run(builder, regs=dict(ecx=v['PATHS']), stack=[y, S.tile(x, y)])
        w = [p for p in reach(H, (100, front), box) if p[1] == 100]; check('tower: the wall is reached from it', len(w) > 5, len(w))
        ow = [w for w in S.one_way(H, box) if all(H.u32(S.FLAGS + 4 * S.tile(*p)) & 0x100 for p in w[:2])]; check('no one-way links between wall tiles', not ow, ow[:3])
        H.put16(b - 2, 0); check('tower destroyed: closed again', scan(H) and not openn())
        for q, d in ground: H.m.write(q, d)              # its tiles are plain ground again
    if part in ('assassin', 'all'):
        # nothing leans on the wall: an assassin from the field onto the wall top and back, with the
        # game's climbing search, walk back and step; and the same wall for everyone else
        scan(H, 5000); check('assassin: raised parts are closed', not openn())
        E, pf = H.E, v['PATHS']
        find = lambda p: E.find(p)[0]
        search = find('51 53 8B 5C 24 0C 81 FB 8F 01 00 00 56 57')
        trace = find('85 3C 95 ? ? ? ? 74 4C EB 09 85 3C 95 ? ? ? ? 75 41') - 0x1D2
        step = find('F7 C7 B1 14 50 4A 75 23') - 0x64
        unit = struct.unpack('<I', E.read(step + 0x51, 4))[0] if hasattr(E, 'read') else H.u32(step + 0x51)
        plan = H.m.read
        out = 100 - rows - 4
        def walk(a, b, kind=0x49):
            H.put32(pf + 0x1BB38, 0x7D100000); H.m.write(0x7D100000, bytes(1024)); H.put32(pf + 0x1BB3C, 0)
            ok = H.run(search, regs=dict(ecx=pf), stack=[a[0], a[1], b[0], b[1], 8000, 0]) or True
            from unicorn import x86_const as X
            if H.m.uc.reg_read(X.UC_X86_REG_EAX) != 1: return 'no route', []
            H.run(trace, regs=dict(ecx=pf), stack=[a[0], a[1], b[0], b[1], 3])
            n = H.u32(pf + 0x1BB3C)
            if not n: return 'no walk back', []
            raw = plan(0x7D100000, 512); at, way = a, [a]
            codes = [(raw[i // 2] >> (4 * (i & 1))) & 15 for i in range(n)]      # (the game has already turned the plan round)
            H.put16(unit + 5 * 0x490, kind)
            for c in codes:
                for d in (c,):
                    dx, dy = S.DIRS[d]; to = (at[0] + dx, at[1] + dy)
                    H.run(step, regs=dict(ecx=0), stack=[5, S.tile(*at), at[1], d, 0, 0]); r = H.m.uc.reg_read(X.UC_X86_REG_EAX)
                    if r == 1: break
                else: return 'step refused at %s' % (at,), way
                at = to; way.append(at)
            return 'arrived' if at == b else 'stopped at %s' % (at,), way
        for name, a, b in (('up onto the wall', (100, out), (100, 100)), ('up from the next column', (101, out), (101, 100)), ('from the wall down', (100, 100), (100, out))):
            r, way = walk(a, b); check('assassin %s' % name, r == 'arrived', r + ' ' + str(way))
        r, way = walk((100, out), (100, 100), 0x18); check('another soldier cannot take that route', r.startswith('step refused'), r)
    if part in ('load', 'all'):
        # save/load while open
        H.put32(rec, 1); H.put32(rec + 4, 1); scan(H, 5000); check('loaded game with a ladder: open', len(openn()) > 0)
        H.put32(rec, 0); scan(H, 5000); check('loaded game without: closed', not openn())
print('BAD' if bad else 'all ok', bad)
