"""PROTOTYPE, throwaway (doodle 2026-12-21). Does a skinned clip tear or stretch its mesh?

    blender -b -P tear_check.py -- <clip.glb> [moments] [report.json]

Loads the exported file the way a viewer would (glTF import, skin evaluated) and at <moments> evenly spread
moments (default 40) measures, against the rest mesh:
- seams: vertices that sit on one point at rest (copies split by a UV or normal seam) must stay on one point;
  the largest gap is printed (a tear opens a slit along the seam);
- stretch: every edge's length against its rest length; the worst ratios, how many edges go past 1.4x or
  below 0.6x, and where the worst one is and which bone moves it most;
- collapse: triangles whose area falls below 25% of their rest area (a joint pinching shut);
- ground: the lowest point of the mesh against the rest mesh's lowest point.
"""
import json
import sys

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
path = argv[0]
moments = int(argv[1]) if len(argv) > 1 else 40
report = argv[2] if len(argv) > 2 else None
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
scene = bpy.context.scene
obj = max((o for o in scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
me = obj.data
n = len(me.vertices)
rest = np.empty(n * 3)
me.vertices.foreach_get("co", rest)
rest = rest.reshape(-1, 3)
M = np.array(obj.matrix_world)
rest = rest @ M[:3, :3].T + M[:3, 3]
key = np.round(rest * 1e6).astype(np.int64)
_, weld = np.unique(key, axis=0, return_inverse=True)
weld = weld.reshape(-1)
E = np.empty(len(me.edges) * 2, int)
me.edges.foreach_get("vertices", E)
E = E.reshape(-1, 2)
me.calc_loop_triangles()
T = np.empty(len(me.loop_triangles) * 3, int)
me.loop_triangles.foreach_get("vertices", T)
T = T.reshape(-1, 3)
rest_len = np.linalg.norm(rest[E[:, 0]] - rest[E[:, 1]], axis=1)
ok_e = rest_len > 1e-6


def area(p):
    return 0.5 * np.linalg.norm(np.cross(p[T[:, 1]] - p[T[:, 0]], p[T[:, 2]] - p[T[:, 0]]), axis=1)


rest_area = area(rest)
ok_t = rest_area > 1e-9
groups = {g.index: g.name for g in obj.vertex_groups}
dominant = np.full(n, -1)
best = np.zeros(n)
for v in me.vertices:
    for g in v.groups:
        if g.weight > best[v.index]:
            best[v.index], dominant[v.index] = g.weight, g.group
actions = list(bpy.data.actions)
first = min((a.frame_range[0] for a in actions), default=0)
last = max((a.frame_range[1] for a in actions), default=0)
graph = bpy.context.evaluated_depsgraph_get()
rest_low = rest[:, 2].min()                       # Blender z is up
worst = dict(seam=0.0, stretch=1.0, shrink=1.0, over=0, under=0, collapsed=0, low=0.0)
where = {}
per = []
for k in range(moments):
    s = k / max(moments - 1, 1)
    f = first + (last - first) * s
    scene.frame_set(int(f), subframe=f - int(f))
    graph = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(graph)
    m = ev.to_mesh()
    p = np.empty(n * 3)
    m.vertices.foreach_get("co", p)
    ev.to_mesh_clear()
    p = p.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    centre = np.zeros((weld.max() + 1, 3))
    centre[weld] = p                                  # any member; the gap to it is the seam's opening
    seam = float(np.linalg.norm(p - centre[weld], axis=1).max())
    plen = np.linalg.norm(p[E[:, 0]] - p[E[:, 1]], axis=1)[ok_e]
    ratio = plen / rest_len[ok_e]
    grow = plen - rest_len[ok_e]
    worst["grow"] = max(worst.get("grow", 0.0), float(grow.max()))
    worst["shrink_mm"] = max(worst.get("shrink_mm", 0.0), float(-grow.min()))
    over = ratio > 1.4
    worst["over_len"] = max(worst.get("over_len", 0.0), float(rest_len[ok_e][over].max()) if over.any() else 0.0)
    a = area(p)[ok_t] / rest_area[ok_t]
    low = float(p[:, 2].min() - rest_low)
    i_max = int(np.argmax(ratio))
    e = E[ok_e][i_max]
    per.append(dict(share=round(s, 3), seam=seam, stretch=float(ratio.max()), shrink=float(ratio.min()),
                    over=int((ratio > 1.4).sum()), under=int((ratio < 0.6).sum()), collapsed=int((a < 0.25).sum()),
                    low=low))
    bad = np.flatnonzero((ratio > 1.4) | (ratio < 0.6))
    per[-1]["bones"] = {}
    for b in dominant[E[ok_e][bad, 0]]:
        nm_ = groups.get(int(b), "?")
        per[-1]["bones"][nm_] = per[-1]["bones"].get(nm_, 0) + 1
    if ratio.max() > worst["stretch"]:
        where["stretch"] = dict(share=round(s, 3), at=np.round(rest[e[0]] @ np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]]).T, 3).tolist(),
                                bone=groups.get(int(dominant[e[0]]), "?"))
    worst["seam"] = max(worst["seam"], seam)
    worst["stretch"] = max(worst["stretch"], float(ratio.max()))
    worst["shrink"] = min(worst["shrink"], float(ratio.min()))
    worst["over"] = max(worst["over"], int((ratio > 1.4).sum()))
    worst["under"] = max(worst["under"], int((ratio < 0.6).sum()))
    worst["collapsed"] = max(worst["collapsed"], int((a < 0.25).sum()))
    worst["low"] = min(worst["low"], low)
name = path.split("/")[-1]
print(f"  stretched edges: longest grows by {worst['grow'] * 1000:.1f} mm, shortest shrinks by {worst['shrink_mm'] * 1000:.1f} mm; "
      f"the longest edge past 1.4x is {worst['over_len'] * 1000:.1f} mm at rest (median edge {np.median(rest_len) * 1000:.1f} mm)")
print(f"TEAR {name}: seam gap {worst['seam'] * 1000:.3f} mm, stretch max x{worst['stretch']:.2f} "
      f"(edges >1.4x: {worst['over']}), shrink min x{worst['shrink']:.2f} (edges <0.6x: {worst['under']}), "
      f"collapsed triangles {worst['collapsed']}, lowest {worst['low'] * 1000:+.1f} mm vs rest, "
      f"of {len(rest_len)} edges; worst stretch {where.get('stretch')}")
tally = {}
for m_ in per:
    for b, c in m_["bones"].items():
        tally[b] = max(tally.get(b, 0), c)
print("  edges past 1.4x or under 0.6x, most at one moment, by the bone that moves them most:",
      dict(sorted(tally.items(), key=lambda kv: -kv[1])[:10]))
print("  lowest by moment (mm):", [round(m_["low"] * 1000) for m_ in per][::4])
if report:
    json.dump(dict(file=name, worst=worst, where=where, moments=per), open(report, "w"), indent=1)
