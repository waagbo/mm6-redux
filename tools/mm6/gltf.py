"""glTF 2.0 export of indoor and outdoor maps.

Buffers keep raw game units and axes (x east, y north, z up); the root node converts to
glTF axes (y up) and scales by 1/100. One terrain tile = 512 game units.
"""
import json
from collections import defaultdict

import numpy as np

from .maps import tile_id

INVISIBLE, PORTAL = 0x2000, 0x1
WATER = "wtrtyl"


def triangulate(p, n):
    """Fan where it works (nearly always); ear clipping for the few concave polygons."""
    k, scale = len(p), max(np.ptp(p, axis=0).max(), 1) ** 2 * 1e-6
    area = lambda a, b, c: float(np.cross(p[b] - p[a], p[c] - p[a]) @ n)
    fan = [(0, i, i + 1) for i in range(1, k - 1)]
    if all(area(*t) > -scale for t in fan):
        return fan
    left, out = list(range(k)), []
    while len(left) > 3:
        for i in range(len(left)):
            a, b, c = left[i - 1], left[i], left[(i + 1) % len(left)]
            if area(a, b, c) < -scale:
                continue
            others = (q for q in left if q not in (a, b, c) and not any((p[q] == p[v]).all() for v in (a, b, c)))
            if any(min(area(a, b, q), area(b, c, q), area(c, a, q)) > scale for q in others):
                continue
            out.append((a, b, c))
            left.pop(i)
            break
        else:
            return fan  # self-intersecting source polygon
    return out + [tuple(left)]


class Builder:
    def __init__(self, textures, tex_uri):
        self.textures, self.tex_uri = textures, tex_uri  # name -> (w, h, has_alpha)
        self.blob, self.views, self.acc = bytearray(), [], []
        self.meshes, self.nodes = [], []
        self.mats, self.matidx = [], {}

    def _accessor(self, arr, target, typ, ctype, minmax=False):
        b = arr.tobytes()
        self.views.append(dict(buffer=0, byteOffset=len(self.blob), byteLength=len(b), target=target))
        self.blob += b
        self.blob += b"\0" * (-len(self.blob) % 4)
        a = dict(bufferView=len(self.views) - 1, componentType=ctype, count=len(arr), type=typ)
        if minmax:
            a.update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
        self.acc.append(a)
        return len(self.acc) - 1

    def material(self, tex):
        tex = tex.lower()
        if tex not in self.matidx:
            m = dict(name=tex or "untextured", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=1))
            if tex in self.textures:
                m["_tex"] = tex
                if self.textures[tex][2]:
                    m["alphaMode"] = "MASK"
            self.matidx[tex] = len(self.mats)
            self.mats.append(m)
        return self.matidx[tex]

    def node(self, name, polys, extras=None):
        """polys: iterable of (texture, Nx3 positions, normal, Nx2 uv in texels or None)."""
        self.mesh(name, ((tex, p, np.tile(n, (len(p), 1)), uv, triangulate(p, n)) for tex, p, n, uv in polys), extras)

    def mesh(self, name, parts, extras=None):
        """parts: iterable of (texture, Nx3 positions, Nx3 normals, Nx2 uv in texels, triangles)."""
        groups = defaultdict(list)
        for tex, p, n, uv, tris in parts:
            groups[tex.lower()].append((p, n, uv, tris))
        prims = []
        for tex, items in sorted(groups.items()):
            w, h, _ = self.textures.get(tex, (64, 64, False))
            P, N, T, I, base = [], [], [], [], 0
            for p, n, uv, tris in items:
                P.append(p), N.append(n), T.append(uv / [w, h])
                I += [(base + a, base + b_, base + c) for a, b_, c in tris]
                base += len(p)
            I = np.array(I, np.uint32).reshape(-1, 3)
            P = np.concatenate(P).astype(np.float32)
            e1, e2 = P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]
            I = I[np.abs(np.cross(e1, e2)).sum(1) > 0]  # duplicate corner vertices give empty triangles
            if not len(I):
                continue
            prims.append(dict(
                attributes=dict(
                    POSITION=self._accessor(P, 34962, "VEC3", 5126, True),
                    NORMAL=self._accessor(np.concatenate(N).astype(np.float32), 34962, "VEC3", 5126),
                    TEXCOORD_0=self._accessor(np.concatenate(T).astype(np.float32), 34962, "VEC2", 5126)),
                indices=self._accessor(I.reshape(-1), 34963, "SCALAR", 5125), material=self.material(tex)))
        if not prims:
            return
        self.meshes.append(dict(name=name, primitives=prims))
        n = dict(name=name, mesh=len(self.meshes) - 1)
        if extras:
            n["extras"] = extras
        self.nodes.append(n)

    def write(self, path, title):
        images, textures = [], []
        for m in self.mats:
            t = m.pop("_tex", None)
            if t:
                images.append(dict(uri=f"{self.tex_uri}/{t}.png"))
                textures.append(dict(source=len(images) - 1, sampler=0))
                m["pbrMetallicRoughness"]["baseColorTexture"] = dict(index=len(textures) - 1)
        s = 0.01
        root = dict(name=title, children=list(range(len(self.nodes))),
                    matrix=[s, 0, 0, 0, 0, 0, -s, 0, 0, s, 0, 0, 0, 0, 0, 1])
        doc = dict(asset=dict(version="2.0", generator="mm6-redux"), scene=0, scenes=[dict(nodes=[len(self.nodes)])],
                   nodes=self.nodes + [root], meshes=self.meshes, materials=self.mats, accessors=self.acc,
                   bufferViews=self.views, buffers=[dict(uri=path.stem + ".bin", byteLength=len(self.blob))])
        if images:
            doc.update(images=images, textures=textures, samplers=[dict(wrapS=10497, wrapT=10497)])
        path.write_text(json.dumps(doc, separators=(",", ":")))
        path.with_suffix(".bin").write_bytes(self.blob)


