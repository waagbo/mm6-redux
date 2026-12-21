"""PROTOTYPE. Do the feet slide in the viewer, and what sinks? blender -b -P foot_slide.py -- <clip.glb> <ground speed>

ground speed: model units per second of the clip's own time that the viewer carries the creature forward.
Per foot, the ball joint (head of ToeBase) is "planted" while it is within 1 cm of its lowest height in the clip;
while planted it should move backward at the ground speed. Prints the planted share, the ball's mean backward speed
while planted and the slide (mean |speed - ground speed|), and the lowest point of the whole mesh per tenth of the
clip with the bone that leads it."""
import sys
import bpy
import numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
path, v = a[0], float(a[1])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
sc = bpy.context.scene
arm = next(o for o in sc.objects if o.type == "ARMATURE")
obj = max((o for o in sc.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
gn = {g.index: g.name.split(":")[-1] for g in obj.vertex_groups}
lead = []
for vx in obj.data.vertices:
    w = {gn[g.group]: g.weight for g in vx.groups}
    lead.append(max(w, key=w.get) if w else "")
pb = {b.name.split(":")[-1]: b for b in arm.pose.bones}
act = bpy.data.actions[0]
f0, f1 = act.frame_range
fps = sc.render.fps / sc.render.fps_base
N = 150
times = np.linspace(f0, f1, N)
ball = {s: [] for s in ("Left", "Right")}
lows = []
for f in times:
    sc.frame_set(int(f), subframe=f - int(f))
    for s in ball:
        h = arm.matrix_world @ pb[f"{s}ToeBase"].head
        ball[s].append((h[2], -h[1]))
    dg = bpy.context.evaluated_depsgraph_get()
    e = obj.evaluated_get(dg)
    m = e.to_mesh()
    P = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get("co", P)
    e.to_mesh_clear()
    P = P.reshape(-1, 3) @ np.array(obj.matrix_world)[:3, :3].T + np.array(obj.matrix_world)[:3, 3]
    i = int(np.argmin(P[:, 2]))
    lows.append((P[i, 2], lead[i]))
dt = (times[1] - times[0]) / fps
for s in ball:
    b = np.array(ball[s])
    vel = np.gradient(b[:, 1], dt)
    down = b[:, 0] < b[:, 0].min() + 0.01
    slide = np.abs(-vel[down] - v)
    print(f"FEET {s}: planted {down.mean():.0%} of the clip, ball's backward speed then {(-vel[down]).mean():.2f} "
          f"(ground {v:.2f}): slide {slide.mean():.2f} = {slide.mean() / v:.0%} of the ground speed")
low = np.array([l for l, _ in lows])
print(f"FEET lowest point {low.min() * 100:+.1f} cm ({lows[int(low.argmin())][1]} at {int(low.argmin()) / (N - 1):.0%}); "
      f"per tenth: " + " ".join(f"{low[k * (N - 1) // 10] * 100:+.1f}" for k in range(11)))
