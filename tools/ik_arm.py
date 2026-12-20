"""Place a hand and aim what it holds, by two-bone IK on top of a clip.

    ik_arm.py <clip.glb> [--out o.glb] --side Right
        [--hand S X Y Z ...]      at share S the wrist goes to X Y Z (mesh frame: x = character's left, y up, z forward)
        [--offset S DX DY DZ ...] at share S the wrist moves by DX DY DZ from where the clip has it
        [--aim S X Y Z ...]       at share S the held weapon points along X Y Z (from the hand to its far end)
        [--grip S F ...]          at share S this hand goes onto the OTHER hand's weapon, F of the way along it
        [--ease 0.12] [--keep-twist]
Each kind of target is interpolated between its moments (smoothstep) and faded out over --ease of the clip before
its first and after its last moment. The elbow keeps the side it bends to in the clip. Rewrites the rotation keys of
the arm, forearm and hand in place (or into --out)."""
import argparse, sys
import numpy as np
from add_clip import quaternion
from fix_rig import Glb, plan
from steady_weapon import Clip, times

ap = argparse.ArgumentParser()
ap.add_argument("clip"); ap.add_argument("--out")
ap.add_argument("--side", default="Right")
ap.add_argument("--hand", nargs=4, type=float, action="append", default=[])
ap.add_argument("--offset", nargs=4, type=float, action="append", default=[])
ap.add_argument("--aim", nargs=4, type=float, action="append", default=[])
ap.add_argument("--grip", nargs=2, type=float, action="append", default=[])
ap.add_argument("--ease", type=float, default=0.12)
ap.add_argument("--roll", type=float, default=0, help="most degrees the forearm may roll about its axis to aim")
ap.add_argument("--bend", type=float, default=180, help="most degrees the wrist may turn to aim, after the roll")
ap.add_argument("--pole", nargs=3, type=float, help="elbow points this way where the clip gives no clear bend")
ap.add_argument("--frame", help="--hand, --offset and --aim are given in the rest pose and move with this bone (e.g. Spine2)")
ap.add_argument("--world-aim", action="store_true", help="with --frame: --aim stays in the mesh frame")
ap.add_argument("--leg", action="store_true", help="place the ankle (UpLeg, Leg, Foot) instead of the wrist; --hand gives the ankle")
a = ap.parse_args()

glb = Glb(a.clip)
anim = glb.doc["animations"][0]
skin = glb.doc["skins"][0]
nodes = glb.doc["nodes"]
names = {nodes[n].get("name", "").split(":")[-1]: n for n in range(len(nodes))}
inverse = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
held = plan(glb)[3]
clip = Clip(glb, anim)
u = clip.times / clip.times[-1]
K = len(u)

def unit(v):
    v = np.asarray(v, float); n = np.linalg.norm(v, axis=-1, keepdims=True); return v / np.maximum(n, 1e-12)

def track(points, vector=False):
    """(share, value) moments -> per key value and fade weight."""
    pts = sorted(points, key=lambda p: p[0])
    s = np.array([p[0] for p in pts]); v = np.array([p[1:] for p in pts], float)
    out = np.empty((K, v.shape[1])); w = np.zeros(K)
    for k, x in enumerate(u):
        if x <= s[0]:
            out[k] = v[0]; f = 1 - (s[0] - x) / a.ease
        elif x >= s[-1]:
            out[k] = v[-1]; f = 1 - (x - s[-1]) / a.ease
        else:
            i = min(np.searchsorted(s, x, side="right") - 1, len(s) - 2)
            t = (x - s[i]) / (s[i + 1] - s[i]); t = t * t * (3 - 2 * t)
            if vector:
                d0, d1 = unit(v[i]), unit(v[i + 1]); ang = np.arccos(np.clip(d0 @ d1, -1, 1))
                out[k] = d0 if ang < 1e-6 else (np.sin((1 - t) * ang) * d0 + np.sin(t * ang) * d1) / np.sin(ang)
            else:
                out[k] = v[i] + t * (v[i + 1] - v[i])
            f = 1.0
        f = np.clip(f, 0, 1); w[k] = f * f * (3 - 2 * f)
    return out, w

def rot(m):
    m = m[..., :3, :3]
    return m / np.linalg.norm(m, axis=-2, keepdims=True)

