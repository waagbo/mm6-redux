"""Rig a creature by hand: a Blender skeleton placed joint by joint, and its clips keyed from the sprite's frames.

    blender -b -P tools/hand_rig/build.py -- cannibal_female [clip ...] [--model X.glb] [--out DIR]

Reads assets/models/<name>.glb and tools/hand_rig/<name>.py, and writes <name>_rigged.glb and one
<name>_<clip>.glb per clip to assets/models (or --out), in the layout every creature has. It takes a few
seconds and no credits, so change a number in the creature's file and run it again. How it works:

- The model's vertices that lie on one point (split there by the texture's seams) are welded for the weighting,
  and every copy gets the welded vertex's weights: no seam can open.
- The weights are Blender's bone heat. The creature's file then puts right what heat cannot know: what is
  rigid, which arm carries what, a loincloth. The texture's colour at each vertex helps it tell parts apart.
- Where the generator fused two things that only touch (a loincloth and a thigh), the file parts them: the few
  triangles that join them are taken out of the rigged mesh.
- Every clip is a function of the share of the clip that has passed, posed with posing.py and keyed at 80
  frames a second, so that the sprites' lengths (0.625 s, 0.75 s) are whole frames.
- A body never goes below the ground it stood on. A clip in the file's SETTLE is also let down onto it.

The creature's file gives JOINTS, EXTRA_BONES, skin(Skin), CLIPS {name: (seconds, function(pose, share))} and
SETTLE. cannibal_female.py is the example to start from; references/hand-rig.md in the sprite-to-3d skill is
the way to make one.
"""
import importlib
import sys
import time
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from posing import Pose, Skeleton, smooth

FPS = 80
AXES = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)      # glTF axes -> Blender's, for column vectors
AXES4 = np.eye(4)
AXES4[:3, :3] = AXES


