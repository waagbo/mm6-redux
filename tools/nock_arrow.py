"""Give the archer an arrow to shoot: her attack takes one from the quiver, lays it on the bow, draws and looses.

The attack sprites show the right hand going over the shoulder to the quiver before the bow is drawn; the
animation the rigging service made only raises the bow and pulls an empty string that does not move. This
rebuilds the model's files so that the attack does what the sprites do:

  * an arrow is added to the quiver, hung on a bone of its own (`Arrow`), so every clip carries it there;
  * the bow string is replaced by a clean one that a second new bone (`BowString`) pulls into a V: the
    string's vertices follow that bone by a share that falls off linearly from the middle to the tips;
  * the top of the quiver, which the rigging service hung on the head, is hung on the shoulder like the rest
    of the quiver, so it no longer bends when she turns her head to aim;
  * loose flakes of mesh the model came with (cloth-coloured slivers floating by the hands) are dropped;
  * the attack is rebuilt from the plain one: the body turns side-on so the bow points where the model
    faces (the sprite shoots at the viewer) and is held upright as the sprite's is, the head turns to the
    target, the right arm is solved to reach the arrow in the quiver, pull it out over the shoulder, lay it
    on the string and draw, the arrow leaves the bow on the sprite's release frame, and the hand ends out
    to her side as in the sprite. The bow arm and the legs keep the service's motion, retimed so the bow is
    up while the arrow is laid on and stays up for the release; the bow is held nearer the body while the
    arrow is laid on, or the string would be out of the other hand's reach, and pushed out during the draw.

The quiver's place (QUIVER_*) is measured on the archer's model; another archer (the Lizard Man) has its own
numbers in CREATURES, and its attack, however long, is stretched over the archer's schedule.

The originals are kept as assets/models/source/<name>_rigged_plain.glb and _attack_plain.glb the first time
this runs; every run starts from those, so it can be repeated after changing the numbers below.

    python tools/nock_arrow.py archer
    python tools/nock_arrow.py archer --report      # also list how near the arrow comes to the body
"""
import argparse
import copy
import io
import shutil
from pathlib import Path

import numpy as np

from add_clip import quaternion, rest_world
from fix_rig import COMPONENT, Glb
from steady_weapon import Clip, matrix, slerp, times as product, turn

ARROW, STRING = "Arrow", "BowString"
CLIPS = ("walking", "running", "flinch", "fidget", "death")      # those that exist get the arrow in the quiver
RATE = 60                               # keys per second of the rebuilt attack

# Sizes, as shares of the character's height
LENGTH, SHAFT, HEAD, HEAD_WIDE = 0.385, 0.0030, 0.03, 0.0065      # arrow length, shaft radius, head length and radius
FEATHER_FROM, FEATHER_TO, FEATHER_HIGH = 0.012, 0.062, 0.011     # fletching: along the shaft from the nock, and its height
STRING_THICK = 0.0024                   # radius of the new string
STRING_NEAR = 0.0065                    # how far from the fitted line a bow vertex still is string
STRING_ENDS = 0.012                     # the old string is left alone this close to the bow's tips
HOLD = 0.018                            # the hand holds the arrow this far in front of its nock
PAST_BOW = 0.03                         # at full draw the arrow's point is this far beyond the bow
BESIDE = 0.007                          # the arrow passes this far beside the middle of the bow's grip
ABOVE_HAND = 0.03                       # and this far up the bow from the middle of the grip: over the bow hand
TUBE = 0.016                            # the quiver's inner radius: the arrow is cut short where it would leave the tube
FLAKE = 100                             # loose pieces of the mesh with fewer vertices than this are dropped
PALM = 0.008                            # the held arrow lies this far off the middle of the hand, palm side

# Where the quiver is on the archer, in the model's own space as shares of its height (x: her left, y: up,
# z: her front).  Measured on the model: the tube runs from the hip up to the right shoulder.
QUIVER_MOUTH = (-0.0703, 0.8153, -0.0600)       # middle of the tube's opening
QUIVER_DEEP = (-0.0010, 0.6680, -0.0550)        # a point on the tube's middle line, well down inside
QUIVER_NOCK = 0.9620                            # height the arrows' nocks reach
QUIVER_RIM = 0.05                               # the arrow leaves through a point this far up from the opening: among the other shafts
# The part of the quiver the service hung on the head: everything behind the back and to her right of the hair.
QUIVER_TOP = {"behind": -0.037, "right": (-0.0605, -0.0710), "above": 0.80}

# The attack, in sprite ticks of 1/16 s.  The sprite: stance 0-3, hand to the quiver 3-6, arrow to the bow
# and the draw 6-11, full draw 11-14, loosed with the bow still up 14-17, back to the stance 17-19.
T_GRAB, T_UP, T_FRONT, T_LOW, T_NOCK, T_FULL, T_LOOSE = 4.6, 5.9, 7.0, 7.8, 8.8, 12.4, 14.0
WARP = ((0.0, 0.0), (8.0, 8.0), (14.0, 11.5), (16.0, 12.2), (19.0, 19.0))    # tick of the result -> tick of the plain clip
TURN = (2.0, 12.0, 16.0, 19.0)          # ticks: body starts turning side-on, has turned, starts back, is back
LOOK = (3.5, 8.0, 15.5, 18.5)           # the same for the head turning to the target
AIM = (5.5, 8.5, 15.0, 17.5)            # and for the bow hand holding the bow exactly on the target
ARM = (0.0, 1.5, 16.6, 18.6)            # and for the right arm following this file's path, not the plain clip's
NEAR = (4.5, 8.0, 9.2, 12.4)            # the bow is held nearer the body while the arrow is laid on, then pushed out
NEAR_SHARE = 0.62                       # of the bow arm's reach in the plain clip
NEAR_ACROSS = 0.0                       # and moved this far (of the height) towards the other shoulder: for broad shoulders
UPRIGHT = 0.85                          # how far the bow is stood upright while it is on the target (the sprite's is upright)
T_FLUNG = 15.6                          # tick at which the right hand, having let go, is out to her side as in the sprite
MOST_LOOK = 70.0                        # degrees the head may be turned from the chest
FLIGHT = 0.26                           # of the height: how far the loosed arrow moves per key before it is gone
# Way points of the right hand between the stance and the arrow, and from the quiver to the string, in the
# model's own space as shares of its height, carried along by the chest.
OUT_FRONT = (-0.200, 0.800, 0.125)      # on the way up: out in front of the right shoulder
ABOVE = (-0.184, 1.057, -0.060)         # arrow pulled up along the quiver, as far as the arm goes
IN_FRONT = (-0.150, 0.990, 0.205)       # brought forward over the shoulder
LOWERED = (-0.165, 0.855, 0.230)        # and down in front of the chest, the point swinging forward under the hand
FLUNG = (-0.300, 0.800, 0.100)          # after the release: out to her right at shoulder height
# Where the right elbow points at each stage: with the chest, or (the draw) in the world, the target being at +z
ELBOW = {"rest": ("chest", (-0.6, -0.2, -0.75)), "quiver": ("chest", (-0.55, 0.45, 0.7)),
         "front": ("chest", (-0.9, 0.25, 0.0)), "draw": ("world", (-0.6, 0.3, -0.74)),
         "flung": ("chest", (-0.5, -0.6, -0.6))}
