"""Blender side of clip_hits.py: at many moments of a clip, does a held thing cut the body, does a hand
go into the body, and does the body sink below the ground it stood on?

    blender -b -P blender_hits.py -- <clip.glb> <moments> [hover]

hover: how far under a flyer's feet its ground is, as a share of its height ("hover" in monsters.json).

A held thing is what moves with one hand alone and reaches well beyond it (a sword, staff or bow that
fix_rig.py bound to the hand; long fingers and claws do not count), or a separate mesh hung on a bone (the peasants' dagger).
A strapped thing is the same on a forearm (the female Cannibal's shield and tusk). The body either
is tested against is everything that does not move with that hand or forearm. The test is exact: which
triangles of the one pass through triangles of the other. Prints lines starting HITS.
"""
import sys
from collections import Counter

import bpy
from mathutils.bvhtree import BVHTree

glb, moments, hover = (sys.argv[sys.argv.index("--") + 1:] + ["0"])[:3]
moments, hover = int(moments), float(hover)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
scene = bpy.context.scene
arm = next((o for o in scene.objects if o.type == "ARMATURE"), None)
meshes = [o for o in scene.objects if o.type == "MESH" and len(o.data.vertices) > 8 and not o.name.startswith("Icosphere")]
if not arm or not meshes:
    print("HITS none: no skeleton, so nothing moves against anything")
    sys.exit(0)
body = max(meshes, key=lambda o: len(o.data.vertices))
groups = {g.index: g.name for g in body.vertex_groups}
short = lambda n: n.split(":")[-1]
weights = [{short(groups[g.group]): g.weight for g in v.groups if g.weight > 0} for v in body.data.vertices]
lead = [max(w, key=w.get) if w else "?" for w in weights]
rest = [body.matrix_world @ v.co for v in body.data.vertices]
floor = min(p.z for p in rest)
height = max(p.z for p in rest) - floor
floor -= hover * height
tris = [tuple(p.vertices) for p in body.data.polygons]
bone = {short(b.name): b for b in arm.data.bones}


def clear_of(side):
    """Triangles of the body that do not move with that side's hand or forearm."""
    free = [w.get(side + "Hand", 0) + w.get(side + "ForeArm", 0) < 0.02 for w in weights]
    return [t for t in tris if all(free[i] for i in t)]


things = []                     # (name, vertex test or object, triangles of the thing, triangles to test against)
for side in ("Left", "Right"):
    if side + "Hand" not in bone:
        continue
    joint = arm.matrix_world @ bone[side + "Hand"].head_local
    held = [w.get(side + "Hand", 0) > 0.999 and (rest[i] - joint).length > 0.07 * height for i, w in enumerate(weights)]
    mine = [t for t in tris if all(held[i] for i in t)]
    reach = max(((rest[i] - joint).length for i, h in enumerate(held) if h), default=0)
    if sum(held) < 30 or reach < 0.2 * height:          # fingers and claws: part of the hand
        held = [False] * len(held)
    else:
        things.append((f"thing in the {side.lower()} hand ({sum(held)} vertices)", None, mine, clear_of(side)))
    palm = [w.get(side + "Hand", 0) > 0.5 and not held[i] for i, w in enumerate(weights)]
    arm_side = [sum(w.get(side + part, 0) for part in ("Shoulder", "Arm", "ForeArm", "Hand")) < 0.02 for w in weights]
    things.append((f"{side.lower()} hand itself", None, [t for t in tris if all(palm[i] for i in t)],
                   [t for t in tris if all(arm_side[i] for i in t)]))
    if side + "ForeArm" not in bone:
        continue
    elbow = arm.matrix_world @ bone[side + "ForeArm"].head_local
    along = joint - elbow
    fixed = [w.get(side + "ForeArm", 0) > 0.999 for w in weights]
    off = [(p - elbow - along * min(1, max(0, (p - elbow).dot(along) / along.length_squared))).length for p in rest]
    strapped = [f and off[i] > 0.06 * height for i, f in enumerate(fixed)]
    if sum(strapped) >= 30 and max(off[i] for i, f in enumerate(strapped) if f) >= 0.2 * height:
        things.append((f"thing strapped to the {side.lower()} forearm ({sum(strapped)} vertices)", None,
                       [t for t in tris if all(strapped[i] for i in t)], clear_of(side)))
        things.append((f"{side.lower()} forearm itself", None,
                       [t for t in tris if all(fixed[i] for i in t) and not all(strapped[i] for i in t)],
                       [t for t in tris if all(arm_side[i] for i in t)]))
