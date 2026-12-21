"""PROTOTYPE. blender -b -P outline_render.py -- <glb> <out dir> <shares json>: silhouettes from the front, one fixed
orthographic camera for every clip (centre x 0, y 1.0, 3.0 units across), so clips and rigs compare in one frame."""
import json, math, sys
import bpy
from mathutils import Vector
glb, out, shares = sys.argv[sys.argv.index("--") + 1:][:3]
shares = json.loads(shares)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
sc = bpy.context.scene
for o in sc.objects:
    if o.type == "MESH" and (len(o.data.vertices) <= 8 or o.name.startswith("Icosphere")):
        o.hide_render = True
acts = list(bpy.data.actions)
f0 = min((a.frame_range[0] for a in acts), default=0)
f1 = max((a.frame_range[1] for a in acts), default=0)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 3.0
d = Vector((0, -1, 0.12)).normalized()                 # the front, slightly from above, as clip_sheet's "front"
target = Vector((0, 0.37, 1.0))                        # Blender axes: the body's centre line at hip height
cam.location = target + d * 10
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
sc.render.engine = "BLENDER_WORKBENCH"
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = 600
for i, s in enumerate(shares):
    f = f0 + (f1 - f0) * s
    sc.frame_set(int(f), subframe=f - int(f))
    sc.render.filepath = f"{out}/m_{i:02d}.png"
    bpy.ops.render.render(write_still=True)
print("OUTLINES", len(shares))