QUIVER_FROM = ("Head",)                 # bones the rigging service hung part of the quiver on; it goes to the shoulder
TICKS = None                            # the attack's length in the ticks above; None: the sprite's own (the archer's)
STRING_TIPS = False                     # take the string from tip to tip of the bow, not from the straight line found on it

# Other archers: what differs from the archer's numbers above, measured on their own models.
CREATURES = {
    # The Lizard Man: the quiver on his back runs from the left hip up behind the right shoulder, and the rigging
    # service hung its upper part on the right upper arm. His attack is 12 ticks: bow up at 2, drawn by 6,
    # loosed at 8 (frame 5 of 6), down at 12; the archer's schedule is stretched over it (TICKS), with the
    # release moved to his frame.
    "lizardman": dict(
        QUIVER_MOUTH=(-0.111, 0.820, -0.190), QUIVER_DEEP=(-0.058, 0.667, -0.190), QUIVER_NOCK=0.930,
        QUIVER_TOP={"behind": -0.15, "right": (0.10, 0.09), "above": 0.60}, QUIVER_FROM=("Head", "RightArm"),
        TICKS=19.0, T_FULL=12.2, T_LOOSE=12.67, T_FLUNG=14.8,
        WARP=((0.0, 0.0), (8.0, 8.0), (12.67, 11.5), (14.67, 12.2), (19.0, 19.0)),
        OUT_FRONT=(-0.250, 0.800, 0.150), ABOVE=(-0.200, 1.050, -0.150), IN_FRONT=(-0.170, 0.990, 0.220),
        LOWERED=(-0.180, 0.855, 0.250), FLUNG=(-0.300, 0.800, 0.000),
        # his shoulders are twice as far apart as hers: the bow comes in before the chest while the arrow is laid on
        # and drawn, or the string is out of the other hand's reach; only a little across, or its lower limb and
        # string cut his hips; on the HD model three quarters of the arm's reach keeps the drawing hand off his snout
        NEAR=(4.5, 8.0, 12.0, 14.0), NEAR_ACROSS=0.05, NEAR_SHARE=0.75,
        # the HD model holds the bow level at the hip; its string is whole once the bow is bound to the hand, so the
        # line fitted on it is the string from end to end
        STRING_TIPS=False),
    # The archer's HD model: the numbers above were measured on her first model. On this one the quiver runs a
    # little higher and steeper behind the right shoulder, and the rigging service hung the arrows' tops on the
    # head, the neck and the right upper arm. The arrow is pulled up wider of her hair and brought forward wider of
    # her head, and it rests a little higher over the bow hand, or its back end went through her bow forearm as
    # the draw began.
    "archer": dict(
        QUIVER_MOUTH=(-0.094, 0.835, -0.057), QUIVER_DEEP=(-0.005, 0.680, -0.056), QUIVER_NOCK=0.970,
        QUIVER_TOP={"behind": -0.045, "right": (-0.065, -0.080), "above": 0.78}, QUIVER_FROM=("Head", "Neck", "RightArm"),
        ABOVE=(-0.240, 1.040, -0.080), IN_FRONT=(-0.190, 0.990, 0.205), ABOVE_HAND=0.04),
}


# ---- the file ---------------------------------------------------------------------------------------------

def put(glb, values, kind, component=5126, target=None, bounds=False):
    """Append an array to the file's buffer and return its new accessor."""
    values = np.ascontiguousarray(values, COMPONENT[component])
    glb.bin += b"\0" * (-len(glb.bin) % 4)
    view = {"buffer": 0, "byteOffset": len(glb.bin), "byteLength": values.nbytes}
    if target:
        view["target"] = target
    glb.doc["bufferViews"].append(view)
    glb.bin += values.tobytes()
    glb.doc["buffers"][0]["byteLength"] = len(glb.bin)
    accessor = {"bufferView": len(glb.doc["bufferViews"]) - 1, "componentType": component,
                "count": len(values), "type": kind}
    if bounds:
        flat = values.reshape(len(values), -1)
        accessor["min"], accessor["max"] = flat.min(0).tolist(), flat.max(0).tolist()
    glb.doc["accessors"].append(accessor)
    return len(glb.doc["accessors"]) - 1


def pack(glb):
    """Drop every accessor nothing points at any more, and the bytes that only they used."""
    doc = glb.doc
    used = []

    def keep(i):
        if i not in used:
            used.append(i)
        return i

    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            for i in list(prim["attributes"].values()) + [prim["indices"]]:
                keep(i)
    for skin in doc.get("skins", []):
        keep(skin["inverseBindMatrices"])
    for animation in doc.get("animations", []):
        for sampler in animation["samplers"]:
            keep(sampler["input"]), keep(sampler["output"])
    views, data = [], bytearray()

    def carry(i):
        view = dict(doc["bufferViews"][i])
        start = view.get("byteOffset", 0)
        data.extend(b"\0" * (-len(data) % 4))
        view["byteOffset"] = len(data)
        data.extend(glb.bin[start:start + view["byteLength"]])
        views.append(view)
        return len(views) - 1

    moved = {}
    accessors = []
    for i in sorted(used):
        a = dict(doc["accessors"][i])
        if a["bufferView"] not in moved:
            moved[a["bufferView"]] = carry(a["bufferView"])
        a["bufferView"] = moved[a["bufferView"]]
        accessors.append(a)
    new = {old: k for k, old in enumerate(sorted(used))}
    for image in doc.get("images", []):
        image["bufferView"] = carry(image["bufferView"])
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            prim["attributes"] = {k: new[v] for k, v in prim["attributes"].items()}
            prim["indices"] = new[prim["indices"]]
    for skin in doc.get("skins", []):
        skin["inverseBindMatrices"] = new[skin["inverseBindMatrices"]]
    for animation in doc.get("animations", []):
        for sampler in animation["samplers"]:
            sampler["input"], sampler["output"] = new[sampler["input"]], new[sampler["output"]]
    doc["accessors"], doc["bufferViews"], glb.bin = accessors, views, data
    doc["buffers"][0]["byteLength"] = len(data)


def node_of(glb, part):
    return next(i for i, n in enumerate(glb.doc["nodes"]) if n.get("name", "").split(":")[-1] == part)


def dense_weights(glb):
    """(vertices, joints) skin weights."""
    joints, weights = glb.attr("JOINTS_0"), glb.attr("WEIGHTS_0").astype(float)
    out = np.zeros((len(joints), len(glb.doc["skins"][0]["joints"])))
    for k in range(4):
        np.add.at(out, (np.arange(len(joints)), joints[:, k]), weights[:, k])
    return out


def texture(glb):
    from PIL import Image
    view = glb.doc["bufferViews"][glb.doc["images"][0]["bufferView"]]
    start = view.get("byteOffset", 0)
    return np.asarray(Image.open(io.BytesIO(bytes(glb.bin[start:start + view["byteLength"]]))).convert("RGB")).astype(float)


