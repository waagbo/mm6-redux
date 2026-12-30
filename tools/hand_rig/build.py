"""Rig a creature by hand: a Blender skeleton placed joint by joint, and its clips keyed from the sprite's frames.

    blender -b -P tools/hand_rig/build.py -- cannibal_female [clip ...] [--model X.glb] [--out DIR]

Reads assets/models/<name>.glb (or the file's MODEL) and tools/hand_rig/<name>.py, and writes <name>_rigged.glb and
one <name>_<clip>.glb per clip to assets/models (or --out), in the layout every creature has. It takes 5 to
25 seconds, up to 110 with much cloth, and no credits, so change a number in the creature's file and run it again.
How it works:

- The model's vertices that lie on one point (split there by the texture's seams) are welded for the weighting,
  and every copy gets the welded vertex's weights: no seam can open.
- A humanoid's weights are Blender's bone heat. The creature's file then puts right what heat cannot know: what is
  rigid, which arm carries what, a loincloth. The texture's colour at each vertex helps it tell parts apart.
- Any other body's limbs are found in the mesh by where their tips are (limbs.py), their bones laid along their
  centre lines, and each limb's skin shared among its own bones, never another limb's. Where it leaves the trunk, the
  two blend.
- A body without limbs gets a net of small bones all over its skin, moved by a function of places (blob.py).
- Where the generator fused two things that only touch (a loincloth and a thigh), the file parts them: the few
  triangles that join them are taken out of the rigged mesh, and the hole left in each is closed, but where the file wants it open.
- Every clip is a function of the share of the clip that has passed, posed with posing.py and keyed at 80
  frames a second, so that the sprites' lengths (0.625 s, 0.75 s) are whole frames.
- Cloth that a pose hung (Pose.drape) is smoothed over the clip afterwards, always outwards (posing.flow). A cloak round
  the whole body falls by itself instead, over the finished poses of the clip (cloth.py).
- A body never goes below its ground: the one it stood on, or for a flyer the one it hovers over ("hover" in
  assets/models/monsters.json). A clip in the file's SETTLE is also let down onto it.

The creature's file gives JOINTS, skin(Skin), CLIPS {name: (seconds, function(pose, share))}, SETTLE (names of
clips) and its bones: a humanoid EXTRA_BONES, beside the humanoid's own; any other body BONES, its trunk's, with
TRUNK [(middle, radii)], LIMBS {name: (tip, bones, parent)} and BLEND, the way along the skin over which one bone
hands over to the next. A limb is cut into bones of one length, one of three bones is a leg, cut at its knee and
ankle, and CUTS {limb: shares of its length} says otherwise. WINGS {limb: where its fingers meet} are cut along
their skin, and HOLLOW {limb: the way it points} are limbs with an open end, a neck with its mouth.
A humanoid's file may also give:
- CLOAK, a cloth.Cloak; METRE, the model units in a metre as the viewer draws him; WIND {clip: units a second he walks
  against}; and sort(skin), which names the cloak's skin as "cloak".
- HIDDEN [(joint, joint, radius, radius)], limbs under a long habit that have no skin: the CLOAK, which then hangs from
  the belt, falls over them as over a body, and a pose can stand on them (Pose.stand).
- DAGGERS {clip: {side: (the middle of the fist, the way the blade points, the way its edge faces)}} at rest, for what
  only that clip shows in his hands, and BLADE, how long it is as a share of his height (../hold_dagger.py).
A body without limbs gives JOINTS and BONES for its root, called Body, and for what is stiff on it (ghost.py: skull and
hands), and NET, a blob.Net; its clips call NET.mould.
Any file may give:
- MODEL, the model it is rigged from, when that is not <name>.glb, and STANDS, a clip whose first pose is how the
  creature stands: <name>.glb is then written from that, without a skeleton (monk.py: his arms are folded, and the
  generator can only build them open). Its box is another one than the clips' at rest, and the viewer places a file by
  its box, so the clips are moved to where <name>.glb stands.
- SEEN, how many times as high as the body the sprite's picture is, for a flat one that is drawn from above: the viewer
  makes a model as high as the picture. WET, how rough its skin is, from 0 to 1.
- STRETCHED, the clips that stretch the skin far: each gets normals of its own (normals.py).
cannibal_female.py, cleric.py (a cape, a long tunic, a staff), thief.py (a cloak, daggers), monk.py (a habit), lich.py
(bare bones, cut where they meet), spider.py, bloodsucker.py, ooze.py (no limbs) and ghost.py (a shroud with nobody in it)
are the examples to start from;
references/hand-rig.md in the sprite-to-3d skill is the way to make one.
"""
import functools
import importlib
import json
import math
import sys
import time
from pathlib import Path
from types import SimpleNamespace

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent.parent)]
import cloth
import hold_dagger
import limbs
import normals
from posing import FPS, Pose, Skeleton, flow, smooth