class Skin:
    """The welded skin the creature's file works on: at (places), colour (0-255), saturation, and the weights
    as shares per bone."""

    def __init__(self, at, edges, colour, skeleton):
        self.at, self.edges, self.colour, self.skeleton = at, edges, colour, skeleton
        self.saturation = (colour.max(1) - colour.min(1)) / np.maximum(colour.max(1), 1)
        self.column = {n: i for i, n in enumerate(skeleton.names)}
        self.weights = np.zeros((len(at), len(skeleton.names)))
        self.parted = []

    def give(self, where, bone, share=1.0):
        """Give `share` (a number or one per vertex) of those vertices to one bone; the rest keeps its mix."""
        share = np.broadcast_to(np.asarray(share, float), (len(self.at),))[where][:, None]
        self.weights[where] *= 1 - share
        self.weights[where, self.column[bone]] += share[:, 0]

    def take(self, where, *bones):
        """Take those bones out of those vertices' mix; a vertex left with nothing gets the first one's parent."""
        for b in bones:
            self.weights[where, self.column[b]] = 0
        none = where & (self.weights.sum(1) < 1e-6)
        self.weights[none, self.column[self.skeleton.parent[bones[0]]]] = 1
        self.even()

    def even(self):
        self.weights /= np.maximum(self.weights.sum(1, keepdims=True), 1e-9)

    def part(self, a, b):
        """Cut a from b where the generator fused two things that only touch: the triangles that join them go."""
        self.parted.append((a, b))

    def soften(self, where, passes):
        """Blend those vertices' mixes with their neighbours', so that a border between two bones becomes a bend
        and not a rip."""
        near = np.concatenate([self.edges, self.edges[:, ::-1]])
        near = near[where[near[:, 0]]]
        for a, b in self.parted:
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
        a, b = self.skeleton.joints[a], self.skeleton.joints[b]
        t = np.clip((self.at - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
        return np.linalg.norm(self.at - (a + t[:, None] * (b - a)), axis=1)


def options():
    args = sys.argv[sys.argv.index("--") + 1:]
    given = {"--model": None, "--out": "assets/models"}
    plain = []
    while args:
        a = args.pop(0)
        if a in given:
            given[a] = args.pop(0)
        else:
            plain.append(a)
    name = plain[0]
    return name, plain[1:], Path(given["--model"] or f"assets/models/{name}.glb"), Path(given["--out"])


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


def colours(mesh, weld):
    """The texture's mean colour around each welded vertex, from inside its triangles."""
    image = next(i for i in bpy.data.images if i.size[0])
    w, h = image.size
    pixels = np.empty(w * h * image.channels, np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(h, w, -1)[:, :, :3]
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
        ends = [(skin.skeleton.head[n], skin.skeleton.tail[n]) for n in skin.skeleton.names]
        t = [np.clip((skin.at[cold] - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1) for a, b in ends]
        d = np.stack([np.linalg.norm(skin.at[cold] - (a + s[:, None] * (b - a)), axis=1) for (a, b), s in zip(ends, t)], 1)
        skin.weights[np.flatnonzero(cold), d.argmin(1)] = 1
    skin.even()
    print(f"RIG   bone heat on {len(skin.at)} vertices, {int(cold.sum())} it left out went to their nearest bone")


def bind(obj, arm, skin, weld):
    w = skin.weights
    w[w < 0.01] = 0
    order = np.argsort(-w, axis=1)
    w[np.arange(len(w))[:, None], order[:, 4:]] = 0
    skin.even()
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    for j, n in enumerate(skin.skeleton.names):
        group = obj.vertex_groups.new(name=n)
        share = w[weld, j]
        for i in np.flatnonzero(share > 0):
            group.add([int(i)], float(share[i]), "REPLACE")
        arm.data.bones[n].use_deform = True


def cut(obj, skin, weld):
    """Take out the triangles that join what the creature's file parts."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    gone = []
    for a, b in skin.parted:
        gone += [f for f in bm.faces if any(a[weld[v.index]] for v in f.verts) and any(b[weld[v.index]] for v in f.verts)]
    bmesh.ops.delete(bm, geom=list(set(gone)), context="FACES_ONLY")
    bm.to_mesh(obj.data)
    bm.free()
    print(f"RIG   {len(set(gone))} triangles cut")


class Clips:
    def __init__(self, obj, arm, sk, skin, weld):
        self.obj, self.arm, self.sk = obj, arm, sk
        self.rest = {b.name: np.array(b.bone.matrix_local) for b in arm.pose.bones}
        self.back = {n: np.linalg.inv(m) for n, m in self.rest.items()}
        self.at = np.concatenate([skin.at, np.ones((len(skin.at), 1))], 1)
        self.weights = skin.weights
        for b in arm.pose.bones:
            b.rotation_mode = "QUATERNION"

    def lowest(self, pose):
        """The lowest point of the posed skin."""
        rows = np.stack([pose.world(n)[1] for n in self.sk.names])
        return float((self.weights * (self.at @ rows.T)).sum(1).min())

    def key(self, name, seconds, pose_at, settle):
        self.arm.animation_data_create()
        self.arm.animation_data.action = None
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
        frames = round(seconds * FPS)
        before = {}
        for f in range(frames + 1):
            u = f / frames
            pose = Pose(self.sk)
            pose_at(pose, u)
            low = self.lowest(pose)
            lift = max(0.0, -low) + min(0.0, -low) * (settle(u) if settle else 0.0)
            pose.local["Hips"][1, 3] += lift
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


def main():
    started = time.time()
    name, wanted, model, out = options()
    creature = importlib.import_module(name)
    extra = {b[0] for b in creature.EXTRA_BONES}
    obj = bare_model(model)
    sk = Skeleton(creature.JOINTS, creature.EXTRA_BONES)
    at, weld, edges = welded(obj.data)
    skin = Skin(at, edges, colours(obj.data, weld), sk)
    arm = armature(sk, extra)
    bone_heat(obj, arm, skin)
    creature.skin(skin)
    bind(obj, arm, skin, weld)
    if skin.parted:
        cut(obj, skin, weld)
    clips = Clips(obj, arm, sk, skin, weld)
    bpy.context.scene.render.fps = FPS
    out.mkdir(parents=True, exist_ok=True)
    export(out / f"{name}_rigged.glb", obj, arm, False)
    for clip in wanted or creature.CLIPS:
        seconds, pose_at = creature.CLIPS[clip]
        clips.key(clip, seconds, pose_at, creature.SETTLE.get(clip))
        export(out / f"{name}_{clip}.glb", obj, arm, True)
        clips.clear()
        print(f"RIG   {clip}: {seconds:.4g} s")
    print(f"RIG   {name} written to {out} in {time.time() - started:.1f} s")


main()
