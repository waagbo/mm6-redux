"""Static map geometry: .blv (indoor) and .odm (outdoor), MM6 revision."""
import struct
from types import SimpleNamespace as NS

from .lod import cstr


class Cur:
    def __init__(self, d):
        self.d, self.o = d, 0

    def raw(self, n):
        if self.o + n > len(self.d):
            raise ValueError(f"read past end at {self.o:#x}")
        b = self.d[self.o : self.o + n]
        self.o += n
        return b

    def st(self, fmt):
        return struct.unpack("<" + fmt, self.raw(struct.calcsize("<" + fmt)))

    def u32(self):
        return self.st("I")[0]

    def arr(self, fmt, n):
        s = struct.Struct("<" + fmt)
        return list(s.iter_unpack(self.raw(s.size * n)))

    def names(self, size, n):
        return [cstr(self.raw(size)) for _ in range(n)]


DECOR = "HHiiii4h"       # 28 bytes
SPAWN = "iiiHHHH"        # 20 bytes
BLV_FACE = "4i3iI6I HHHh 6h BB2x".replace(" ", "")   # 80 bytes


def _decor(c):
    n = c.u32()
    recs, names = c.arr(DECOR, n), None
    names = c.names(32, n)
    return [NS(name=nm, id=r[0], flags=r[1], pos=r[2:5], yaw=r[5], extra=r[6:10]) for r, nm in zip(recs, names)]


def _spawns(c):
    n = c.u32()
    return [NS(pos=r[:3], radius=r[3], type=r[4], index=r[5], flags=r[6]) for r in c.arr(SPAWN, n)]


def parse_blv(data):
    c = Cur(data)
    m = NS(kind="indoor")
    head = c.raw(104)
    m.name, m.sky = cstr(head[4:0x44]), cstr(head[0x48:0x60])
    fdata, rdata, lrdata, ddata = c.st("4I")
    c.raw(16)
    m.vertices = c.arr("3h", c.u32())
    nf = c.u32()
    faces = c.arr(BLV_FACE, nf)
    end = c.o + fdata
    m.faces = []
    for f in faces:
        n = f[-1]
        v = c.arr(f"{n + 1}h", 6)
        m.faces.append(NS(normal=f[0:3], dist=f[3], zcalc=f[4:7], attributes=f[7], extra=f[14], sector=f[16],
                          back_sector=f[17], bbox=f[18:24], type=f[24], verts=v[0][:n], inter=[x[:n] for x in v[1:4]],
                          us=v[4][:n], vs=v[5][:n], texture="", event=0))
    if c.o != end:
        raise ValueError("face data size mismatch")
    for f, t in zip(m.faces, c.names(10, nf)):
        f.texture = t
    ne = c.u32()
    m.extras = c.arr("3i 12h".replace(" ", ""), ne)
    m.extra_names = c.names(10, ne)
    m.extras = [NS(raw=e, face=e[3], du=e[7], dv=e[8], cog=e[9], event=e[10] & 0xFFFF) for e in m.extras]
    for f in m.faces:
        x = m.extras[f.extra]
        f.du, f.dv, f.cog, f.event = x.du, x.dv, x.cog, x.event
    ns = c.u32()
    secs = [c.raw(116) for _ in range(ns)]
    rd, lr = Cur(c.raw(rdata)), Cur(c.raw(lrdata))
    m.sectors = []
    for s in secs:
        g = lambda o: struct.unpack_from("<H", s, o)[0]
        sec = NS(flags=struct.unpack_from("<I", s)[0])
        for nm, o in (("floors", 4), ("walls", 12), ("ceilings", 20), ("fluids", 28), ("portals", 36), ("faces", 44),
                      ("cogs", 60), ("decorations", 68), ("markers", 76)):
            sec.__dict__[nm] = rd.st(f"{g(o)}H")
        sec.nonbsp_faces = g(46)
        sec.lights = lr.st(f"{g(84)}H")
        sec.water, sec.mist, sec.light_mult, sec.min_ambient, sec.bsp, sec.exit_tag = struct.unpack_from("<6h", s, 92)
        sec.bbox = struct.unpack_from("<6h", s, 104)
        m.sectors.append(sec)
    m.rdata_left, m.lrdata_left = len(rd.d) - rd.o, len(lr.d) - lr.o
    m.door_count, m.door_data_size = c.u32(), ddata
    m.decorations = _decor(c)
    m.lights = c.arr("6h", c.u32())
    m.bsp = c.arr("4h", c.u32())
    m.spawns = _spawns(c)
    m.outlines = c.arr("4HhH", c.u32())
    m.left = len(data) - c.o
    return m