LOOPS = {"walking", "running"}          # the clips that go round and round
AXES = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)      # glTF axes -> Blender's, for column vectors
AXES4 = np.eye(4)
AXES4[:3, :3] = AXES


def from_line(at, a, b):
    """Distance from each place to the line from a to b."""
    t = np.clip((at - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
    return np.linalg.norm(at - (a + t[:, None] * (b - a)), axis=1)


class Skin:
    """The welded skin the creature's file works on: at (places), colour (0-255), saturation, and the weights
    as shares per bone."""

    def __init__(self, at, edges, colour, skeleton, body=None):
        self.at, self.edges, self.colour, self.skeleton, self.body = at, edges, colour, skeleton, body
        self.saturation = (colour.max(1) - colour.min(1)) / np.maximum(colour.max(1), 1)
        self.column = {n: i for i, n in enumerate(skeleton.names)}
        self.weights = np.zeros((len(at), len(skeleton.names)))
        self.parted = []

    def give(self, where, bone, share=1.0):
        """Give `share` (a number or one per vertex) of those vertices to one bone; the rest keeps its mix."""
        share = np.broadcast_to(np.asarray(share, float), (len(self.at),))[where][:, None]
        self.weights[where] *= 1 - share
        self.weights[where, self.column[bone]] += share[:, 0]

    def hand_over(self, a, b, share):
        """Give `share` (one per vertex) of what bone a moves to bone b, and leave the other bones' parts alone."""
        moved = self.weights[:, self.column[a]] * share
        self.weights[:, self.column[a]] -= moved
        self.weights[:, self.column[b]] += moved

    def take(self, where, *bones):
        """Take those bones out of those vertices' mix; a vertex left with nothing gets the first one's parent."""
        for b in bones:
            self.weights[where, self.column[b]] = 0
        none = where & (self.weights.sum(1) < 1e-6)
        self.weights[none, self.column[self.skeleton.parent[bones[0]]]] = 1
        self.normalise()

    def normalise(self):
        self.weights /= np.maximum(self.weights.sum(1, keepdims=True), 1e-9)

    def part(self, a, b, bare=None, wall=None, swell=0.0, like=None):
        """Cut a from b where the generator fused two things that only touch: the triangles that join them go,
        and the hole left in each is closed.
        bare: where it stays open, for cloth of two layers whose outer one lies right behind the hole and would be cut
        by a flat patch.
        wall: the thing that the other one is a ring round, as a skull in a crown: two rings are left in it, and a wall
        from the one to the other closes them.
        swell: how far what closes a stands out, round as the end of a bone, for a joint that opens as it bends.
        like: skin of a or of b whose colour what closes it gets, where the rim of the hole is painted in both colours
        or in shadow."""
        none = np.zeros(len(self.at), bool)
        self.parted.append(SimpleNamespace(a=a, b=b, swell=swell, bare=none if bare is None else bare,
                                           wall=none if wall is None else wall, like=none if like is None else like))

    def soften(self, where, passes):
        """Blend those vertices' mixes with their neighbours', so that a border between two bones becomes a bend
        and not a rip."""
        near = np.concatenate([self.edges, self.edges[:, ::-1]])
        near = near[where[near[:, 0]]]
        for parted in self.parted:
            a, b = parted.a, parted.b
            near = near[~(a[near[:, 0]] & b[near[:, 1]] | b[near[:, 0]] & a[near[:, 1]])]
        count = np.bincount(near[:, 0], minlength=len(self.at))[:, None]
        for _ in range(passes):
            total = np.zeros_like(self.weights)
            np.add.at(total, near[:, 0], self.weights[near[:, 1]])
            mixed = (self.weights + total) / (1 + count)
            self.weights[where] = mixed[where]

    def past(self, joint, before, after, width):
        """How far past a joint each vertex is, 0 to 1 over `width`, across the plane that halves its bend."""
        j = self.skeleton.joints
        a, b = j[joint] - j[before], j[after] - j[joint]
        n = a / np.linalg.norm(a) + b / np.linalg.norm(b)
        return smooth(0.5 + (self.at - j[joint]) @ (n / np.linalg.norm(n)) / width)

    def near(self, a, b):
        """Distance from each vertex to the line between two joints."""
        return from_line(self.at, self.skeleton.joints[a], self.skeleton.joints[b])


class Body:
    """A body that is no humanoid, read off its mesh: its limbs, where each is cut into bones, and its skeleton."""

    def __init__(self, creature, at, edges):
        self.surface = limbs.Surface(at, edges)
        self.limbs, self.trunk = limbs.find(self.surface, creature.TRUNK, {n: tip for n, (tip, *_) in creature.LIMBS.items()},
                                            getattr(creature, "HOLLOW", {}))
        self.bones = {n: own for n, (_, own, _) in creature.LIMBS.items()}
        self.parent = {n: parent for n, (*_, parent) in creature.LIMBS.items()}
        self.wings, given = getattr(creature, "WINGS", {}), getattr(creature, "CUTS", {})
        self.cuts, ends = {}, {}
        for n, limb in self.limbs.items():
            if n in self.wings:
                self.cuts[n], ends[n] = limb.wing(at, self.wings[n])
                continue
            self.cuts[n] = (np.array(given[n]) * limb.length[-1] if n in given else
                            limb.leg() if len(self.bones[n]) == 3 else limb.even(len(self.bones[n])))
            ends[n] = [limb.place(c) for c in self.cuts[n]]
        joints, bones, leaves = dict(creature.JOINTS), list(creature.BONES), []
        for n, own in self.bones.items():
            joints |= dict(zip((*own, n + "Tip"), ends[n]))
            bones += [(b, b, end, up) for b, end, up in zip(own, (*own[1:], n + "Tip"), (self.parent[n], *own))]
            leaves.append((n + "Tip", own[-1]))
        self.skeleton = Skeleton(joints, bones, leaves)
        print(f"RIG   {len(self.limbs)} limbs found: " + ", ".join(f"{n} {len(self.limbs[n].own)}" for n in self.bones)
              + f"; {int(self.trunk.sum())} vertices are the trunk")

    def weigh(self, skin, blend):
        """The trunk to the root, and each limb to its own bones along its centre line, or a wing along its skin, joined to
        the bone it hangs on over `blend` to either side of where it leaves the trunk. The creature's file then shares out the trunk."""
        skin.weights[:, skin.column[self.skeleton.root]] = 1
        for n, limb in self.limbs.items():
            own, columns = limb.own, [skin.column[b] for b in self.bones[n]]
            free = smooth((limb.far + blend) / (2 * blend))
            skin.weights[own] = 0
            along = limb.far if n in self.wings else limb.along(skin.at[own])
            skin.weights[np.ix_(own, columns)] = limb.shares(along, self.cuts[n], blend) * free[:, None]
            skin.weights[own, skin.column[self.parent[n]]] += 1 - free
            beside = [w for v in limb.ring for w, _ in self.surface.near[v] if self.trunk[w]]
            far = self.surface.distance(beside, self.trunk, blend)
            skin.give(far < blend, self.bones[n][0], smooth((blend - np.minimum(far, blend)) / (2 * blend)))


def options():
    args = sys.argv[sys.argv.index("--") + 1:]
    given = {"--model": "", "--out": "assets/models"}
    plain = []
    while args:
        a = args.pop(0)
        if a in given:
            given[a] = args.pop(0)
        else:
            plain.append(a)
    name = plain[0]
    return name, plain[1:], given["--model"], Path(given["--out"])


def only(*objects):
    for o in bpy.context.scene.objects:
        o.select_set(o in objects)
    bpy.context.view_layer.objects.active = objects[0]


def bare_model(path):
    """The model's mesh alone, standing on y 0."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    obj = max((o for o in bpy.context.scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world = world
    for o in list(bpy.context.scene.objects):
        if o is not obj:
            bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    obj.modifiers.clear()
    obj.vertex_groups.clear()
    only(obj)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.location.z = -min(v.co.z for v in obj.data.vertices)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    return obj


def places(mesh):
    p = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", p)
    return p.reshape(-1, 3) @ AXES


def welded(mesh):
    """(places of the welded vertices, the welded vertex of each vertex, the welded edges)."""
    p = places(mesh)
    _, weld = np.unique(np.round(p * 1e5).astype(np.int64), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    at = np.zeros((weld.max() + 1, 3))
    np.add.at(at, weld, p)
    at /= np.bincount(weld)[:, None]
    e = np.empty(len(mesh.edges) * 2, int)
    mesh.edges.foreach_get("vertices", e)
    e = np.sort(weld[e].reshape(-1, 2), 1)
    return at, weld, np.unique(e[e[:, 0] != e[:, 1]], axis=0)


def marked(obj, tall):
    """Add three points in a row, a triangle without any area, `tall` times as high as the body: nothing shows, but the
    viewer makes a model as high as the sprite's picture, and a flat body drawn from above is lower than that."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    own = bm.verts.layers.deform.active
    p = np.array([v.co for v in bm.verts])
    middle, high = (p.min(0) + p.max(0)) / 2, p[:, 2].min() + tall * np.ptp(p[:, 2])
    f = bm.faces.new([bm.verts.new((middle[0] + d, middle[1], high)) for d in (-1e-3, 0, 1e-3)])
    for v in f.verts:
        v[own][obj.vertex_groups["Body"].index] = 1.0
    bm.to_mesh(obj.data)
    bm.free()


def finer(obj, arms):
    """Cut the triangles smaller where an arm grows out of the skin, that it is round and not a prism: a few of them
    make its whole tip."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    before = len(bm.faces)
    for arm, radius in [(arm, radius) for arm in arms for radius in arm.finer]:
        near = lambda v: arm.on_top(np.array(v.co)[None] @ AXES, radius)[0]
        edges = [e for e in bm.edges if near(e.verts[0]) and near(e.verts[1])]
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(obj.data)
    bm.free()
    print(f"RIG   {len(obj.data.polygons) - before} triangles more where the arm grows")


def texture():
    """The model's texture as rows of rgb, 0 to 1, from the bottom up as Blender has it."""
    image = next(i for i in bpy.data.images if i.size[0])
    w, h = image.size
    pixels = np.empty(w * h * image.channels, np.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(h, w, -1)[:, :, :3]


def colours(mesh, weld):
    """The texture's mean colour around each welded vertex, from inside its triangles."""
    pixels = texture()
    h, w = pixels.shape[:2]
    mesh.calc_loop_triangles()
    loops = np.empty(len(mesh.loop_triangles) * 3, int)
    mesh.loop_triangles.foreach_get("loops", loops)
    corner = np.empty(len(mesh.loops), int)
    mesh.loops.foreach_get("vertex_index", corner)
    uv = np.empty(len(mesh.loops) * 2)
    mesh.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)[loops].reshape(-1, 3, 2)
    mean = np.zeros((len(uv), 3))
    for share in ((1 / 3, 1 / 3, 1 / 3), (0.6, 0.2, 0.2), (0.2, 0.6, 0.2), (0.2, 0.2, 0.6)):
        at = (uv * np.array(share)[None, :, None]).sum(1)
        x = np.clip((at[:, 0] * w).astype(int), 0, w - 1)
        y = np.clip((at[:, 1] * h).astype(int), 0, h - 1)
        mean += pixels[y, x] * 255 / 4
    own = weld[corner[loops]].reshape(-1, 3)
    out, seen = np.zeros((weld.max() + 1, 3)), np.zeros(weld.max() + 1)
    for k in range(3):
        np.add.at(out, own[:, k], mean)
        np.add.at(seen, own[:, k], 1)
    return out / np.maximum(seen, 1)[:, None]


def armature(sk, extra):
    data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(arm)
    only(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    for n in sk.names:
        b = data.edit_bones.new(n)
        b.head, b.tail = (AXES @ sk.head[n]).tolist(), (AXES @ sk.tail[n]).tolist()
        if sk.parent[n]:
            b.parent = data.edit_bones[sk.parent[n]]
        b.use_deform = n not in extra              # bone heat is for the body; the file weights its own bones
        if n in sk.out:
            b.align_roll((AXES @ sk.out[n]).tolist())
    for n, p in sk.leaves:                         # a tip past each end, where the checks look for one
        b, of = data.edit_bones.new(n), data.edit_bones[p]
        b.head = of.tail.copy()
        b.tail = of.tail + (of.tail - of.head) * 0.3
        b.parent = of
        b.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def bone_heat(obj, arm, skin):
    """Blender's automatic weights, worked out on a welded copy of the mesh."""
    copy = bpy.data.objects.new("welded", obj.data.copy())
    bpy.context.scene.collection.objects.link(copy)
    bm = bmesh.new()
    bm.from_mesh(copy.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-5)
    bm.to_mesh(copy.data)
    bm.free()
    only(arm, copy)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    at = places(copy.data)
    names = {g.index: g.name for g in copy.vertex_groups}
    found = np.zeros((len(at), len(skin.skeleton.names)))
    for v in copy.data.vertices:
        for g in v.groups:
            if names[g.group] in skin.column:
                found[v.index, skin.column[names[g.group]]] = g.weight
    key = {tuple(k): i for i, k in enumerate(np.round(at * 1e4).astype(int).tolist())}
    for i, k in enumerate(np.round(skin.at * 1e4).astype(int).tolist()):
        j = key.get(tuple(k))
        if j is None:
            j = int(np.argmin(((at - skin.at[i]) ** 2).sum(1)))
        skin.weights[i] = found[j]
    bpy.data.objects.remove(copy)
    cold = skin.weights.sum(1) < 1e-6
    if cold.any():
        d = np.stack([from_line(skin.at[cold], skin.skeleton.head[n], skin.skeleton.tail[n]) for n in skin.skeleton.names], 1)
        skin.weights[np.flatnonzero(cold), d.argmin(1)] = 1
    skin.normalise()
    print(f"RIG   bone heat on {len(skin.at)} vertices, {int(cold.sum())} it left out went to their nearest bone")


def bind(obj, arm, skin, weld):
    w = skin.weights
    w[w < 0.01] = 0
    order = np.argsort(-w, axis=1)
    w[np.arange(len(w))[:, None], order[:, 4:]] = 0
    skin.normalise()
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    for j, n in enumerate(skin.skeleton.names):
        group = obj.vertex_groups.new(name=n)
        share = w[weld, j]
        for i in np.flatnonzero(share > 0):
            group.add([int(i)], float(share[i]), "REPLACE")
        arm.data.bones[n].use_deform = True


def closed(ring, at, there):
    """The triangles of least area that close a ring of vertices, as places in the ring; none that is there already."""
    def area(i, j, k):
        if frozenset((ring[i], ring[j], ring[k])) in there:
            return 1e9
        return float(np.linalg.norm(np.cross(at[ring[j]] - at[ring[i]], at[ring[k]] - at[ring[i]])))

    @functools.cache
    def least(i, k):
        if k - i < 2:
            return 0.0, ()
        return min((least(i, j)[0] + least(j, k)[0] + area(i, j, k), least(i, j)[1] + least(j, k)[1] + ((i, j, k),))
                   for j in range(i + 1, k))
    return least(0, len(ring) - 1)[1]


def walled(ring, other, at):
    """The triangles of the wall of least area between two rings of vertices that go round opposite ways, as those
    vertices."""
    other = other[::-1]
    start = int(np.linalg.norm(at[other] - at[ring[0]], axis=1).argmin())
    ring, other = ring + ring[:1], other[start:] + other[:start + 1]
    area = lambda a, b, c: float(np.linalg.norm(np.cross(at[b] - at[a], at[c] - at[a])))
    least = {(0, 0): (0.0, None)}                       # (how far on in each ring): (area so far, the last triangle)
    for i in range(len(ring)):
        for j in range(len(other)):
            ways = []
            if i:
                last = ring[i - 1], ring[i], other[j]
                ways.append((least[i - 1, j][0] + area(*last), last))
            if j:
                last = other[j], other[j - 1], ring[i]
                ways.append((least[i, j - 1][0] + area(*last), last))
            if ways:
                least[i, j] = min(ways)
    i, j, out = len(ring) - 1, len(other) - 1, []
    while i or j:
        last = least[i, j][1]
        out.append(last)
        i, j = (i - 1, j) if i and last == (ring[i - 1], ring[i], other[j]) else (i, j - 1)
    return out


def cut(obj, skin, weld):
    """Take out the triangles that join what the creature's file parts, and close the hole left on each side,
    where it is not to stay bare. Returns weld with the vertices that this adds."""
    bm, weld = bmesh.new(), weld.tolist()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    uv = bm.loops.layers.uv.active
    taken = made = still_open = 0
    for closing in skin.parted:
        a, b = closing.a, closing.b
        gone = [f for f in bm.faces if any(a[weld[v.index]] for v in f.verts) and any(b[weld[v.index]] for v in f.verts)]
        copy, sides = {}, set()
        for f in gone:
            own = [int(weld[v.index]) for v in f.verts]
            copy.update(zip(own, (v.index for v in f.verts)))
            sides.update(zip(own, own[1:] + own[:1]))
        rim = {}                                                    # the way round that a triangle in the hole goes
        for p, q in sides:
            if (q, p) not in sides:
                rim.setdefault(p, []).append(q)                     # two ways on from where two holes touch
        material, smooth_face = gone[0].material_index, gone[0].smooth
        bmesh.ops.delete(bm, geom=gone, context="FACES_ONLY")
        taken += len(gone)
        beside = {int(weld[v.index]): f for f in bm.faces for v in f.verts}
        there = {frozenset(int(weld[v.index]) for v in f.verts) for f in bm.faces}
        first = None                                                # of the two rings that a wall joins

        def fill(rim_of, triangles):
            """Put those triangles in, all in one plain colour: the usual one of `like` on that side, or without it of
            the vertices beside the hole."""
            alike = np.flatnonzero(closing.like & (a if a[rim_of].all() else b))
            rim_of = alike if len(alike) else rim_of
            usual = rim_of[np.linalg.norm(skin.colour[rim_of] - np.median(skin.colour[rim_of], 0), axis=1).argmin()]
            spot = sum((c[uv].uv for c in beside[int(usual)].loops), Vector((0, 0))) / 3
            put = 0
            for corners in triangles:
                if frozenset(corners) in there:                     # a triangle left alone, its three sides the rim
                    continue
                f = bm.faces.new([bm.verts[copy[p]] for p in corners])
                f.material_index, f.smooth = material, smooth_face
                for c in f.loops:
                    c[uv].uv = spot
                there.add(frozenset(corners))
                put += 1
            return put

        def domed(patch):
            """The triangles of a round end over a hole, on two rings of new vertices and one at the top. Each moves as
            the vertex of the rim does that it lies above."""
            at, middle = skin.at[patch], skin.at[patch].mean(0)
            out = np.cross(at - middle, np.roll(at, -1, 0) - middle).sum(0)
            out *= closing.swell / np.linalg.norm(out)
            below, rings = [bm.verts[copy[p]] for p in patch], [patch]
            for turned in (30, 60, 90):
                low, high = math.cos(math.radians(turned)), math.sin(math.radians(turned))
                for _ in range(4):                                  # rounder than the rim
                    at = (np.roll(at, 1, 0) + at + np.roll(at, -1, 0)) / 3
                rings.append([(turned, p) for p in patch] if turned < 90 else [(turned, patch[0])])
                for key, own, place in zip(rings[-1], below, at):
                    bm.verts.new((AXES @ (middle + low * (place - middle) + high * out)).tolist(), own)
                    copy[key] = len(weld)
                    weld.append(key[1])
            bm.verts.index_update()
            bm.verts.ensure_lookup_table()
            triangles = []
            for lower, upper in zip(rings, rings[1:]):
                for i, p in enumerate(lower):
                    k = (i + 1) % len(lower)
                    if len(upper) == 1:
                        triangles.append((p, lower[k], upper[0]))
                    else:
                        triangles += [(p, lower[k], upper[k]), (p, upper[k], upper[i])]
            return triangles

        while rim:
            ring = [next((p for p in rim if not (a[p] or b[p])), next(iter(rim)))]      # from where the two meet
            while ring[-1] in rim and ring[-1] not in ring[:-1]:
                on = rim[ring[-1]]
                if len(on) == 1:
                    del rim[ring[-1]]
                ring.append(on.pop())
            start = ring.index(ring[-1])
            if start == len(ring) - 1:
                still_open += 1
                continue
            for p, q in zip(ring[:start], ring[1:]):                # it closed on itself farther on: the way there is
                rim.setdefault(p, []).append(q)                     # part of another ring
            ring = ring[start:]
            meet = [i for i, p in enumerate(ring) if not (a[p] or b[p])]
            patches = [ring[:-1]]
            if len(meet) > 2:       # it runs along the one and back along the other: a patch for each
                patches = [ring[i:k + 1] for i, k in zip(meet, meet[1:])] + [[ring[i] for i in meet[:-1]]]
            if closing.wall[ring].all():
                if first:
                    made += fill(np.array(ring), walled(first, ring[:-1], skin.at))
                first = None if first else ring[:-1]
                continue
            for patch in patches:
                if len(patch) < 3 or closing.bare[patch].all():
                    continue
                made += fill(np.array(patch[1:-1]), domed(patch) if closing.swell and a[patch].all() else
                             [[patch[i] for i in corners] for corners in closed(patch, skin.at, there)])
        still_open += first is not None                             # a ring that found no other to be walled to
    bm.to_mesh(obj.data)
    bm.free()
    print(f"RIG   {taken} triangles cut, {made} put in to close the holes"
          + (f", {still_open} HOLES LEFT OPEN" if still_open else ""))
    return np.array(weld)


class Clips:
    def __init__(self, arm, sk, skin, ground, cloak=None, wind=None, net=None):
        self.arm, self.sk, self.ground, self.cloak, self.wind, self.net = arm, sk, ground, cloak, wind or {}, net
        self.rest = {b.name: np.array(b.bone.matrix_local) for b in arm.pose.bones}
        self.back = {n: np.linalg.inv(m) for n, m in self.rest.items()}
        self.at = np.concatenate([skin.at, np.ones((len(skin.at), 1))], 1)
        self.weights = skin.weights
        for b in arm.pose.bones:
            b.rotation_mode = "QUATERNION"
        if cloak:                               # the skin that is not the cloak's
            self.bare = self.weights[:, [skin.column[n] for n in cloak.names]].sum(1) < 0.01

    def lowest(self, pose, of=slice(None)):
        """The lowest point of the posed skin."""
        rows = np.stack([pose.world(n)[1] for n in self.sk.names])
        return float((self.weights[of] * (self.at[of] @ rows.T)).sum(1).min())

    def land(self, pose, settle, of=slice(None)):
        """Lift a pose out of the ground, or settle it onto the ground."""
        up = self.ground - self.lowest(pose, of)
        pose.local.setdefault(self.sk.root, np.eye(4))[1, 3] += up if settle else max(0.0, up)

    def key(self, name, seconds, pose_at, settle):
        self.arm.animation_data_create()
        self.arm.animation_data.action = None
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
        frames = round(seconds * FPS)
        poses = [Pose(self.sk) for _ in range(frames + 1)]
        for f, pose in enumerate(poses):
            pose_at(pose, f / frames)
        flow(poses, loop=name in LOOPS)
        self.off = self.net.follow(name in LOOPS) if self.net else None
        if self.cloak:      # the body lands by its own skin, for the cloak must not carry it, and the cloak falls round it
            for pose in poses:
                self.land(pose, settle, self.bare)
            self.cloak.fall(poses, wind=self.wind.get(name, 0.0), loop=name in LOOPS, floor=self.ground)
            settle = False  # below, only what the cloak's skin, bent coarsely, still has in the ground lifts them both
        before = {}
        for f, pose in enumerate(poses):
            self.land(pose, settle)
            for b in self.arm.pose.bones:
                m = AXES4 @ pose.local.get(b.name, np.eye(4)) @ AXES4.T
                b.matrix_basis = Matrix((self.back[b.name] @ m @ self.rest[b.name]).tolist())
                q = b.rotation_quaternion.copy()
                if b.name in before:
                    q.make_compatible(before[b.name])
                b.rotation_quaternion = before[b.name] = q
                for channel in ("location", "rotation_quaternion", "scale"):
                    b.keyframe_insert(channel, frame=f)
        self.arm.animation_data.action.name = name.capitalize()
        bpy.context.scene.frame_start, bpy.context.scene.frame_end = 0, frames

    def clear(self):
        self.arm.animation_data_clear()
        for b in self.arm.pose.bones:
            b.matrix_basis = Matrix.Identity(4)


def export(path, obj, arm, animated):
    only(arm, obj)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_animations=animated, export_animation_mode="ACTIONS", export_force_sampling=True,
                              export_optimize_animation_size=False)     # every channel keyed alike: the readers in
                                                                        # tools/ (steady_weapon.Clip) expect that


def standing(path, obj, arm):
    """Write the model as the clip that is keyed now begins, without its skeleton."""
    bpy.context.scene.frame_set(0)
    posed = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    still = bpy.data.objects.new(path.stem, posed)
    bpy.context.scene.collection.objects.link(still)
    only(still)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_animations=False)
    bpy.data.objects.remove(still)


def outwards(mesh, weld, at):
    """Which way the welded skin faces at each of its vertices."""
    mesh.calc_loop_triangles()
    corners = np.empty(len(mesh.loop_triangles) * 3, int)
    mesh.loop_triangles.foreach_get("vertices", corners)
    return limbs.facing(at, weld[corners].reshape(-1, 3))


def ground(name, at):
    """The height of a creature's ground: 0, where it stands, or as far below as it hovers."""
    listing = Path("assets/models/monsters.json")
    hover = json.loads(listing.read_text()).get(name, {}).get("hover", 0) if listing.exists() else 0
    return -hover * float(np.ptp(at[:, 1]))


def main():
    started = time.time()
    name, wanted, model, out = options()
    creature = importlib.import_module(name)
    cloak, hidden, stands, net = (getattr(creature, n, None) for n in ("CLOAK", "HIDDEN", "STANDS", "NET"))
    obj = bare_model(Path(model or getattr(creature, "MODEL", f"assets/models/{name}.glb")))
    if net:
        finer(obj, net.arms)
    at, weld, edges = welded(obj.data)
    if hasattr(creature, "LIMBS"):
        body = Body(creature, at, edges)
        sk = body.skeleton
        skin = Skin(at, edges, colours(obj.data, weld), sk, body)
        arm = armature(sk, ())
        body.weigh(skin, creature.BLEND)
    elif net:
        net.measure(at, outwards(obj.data, weld, at), creature.JOINTS["Body"])
        sk = Skeleton(creature.JOINTS | net.joints, [*creature.BONES, *net.bones])
        sk.out = dict(zip(net.names, net.axes[:, :, 2]))
        skin = Skin(at, edges, colours(obj.data, weld), sk)
        arm = armature(sk, ())
        skin.weights[:, [skin.column[n] for n in net.names]] = net.shares()
    else:
        colour, joints, extra = colours(obj.data, weld), creature.JOINTS, creature.EXTRA_BONES
        if cloak:
            cloak.measure(at, creature.sort(SimpleNamespace(at=at, edges=edges, colour=colour))["cloak"])
            joints, extra = joints | cloak.joints, [*extra, *cloak.bones]
        sk = Skeleton.humanoid(joints, extra)
        skin = Skin(at, edges, colour, sk)
        arm = armature(sk, {b[0] for b in extra})
        bone_heat(obj, arm, skin)
    creature.skin(skin)
    bind(obj, arm, skin, weld)
    lead = skin.weights.argmax(1)
    sk.skin = {n: at[lead == j] for j, n in enumerate(sk.names) if (lead == j).any()}
    rods = cloth.limb_skin(sk.joints, hidden) if hidden else None
    if rods:
        sk.skin |= {b: rods.at[[of == b for of in rods.bones]] for b in dict.fromkeys(rods.bones)}
    if skin.parted:
        weld = cut(obj, skin, weld)
    if hasattr(creature, "SEEN"):
        marked(obj, creature.SEEN)
    if hasattr(creature, "WET"):
        for m in obj.data.materials:
            m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = creature.WET
    clips = Clips(arm, sk, skin, ground(name, at), cloak, getattr(creature, "WIND", None), net)
    if cloak:
        bare = clips.bare
        cloak.ready(cloth.Wearer(sk, at[bare], outwards(obj.data, weld, at)[bare], skin.weights[bare], rods),
                    creature.METRE)
    bpy.context.scene.render.fps = FPS
    out.mkdir(parents=True, exist_ok=True)
    export(out / f"{name}_rigged.glb", obj, arm, False)
    todo, still = wanted or list(creature.CLIPS), out / f"{name}.glb"
    if stands and (stands in todo or not still.exists()):           # first, for the other clips are placed by it
        todo = [stands, *(c for c in todo if c != stands)]
    for clip in todo:
        seconds, pose_at = creature.CLIPS[clip]
        clips.key(clip, seconds, pose_at, clip in creature.SETTLE)
        export(out / f"{name}_{clip}.glb", obj, arm, True)
        if clip == stands:
            standing(still, obj, arm)
        if stands:
            hold_dagger.place(out / f"{name}_{clip}.glb", still)
        if clip in getattr(creature, "DAGGERS", {}):
            shift = hold_dagger.give(out / f"{name}_{clip}.glb", creature.DAGGERS[clip], texture()[::-1] * 255,
                                     creature.BLADE)
            print(f"RIG   {clip}: daggers in hand, the body moved by {np.round(shift, 3).tolist()} to keep its place")
        if clip in getattr(creature, "STRETCHED", ()):
            before, after = normals.fit(out / f"{name}_{clip}.glb")
            print(f"RIG   {clip}: the stretched skin is shaded {after:.0f} degrees off at the worst key, not {before:.0f}")
        clips.clear()
        print(f"RIG   {clip}: {seconds:.4g} s")
        if net:
            off = clips.off / np.ptp(at[:, 1])
            print(f"RIG   {clip}: the skin is {off.max():.0%} of its height off the shape at worst, and at the worst key "
                  f"{(off > 0.1).mean(1).max():.0%} of it more than a tenth")
    print(f"RIG   {name} written to {out} in {time.time() - started:.1f} s")


main()