def plain_spot(tex, uv, colour, window=24):
    """Of the texture points uv, the one whose surroundings are most evenly of the given colour."""
    h, w = tex.shape[:2]
    best, least = None, np.inf
    for u, v in uv:
        x, y = int(u % 1 * w), int(v % 1 * h)
        patch = tex[max(0, y - window):y + window + 1, max(0, x - window):x + window + 1].reshape(-1, 3)
        uneven = np.abs(patch - colour).mean()
        if uneven < least:
            best, least = (float(u), float(v)), uneven
    return best


# ---- measuring the model ------------------------------------------------------------------------------------

class Fit:
    pass


def fit(glb, attack):
    """Where the bow's string, the bow's grip, the quiver and the right hand's grasp are on the plain model.
    The plain attack tells which end of the bow is up when it is drawn."""
    f = Fit()
    skin = glb.doc["skins"][0]
    f.names = [glb.doc["nodes"][n]["name"].split(":")[-1] for n in skin["joints"]]
    pos, uv = glb.attr("POSITION").astype(float), glb.attr("TEXCOORD_0").astype(float)
    weight = dense_weights(glb)
    f.height = h = float(pos[:, 1].max() - pos[:, 1].min())
    f.rest = {name: rest_world(glb, node_of(glb, name)) for name in f.names}
    tex = texture(glb)
    colour = tex[np.clip((uv[:, 1] % 1 * tex.shape[0]).astype(int), 0, tex.shape[0] - 1),
                 np.clip((uv[:, 0] % 1 * tex.shape[1]).astype(int), 0, tex.shape[1] - 1)]

    # the string: the straight line that most of the bow's thin vertices lie on
    bow = np.flatnonzero(weight[:, f.names.index("LeftHand")] > 0.99)
    p = pos[bow]
    rng, best = np.random.default_rng(6), (0, None)
    for _ in range(600):
        a, b = p[rng.integers(len(p), size=2)]
        if np.linalg.norm(b - a) < 0.25 * h:
            continue
        d = (b - a) / np.linalg.norm(b - a)
        off = (p - a) - np.outer((p - a) @ d, d)
        count = int((np.linalg.norm(off, axis=1) < STRING_NEAR * h).sum())
        if count > best[0]:
            best = (count, (a, d))
    a, d = best[1]
    for _ in range(3):                                          # refit on what lies near the line
        off = (p - a) - np.outer((p - a) @ d, d)
        near = np.linalg.norm(off, axis=1) < STRING_NEAR * h
        a = p[near].mean(0)
        d = np.linalg.svd(p[near] - a)[2][0]
    along = (p - a) @ d
    lo, hi = along[near].min(), along[near].max()
    f.string_ends = (a + d * lo, a + d * hi)
    f.string_mid = a + d * (lo + hi) / 2
    # vertices of the string the model came with: its middle, where it touches the wrist, was hung on the forearm
    reach = (pos - a) @ d
    off_line = np.linalg.norm((pos - a) - np.outer(reach, d), axis=1)
    arm = weight[:, f.names.index("LeftHand")] + weight[:, f.names.index("LeftForeArm")]
    f.old_string = np.flatnonzero((off_line < STRING_NEAR * h) & (arm > 0.5)
                                  & (reach > lo + STRING_ENDS * h) & (reach < hi - STRING_ENDS * h))
    if STRING_TIPS:                                             # the bow's two tips: its two points farthest apart
        first = p[np.argmax(np.linalg.norm(p - p.mean(0), axis=1))]
        second = p[np.argmax(np.linalg.norm(p - first, axis=1))]
        a, d = first, (second - first) / np.linalg.norm(second - first)
        lo, hi = 0.0, float(np.linalg.norm(second - first))
        f.string_ends = (first, second)
        f.string_mid = (first + second) / 2
        reach = (pos - a) @ d
        off_line = np.linalg.norm((pos - a) - np.outer(reach, d), axis=1)
        f.old_string = np.union1d(f.old_string, np.flatnonzero(
            (off_line < STRING_NEAR * h) & (arm > 0.5) & (reach > lo + STRING_ENDS * h) & (reach < hi - STRING_ENDS * h)))

    # the grip: the bow's own vertices level with the middle of the string, farthest from it
    level = np.abs((p - f.string_mid) @ d) < 0.02 * h
    away = (p - f.string_mid) - np.outer((p - f.string_mid) @ d, d)
    far = np.linalg.norm(away, axis=1)
    grip = level & (far > 0.6 * far[level].max())
    belly = away[grip].mean(0)
    f.brace = float(np.linalg.norm(belly))
    f.aim = belly / f.brace                                     # from the string to the grip: where the arrow points
    f.beside = np.cross(d, f.aim)                               # across the bow; which way round is settled in the drawn pose
    clip = Clip(attack, attack.doc["animations"][0])
    drawn = int(np.searchsorted(clip.times, WARP[2][1] / WARP[-1][1] * clip.times[-1] if TICKS else WARP[2][1] / 16))
    hand = clip.world()[drawn, node_of(attack, "LeftHand"), :3, :3] @ f.rest["LeftHand"][:3, :3].T
    f.up = up = d * np.sign((hand @ d)[1])                      # along the string, towards the limb that is up when drawn
    f.string_mid = f.string_mid + up * ABOVE_HAND * h           # where the arrow sits on the string: level with the top of the bow hand
    f.string_dir = d
    f.grip = f.string_mid + belly

    # the quiver
    f.mouth, deep = np.array(QUIVER_MOUTH) * h, np.array(QUIVER_DEEP) * h
    f.quiver = (deep - f.mouth) / np.linalg.norm(deep - f.mouth)         # down into the tube
    f.nock = f.mouth - f.quiver * (QUIVER_NOCK * h - f.mouth[1]) / -f.quiver[1]
    head = sum(weight[:, f.names.index(b)] for b in QUIVER_FROM)
    top = QUIVER_TOP
    share = np.clip((top["right"][0] * h - pos[:, 0]) / ((top["right"][0] - top["right"][1]) * h), 0, 1)
    f.quiver_top = np.where((head > 0) & (pos[:, 2] < top["behind"] * h) & (pos[:, 1] > top["above"] * h), share, 0.0)

    # the right hand's grasp: the middle of the hand, a little to the palm side
    hand = weight.argmax(1) == f.names.index("RightHand")
    centre = pos[hand].mean(0)
    flat = np.linalg.svd(pos[hand] - centre)[2][2]
    f.palm = flat * np.sign(flat[0])                            # the right hand's palm faces the body at rest
    f.grasp = centre + f.palm * PALM * h

    # texture points to colour the new parts with: the bow's wood for shaft, head and string, a feather for the fletching
    limb = bow[~near & (far > 0.03 * h) & (np.linalg.norm(p - f.rest["LeftHand"][:3, 3], axis=1) > 0.12 * h)]
    f.wood = plain_spot(tex, uv[limb[::7]], np.median(colour[limb], axis=0))
    feather = np.flatnonzero((f.quiver_top > 0.99) & (pos[:, 1] > f.nock[1] - 0.045 * h))
    f.feather = plain_spot(tex, uv[feather[::3]], np.median(colour[feather], axis=0))
    f.colours = (np.median(colour[limb], axis=0), np.median(colour[feather], axis=0))
    return f


