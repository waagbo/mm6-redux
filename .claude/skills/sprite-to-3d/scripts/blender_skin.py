"""Blender side of clip_skin.py: what a clip does to the skin itself.

    blender -b -P blender_skin.py -- <clip.glb> <moments>

Against the rest pose it measures the seams (copies of one point that a texture seam splits must stay on one
point), the stretch of every edge, the triangles squeezed flat, and the limbs: a limb is what hangs on one
branch of the skeleton (an arm, a leg, a wing, the head, a whole cloak on its net of bones), the trunk is every bone
with a branch at or below it.
Triangles of two limbs, or of a limb and the trunk, that pass through each other are a crossing, knees and elbows
included, and so are two parts of one limb (shin through thigh; there the joint's own skin is left out). Crossings the rest pose has too, triangle for triangle, are how
the model was made and are left out. Prints lines starting SKIN.
"""
import re
import sys
from collections import Counter

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

glb, moments = sys.argv[sys.argv.index("--") + 1:][:2]
moments = int(moments)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
scene = bpy.context.scene
arm = next((o for o in scene.objects if o.type == "ARMATURE"), None)
if not arm:
    print("SKIN none: no skeleton, so the skin does not bend")
    sys.exit(0)
obj = max((o for o in scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
mesh, world = obj.data, np.array(obj.matrix_world)
n = len(mesh.vertices)


def places(m):
    p = np.empty(n * 3)
    m.vertices.foreach_get("co", p)
    return p.reshape(-1, 3) @ world[:3, :3].T + world[:3, 3]


rest = places(mesh)
_, weld = np.unique(np.round(rest * 1e5).astype(np.int64), axis=0, return_inverse=True)
weld = weld.reshape(-1)
first_of = np.zeros(weld.max() + 1, int)
first_of[weld[::-1]] = np.arange(n)[::-1]
edges = np.empty(len(mesh.edges) * 2, int)
mesh.edges.foreach_get("vertices", edges)
edges = edges.reshape(-1, 2)
length = np.linalg.norm(rest[edges[:, 0]] - rest[edges[:, 1]], axis=1)
edges, length = edges[length > 1e-6], length[length > 1e-6]
mesh.calc_loop_triangles()
tris = np.empty(len(mesh.loop_triangles) * 3, int)
mesh.loop_triangles.foreach_get("vertices", tris)
tris = tris.reshape(-1, 3)


def area(p):
    return np.linalg.norm(np.cross(p[tris[:, 1]] - p[tris[:, 0]], p[tris[:, 2]] - p[tris[:, 0]]), axis=1) / 2


flat = area(rest)

# ---- which limb, and which part of it, each triangle belongs to
net = re.compile(r"_\d+_\d+$")                                 # the bones of a net of cloth (Cloak_07_3) are one limb
short = lambda b: net.sub("", b.split(":")[-1])
deform = {short(g.name) for g in obj.vertex_groups}
kids, parent = {}, {}
for bone in arm.data.bones:
    of, up = short(bone.name), short(bone.parent.name) if bone.parent else None
    kids.setdefault(of, [])
    if up != of:
        parent.setdefault(of, up)
        if up and of in deform and of not in kids[up]:
            kids[up].append(of)


def branches(b):
    return len(kids[b]) > 1 or any(branches(c) for c in kids[b])


trunk = {b for b in kids if branches(b)}


def limb(b):
    while b not in trunk and parent[b] and parent[b] not in trunk:
        b = parent[b]
    return "trunk" if b in trunk else b


names = [short(g.name) for g in obj.vertex_groups]
share = np.zeros((n, len(names)))
for v in mesh.vertices:
    for g in v.groups:
        share[v.index, g.group] = g.weight
lead = share.argmax(1)
part = ["trunk" if b in trunk else b for b in names]           # the part of the body each bone moves
whole = ["trunk" if b in trunk else limb(b) for b in names]    # and the limb that part belongs to


def skin_of(kind, name):
    """The triangles that move with that limb, or that part, alone."""
    own = share[:, [k for k, other in enumerate(kind) if other == name]].sum(1) > 0.97
    return np.flatnonzero(own[tris].all(1))


limbs = {name: skin_of(whole, name) for name in dict.fromkeys(whole)}
parts = {name: skin_of(part, name) for name in dict.fromkeys(part)}
home = dict(zip(part, whole))
groups = {("limb", k): ids for k, ids in limbs.items() if len(ids)} | {("part", k): ids for k, ids in parts.items() if len(ids)}
pairs = [(a, b) for i, a in enumerate(groups) for b in list(groups)[i + 1:]
         if a[0] == b[0] and (a[0] == "limb" or home[a[1]] == home[b[1]])]


def crossings(p):
    pts = p.tolist()
    trees = {k: BVHTree.FromPolygons(pts, tris[ids].tolist(), all_triangles=True) for k, ids in groups.items()}
    return {(a, b): {(groups[a][i], groups[b][j]) for i, j in trees[a].overlap(trees[b])} for a, b in pairs}


made = crossings(rest)
actions = list(bpy.data.actions)
first = min((a.frame_range[0] for a in actions), default=0)
last = max((a.frame_range[1] for a in actions), default=0)
seam = grow = 0.0
over = collapsed = 0
where, found = (1.0, 0.0, "", None), {}
by_bone = Counter()
for k in range(moments):
    at = k / max(1, moments - 1)
    f = first + (last - first) * at
    scene.frame_set(int(f), subframe=f - int(f))
    e = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = e.to_mesh()
    p = places(m)
    e.to_mesh_clear()
    seam = max(seam, float(np.linalg.norm(p - p[first_of[weld]], axis=1).max()))
    ratio = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1) / length
    far = ratio > 1.4
    over = max(over, int(far.sum()))
    i = int(ratio.argmax())
    if ratio[i] > where[0]:
        x, y, z = rest[edges[i, 0]]
        where = (float(ratio[i]), at, f"{names[lead[edges[i, 0]]]}/{names[lead[edges[i, 1]]]}", (x, z, -y))
    for b, c in Counter(names[j] for j in lead[edges[far, 0]]).items():
        by_bone[b] = max(by_bone[b], c)
    grow = max(grow, float((ratio * length - length).max()))
    collapsed = max(collapsed, int((area(p)[flat > 1e-9] < 0.25 * flat[flat > 1e-9]).sum()))
    for pair, cut in crossings(p).items():
        met = Counter((part[lead[tris[a, 0]]], part[lead[tris[b, 0]]]) for a, b in cut - made[pair])
        for two, count in met.items():
            found.setdefault(two, []).append((at, count))
height = float(rest[:, 2].max() - rest[:, 2].min())
print(f"SKIN {'TEARS' if seam > 1e-4 * height else 'clear'}   seams open by at most {seam / height * 100:.3f}% of the height")
print(f"SKIN stretch {over} of {len(edges)} edges past 1.4x at one moment, the worst {where[0]:.1f}x at {where[1] * 100:.0f}%"
      + (f" ({where[2]}, near {', '.join(f'{v:.2f}' for v in where[3])})" if where[3] else "")
      + f"; the longest grows by {grow / height * 100:.1f}% of the height; {collapsed} triangles squeezed flat"
      + (f"; most at {', '.join(f'{b} {c}' for b, c in by_bone.most_common(4))}" if by_bone else ""))
if not found:
    print(f"SKIN clear   no limb passes through another at {moments} moments")
for (a, b), hits in sorted(found.items(), key=lambda h: -max(c for _, c in h[1])):
    worst = max(hits, key=lambda h: h[1])
    same = " (one limb folding)" if home[a] == home[b] else ""
    print(f"SKIN CROSSES {a} x {b}{same}: at {len(hits)} of {moments} moments, {hits[0][0] * 100:.0f}-{hits[-1][0] * 100:.0f}% "
          f"of the clip, worst at {worst[0] * 100:.0f}% ({worst[1]} triangle pairs)")