def qmat(q):
    from steady_weapon import matrix
    return matrix(np.zeros(3), q)[:3, :3]

def between(a_, b_):
    """Smallest rotation matrix taking direction a_ to b_."""
    a_, b_ = unit(a_), unit(b_)
    c = np.cross(a_, b_); s = np.linalg.norm(c); cos = np.clip(a_ @ b_, -1, 1)
    if s < 1e-9:
        if cos > 0: return np.eye(3)
        perp = unit(np.cross(a_, [1, 0, 0] if abs(a_[0]) < 0.9 else [0, 1, 0]))
        return 2 * np.outer(perp, perp) - np.eye(3)
    k = c / s; K_ = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    ang = np.arctan2(s, cos)
    return np.eye(3) + np.sin(ang) * K_ + (1 - np.cos(ang)) * K_ @ K_

side = a.side
other = "Left" if side == "Right" else "Right"
arm, fore, hand = names[side + "Arm"], names[side + "ForeArm"], names[side + "Hand"]
if a.leg:
    arm, fore, hand = names[side + "UpLeg"], names[side + "Leg"], names[side + "Foot"]

def weapon_axis(sd):
    """(hand joint node, axis in the hand's frame from the hand to the far end, length)."""
    if sd not in held:
        return None
    j, _, mask = held[sd]
    pos = glb.attr("POSITION")[mask].astype(float)
    local = pos @ inverse[j][:3, :3].T + inverse[j][:3, 3]
    ax = np.linalg.svd(local - local.mean(0), full_matrices=False)[2][0]
    proj = local @ ax
    if abs(proj.max()) < abs(proj.min()):
        ax, proj = -ax, -proj
    return skin["joints"][j], ax, proj.min(), proj.max()

world = clip.world()
S = world[:, arm, :3, 3]; E0 = world[:, fore, :3, 3]; H0 = world[:, hand, :3, 3]
L1 = np.linalg.norm(E0 - S, axis=1).mean(); L2 = np.linalg.norm(H0 - E0, axis=1).mean()

# the skinning matrix of the --frame bone: takes a rest-pose point to where it is at each key
if a.frame:
    fj = skin["joints"].index(names[a.frame])
    M = world[:, names[a.frame]] @ inverse[fj]
    Mr = rot(M)
else:
    M = np.tile(np.eye(4), (K, 1, 1)); Mr = M[:, :3, :3]
T = H0.copy()
if a.hand:
    tgt, w = track([(p[0], *p[1:]) for p in a.hand])
    tgt = np.einsum("kij,kj->ki", M[:, :3, :3], tgt) + M[:, :3, 3]
    T = H0 + w[:, None] * (tgt - H0)
if a.grip:
    wa = weapon_axis(other)
    assert wa, f"the {other.lower()} hand holds nothing"
    wnode, wax, lo, hi = wa
    frac, w = track([(p[0], p[1]) for p in a.grip])
    local_pt = wax[None, :] * (lo + frac[:, 0:1] * (hi - lo))
    point = np.einsum("kij,kj->ki", world[:, wnode, :3, :3], local_pt) + world[:, wnode, :3, 3]
    T = T + w[:, None] * (point - T)
# offsets come last, so they also move a --grip target (e.g. the wrist just below the staff, not on its axis)
if a.offset:
    off, w = track([(p[0], *p[1:]) for p in a.offset]); T = T + w[:, None] * np.einsum("kij,kj->ki", Mr, off)

aim_dir, aim_w = (None, None)
if a.aim:
    aim_dir, aim_w = track([(p[0], *p[1:]) for p in a.aim], vector=True)
    if not a.world_aim:
        aim_dir = np.einsum("kij,kj->ki", Mr, aim_dir)