# ---- new parts ------------------------------------------------------------------------------------------------

def facing(direction):
    """A rotation matrix whose y axis is the given direction."""
    y = direction / np.linalg.norm(direction)
    x = np.cross(y, [0.0, 0, 1] if abs(y[2]) < 0.9 else [1.0, 0, 0])
    x /= np.linalg.norm(x)
    return np.stack([x, y, np.cross(x, y)], axis=1)


def flat(tris):
    """(positions, normals) of flat-shaded triangles given as (n, 3, 3) corners."""
    tris = np.asarray(tris, float)
    normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-12)
    return tris.reshape(-1, 3), np.repeat(normal, 3, axis=0)


def tube(rings, sides, close=True):
    """Triangles of a tube through rings of points [(centre, radius)], along y."""
    angle = np.arange(sides) * 2 * np.pi / sides
    loops = [np.stack([r * np.cos(angle), np.full(sides, y), r * np.sin(angle)], axis=1) for y, r in rings]
    tris = []
    for a, b in zip(loops, loops[1:]):
        for k in range(sides):
            n = (k + 1) % sides
            tris += [(a[k], b[k], b[n]), (a[k], b[n], a[n])]
    if close:
        for loop, turn_ in ((loops[0], 1), (loops[-1], -1)):
            centre = loop.mean(0)
            for k in range(sides):
                n = (k + 1) % sides
                tris.append((centre, loop[k], loop[n]) if turn_ > 0 else (centre, loop[n], loop[k]))
    return [t for t in tris if np.linalg.norm(np.cross(t[1] - t[0], t[2] - t[0])) > 1e-12]


def arrow_parts(h):
    """The arrow along +y from its nock at the origin: ((positions, normals) of shaft and head, the same of the feathers)."""
    length, shaft = LENGTH * h, SHAFT * h
    wood = tube([(0, shaft), (length - HEAD * h, shaft)], 6)
    wood += tube([(length - HEAD * h, HEAD_WIDE * h), (length - HEAD * h * 0.35, HEAD_WIDE * h * 0.6), (length, 0.0)], 4)
    feathers = []
    a, b, high = FEATHER_FROM * h, FEATHER_TO * h, FEATHER_HIGH * h
    for k in range(3):
        out = np.array([np.cos(k * 2 * np.pi / 3), 0, np.sin(k * 2 * np.pi / 3)])
        up = np.array([0.0, 1, 0])
        fin = [out * shaft * 0.5 + up * a, out * (shaft + high) + up * (a - high * 0.2),
               out * (shaft + high * 0.85) + up * (b - high * 0.9), out * shaft * 0.5 + up * b]
        feathers += [(fin[0], fin[1], fin[2]), (fin[0], fin[2], fin[3]), (fin[0], fin[2], fin[1]), (fin[0], fin[3], fin[2])]
    return flat(wood), flat(feathers)


def equip(glb, f):
    """Add the arrow and its bone, the new string and its bone, and hang the quiver's top on the shoulder."""
    doc, h = glb.doc, f.height
    nodes, skin = doc["nodes"], doc["skins"][0]
    names = f.names
    weight = dense_weights(glb)
    arrays = {k: glb.attr(k) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT")}
    index = glb.get(glb.prim["indices"]).ravel().reshape(-1, 3)

    # the quiver's top follows the shoulder
    shoulder = names.index("RightShoulder")
    for bone_ in QUIVER_FROM:
        moved = weight[:, names.index(bone_)] * f.quiver_top
        weight[:, names.index(bone_)] -= moved
        weight[:, shoulder] += moved

    # the old string goes: every triangle that lies wholly on it
    old = np.zeros(len(weight), bool)
    old[f.old_string] = True
    index = index[~old[index].all(axis=1)]

    # so do loose flakes: small pieces joined to nothing else
    _, welded = np.unique(np.round(arrays["POSITION"] / 1e-5).astype(np.int64), axis=0, return_inverse=True)
    welded = welded.ravel()
    piece = np.arange(welded.max() + 1)

    def root(x):
        while piece[x] != x:
            piece[x] = piece[piece[x]]
            x = piece[x]
        return x

    for a, b, c in welded[index]:
        piece[root(b)] = root(a)
        piece[root(c)] = root(a)
    of = np.array([root(x) for x in range(len(piece))])[welded]
    size = np.bincount(of, minlength=len(piece))
    f.flakes = int((size[np.unique(of[index])] < FLAKE).sum())
    index = index[size[of[index[:, 0]]] >= FLAKE]

    # the bones
    def bone(name, parent, world):
        local = np.linalg.inv(f.rest[parent]) @ world
        nodes.append({"name": name, "translation": local[:3, 3].tolist(), "rotation": quaternion(local[:3, :3]).tolist()})
        nodes[node_of(glb, parent)].setdefault("children", []).append(len(nodes) - 1)
        skin["joints"].append(len(nodes) - 1)
        return world

    arrow = np.eye(4)
    arrow[:3, :3], arrow[:3, 3] = facing(f.quiver), f.nock
    string = f.rest["LeftHand"].copy()
    string[:3, 3] = f.string_mid
    f.rest[ARROW], f.rest[STRING] = bone(ARROW, "RightShoulder", arrow), bone(STRING, "LeftHand", string)
    inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4)
    inverse = np.concatenate([inverse, [np.linalg.inv(arrow).T, np.linalg.inv(string).T]])       # stored by columns
    skin["inverseBindMatrices"] = put(glb, inverse.reshape(-1, 16), "MAT4")
    weight = np.concatenate([weight, np.zeros((len(weight), 2))], axis=1)
    slot = {ARROW: weight.shape[1] - 2, STRING: weight.shape[1] - 1, "LeftHand": names.index("LeftHand")}

    # the new geometry
    added = {k: [] for k in arrays}
    added_weight = []

    def add(positions, normals, spot, weights):
        added["POSITION"].append(positions)
        added["NORMAL"].append(normals)
        added["TEXCOORD_0"].append(np.tile(spot, (len(positions), 1)))
        added["TANGENT"].append(np.tile([1.0, 0, 0, 1], (len(positions), 1)))
        added_weight.append(weights)

    def whole(joint, count):
        w = np.zeros((count, weight.shape[1]))
        w[:, joint] = 1
        return w

    (wood, wood_n), (fins, fins_n) = arrow_parts(h)
    turn_ = arrow[:3, :3]
    add(wood @ turn_.T + f.nock, wood_n @ turn_.T, f.wood, whole(slot[ARROW], len(wood)))
    add(fins @ turn_.T + f.nock, fins_n @ turn_.T, f.feather, whole(slot[ARROW], len(fins)))
    lo, hi = ((end - f.string_mid) @ f.string_dir for end in f.string_ends)
    cord, cord_n = flat(tube([(lo, STRING_THICK * h), (0, STRING_THICK * h), (hi, STRING_THICK * h)], 4, close=False))
    share = 1 - np.where(cord[:, 1] < 0, cord[:, 1] / lo, cord[:, 1] / hi)      # how far each vertex follows the string bone
    cord_w = np.zeros((len(cord), weight.shape[1]))
    cord_w[:, slot[STRING]], cord_w[:, slot["LeftHand"]] = share, 1 - share
    turn_ = facing(f.string_dir)
    add(cord @ turn_.T + f.string_mid, cord_n @ turn_.T, f.wood, cord_w)

    first = len(weight)
    count = sum(len(p) for p in added["POSITION"])
    index = np.concatenate([index, first + np.arange(count).reshape(-1, 3)])
    weight = np.concatenate([weight] + added_weight)
    order = np.argsort(-weight, axis=1)[:, :4]
    top = np.take_along_axis(weight, order, axis=1)
    top /= top.sum(axis=1, keepdims=True)
    order[top == 0] = 0
    attributes = glb.prim["attributes"]
    kinds = {"POSITION": "VEC3", "NORMAL": "VEC3", "TEXCOORD_0": "VEC2", "TANGENT": "VEC4"}
    for k, values in arrays.items():
        attributes[k] = put(glb, np.concatenate([values] + added[k]), kinds[k], target=34962, bounds=k == "POSITION")
    attributes["JOINTS_0"] = put(glb, order, "VEC4", component=5121, target=34962)
    attributes["WEIGHTS_0"] = put(glb, top, "VEC4", target=34962)
    wide = 5125 if len(weight) > 65535 else 5123
    glb.prim["indices"] = put(glb, index.reshape(-1, 1), "SCALAR", component=wide, target=34963)
    return count


