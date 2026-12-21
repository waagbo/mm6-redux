"""Look closely at a model or a clip while rigging it by hand: one picture per shot, side by side.

    blender -b -P tools/hand_rig/look.py -- X.glb out.png [--tile 560] [--width 0.8] [--grid 0.05] <shot> ...

A shot is share,azimuth,x,y,z: the share of the clip (0 for a model that stands), the side it is seen from (0 the
front, 90 its left, 180 the back, -90 its right) and the point in the middle, in the model's own units (y up, z
its front). --width is how much of the model a picture spans. --grid draws lines that far apart, every tenth one
strong, and levels the camera: joints are read off such pictures. Without it the camera looks slightly down.

    # the arms from the front with a 5 cm grid; then the hips at two moments of the run
    ... -- assets/models/cannibal_female_rigged.glb arms.png --width 1 --grid 0.05 0,0,-0.045,1.3,0
    ... -- assets/models/cannibal_female_running.glb hips.png 0.26,0,-0.05,0.85,0.1 0.77,-60,-0.05,0.85,0.1
"""
import argparse
import math
import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector


def scene(path, width, tile):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = tile
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("World")
    sc.world.use_nodes = True
    sky = sc.world.node_tree.nodes["Background"].inputs
    sky[0].default_value, sky[1].default_value = (0.35, 0.36, 0.4, 1), 1.6
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", width
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 4
    for o in (cam, sun):
        sc.collection.objects.link(o)
    sc.camera = cam
    return sc, cam, sun


def lines(picture, middle, width, step):
    """Draw the grid: middle is (across, up) of the picture's middle in the model's units."""
    tile = len(picture)
    for axis, at in enumerate(middle):
        for k in range(math.ceil((at - width / 2) / step), math.floor((at + width / 2) / step) + 1):
            p = min(tile - 1, int((k * step - at + width / 2) / width * tile))
            strong = 0.75 if k % 10 == 0 else 0.25
            row = (slice(None), p) if axis == 0 else (p, slice(None))
            picture[row] = picture[row] * (1 - strong) + np.array([1, 1, 0, 1]) * strong


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("glb")
    ap.add_argument("out")
    ap.add_argument("shots", nargs="+")
    ap.add_argument("--tile", type=int, default=560)
    ap.add_argument("--width", type=float, default=0.8)
    ap.add_argument("--grid", type=float)
    argv = sys.argv[sys.argv.index("--") + 1:]
    a, rest = ap.parse_known_args(argv)
    a.shots += rest                                             # a shot whose share is written -0
    sc, cam, sun = scene(a.glb, a.width, a.tile)
    end = max((x.frame_range[1] for x in bpy.data.actions), default=0)
    pictures = []
    with tempfile.TemporaryDirectory() as folder:
        for i, shot in enumerate(a.shots):
            share, azimuth, x, y, z = map(float, shot.split(","))
            sc.frame_set(int(share * end), subframe=share * end % 1)
            t = math.radians(azimuth)
            away = Vector((math.sin(t), -math.cos(t), 0 if a.grid else 0.12)).normalized()
            cam.location = Vector((x, -z, y)) + away * 5
            cam.rotation_euler = (-away).to_track_quat("-Z", "Y").to_euler()
            sun.rotation_euler = (-(away + Vector((0.3, 0, 0.5)))).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = str(Path(folder) / f"{i}.png")
            bpy.ops.render.render(write_still=True)
            image = bpy.data.images.load(sc.render.filepath)
            pixels = np.empty(a.tile * a.tile * 4, np.float32)
            image.pixels.foreach_get(pixels)
            pictures.append(pixels.reshape(a.tile, a.tile, 4))
            if a.grid:
                across = x * math.cos(t) - z * math.sin(t)      # towards the picture's right: x from the front, -z from its left
                lines(pictures[-1], (across, y), a.width, a.grid)
                print(f"LOOK  {shot}: across {across - a.width / 2:+.3f} to {across + a.width / 2:+.3f}, "
                      f"up {y - a.width / 2:+.3f} to {y + a.width / 2:+.3f}")
    columns = min(4, len(pictures))
    rows = -(-len(pictures) // columns)
    sheet = np.ones((rows * a.tile, columns * a.tile, 4), np.float32)
    for i, p in enumerate(pictures):
        r, c = rows - 1 - i // columns, i % columns             # Blender's pictures start at the bottom
        sheet[r * a.tile:(r + 1) * a.tile, c * a.tile:(c + 1) * a.tile] = p
    out = bpy.data.images.new("sheet", columns * a.tile, rows * a.tile, alpha=True)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw, out.file_format = str(Path(a.out).resolve()), "PNG"
    out.save()
    print(f"LOOK  {len(pictures)} pictures in {a.out}")


main()
