"""Blender side of clip_sheet.py: stills of one .glb from several directions at several moments.

    blender -b -P blender_frames.py -- <file.glb> <out dir> '{"views": [[0, 0.12], [-90, 0.12]], "shares": [0, 0.5, 1], "size": 320}'

A share is a position in the clip from 0 (start) to 1 (end). A view is [yaw, lift]: yaw 0 looks at the
model's front, -90 at its right side, 90 at its left, 180 at its back; lift is how far above level the
camera stands (0.12 slightly above, 8 from straight overhead). Writes y<view index>_<share index>.png.
The camera is fixed over the whole clip, so the figure's movement shows.
"""
import json
import math
import sys

import bpy
from mathutils import Vector

glb, out, job = sys.argv[sys.argv.index("--") + 1:][:3]
job = json.loads(job)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
scene = bpy.context.scene
if job.get("skin"):
    picture = bpy.data.images.load(job["skin"])
    for m in bpy.data.materials:
        if m.use_nodes:
            for node in m.node_tree.nodes:
                if node.type == "TEX_IMAGE":
                    node.image = picture
for o in scene.objects:                       # the importer's bone shapes are not part of the model
    if o.type == "MESH" and (len(o.data.vertices) <= 8 or o.name.startswith("Icosphere")):
        o.hide_render = True
actions = list(bpy.data.actions)
first = min((a.frame_range[0] for a in actions), default=0)
last = max((a.frame_range[1] for a in actions), default=0)
frames = [first + (last - first) * s for s in job["shares"]]


def go(frame):
    scene.frame_set(int(frame), subframe=frame - int(frame))


def points():
    found = []
    graph = bpy.context.evaluated_depsgraph_get()
    for o in scene.objects:
        if o.type == "MESH" and not o.hide_render:
            e = o.evaluated_get(graph)
            mesh = e.to_mesh()
            step = max(1, len(mesh.vertices) // 1500)
            found += [e.matrix_world @ v.co for v in list(mesh.vertices)[::step]]
            e.to_mesh_clear()
    return found


seen = []
for f in frames:
    go(f)
    seen += points()
low = Vector([min(p[i] for p in seen) for i in range(3)])
high = Vector([max(p[i] for p in seen) for i in range(3)])
centre, reach = (low + high) / 2, (high - low).length / 2
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
scene.collection.objects.link(camera)
scene.camera = camera
camera.data.type = "ORTHO"
camera.data.clip_end = reach * 20
scene.render.engine = "BLENDER_WORKBENCH"
shading = scene.display.shading
shading.light, shading.color_type, shading.show_shadows = job.get("light", "STUDIO"), "TEXTURE", False
shading.show_backface_culling = any(m.use_backface_culling for m in bpy.data.materials)     # as the viewer draws it
scene.render.resolution_x = scene.render.resolution_y = job.get("size", 320)
scene.world = bpy.data.worlds.new("world")
scene.world.color = (0.35, 0.35, 0.42)
for yi, (yaw, lift) in enumerate(job["views"]):
    y = math.radians(yaw)
    direction = Vector((math.sin(y), -math.cos(y), lift)).normalized()
    turn = (-direction).to_track_quat("-Z", "Y")
    # Frame what this camera sees over the whole clip, not the clip's largest extent in any
    # direction: a sword swung out sideways no longer shrinks the figure in the side views.
    right, up = turn @ Vector((1, 0, 0)), turn @ Vector((0, 1, 0))
    across, along = [p.dot(right) for p in seen], [p.dot(up) for p in seen]
    camera.data.ortho_scale = max(max(across) - min(across), max(along) - min(along)) * 1.06
    middle = right * ((max(across) + min(across)) / 2) + up * ((max(along) + min(along)) / 2)
    camera.location = middle + direction * (direction.dot(centre) + reach * 4)
    camera.rotation_euler = turn.to_euler()
    for si, f in enumerate(frames):
        go(f)
        scene.render.filepath = f"{out}/y{yi}_{si:02d}.png"
        bpy.ops.render.render(write_still=True)
print("RENDERED", len(job["views"]), "directions x", len(frames), "moments; clip frames", first, "to", last)