def transplant(glb, source):
    """Copy the source file's animations onto glb's nodes of the same names."""
    here = {n.get("name"): i for i, n in enumerate(glb.doc["nodes"])}
    glb.doc["animations"] = []
    for animation in source.doc.get("animations", []):
        channels, samplers, inputs = [], [], {}
        for channel in animation["channels"]:
            sampler = animation["samplers"][channel["sampler"]]
            if sampler["input"] not in inputs:
                inputs[sampler["input"]] = put(glb, source.get(sampler["input"]), "SCALAR", bounds=True)
            kind = source.doc["accessors"][sampler["output"]]["type"]
            samplers.append({"input": inputs[sampler["input"]], "output": put(glb, source.get(sampler["output"]), kind),
                             "interpolation": sampler.get("interpolation", "LINEAR")})
            name = source.doc["nodes"][channel["target"]["node"]].get("name")
            channels.append({"sampler": len(samplers) - 1, "target": {"node": here[name], "path": channel["target"]["path"]}})
        glb.doc["animations"].append({**{k: v for k, v in animation.items() if k not in ("channels", "samplers")},
                                      "channels": channels, "samplers": samplers})


# ---- the attack -----------------------------------------------------------------------------------------------

def ramp(t, a, b):
    """0 before a, 1 after b, eased between."""
    s = np.clip((t - a) / max(b - a, 1e-9), 0, 1)
    return s * s * (3 - 2 * s)


def window(t, span):
    """0 outside the span's ends, 1 between its two middle times, eased."""
    return ramp(t, span[0], span[1]) * (1 - ramp(t, span[2], span[3]))


def between(a, b):
    """The least rotation (matrix) taking direction a to direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    axis = np.cross(a, b)
    sin, cos = np.linalg.norm(axis), float(a @ b)
    if sin < 1e-9:
        return np.eye(3)
    return about(axis / sin, np.arctan2(sin, cos))


def about(axis, angle):
    return matrix(np.zeros(3), turn(np.asarray(axis, float), np.array(angle)))[:3, :3]


def unit(v):
    return np.asarray(v, float) / np.linalg.norm(v)


class Pose:
    """Local translation, rotation and scale of every node at every key, and the world matrices they give."""

    def __init__(self, glb, keys):
        nodes = glb.doc["nodes"]
        self.above = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
        depth = lambda i: 0 if i not in self.above else 1 + depth(self.above[i])
        self.order = sorted(range(len(nodes)), key=depth)
        self.t = np.tile(np.array([n.get("translation", [0, 0, 0]) for n in nodes], float), (keys, 1, 1))
        self.q = np.tile(np.array([n.get("rotation", [0, 0, 0, 1]) for n in nodes], float), (keys, 1, 1))
        self.s = np.tile(np.array([n.get("scale", [1, 1, 1]) for n in nodes], float), (keys, 1, 1))
        self.at = {n.get("name", "").split(":")[-1]: i for i, n in enumerate(nodes)}

    def world(self):
        local = matrix(self.t, self.q, self.s)
        out = np.empty_like(local)
        for i in self.order:
            out[:, i] = out[:, self.above[i]] @ local[:, i] if i in self.above else local[:, i]
        return out

    def turn_to(self, world, k, name, rotation):
        """Set the node's local rotation at key k so that its world rotation becomes the given matrix."""
        i = self.at[name]
        self.q[k, i] = quaternion(world[k, self.above[i], :3, :3].T @ rotation)


def sample(clip, at):
    """The clip's local rotations and translations at the given times."""
    k = np.clip(np.searchsorted(clip.times, at, side="right") - 1, 0, len(clip.times) - 2)
    share = np.clip((at - clip.times[k]) / (clip.times[k + 1] - clip.times[k]), 0, 1)
    q = np.stack([slerp(clip.q[i], clip.q[i + 1], s) for i, s in zip(k, share)])
    t = clip.t[k] + share[:, None, None] * (clip.t[k + 1] - clip.t[k])
    return q, t


def path(points, ticks, stops, now):
    """A point on the smooth curve through the points, which are passed at the given ticks, pausing at the stops."""
    n = len(points)
    i = int(np.clip(np.searchsorted(ticks, now, side="right") - 1, 0, n - 2))
    s = float(np.clip((now - ticks[i]) / (ticks[i + 1] - ticks[i]), 0, 1))
    if stops[i] and stops[i + 1]:
        s = s * s * (3 - 2 * s)
    elif stops[i]:
        s = 1.5 * s * s - 0.5 * s ** 3
    elif stops[i + 1]:
        s = 1 - (1.5 * (1 - s) ** 2 - 0.5 * (1 - s) ** 3)
    p0, p1, p2, p3 = points[max(i - 1, 0)], points[i], points[i + 1], points[min(i + 2, n - 1)]
    m1 = np.zeros(3) if stops[i] else (p2 - p0) / 2
    m2 = np.zeros(3) if stops[i + 1] else (p3 - p1) / 2
    return ((2 * s ** 3 - 3 * s ** 2 + 1) * p1 + (s ** 3 - 2 * s ** 2 + s) * m1
            + (-2 * s ** 3 + 3 * s ** 2) * p2 + (s ** 3 - s ** 2) * m2), i, s