def _poly(f, V):
    uv = np.column_stack([np.array(f.us, float) + f.du, np.array(f.vs, float) + f.dv])
    return f.texture, V[list(f.verts)], np.array(f.normal) / 65536, uv


def _drawable(f):
    return len(f.verts) >= 3 and f.texture and not f.attributes & INVISIBLE


def export(m, delta, tiles, textures, tex_uri, path, title, dynamic=frozenset()):
    """`dynamic`: faces left out because the caller builds them itself (doors, switches,
    faces with events): face indices indoors, (model, face) pairs outdoors."""
    b = Builder(textures, tex_uri)
    if m.kind == "indoor":
        V = np.array(m.vertices, float)
        door_of = {i: d["id"] for d in delta.doors for i in d["faces"]}
        groups = defaultdict(list)
        for i, f in enumerate(m.faces):
            if _drawable(f) and not f.attributes & PORTAL and i not in dynamic:
                groups[("door", door_of[i]) if i in door_of else ("sector", f.sector)].append(_poly(f, V))
        for (kind, i), polys in sorted(groups.items()):
            b.node(f"{kind}_{i}", polys, {kind: i})
    else:
        H = np.frombuffer(m.height, np.uint8).reshape(128, 128).astype(float) * 32
        polys, under = [], []
        for r in range(127):
            for c in range(127):
                tex = tiles[tile_id(m, m.tiles[r * 128 + c])]["name"]
                w, h, _ = textures.get(tex.lower(), (64, 64, False))
                q = [(r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1)]
                p = np.array([((x - 64) * 512, (64 - y) * 512, H[y, x]) for y, x in q])
                n = np.cross(p[2] - p[0], p[3] - p[1])
                polys.append((tex, p, n / np.linalg.norm(n), np.array([(0, 0), (0, h), (w, h), (w, 0)], float)))
                if textures.get(tex.lower(), (0, 0, False))[2]:  # shore tiles: engine draws water below
                    under.append((WATER, p - [0, 0, 1], polys[-1][2], polys[-1][3] / [w, h] * textures[WATER][:2]))
        b.node("terrain", polys)
        b.node("shore_water", under)
        for i, mod in enumerate(m.models):
            V = np.array(mod.vertices, float)
            b.node(f"model_{i}_{mod.name}", [_poly(f, V) for k, f in enumerate(mod.faces)
                                             if _drawable(f) and (i, k) not in dynamic], {"model": i})
    b.write(path, title)