def parse_odm(data):
    c = Cur(data)
    m = NS(kind="outdoor")
    m.name, m.filename, m.version, m.sky, m.ground = c.names(32, 5)
    m.tilesets = c.arr("2H", 4)
    m.height, m.tiles, m.attrs = c.raw(16384), c.raw(16384), c.raw(16384)
    m.models = []
    heads = [c.raw(188) for _ in range(c.u32())]
    for h in heads:
        b = NS(name=cstr(h[:32]), name2=cstr(h[32:64]))
        b.attributes, nv = struct.unpack_from("<II", h, 64)
        nf, = struct.unpack_from("<I", h, 76)
        nb, = struct.unpack_from("<I", h, 92)
        b.head = h
        # the circle round it seen from above, in game units: the middle's x and y, and the radius
        b.circle = [*struct.unpack_from("<2i", h, 0xAC), *struct.unpack_from("<i", h, 0xB8)]
        b.vertices = c.arr("3i", nv)
        raw = [c.raw(308) for _ in range(nf)]
        b.order = c.st(f"{nf}H")
        tex = c.names(10, nf)
        b.bsp = c.arr("4h", nb)
        b.faces = []
        for r, t in zip(raw, tex):
            n, typ = r[0x12E], r[0x12F]
            arr = lambda o, k: struct.unpack_from(f"<{n}{k}", r, o)
            g = struct.unpack_from("<4i3iI", r)
            bm, du, dv = struct.unpack_from("<Hhh", r, 0x110)
            cog, ev, trig = struct.unpack_from("<3H", r, 0x122)
            b.faces.append(NS(normal=g[:3], dist=g[3], attributes=g[7], verts=arr(0x20, "H"), us=arr(0x48, "h"),
                              vs=arr(0x70, "h"), du=du, dv=dv, bbox=struct.unpack_from("<6h", r, 0x116), cog=cog,
                              event=ev, trigger=trig, type=typ, texture=t))
        m.models.append(b)
    m.decorations = _decor(c)
    m.idlist = c.st(f"{c.u32()}H")
    m.idmap = c.st("16384I")
    m.spawns = _spawns(c)
    m.left = len(data) - c.o
    return m


def _item(b):
    i = struct.unpack_from("<6i4B", b)
    return dict(id=i[0], bonus=i[1], bonusStrength=i[2], special=i[3], charges=i[4], flags=i[5]) if i[0] else None


def parse_delta(data, m):
    """.dlv / .ddm as shipped (initial state: no per-face / per-decoration arrays present)."""
    c = Cur(data)
    d = NS(header=c.raw(8), revealed=c.raw(875 if m.kind == "indoor" else 1936))
    d.actors, d.objects, d.chests, d.doors = [], [], [], []
    for _ in range(c.u32()):
        r = c.raw(548)
        d.actors.append(dict(name=cstr(r[:32]), npc=struct.unpack_from("<h", r, 0x20)[0],
                             hp=struct.unpack_from("<h", r, 0x28)[0], monster=r[0x34], level=r[0x35],
                             maxHp=struct.unpack_from("<i", r, 0x5C)[0], ac=struct.unpack_from("<i", r, 0x60)[0],
                             experience=struct.unpack_from("<i", r, 0x64)[0],
                             radius=struct.unpack_from("<H", r, 0x78)[0], height=struct.unpack_from("<H", r, 0x7A)[0],
                             pos=struct.unpack_from("<3h", r, 0x7E), item=struct.unpack_from("<H", r, 0xA4)[0]))
    for _ in range(c.u32()):
        r = c.raw(100)
        d.objects.append(dict(type=struct.unpack_from("<H", r)[0], desc=struct.unpack_from("<H", r, 2)[0],
                              pos=struct.unpack_from("<3i", r, 4), item=_item(r[0x24:0x40])))
    for _ in range(c.u32()):
        r = c.raw(4204)
        its = [_item(r[4 + 28 * i : 32 + 28 * i]) for i in range(140)]
        d.chests.append(dict(type=struct.unpack_from("<H", r)[0], flags=struct.unpack_from("<H", r, 2)[0],
                             items=[i for i in its if i]))
    if m.kind == "indoor":
        heads = [c.raw(80) for _ in range(m.door_count)]
        dd = Cur(c.raw(m.door_data_size))
        for h in heads:
            attr, did, t, dx, dy, dz, length, opens, closes = struct.unpack_from("<3I6i", h)
            nv, nf, ns, no, state = struct.unpack_from("<5H", h, 68)
            if not (did or nv or nf):
                continue
            rec = dict(id=did, attributes=attr, direction=[v / 65536 for v in (dx, dy, dz)], length=length,
                       openSpeed=opens, closeSpeed=closes, state=state, vertices=dd.st(f"{nv}H"), faces=dd.st(f"{nf}H"),
                       sectors=dd.st(f"{ns}H"), deltaU=dd.st(f"{nf}h"), deltaV=dd.st(f"{nf}h"), xOff=dd.st(f"{no}h"),
                       yOff=dd.st(f"{no}h"), zOff=dd.st(f"{no}h"))
            d.doors.append(rec)
        d.door_left = len(dd.d) - dd.o
    d.vars, d.time = c.raw(200), c.raw(56)
    d.left = len(data) - c.o
    return d


def tile_id(m, t):
    """Terrain byte -> DTILE index: <90 direct, else 36-tile blocks of the map's tilesets."""
    if t < 90:
        return t
    s, k = divmod(t - 90, 36)
    return m.tilesets[s][1] + k if s < 4 else 0