class Arm:
    """A two-bone arm: its rest measures, and the bone rotations that put its end at a goal."""

    def __init__(self, f, upper, fore, end):
        self.upper, self.fore = upper, fore
        s0, e0 = f.rest[upper][:3, 3], f.rest[fore][:3, 3]
        self.a, self.b = np.linalg.norm(e0 - s0), np.linalg.norm(end - e0)
        u0, f0 = (e0 - s0) / self.a, (end - e0) / self.b
        n0 = unit(np.cross(u0, f0))                 # the elbow's hinge
        self.frame_u, self.frame_f = np.stack([u0, n0, np.cross(u0, n0)], 1), np.stack([f0, n0, np.cross(f0, n0)], 1)
        self.rest_u, self.rest_f = f.rest[upper][:3, :3], f.rest[fore][:3, :3]

    def reach(self, top, goal, bend):
        """(world rotation of the upper bone, of the lower bone, where the end comes, how far short of the goal)."""
        a, b = self.a, self.b
        far = np.linalg.norm(goal - top)
        near = np.clip(far, abs(a - b) * 1.02, (a + b) * 0.999)
        along = (goal - top) / far
        x = (a * a - b * b + near * near) / (2 * near)
        aside = unit(bend - along * (bend @ along))
        elbow = top + along * x + aside * np.sqrt(max(a * a - x * x, 0.0))
        end = top + along * near
        u, v, n = unit(elbow - top), unit(end - elbow), unit(np.cross(aside, along))
        return (np.stack([u, n, np.cross(u, n)], 1) @ self.frame_u.T @ self.rest_u,
                np.stack([v, n, np.cross(v, n)], 1) @ self.frame_f.T @ self.rest_f, end, max(far - (a + b) * 0.999, 0.0))