newq = {n: clip.q[:, n].copy() for n in (arm, fore, hand)}
rolls, bends = [], []
prev_raw = None
for k in range(K):
    s_, e0, h0, t = S[k], E0[k], H0[k], T[k]
    d = np.linalg.norm(t - s_)
    d = np.clip(d, abs(L1 - L2) * 1.001 + 1e-6, (L1 + L2) * 0.999)
    n2 = unit(t - s_); t = s_ + n2 * d
    n0 = unit(h0 - s_)
    pole = (e0 - s_) - ((e0 - s_) @ n0) * n0
    if np.linalg.norm(pole) < 0.02 * L1 and a.pole:
        pole = np.array(a.pole, float)
    pole = pole - (pole @ n2) * n2
    pole = unit(pole) if np.linalg.norm(pole) > 1e-9 else unit(np.cross(n2, [1, 0, 0]))
    along = (L1 * L1 - L2 * L2 + d * d) / (2 * d)
    e = s_ + n2 * along + pole * np.sqrt(max(L1 * L1 - along * along, 0))
    R1 = between(e0 - s_, e - s_)
    R2 = between(R1 @ (h0 - e0), t - e)
    Wsh = rot(world[k, clip.above[arm]]); Warm = rot(world[k, arm]); Wfore = rot(world[k, fore]); Whand = rot(world[k, hand])
    Warm2 = R1 @ Warm
    Wfore2 = R2 @ R1 @ Wfore
    Whand2 = R2 @ R1 @ Whand
    if aim_dir is not None and not a.leg and held.get(side) and aim_w[k] > 0:
        wnode, wax, lo, hi = weapon_axis(side)
        want = unit(aim_dir[k])
        f = unit(t - e)                                   # the forearm's own axis
        cur = Whand2 @ wax
        # first roll the forearm about its axis (pronation / supination), at most --roll degrees
        cp, wp = cur - (cur @ f) * f, want - (want @ f) * f
        phi = 0.0
        if np.linalg.norm(cp) > 1e-6 and np.linalg.norm(wp) > 1e-6:
            cp, wp = unit(cp), unit(wp)
            phi = np.arctan2(np.cross(cp, wp) @ f, np.clip(cp @ wp, -1, 1))
            # keep the roll continuous from key to key: never jump across the half turn
            if prev_raw is not None:
                phi += 2 * np.pi * np.round((prev_raw - phi) / (2 * np.pi))
            prev_raw = phi
            phi = np.clip(phi, -np.radians(a.roll), np.radians(a.roll)) * aim_w[k]
        Kf = np.array([[0, -f[2], f[1]], [f[2], 0, -f[0]], [-f[1], f[0], 0]])
        Rroll = np.eye(3) + np.sin(phi) * Kf + (1 - np.cos(phi)) * Kf @ Kf
        Wfore2 = Rroll @ Wfore2
        Whand2 = Rroll @ Whand2
        # then bend the wrist for what is left
        cur = Whand2 @ wax
        R3full = between(cur, want)
        ang = np.arccos(np.clip((np.trace(R3full) - 1) / 2, -1, 1))
        if ang > 1e-6:
            axis = np.array([R3full[2, 1] - R3full[1, 2], R3full[0, 2] - R3full[2, 0], R3full[1, 0] - R3full[0, 1]]) / (2 * np.sin(ang))
            ang = min(ang, np.radians(a.bend)) * aim_w[k]
            Kx = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
            Whand2 = (np.eye(3) + np.sin(ang) * Kx + (1 - np.cos(ang)) * Kx @ Kx) @ Whand2
        rolls.append(np.degrees(phi)); bends.append(np.degrees(np.arccos(np.clip(unit(Whand2 @ wax) @ f, -1, 1))))
    newq[arm][k] = quaternion(Wsh.T @ Warm2)
    newq[fore][k] = quaternion(Warm2.T @ Wfore2)
    newq[hand][k] = quaternion(Wfore2.T @ Whand2)

for n, q in newq.items():
    # keep the sign continuous
    for k in range(1, K):
        if q[k] @ q[k - 1] < 0:
            q[k] = -q[k]
    glb.put(clip.output[n], q.astype("f4"))
anim.setdefault("extras", {}).setdefault("ik", []).append({"side": side, "hand": a.hand, "offset": a.offset, "aim": a.aim, "grip": a.grip, "ease": a.ease})
glb.save(a.out or a.clip)
clip2 = Clip(glb, anim); w2 = clip2.world()
err = np.linalg.norm(w2[:, hand, :3, 3] - T, axis=1)
print(f"{a.out or a.clip}: {side.lower()} arm placed; wrist error max {err.max():.3f} (reach clamps where the target is out of reach)")
if rolls:
    print(f"   forearm roll {min(rolls):.0f}..{max(rolls):.0f} deg; weapon to forearm {min(bends):.0f}..{max(bends):.0f} deg (grip is ~80-95)")
