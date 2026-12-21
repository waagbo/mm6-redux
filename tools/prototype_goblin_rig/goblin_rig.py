"""PROTOTYPE, throwaway (experiment 2026-12-21). A hand-built Blender armature with hand-keyed clips for the HD
Goblin, to compare with the rig and clips the rigging service made for the same mesh.

    blender -b -P goblin_rig.py -- <goblin_rigged.glb> <joints.json> <out dir> [clip ...]

Writes <out>/goblin_rigged.glb and <out>/goblin_<clip>.glb (walking running attack flinch fidget death), the
viewer's layout, with the same bone names as the service's rig (minus its "mixamorig:" prefix), so the skill's
checks (clip_hits, clip_sheet, keep_ground) read them unchanged. How it works:
- the service's mesh is taken bare (its skeleton and weights thrown away), so both rigs move the same triangles;
- joints are placed from joints.json: heights read by eye from orthographic renders, centres from mesh slices;
- weights come from Blender's bone heat on the welded mesh (UV-seam copies made one vertex, so no seam opens);
  the sword (everything that falls off when a ball round the grip is cut away) and the fist go wholly to RightHand;
- clips are posed frame by frame from formulas in the rest frame (glTF axes: x the goblin's left, y up, z its
  front): turns about joints, two-bone IK for planted feet and for the sword hand, the blade aimed by the wrist.
"""
import json
import math
import os
import sys
import time
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix
from mathutils.kdtree import KDTree

T0 = time.time()
argv = sys.argv[sys.argv.index("--") + 1:]
SRC, JOINTS, OUT = argv[:3]
ONLY = argv[3:] or ["walking", "running", "attack", "flinch", "fidget", "death"]
FPS = 80                # the sprite lengths (0.625 s, 0.75 s) are whole frames
C3 = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)      # glTF axes -> Blender axes (column vectors)
C4 = np.eye(4)
C4[:3, :3] = C3
X, Y, Z = np.eye(3)
I4 = np.eye(4)


# ------------------------------------------------------------------ small maths, glTF axes
def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot(axis, deg):
    x, y, z = unit(axis)
    t = math.radians(deg)
    c, s = math.cos(t), math.sin(t)
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                     [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


def rxyz(ax=0.0, ay=0.0, az=0.0):
    """Turns about x (bow: + tips the top backward... see below), then y, then z, in degrees, rest axes."""
    return rot(Z, az) @ rot(Y, ay) @ rot(X, ax)


def between(a, b):
    """The smallest turn that takes direction a to direction b."""
    a, b = unit(a), unit(b)
    v = np.cross(a, b)
    s, c = np.linalg.norm(v), float(np.dot(a, b))
    if s < 1e-9:
        if c > 0:
            return np.eye(3)
        p = unit(np.cross(a, X if abs(a[0]) < 0.9 else Y))
        return rot(p, 180)
    return rot(v, math.degrees(math.atan2(s, c)))


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3 - 2 * x)


def ease(u, a, b):
    return float(smooth((u - a) / (b - a))) if b > a else float(u >= a)


def keys(u, pts):
    """Smooth interpolation through (share, value) points; values may be numbers or arrays."""
    pts = sorted(pts, key=lambda p: p[0])
    if u <= pts[0][0]:
        return np.asarray(pts[0][1], float)
    for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
        if u <= u1:
            w = ease(u, u0, u1)
            return (1 - w) * np.asarray(v0, float) + w * np.asarray(v1, float)
    return np.asarray(pts[-1][1], float)


def M4(R=None, t=None, pivot=None):
    """T(t) T(pivot) R T(-pivot)."""
    m = np.eye(4)
    if R is not None:
        m[:3, :3] = R
    if pivot is not None:
        p = np.asarray(pivot, float)
        m[:3, 3] = p - m[:3, :3] @ p
    if t is not None:
        m[:3, 3] += np.asarray(t, float)
    return m


def apply(m, p):
    return m[:3, :3] @ np.asarray(p, float) + m[:3, 3]