def shoot(glb, f, plain, seconds, report=False):
    """Build the attack on the equipped file from the plain attack's motion; returns what was done, in words."""
    h, notes = f.height, []
    source = Clip(plain, plain.doc["animations"][0])
    count = int(round(seconds * RATE)) + 1
    time = np.linspace(0, seconds, count)
    tick = time * 16 * (TICKS / (seconds * 16) if TICKS else 1)
    pose = Pose(glb, count)
    names = [n.get("name") for n in plain.doc["nodes"]]
    here = [next(i for i, n in enumerate(glb.doc["nodes"]) if n.get("name") == name) for name in names]
    warped = np.interp(tick, [w[0] for w in WARP], [w[1] for w in WARP])
    kernel = np.ones(7) / 7                                              # round the corners of the retiming
    warped = np.convolve(np.pad(warped, 3, mode="edge"), kernel, mode="valid")
    warped[0], warped[-1] = WARP[0][1], WARP[-1][1]
    q, t = sample(source, warped / 16 * source.times[-1] / (WARP[-1][1] / 16))
    pose.q[:, here], pose.t[:, here] = q, t
    plain_pose = copy.deepcopy(pose)

    at = pose.at
    rest_turn = {name: m[:3, :3] for name, m in f.rest.items()}
    carried = lambda world, k, name, point: (world[k, at[name]] @ np.linalg.inv(f.rest[name]) @ np.append(point, 1))[:3]
    turned = lambda world, k, name, direction: world[k, at[name], :3, :3] @ rest_turn[name].T @ direction

    # 1. the body turns side-on, so that the bow points where the model faces
    world = pose.world()
    full = (tick >= AIM[1]) & (tick <= AIM[2])
    aims = np.array([turned(world, k, "LeftHand", f.aim) for k in np.flatnonzero(full)])
    mean = aims.mean(0)
    angle = -np.arctan2(mean[0], mean[2])
    hips = at["Hips"]
    feet = (f.rest["LeftFoot"][:3, 3] + f.rest["RightFoot"][:3, 3]) / 2
    for k in range(count):
        share = window(tick[k], TURN)
        spin = turn(np.array([0.0, 1, 0]), np.array(angle * share))
        pose.q[k, hips] = product(spin, pose.q[k, hips])
        pose.t[k, hips] = feet + about([0, 1, 0], angle * share) @ (pose.t[k, hips] - feet)
    notes.append(f"body turns {np.degrees(angle):.0f} degrees about the feet")

    # 2. the bow is held nearer the body while the arrow is laid on, and pushed out as the string is drawn
    world = pose.world()
    bow_arm = Arm(f, "LeftArm", "LeftForeArm", f.rest["LeftHand"][:3, 3])
    for k in range(count):
        share = window(tick[k], NEAR)
        if share <= 0:
            continue
        top, elbow, wrist = (world[k, at[name], :3, 3] for name in ("LeftArm", "LeftForeArm", "LeftHand"))
        bend = elbow - top if np.linalg.norm(np.cross(elbow - top, wrist - top)) > 1e-4 else np.array([0.0, -1, 0])
        inward = unit(world[k, at["RightArm"], :3, 3] - top) * NEAR_ACROSS * h * share
        turn_u, turn_f, _, _ = bow_arm.reach(top, top + (wrist - top) * (1 - (1 - NEAR_SHARE) * share) + inward, bend)
        hand_turn = world[k, at["LeftHand"], :3, :3]
        mine = [quaternion(world[k, at["LeftShoulder"], :3, :3].T @ turn_u), quaternion(turn_u.T @ turn_f),
                quaternion(turn_f.T @ hand_turn)]
        for name, value in zip(("LeftArm", "LeftForeArm", "LeftHand"), mine):
            pose.q[k, at[name]] = slerp(pose.q[k, at[name]], value, share)

    # 3. the bow hand holds the bow exactly on the target, level
    world = pose.world()
    target = np.array([0.0, 0, 1])
    worst = 0.0
    for k in range(count):
        share = window(tick[k], AIM)
        if share <= 0:
            continue
        now, limb = turned(world, k, "LeftHand", f.aim), turned(world, k, "LeftHand", f.up)
        stood = np.stack([target, [0.0, 1, 0], np.cross(target, [0.0, 1, 0])], 1) @ np.stack([now, limb, np.cross(now, limb)], 1).T
        fix = slerp(quaternion(between(now, target)), quaternion(stood), UPRIGHT)      # on the target, and nearly upright
        if share >= 1:
            worst = max(worst, np.degrees(2 * np.arccos(np.clip(abs(fix[3]), 0, 1))))
        fix = matrix(np.zeros(3), slerp(np.array([0.0, 0, 0, 1]), fix, share))[:3, :3]
        pose.turn_to(world, k, "LeftHand", fix @ world[k, at["LeftHand"], :3, :3])
    notes.append(f"bow hand turned up to {worst:.0f} degrees to hold the bow on the target and upright")

    # 4. the head turns to the target
    world = pose.world()
    most = 0.0
    for k in range(count):
        share = window(tick[k], LOOK)
        if share <= 0:
            continue
        face = turned(world, k, "Head", np.array([0.0, 0, 1]))
        chest = turned(world, k, "Spine2", np.array([0.0, 0, 1]))
        need = -np.arctan2(face[0], face[2])
        from_chest = np.arctan2(face[0], face[2]) - np.arctan2(chest[0], chest[2])
        from_chest = (from_chest + np.pi) % (2 * np.pi) - np.pi
        after = np.clip(from_chest + need, -np.radians(MOST_LOOK), np.radians(MOST_LOOK))
        need = (after - from_chest) * share
        most = max(most, abs(np.degrees(need)))
        neck = about([0, 1, 0], need / 2) @ world[k, at["Neck"], :3, :3]
        head_ = about([0, 1, 0], need) @ world[k, at["Head"], :3, :3]
        pose.turn_to(world, k, "Neck", neck)
        pose.q[k, at["Head"]] = quaternion(neck.T @ head_)
    notes.append(f"head turned up to {most:.0f} degrees more towards the target")

    # 5. the right shoulder keeps still while the arm works, so the quiver does
    shoulder = at["RightShoulder"]
    rest_q = np.array(glb.doc["nodes"][shoulder].get("rotation", [0, 0, 0, 1]), float)
    for k in range(count):
        pose.q[k, shoulder] = slerp(pose.q[k, shoulder], rest_q, window(tick[k], ARM))

    # 6. the right arm: to the quiver, out with the arrow, to the string, the draw
    world = pose.world()
    drawn = int(np.flatnonzero(tick >= T_FULL)[0])
    elbow = world[drawn, at["LeftForeArm"], :3, 3] - carried(world, drawn, "LeftHand", f.grip)
    away = -np.sign(turned(world, drawn, "LeftHand", f.beside) @ elbow)      # the side of the bow away from the bow arm
    rest_point = f.grip + f.beside * away * BESIDE * h                       # where the arrow passes the bow
    plain_world = plain_pose.world()
    upper, fore, hand = at["RightArm"], at["RightForeArm"], at["RightHand"]
    g0 = f.grasp
    arm = Arm(f, "RightArm", "RightForeArm", g0)
    length, hold = LENGTH * h, HOLD * h
    pull = length - f.brace - PAST_BOW * h                               # how far the string comes back
    ticks = np.array([0.0, 2.4, T_GRAB, T_UP, T_FRONT, T_LOW, T_NOCK, T_FULL, T_LOOSE, T_FLUNG, 19.0])
    stops = [True, False, True, False, False, False, True, True, True, True, True]
    elbows = [ELBOW["rest"], ELBOW["quiver"], ELBOW["quiver"], ELBOW["quiver"], ELBOW["front"], ELBOW["front"],
              ELBOW["front"], ELBOW["draw"], ELBOW["draw"], ELBOW["flung"], ELBOW["flung"]]
    string_at = np.zeros(count)                                          # how far the string is drawn
    nock, point = np.zeros((count, 3)), np.zeros((count, 3))            # the arrow's nock and the way it points
    whole = np.ones(count)                                               # the share of the arrow's length that shows
    held = np.zeros(count, bool)
    short = 0.0
    for k in range(count):
        now = tick[k]
        aim = turned(world, k, "LeftHand", f.aim)
        string_mid = carried(world, k, "LeftHand", f.string_mid)
        onto = unit(carried(world, k, "LeftHand", rest_point) - string_mid)      # along the arrow as it lies on the bow
        mouth = carried(world, k, "RightShoulder", f.mouth - f.quiver * QUIVER_RIM * h)
        chest = lambda p: carried(world, k, "Spine2", np.array(p) * h)
        points = [carried(plain_world, k, "RightHand", g0), chest(OUT_FRONT),
                  carried(world, k, "RightShoulder", f.nock + f.quiver * hold), chest(ABOVE), chest(IN_FRONT), chest(LOWERED),
                  string_mid + onto * hold, string_mid + onto * hold - aim * pull, string_mid + onto * hold - aim * pull,
                  chest(FLUNG), chest(FLUNG)]
        goal, i, s = path(points, ticks, stops, now)
        if T_NOCK <= now < T_LOOSE:
            string_at[k] = pull * ramp(now, T_NOCK, T_FULL)
            goal = string_mid + onto * hold - aim * string_at[k]
        with_chest = world[k, at["Spine2"], :3, :3] @ rest_turn["Spine2"].T
        hints = [unit(with_chest @ np.array(v) if frame == "chest" else v) for frame, v in (elbows[i], elbows[i + 1])]
        bend = unit((1 - s) * hints[0] + s * hints[1])
        turn_u, turn_f, grasp, missed = arm.reach(world[k, upper, :3, 3], goal, bend)
        short = max(short, missed)
        turn_h = turn_f @ rest_turn["RightForeArm"].T @ rest_turn["RightHand"]
        mine = [quaternion(world[k, shoulder, :3, :3].T @ turn_u), quaternion(turn_u.T @ turn_f), quaternion(turn_f.T @ turn_h)]
        share = window(now, ARM)
        for node, value in zip((upper, fore, hand), mine):
            pose.q[k, node] = slerp(pose.q[k, node], value, share)

        # the arrow, while it is in the hand
        held[k] = T_GRAB <= now < T_LOOSE
        if not held[k]:
            continue
        if now < T_FRONT:                               # sliding out through the quiver's mouth
            point[k] = unit(mouth - grasp)
            out = np.linalg.norm(mouth - grasp) + hold
            tilt = np.linalg.norm(np.cross(point[k], turned(world, k, "RightShoulder", f.quiver)))
            whole[k] = left = np.clip((out + min(length - out, TUBE * h / max(tilt, 1e-3))) / length, 0.2, 1)
        elif now < T_NOCK:
            whole[k] = left + (1 - left) * ramp(now, T_FRONT, T_LOW)                              # swung forward under the hand onto the bow
            swing = ramp(now, T_FRONT, T_NOCK)
            start = unit(mouth - chest(IN_FRONT))
            low = world[k, at["Spine2"], :3, :3] @ rest_turn["Spine2"].T @ unit([0.1, -0.85, 0.5])
            first = slerp_direction(start, low, min(swing * 2, 1))
            point[k] = slerp_direction(first, onto, max(swing * 2 - 1, 0)) if swing > 0.5 else first
        else:
            point[k] = onto
        nock[k] = grasp - point[k] * hold
        if now >= T_NOCK:
            nock[k] = string_mid - aim * string_at[k]           # on the string
    if short > 0:
        notes.append(f"the hand falls {short / h * 100:.1f}% of the height short of its goal at the worst key")

    # 7. the arrow and the string
    world = pose.world()
    arrow, string = at[ARROW], at[STRING]
    rest_arrow = (pose.t[0, arrow].copy(), pose.q[0, arrow].copy())
    loose = int(np.flatnonzero(tick >= T_LOOSE)[0])
    gone = 1e-4
    turn_now = None
    for k in range(count):
        if held[k]:
            if turn_now is None:
                turn_now = world[k, at["RightShoulder"], :3, :3] @ rest_turn["RightShoulder"].T @ rest_turn[ARROW]
            turn_now = between(turn_now[:, 1], point[k]) @ turn_now
            place, last = nock[k], (nock[k], turn_now)
            pose.s[k, arrow] = (1, whole[k], 1)
        elif loose <= k < loose + 3:                    # loosed: it leaves along the aim
            place = last[0] + np.array([0.0, 0, 1]) * FLIGHT * h * (k - loose + 1)
            turn_now = between(last[1][:, 1], [0, 0, 1]) @ last[1]
        else:
            if k >= loose and k < count - 1:
                pose.s[k, arrow] = gone                 # away until the clip's last key puts it back in the quiver
            continue
        parent = world[k, pose.above[arrow]]
        local = np.linalg.inv(parent)
        pose.t[k, arrow] = local[:3, :3] @ place + local[:3, 3]
        pose.q[k, arrow] = quaternion(local[:3, :3] @ turn_now)
    back = rest_turn["LeftHand"].T @ -f.aim                               # the string bone moves in the bow hand's frame
    pose.t[:, string] += np.outer(string_at, back)
    notes.append(f"string drawn {pull / h * 100:.0f}% of the height; arrow loosed at {time[loose]:.2f} s")

    # 8. write the clip
    stamp = put(glb, time.astype("f4"), "SCALAR", bounds=True)
    channels, samplers = [], []

    def channel(node, kind, values):
        samplers.append({"input": stamp, "output": put(glb, values, "VEC4" if kind == "rotation" else "VEC3"),
                         "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": kind}})

    for q_ in (pose.q,):                                                  # keep neighbouring keys on the same side
        for k in range(1, count):
            flip = (q_[k] * q_[k - 1]).sum(-1) < 0
            q_[k][flip] *= -1
    moving = {(c["target"]["node"], c["target"]["path"]) for c in plain.doc["animations"][0]["channels"]}
    for old, node in enumerate(here):
        if (old, "translation") in moving:
            channel(node, "translation", pose.t[:, node])
        if (old, "rotation") in moving:
            channel(node, "rotation", pose.q[:, node])
    for kind, values in (("translation", pose.t), ("rotation", pose.q), ("scale", pose.s)):
        channel(arrow, kind, values[:, arrow])
    channel(string, "translation", pose.t[:, string])
    glb.doc["animations"] = [{"name": "Attack", "channels": channels, "samplers": samplers,
                              "extras": {"source": "plain attack, rebuilt by nock_arrow.py", "notes": notes}}]
    if report:
        notes += clearance(glb, f, pose, tick, held)
    return notes