for o in meshes:
    if o is not body:
        side = "Left" if "Left" in (o.parent_bone or "") else "Right"
        things.append((f"separate mesh {o.name} on {short(o.parent_bone or '?')}", o,
                       [tuple(p.vertices) for p in o.data.polygons], clear_of(side)))
actions = list(bpy.data.actions)
first = min((a.frame_range[0] for a in actions), default=0)
last = max((a.frame_range[1] for a in actions), default=0)
moments = moments if last > first else 1
found = {name: [] for name, *_ in things}
sunk = []
for k in range(moments):
    share = k / max(1, moments - 1)
    f = first + (last - first) * share
    scene.frame_set(int(f), subframe=f - int(f))
    graph = bpy.context.evaluated_depsgraph_get()
    e = body.evaluated_get(graph)
    m = e.to_mesh()
    pts = [e.matrix_world @ v.co for v in m.vertices]
    e.to_mesh_clear()
    for name, other, mine, against in things:
        if not mine or not against:
            continue
        if other is None:
            own, own_tris = pts, mine
        else:
            oe = other.evaluated_get(graph)
            om = oe.to_mesh()
            own, own_tris = [oe.matrix_world @ v.co for v in om.vertices], mine
            oe.to_mesh_clear()
        pairs = BVHTree.FromPolygons(own, own_tris).overlap(BVHTree.FromPolygons(pts, against))
        if pairs:
            cut = Counter(lead[against[b][0]] for _, b in pairs)
            found[name].append((share, len(pairs), ", ".join(n for n, _ in cut.most_common(3))))
    low = min(range(len(pts)), key=lambda i: pts[i].z)
    if floor - pts[low].z > 0.03 * height:
        sunk.append((share, (floor - pts[low].z) / height, lead[low]))


def spans(shares):
    """0.10 0.12 0.15 0.60 -> '10-15%, 60%' for moments that follow one another."""
    step, out, start, prev = 1 / max(1, moments - 1), [], None, None
    for s in shares:
        if prev is None or s - prev > step * 1.5:
            if start is not None:
                out.append((start, prev))
            start = s
        prev = s
    if start is not None:
        out.append((start, prev))
    return ", ".join(f"{a * 100:.0f}%" if a == b else f"{a * 100:.0f}-{b * 100:.0f}%" for a, b in out)


print(f"HITS examined {moments} moments; the body is {len(tris)} triangles")
for name, other, mine, against in things:
    hits = found[name]
    if not mine:
        continue
    if not hits:
        print(f"HITS clear   {name}: never cuts the body")
        continue
    worst = max(hits, key=lambda h: h[1])
    always = " (these parts touch in the model as it was made)" if moments == 1 else ""
    print(f"HITS CUTS    {name}: cuts the body at {len(hits)} of {moments} moments, {spans([h[0] for h in hits])} of the clip; "
          f"worst at {worst[0] * 100:.0f}% ({worst[1]} triangle pairs) into {worst[2]}{always}")
ground = f"the ground it hovers {hover * 100:.0f}% of its height over" if hover else "the ground it stood on"
if sunk:
    worst = max(sunk, key=lambda s: s[1])
    print(f"HITS SINKS   below {ground} at {spans([s[0] for s in sunk])} of the clip; deepest "
          f"{worst[1] * 100:.0f}% of the height at {worst[0] * 100:.0f}% ({worst[2]})")
else:
    print(f"HITS clear   never more than 3% of the height below {ground}")