# ------------------------------------------------------------------ the mesh, bare and welded
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
mesh_obj = max((o for o in bpy.context.scene.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
mw = mesh_obj.matrix_world.copy()
mesh_obj.parent = None
mesh_obj.matrix_world = mw
for o in list(bpy.context.scene.objects):
    if o is not mesh_obj:
        bpy.data.objects.remove(o)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
mesh_obj.modifiers.clear()
mesh_obj.vertex_groups.clear()
if mesh_obj.data.shape_keys:
    mesh_obj.shape_key_clear()
for o in bpy.context.scene.objects:
    o.select_set(o == mesh_obj)
bpy.context.view_layer.objects.active = mesh_obj
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = mesh_obj.data
nv = len(me.vertices)
P = np.empty(nv * 3)
me.vertices.foreach_get("co", P)
P = P.reshape(-1, 3) @ C3                       # Blender -> glTF axes
key = np.round(P * 1e5).astype(np.int64)
_, weld = np.unique(key, axis=0, return_inverse=True)
weld = weld.reshape(-1)
nm = weld.max() + 1
Q = np.zeros((nm, 3))
np.add.at(Q, weld, P)
Q /= np.bincount(weld, minlength=nm)[:, None]
E = np.empty(len(me.edges) * 2, int)
me.edges.foreach_get("vertices", E)
E = weld[E.reshape(-1, 2)]
E = np.unique(np.sort(E[E[:, 0] != E[:, 1]], 1), axis=0)
GROUND = float(Q[:, 1].min())
print(f"mesh {nv} vertices, {nm} welded, ground {GROUND:.3f}")


def components(mask):
    par = np.arange(nm)

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    for a, b in E:
        if mask[a] and mask[b]:
            ra, rb = find(a), find(b)
            if ra != rb:
                par[ra] = rb
    return np.array([find(i) if mask[i] else -1 for i in range(nm)])


# ------------------------------------------------------------------ the skeleton
J = {k: np.array(v, float) for k, v in json.load(open(JOINTS)).items()}
BONES = [  # name, head joint, tail joint, parent
    ("Hips", "Hips", "Spine", None),
    ("Spine", "Spine", "Spine1", "Hips"),
    ("Spine1", "Spine1", "Spine2", "Spine"),
    ("Spine2", "Spine2", "Neck", "Spine1"),
    ("Neck", "Neck", "Head", "Spine2"),
    ("Head", "Head", "HeadTop", "Neck"),
]
for s in ("Left", "Right"):
    BONES += [(f"{s}Shoulder", f"{s}Shoulder", f"{s}Arm", "Spine2"),
              (f"{s}Arm", f"{s}Arm", f"{s}ForeArm", f"{s}Shoulder"),
              (f"{s}ForeArm", f"{s}ForeArm", f"{s}Hand", f"{s}Arm"),
              (f"{s}Hand", f"{s}Hand", f"{s}HandEnd", f"{s}ForeArm"),
              (f"{s}UpLeg", f"{s}UpLeg", f"{s}Leg", "Hips"),
              (f"{s}Leg", f"{s}Leg", f"{s}Foot", f"{s}UpLeg"),
              (f"{s}Foot", f"{s}Foot", f"{s}ToeBase", f"{s}Leg"),
              (f"{s}ToeBase", f"{s}ToeBase", f"{s}ToeEnd", f"{s}Foot")]
LEAVES = [("HeadTop_End", "HeadTop", "Head")]
for s in ("Left", "Right"):
    LEAVES += [(f"{s}HandMiddle4", f"{s}HandEnd", f"{s}Hand"), (f"{s}Toe_End", f"{s}ToeEnd", f"{s}ToeBase")]
PARENT = {b[0]: b[3] for b in BONES}
HEAD = {b[0]: J[b[1]] for b in BONES}
TAIL = {b[0]: J[b[2]] for b in BONES}
ORDER = [b[0] for b in BONES]

arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
for o in bpy.context.scene.objects:
    o.select_set(o == arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for n, h, t, p in BONES:
    eb = arm_data.edit_bones.new(n)
    eb.head = (C3 @ J[h]).tolist()
    eb.tail = (C3 @ J[t]).tolist()
    if p:
        eb.parent = arm_data.edit_bones[p]
        eb.use_connect = False
for n, j, p in LEAVES:                          # a short tip past each end, not deforming
    eb = arm_data.edit_bones.new(n)
    eb.head = arm_data.edit_bones[p].tail.copy()
    eb.tail = eb.head + (arm_data.edit_bones[p].tail - arm_data.edit_bones[p].head) * 0.3
    eb.parent = arm_data.edit_bones[p]
    eb.use_deform = False
bpy.ops.object.mode_set(mode="OBJECT")

# ------------------------------------------------------------------ weights: bone heat on the welded mesh
Path(OUT).mkdir(parents=True, exist_ok=True)
cache = Path(OUT) / "weights_cache.npz"
t_w = time.time()
if cache.exists() and os.environ.get("REWEIGHT") is None:
    W = np.load(cache)["W"]
    heat_note = "cached"
else:
    weld_me = me.copy()
    weld_obj = bpy.data.objects.new("welded", weld_me)
    bpy.context.scene.collection.objects.link(weld_obj)
    bm = bmesh.new()
    bm.from_mesh(weld_me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-5)
    bm.to_mesh(weld_me)
    bm.free()
    for o in bpy.context.scene.objects:
        o.select_set(o in (weld_obj, arm))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    nw = len(weld_me.vertices)
    Pw = np.empty(nw * 3)
    weld_me.vertices.foreach_get("co", Pw)
    Pw = Pw.reshape(-1, 3) @ C3
    kd = KDTree(nw)
    for i, p in enumerate(Pw):
        kd.insert(p.tolist(), i)
    kd.balance()
    gname = {g.index: g.name for g in weld_obj.vertex_groups}
    col = {n: i for i, n in enumerate(ORDER)}
    Ww = np.zeros((nw, len(ORDER)))
    for v in weld_me.vertices:
        for g in v.groups:
            if gname[g.group] in col:
                Ww[v.index, col[gname[g.group]]] = g.weight
    W = np.zeros((nm, len(ORDER)))
    for i, q in enumerate(Q):
        _, j, d = kd.find(q.tolist())
        W[i] = Ww[j]
    bpy.data.objects.remove(weld_obj)
    heat_note = f"bone heat {time.time() - t_w:.1f} s, {int((Ww.sum(1) == 0).sum())} of {nw} welded vertices left unweighted"
    np.savez(cache, W=W)
print("WEIGHTS", heat_note)
col = {n: i for i, n in enumerate(ORDER)}


def seg_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - (a[None] + t[:, None] * ab[None]), axis=1)


empty = W.sum(1) < 1e-6                         # bone heat found no bone: nearest bone instead
if empty.any():
    d = np.stack([seg_dist(Q[empty], HEAD[n], TAIL[n]) for n in ORDER], 1)
    W[np.flatnonzero(empty), d.argmin(1)] = 1.0
print(f"WEIGHTS {int(empty.sum())} vertices given to their nearest bone")

# the sword and the fist go wholly to the right hand
GRIP = J["RightHandEnd"]
fist = np.linalg.norm(Q - GRIP, axis=1) < 0.06
r = components(~fist)
ids, cnt = np.unique(r[r >= 0], return_counts=True)
sword = (r >= 0) & (r != ids[np.argmax(cnt)])
rigid = sword | fist
W[rigid] = 0
W[rigid, col["RightHand"]] = 1
SWORD_TIP = Q[sword][np.argmax(np.linalg.norm(Q[sword] - GRIP, axis=1))]
BLADE = unit(SWORD_TIP - GRIP)
print(f"SWORD {int(sword.sum())} welded vertices, fist {int(fist.sum())}, tip {np.round(SWORD_TIP, 3)}")
# fingers of the free hand: wholly the hand past the wrist (bone heat lets the hip pull at the claws)
for s in ("Left",):
    h, e = HEAD[f"{s}Hand"], TAIL[f"{s}Hand"]
    near = seg_dist(Q, h, e + (e - h) * 0.2) < 0.07
    past = ((Q - h) @ unit(e - h)) > 0.02
    m = near & past
    W[m] = 0
    W[m, col[f"{s}Hand"]] = 1
W[W < 0.01] = 0
order = np.argsort(-W, axis=1)
W[np.arange(nm)[:, None], order[:, 4:]] = 0
W /= W.sum(1, keepdims=True)

mesh_obj.parent = arm
mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
mod.object = arm
for j, n in enumerate(ORDER):
    vg = mesh_obj.vertex_groups.new(name=n)
    ws = W[weld, j]
    for i in np.flatnonzero(ws > 0):
        vg.add([int(i)], float(ws[i]), "REPLACE")
REST = {pb.name: np.array(pb.bone.matrix_local) for pb in arm.pose.bones}
for n, j, p in LEAVES:
    PARENT[n] = p
for pb in arm.pose.bones:
    pb.rotation_mode = "QUATERNION"
print(f"RIG built in {time.time() - T0:.1f} s")


# ------------------------------------------------------------------ posing, in the rest frame
class Pose:
    """local[n]: the bone's turn about its own rest joint, in its parent's frame; world = parent's world @ local."""

    def __init__(self):
        self.local = {}

    def W(self, n):
        m = np.eye(4)
        while n:
            m = self.local.get(n, I4) @ m
            n = PARENT[n]
        return m

    def turn(self, n, R):
        self.local[n] = self.local.get(n, I4) @ M4(R, pivot=HEAD[n])

    def move(self, n, t):
        self.local[n] = M4(t=t) @ self.local.get(n, I4)

    def joint(self, n):
        return apply(self.W(n), HEAD[n])

    def world_R(self, n):
        return self.W(n)[:3, :3]

    def set_world_R(self, n, Rw):
        """Turn bone n about its joint so that its world turn is Rw."""
        Wp = self.W(PARENT[n])
        h = apply(Wp, HEAD[n])
        Wd = M4(Rw, pivot=HEAD[n])
        Wd[:3, 3] += h - HEAD[n]
        self.local[n] = np.linalg.inv(Wp) @ Wd

    def two_bone(self, upper, lower, end, target, pole):
        """Upper and lower bone so the end joint reaches target, the middle joint bent toward pole."""
        h = self.joint(upper)
        a = np.linalg.norm(HEAD[lower] - HEAD[upper])
        b = np.linalg.norm(HEAD[end] - HEAD[lower])
        d_vec = np.asarray(target, float) - h
        d = float(np.clip(np.linalg.norm(d_vec), abs(a - b) + 1e-4, (a + b) * 0.9995))
        u = unit(d_vec)
        v = unit(np.asarray(pole, float) - np.dot(pole, u) * u)
        cos_al = (a * a + d * d - b * b) / (2 * a * d)
        al = math.acos(float(np.clip(cos_al, -1, 1)))
        mid = h + a * (math.cos(al) * u + math.sin(al) * v)
        tip = h + d * u
        Rp = self.world_R(PARENT[upper])
        Ru = between(Rp @ (HEAD[lower] - HEAD[upper]), mid - h) @ Rp
        self.set_world_R(upper, Ru)
        Rl = between(Ru @ (HEAD[end] - HEAD[lower]), tip - mid) @ Ru
        self.set_world_R(lower, Rl)

    def aim_hand(self, side, direction, roll=0.0, axis=None):
        """Turn the hand so what it holds (axis, rest) points along direction, rolled about it by roll degrees."""
        n = f"{side}Hand"
        axis = BLADE if axis is None else axis
        Rf = self.world_R(f"{side}ForeArm")
        Rw = between(Rf @ axis, direction) @ Rf
        Rw = rot(direction, roll) @ Rw
        self.set_world_R(n, Rw)


def leg_ik(p, side, ankle, pitch=0.0, yaw=0.0, toes_flat=False, toes=0.0):
    """Plant a foot: ankle joint at ankle, the knee forward, the sole flat (pitch: + lifts the heel, toes down).
    toes_flat: the toes stay flat on the ground (heel-off: the caller pivots the ankle about the ball)."""
    pole = rot(Y, yaw) @ np.array([0.0, 0.0, 1.0])
    knee_pole = apply(p.W("Hips"), HEAD[f"{side}Leg"]) + pole * 0.5     # a point in front of the knee
    p.two_bone(f"{side}UpLeg", f"{side}Leg", f"{side}Foot", ankle, knee_pole - p.joint(f"{side}UpLeg"))
    p.set_world_R(f"{side}Foot", rot(Y, yaw) @ rot(X, pitch))
    if toes_flat:                      # the toes level with the ground (toes: + curls them down, - lifts)
        p.set_world_R(f"{side}ToeBase", rot(Y, yaw) @ rot(X, toes))


def ball_plant(side, ball, pitch):
    """The ankle for a foot whose ball (toe joint) is at ball, the heel lifted by pitch degrees about the ball."""
    return ball + rot(X, pitch) @ (HEAD[f"{side}Foot"] - HEAD[f"{side}ToeBase"])


def rest_pole(p, side):
    """Where the elbow points at rest, off the shoulder-wrist line, turned as the shoulder now is."""
    s, e, w = HEAD[f"{side}Arm"], HEAD[f"{side}ForeArm"], HEAD[f"{side}Hand"]
    u = unit(w - s)
    off = (e - s) - np.dot(e - s, u) * u
    return p.world_R(f"{side}Shoulder") @ unit(off)


def arm_ik(p, side, wrist, pole=None, aim=None, roll=0.0):
    p.two_bone(f"{side}Arm", f"{side}ForeArm", f"{side}Hand", wrist, rest_pole(p, side) if pole is None else pole)
    if aim is not None:
        p.aim_hand(side, unit(aim), roll)


ANKLE = {s: HEAD[f"{s}Foot"] for s in ("Left", "Right")}
SIDE = {"Left": 1.0, "Right": -1.0}            # x sign of each side


def body(p, drop=0.0, lean=0.0, yaw=0.0, roll=0.0, shift=(0, 0, 0), spine=(0, 0, 0)):
    """Hips moved and turned; the spine bent by (bow, twist, lean-to-side) spread over three bones."""
    p.local["Hips"] = M4(rxyz(lean, yaw, roll), t=np.array(shift, float) + [0, -drop, 0], pivot=HEAD["Hips"])
    for n in ("Spine", "Spine1", "Spine2"):
        p.turn(n, rxyz(spine[0] / 3, spine[1] / 3, spine[2] / 3))


# ------------------------------------------------------------------ the clips
STRIDE_WALK = 1.2       # model units a walk cycle covers: the goblin's 1.6 m/s at the viewer's speed scale
STRIDE_RUN = 2.32       # a run cycle (0.633 s) at twice that speed, played unscaled


def gait(p, u, stride, duty, lift, drop, bob, lean, arm_swing, elbow, out, run=False):
    """A cycle: the left foot strikes at u=0, the right at u=0.5. Feet planted by IK, sliding back at the
    ground's speed while down."""
    ph = {"Left": u % 1.0, "Right": (u + 0.5) % 1.0}
    # the body: lowest just after each strike, highest at mid-stance (walk) or mid-flight (run)
    wave = math.cos(4 * math.pi * u)
    y = -drop + (bob * wave if run else -bob * wave)
    sway = math.sin(2 * math.pi * u)
    body(p, drop=-y, lean=lean, yaw=-5 * sway, roll=2.5 * math.cos(2 * math.pi * u),
         shift=(0.015 * math.cos(2 * math.pi * u), 0, 0), spine=(4 if run else 2, 8 * sway, 0))
    p.turn("Neck", rxyz(-lean * 0.5, 3 * sway, 0))
    p.turn("Head", rxyz(-lean * 0.4, 0, 0))
    for s in ("Left", "Right"):
        f = ph[s]
        ball = HEAD[f"{s}ToeBase"].copy()
        if f < duty:                       # down: the ball goes from front to back at the ground's speed,
            k = f / duty                   # the heel peels off over the last quarter, the toes stay down
            z = stride * duty * (0.5 - k)
            yy = 0.0
            pitch = 0.0 if k < 0.7 else 30 * (k - 0.7) / 0.3
        elif not run:                      # swing: forward, lifted, the toes unpeeling then rising
            k = (f - duty) / (1 - duty)
            z = stride * duty * (-0.5 + smooth(k))
            yy = lift * math.sin(math.pi * k) ** 1.2
            pitch = 30 * (1 - smooth(k * 2.5)) - 8 * math.sin(math.pi * k)
        else:                              # running swing: the heel kicks up behind, then the knee drives forward
            k = (f - duty) / (1 - duty)
            z = stride * duty * float(keys(k, [(0, -0.5), (0.3, -0.42), (0.72, 0.38), (1, 0.5)]))
            yy = lift * float(keys(k, [(0, 0), (0.32, 1.0), (0.66, 0.75), (1, 0)]))
            pitch = float(keys(k, [(0, 30), (0.32, 55), (0.7, 5), (1, -4)]))
        ball = ball + [0, yy, z]
        toes = 0.0 if f < duty else -12 * math.sin(math.pi * k)
        leg_ik(p, s, ball_plant(s, ball, pitch), pitch=pitch, toes_flat=True, toes=toes)
    # arms swing against the legs: the right arm forward when the left foot is forward (u=0)
    for s in ("Left", "Right"):
        sw = math.cos(2 * math.pi * u) * (1 if s == "Right" else -1)
        k = 0.5 if s == "Right" else 1.0                       # the sword arm swings less
        p.turn(f"{s}Arm", rxyz(-arm_swing * k * sw, 0, SIDE[s] * out))
        p.turn(f"{s}ForeArm", rxyz(-(elbow + (25 if run else 10) * max(sw, 0)), 0, 0))
    # the blade points forward, down and out, clear of the stepping leg (the sprite's walk carries it low)
    p.aim_hand("Right", unit([-0.45, -0.35 if not run else -0.15, 0.82]), roll=0)


def walking(p, u):
    gait(p, u, STRIDE_WALK, duty=0.6, lift=0.10, drop=0.035, bob=0.012, lean=7, arm_swing=16, elbow=20, out=14)


def running(p, u):
    gait(p, u, STRIDE_RUN, duty=0.36, lift=0.30, drop=0.08, bob=0.045, lean=18, arm_swing=42, elbow=70, out=10,
         run=True)


def attack(p, u):
    # the sprite: across the belly (frame 1), cocked over the left shoulder (2-3), forward at the waist (4),
    # swept flat out to the right (5), lowered at the right side (6)
    tw = keys(u, [(0, 0), (0.12, 8), (0.28, 28), (0.42, 26), (0.56, 0), (0.70, -30), (0.82, -26), (1, 0)])
    bow = keys(u, [(0, 0), (0.28, -4), (0.42, -4), (0.56, 10), (0.70, 26), (0.82, 20), (1, 0)])
    body(p, drop=float(keys(u, [(0, 0), (0.2, 0.02), (0.56, 0.05), (0.75, 0.06), (1, 0)])),
         yaw=float(tw) * 0.35, spine=(float(bow), float(tw) * 0.65, 0))
    p.turn("Neck", rxyz(-float(bow) * 0.5, -float(tw) * 0.6, 0))
    p.turn("Head", rxyz(0, -float(tw) * 0.3, 0))
    # feet stay where they stood; the left steps a little forward for the swing
    step = float(keys(u, [(0, 0), (0.42, 0), (0.56, 0.12), (0.85, 0.12), (1, 0)]))
    lift = 0.06 * math.sin(math.pi * float(np.clip((u - 0.42) / 0.14, 0, 1))) + 0.06 * math.sin(
        math.pi * float(np.clip((u - 0.85) / 0.15, 0, 1)))
    leg_ik(p, "Left", ANKLE["Left"] + [0, lift, step])
    leg_ik(p, "Right", ANKLE["Right"])
    wrist = keys(u, [(0, HEAD["RightHand"]), (0.07, [-0.30, 1.04, -0.12]), (0.14, [-0.08, 1.04, 0.0]), (0.28, [0.12, 1.44, 0.0]),
                     (0.42, [0.10, 1.46, 0.02]), (0.56, [-0.22, 1.10, 0.12]), (0.70, [-0.62, 1.08, -0.08]),
                     (0.82, [-0.58, 1.00, -0.18]), (0.92, [-0.46, 0.92, -0.26]), (1, HEAD["RightHand"])])
    aim = keys(u, [(0, BLADE), (0.07, [0.25, 0.35, 0.9]), (0.14, [0.9, 0.25, 0.35]), (0.28, [0.6, 0.72, -0.35]), (0.42, [0.55, 0.75, -0.36]),
                   (0.56, [-0.15, 0.05, 1.0]), (0.70, [-1.0, 0.05, 0.25]), (0.82, [-0.85, -0.25, 0.45]),
                   (0.92, [-0.2, -0.95, 0.25]), (1, BLADE)])
    arm_ik(p, "Right", wrist, pole=[-0.6, -0.3, -0.7], aim=aim)
    # the free hand: tucked back while cocking, forward in the swing (frame 5)
    lw = keys(u, [(0, HEAD["LeftHand"]), (0.28, [0.42, 0.98, -0.42]), (0.56, [0.30, 1.0, -0.12]),
                  (0.72, [0.06, 0.98, 0.10]), (0.85, [0.24, 0.96, -0.04]), (0.93, [0.44, 0.98, -0.16]),
                  (1, HEAD["LeftHand"])])
    arm_ik(p, "Left", lw)


def flinch(p, u):
    # the sprite: hit, the left hand flies to the face and the head turns away; the sword arm is thrown out
    # and up beside the body (frames 2-5), then it recovers
    k = float(keys(u, [(0, 0), (0.14, 0.8), (0.28, 1.0), (0.62, 1.0), (0.84, 0.35), (1, 0)]))
    body(p, drop=0.03 * k, yaw=12 * k, roll=4 * k, spine=(-8 * k, 10 * k, 6 * k))
    p.turn("Neck", rxyz(12 * k, 10 * k, 4 * k))
    p.turn("Head", rxyz(14 * k, 14 * k, 6 * k))
    leg_ik(p, "Left", ANKLE["Left"])
    leg_ik(p, "Right", ANKLE["Right"] + [0, 0.0, -0.04 * k])
    rest_r = HEAD["RightHand"]
    up = np.array([-0.62, 1.30, -0.30])
    wrist = keys(u, [(0, rest_r), (0.14, [-0.66, 1.05, -0.32]), (0.28, up), (0.62, up + [0.02, 0.02, 0.0]),
                     (0.84, [-0.52, 1.0, -0.30]), (1, rest_r)])
    aim = keys(u, [(0, BLADE), (0.14, [-0.6, -0.6, 0.5]), (0.28, [-0.25, 0.95, 0.15]), (0.62, [-0.2, 0.95, 0.2]),
                   (0.84, [-0.35, 0.2, 0.9]), (1, BLADE)])
    arm_ik(p, "Right", wrist, pole=[-0.4, -0.6, -0.6], aim=aim)
    face = np.array([0.10, 1.58, -0.02])
    lw = keys(u, [(0, HEAD["LeftHand"]), (0.14, [0.26, 1.42, -0.12]), (0.28, face), (0.62, face + [0.0, -0.02, 0.0]),
                  (0.84, [0.38, 1.10, -0.30]), (1, HEAD["LeftHand"])])
    arm_ik(p, "Left", lw)
    p.turn("LeftHand", rxyz(-40 * k, 0, 30 * k))     # the palm to the face


def fidget(p, u):
    # the sprite's fidget is the stand with a small shift: breathe, a glance aside, the blade's point dips
    k = float(keys(u, [(0, 0), (0.35, 1), (0.65, 1), (1, 0)]))
    s = math.sin(math.pi * u)
    body(p, drop=0.004 * s, spine=(-1.5 * s, 2 * k, 0))
    p.turn("Neck", rxyz(2 * k, 4 * k, 0))
    p.turn("Head", rxyz(3 * k, 6 * k, -3 * k))
    leg_ik(p, "Left", ANKLE["Left"])
    leg_ik(p, "Right", ANKLE["Right"])
    p.turn("RightHand", rxyz(5 * k, 0, -6 * k))
    p.turn("LeftForeArm", rxyz(-4 * k, 0, 0))
    p.turn("LeftHand", rxyz(-6 * k, 0, 4 * k))


def point(p, n, child, d, frame):
    """FK: turn bone n so that it points along d, a direction in the rest axes of bone `frame` (as it moves now)."""
    Rp = p.world_R(PARENT[n])
    want = p.world_R(frame) @ unit(d)
    p.set_world_R(n, between(Rp @ (HEAD[child] - HEAD[n]), want) @ Rp)


def death(p, u):
    # the sprite: hunched over the sword held flat across the belly (1), bowing deeper (2), down on hands and
    # knees with the sword flat on the ground (3), then face down, arms spread to the sides (4, 5, dead frame)
    # moments of the five frames: 0, 0.2, 0.4, 0.6, 0.8 (the dead frame holds from 1.0)
    hips = keys(u, [(0, [0, 0, 0]), (0.18, [0, -0.03, 0.01]), (0.38, [0, -0.12, 0.06]), (0.55, [0, -0.50, 0.22]),
                    (0.66, [0, -0.62, 0.36]), (0.80, [0, -0.76, 0.48]), (1, [0, -0.76, 0.48])])
    pitch = float(keys(u, [(0, 0), (0.18, 6), (0.38, 18), (0.55, 62), (0.66, 76), (0.80, 90), (1, 90)]))
    bow = float(keys(u, [(0, 0), (0.18, 24), (0.38, 42), (0.55, 24), (0.70, 6), (0.80, 0), (1, 0)]))
    body(p, lean=pitch, shift=hips, spine=(bow, 0, 0))
    p.turn("Neck", rxyz(float(keys(u, [(0, 0), (0.18, 16), (0.38, 18), (0.55, 8), (0.8, -8), (1, -8)])), 0, 0))
    p.turn("Head", rxyz(float(keys(u, [(0, 0), (0.18, 12), (0.55, 10), (0.8, 0), (1, 0)])),
                        float(keys(u, [(0, 0), (0.62, 0), (0.85, 62), (1, 64)])), 0))
    # legs: planted until it kneels, then knees and shins down, then straight behind with the toes pointed
    for s in ("Left", "Right"):
        x = ANKLE[s][0]
        if u < 0.66:
            ank = keys(u, [(0, ANKLE[s]), (0.38, ANKLE[s]), (0.55, [x * 1.1, 0.10, -0.42])])
            pitch_f = float(keys(u, [(0, 0), (0.38, 0), (0.55, 95)]))
            leg_ik(p, s, ank, pitch=pitch_f)
            if u > 0.55:                       # hand over to the lying legs: unbend the knee
                pass
        else:
            k = ease(u, 0.66, 0.80)
            p.turn(f"{s}UpLeg", rxyz(-(1 - k) * 70, 0, SIDE[s] * 5 * k))
            p.turn(f"{s}Leg", rxyz((1 - k) * 85 + 4 * k, 0, 0))
            p.turn(f"{s}Foot", rxyz(30 + 35 * k, 0, 0))
    # arms: the sword flat across the belly, the free hand over it; then hands to the ground; then spread
    if u < 0.62:
        wr = keys(u, [(0, HEAD["RightHand"]), (0.18, [-0.16, 0.94, 0.02]), (0.38, [-0.14, 0.78, 0.12]),
                      (0.55, [-0.32, 0.12, 0.22])])
        aim = keys(u, [(0, BLADE), (0.18, [1.0, 0.12, 0.30]), (0.38, [0.85, -0.05, 0.5]), (0.55, [0.6, 0.0, 0.8])])
        arm_ik(p, "Right", wr, pole=[-0.6, 0.0, -0.8], aim=aim)
        lw = keys(u, [(0, HEAD["LeftHand"]), (0.08, [0.36, 1.04, -0.18]), (0.18, [0.12, 1.10, -0.13]),
                      (0.30, [0.20, 0.96, -0.06]), (0.38, [0.32, 0.80, 0.02]), (0.46, [0.42, 0.55, 0.20]), (0.55, [0.40, 0.12, 0.08])])
        arm_ik(p, "Left", lw)
    else:
        k = ease(u, 0.62, 0.82)
        for s in ("Left", "Right"):
            # in the chest's rest axes: out to the side, toward the head a little, down to the ground (+z)
            up = (1 - k) * np.array([SIDE[s] * 0.35, -0.55, 0.75]) + k * np.array([SIDE[s] * 0.96, 0.22, 0.12])
            fore = (1 - k) * np.array([SIDE[s] * 0.1, -0.7, 0.7]) + k * np.array([SIDE[s] * 0.90, 0.36, 0.24])
            point(p, f"{s}Arm", f"{s}ForeArm", up, "Spine2")
            point(p, f"{s}ForeArm", f"{s}Hand", fore, "Spine2")
        # the blade lies flat along the ground beside the head
        p.aim_hand("Right", unit((1 - k) * np.array([0.6, 0.0, 0.8]) + k * np.array([-0.35, 0.0, 0.94])),
                   roll=float(90 * k))
        p.turn("LeftHand", rxyz(20 * k, 0, 0))


CLIPS = dict(walking=walking, running=running, attack=attack, flinch=flinch, fidget=fidget, death=death)
SECONDS = dict(walking=0.75, running=0.633, attack=0.75, flinch=0.75, fidget=0.75, death=0.625)
TITLE = dict(walking="Walking", running="Running", attack="Attack", flinch="Flinch", fidget="Fidget", death="Death")


def lowest_now():
    graph = bpy.context.evaluated_depsgraph_get()
    ev = mesh_obj.evaluated_get(graph)
    m = ev.to_mesh()
    z = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get("co", z)
    ev.to_mesh_clear()
    return float(z.reshape(-1, 3)[:, 2].min())


SHIFT = {}


def key_clip(clip):
    arm.animation_data_create()
    arm.animation_data.action = None
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    n = round(SECONDS[clip] * FPS)
    prev = {}
    for f in range(n + 1):
        p = Pose()
        CLIPS[clip](p, f / n)
        if f in SHIFT:
            p.local["Hips"] = M4(t=[0, SHIFT[f], 0]) @ p.local.get("Hips", I4)
        for pb in arm.pose.bones:
            D = C4 @ p.local.get(pb.name, I4) @ C4.T
            B = REST[pb.name]
            pb.matrix_basis = Matrix((np.linalg.inv(B) @ D @ B).tolist())
            q = pb.rotation_quaternion.copy()
            if pb.name in prev:
                q.make_compatible(prev[pb.name])
            pb.rotation_quaternion = q
            prev[pb.name] = q
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    arm.animation_data.action.name = TITLE[clip]
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 0, n
    return n


def export(path, animated):
    for o in bpy.context.scene.objects:
        o.select_set(o in (arm, mesh_obj))
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_animations=animated, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_apply=False,
                              export_optimize_animation_size=False)     # every channel keyed alike: the repo's
                                                                        # glTF readers (steady_weapon.Clip) want that


bpy.context.scene.render.fps = FPS
out = Path(OUT)
out.mkdir(parents=True, exist_ok=True)
arm.animation_data_create()
arm.animation_data.action = None
for pb in arm.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
export(out / "goblin_rigged.glb", False)
for clip in ONLY:
    t_c = time.time()
    SHIFT.clear()
    n = key_clip(clip)
    # the death is let down onto the ground it stood on: never under it, and lying on it at the end
    if clip == "death":
        lows = []
        for f in range(n + 1):
            bpy.context.scene.frame_set(f)
            lows.append(lowest_now())
        for f in range(n + 1):
            u = f / n
            SHIFT[f] = max(0.0, GROUND - lows[f]) if u < 0.36 else (GROUND - lows[f])
        key_clip(clip)
    export(out / f"goblin_{clip}.glb", True)
    print(f"CLIP {clip}: {n} frames, {SECONDS[clip]} s, keyed in {time.time() - t_c:.1f} s")
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
(out / "goblin_rig.json").write_text(json.dumps(dict(
    bones=[dict(name=n, parent=PARENT[n], head=np.round(HEAD[n], 4).tolist(), tail=np.round(TAIL[n], 4).tolist())
           for n in ORDER], welded=int(nm), vertices=int(nv), sword=int(sword.sum()), weights=heat_note), indent=1))
print(f"DONE {out} in {time.time() - T0:.1f} s")