def slerp_direction(a, b, share):
    """From direction a towards direction b by share, along the great circle."""
    angle = np.arccos(np.clip(a @ b, -1, 1))
    if angle < 1e-6:
        return b
    return unit(np.sin((1 - share) * angle) * a + np.sin(share * angle) * b)


def clearance(glb, f, pose, tick, held):
    """How near the held arrow's shaft comes to the body: lines for the keys where a point of it is inside."""
    h = f.height
    skin = glb.doc["skins"][0]
    inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    world_all = pose.world()
    world = world_all[:, skin["joints"]] @ inverse
    pos, normal = glb.attr("POSITION").astype(float), glb.attr("NORMAL").astype(float)
    weight = dense_weights(glb)
    names = [glb.doc["nodes"][n]["name"].split(":")[-1] for n in skin["joints"]]
    own = weight[:, names.index(ARROW)] + weight[:, names.index(STRING)] > 0
    quiver = (pos[:, 2] < QUIVER_TOP["behind"] * h) & (pos[:, 0] < 0.02 * h) & (pos[:, 1] > 0.6 * h)
    hands = weight[:, names.index("RightHand")] + weight[:, names.index("LeftHand")] > 0.5
    body = np.flatnonzero(~own & ~quiver & ~hands)
    arrow = pose.at[ARROW]
    lines = []
    for k in np.flatnonzero(held):
        mats = np.einsum("vj,jab->vab", weight[body], world[k])
        p = np.einsum("vab,vb->va", mats[:, :3, :3], pos[body]) + mats[:, :3, 3]
        nrm = np.einsum("vab,vb->va", mats[:, :3, :3], normal[body])
        m = world_all[k, arrow]
        deepest, where = 0.0, None
        tube = world_all[k, pose.at["RightShoulder"]] @ np.linalg.inv(f.rest["RightShoulder"])
        mouth = (tube @ np.append(f.mouth, 1))[:3]
        down = tube[:3, :3] @ f.quiver
        for share in np.linspace(0.12, 1.0, 12):
            spot = (m @ [0, LENGTH * h * share, 0, 1])[:3]
            depth = (spot - mouth) @ down
            if depth > -0.01 * h and np.linalg.norm(spot - mouth - down * depth) < 0.035 * h:
                continue                                # still in the quiver
            d = np.linalg.norm(p - spot, axis=1)
            near = d.argmin()
            inside = -(spot - p[near]) @ unit(nrm[near])
            if d[near] < 0.04 * h and inside > deepest:
                deepest, where = inside, (share, names[weight[body[near]].argmax()])
        if deepest > 0.004 * h:
            lines.append(f"tick {tick[k]:.1f}: arrow {deepest / h * 100:.1f}% of the height inside the body "
                         f"at {where[0]:.0%} of its length, by {where[1]}")
    return lines or ["the held arrow stays outside the body at every key"]


# ---- main ---------------------------------------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("--models", type=Path, default=Path("assets/models"))
    ap.add_argument("--report", action="store_true", help="list the keys where the held arrow enters the body")
    a = ap.parse_args()
    globals().update(CREATURES.get(a.name, {}))

    kept = a.models / "source"
    kept.mkdir(exist_ok=True)
    for kind in ("rigged", "attack"):
        plain, now = kept / f"{a.name}_{kind}_plain.glb", a.models / f"{a.name}_{kind}.glb"
        if not plain.exists():
            assert not any(n.get("name") == ARROW for n in Glb(now).doc["nodes"]), \
                f"{now.name} already has an arrow and {plain} is missing: there is no plain file to start from"
            shutil.copy2(now, plain)
            print(f"kept the original {now.name} as {plain}")
    base = Glb(kept / f"{a.name}_rigged_plain.glb")
    plain_attack = Glb(kept / f"{a.name}_attack_plain.glb")
    f = fit(base, plain_attack)
    h = f.height
    print(f"string {np.linalg.norm(f.string_ends[1] - f.string_ends[0]) / h * 100:.0f}% of the height long, "
          f"{len(f.old_string)} old vertices; grip {f.brace / h * 100:.1f}% in front of it; "
          f"quiver top: {int((f.quiver_top > 0).sum())} vertices moved from head to shoulder; "
          f"colours: wood {f.colours[0].round()}, feather {f.colours[1].round()}")
    added = equip(base, f)
    seconds = plain_attack.get(plain_attack.doc["animations"][0]["samplers"][0]["input"]).max()

    def write(glb, clip):
        pack(glb)
        out = a.models / f"{a.name}_{clip}.glb"
        glb.save(out)
        print(f"{out.name}: {out.stat().st_size / 1e6:.1f} MB, {len(glb.doc['nodes'])} nodes, "
              f"{[x['name'] for x in glb.doc.get('animations', [])]}")

    for clip in CLIPS:
        now = a.models / f"{a.name}_{clip}.glb"
        if now.exists():
            out = copy.deepcopy(base)
            transplant(out, Glb(now))
            write(out, clip)
    attack = copy.deepcopy(base)
    for line in shoot(attack, f, plain_attack, float(seconds), a.report):
        print("  attack:", line)
    write(attack, "attack")
    base.doc.pop("animations", None)
    write(base, "rigged")
    print(f"{added} vertices added for the arrow and the string; {f.flakes} loose flakes dropped")


if __name__ == "__main__":
    main()
