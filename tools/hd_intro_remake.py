#!/usr/bin/env python3
"""A 2K remake of the Might and Magic VI introduction movie (extracted/videos/mm6intro.smk).

Unlike tools/hd_intro.py, which enlarges the movie as it is, this rebuilds every shot
with generative models (run through ElevenLabs, flow "MM6 intro 2K — remake"), keeping
the same shots, order, action, characters and camera moves, cut to the original's timing
so that the original sound track (music and narration) still fits.  The shots and their
frame ranges are in tools/hd_intro_shots.json.

Method
------
1. Reference boards: frames of the original, enlarged x4 (Lanczos, or crops of the Topaz
   upscale once it exists), pasted six to a board per character (`boards`).
2. Asset sheets, one per recurring character or set, made by Gemini "nano banana 3"
   (2K, 16:9) from a board, in one remake style (STYLE below).  Every keyframe and every
   video of a shot is fed the sheets of who is in it.
3. Keyframes: for each shot, the original frame at its start (and, for shots whose
   camera travels far, its end) is redrawn by nano banana 3 as a 16:9 frame in the remake
   style, widened to 16:9 rather than cropped, from the frame and the sheets (KEYFRAME
   prompt below plus a description of the shot).
   Canvas method (`canvas`, CANVAS_KEYFRAME prompt): the model is not given the bare 4:3
   frame, because asked to "widen" it, nano banana 3 sometimes stretched the picture
   sideways instead (an oval planet, wide shields, squat heroes).  It gets the frame
   unstretched in the middle of a 16:9 canvas (1920x1440 on 2560x1440) with flat grey
   sides, and is told to use the middle only as a layout guide (same places, sizes and
   proportions, round things stay round), to redraw the whole frame anew and to fill
   the sides.  Saying "keep the middle exactly" made it keep the low-resolution pixels
   in a visible box; even the "redraw" wording did that for the star field of s01a.
   There the stretched first keyframe was squeezed back to 4:3 (`unstretch`), put on
   the grey canvas, and the model filled only the sides (CANVAS_FILL prompt).  That
   squeeze was too much: the model had widened that keyframe by about 1.19, not 4/3, so
   the planet came out an upright egg (0.89 as wide as tall), in the keyframe made from
   it (s01b end) and in both clips.  `unstretch` now takes the factor to undo (measure
   the round thing's width over height); the clips of s01a and s01b are widened back
   by 1.12 in the cut (cut.json "widen"), which crops only star field at the sides.
   Every keyframe is checked with `stretch` (edges of the source frame against the
   middle of the keyframe, as is and squeezed back by 3/4); a STRETCHED verdict is
   redone, and round things (planet, sun, moon, shields, the well) are looked at by
   eye.  The first keyframes were made before this and were checked the same way:
   s01a end, s03b end and s21 start were stretched and were redone, with the clips
   made from them (s01a, s01b, s03b, s04, s21).
4. Video: Kling O3 Pro, 1080p, 16:9, the shortest duration that covers the shot
   (3 s minimum), from the start keyframe (and end keyframe), the sheets as reference
   images, and a prompt describing the action and the camera move of the original shot.
5. Logos and title text are never drawn by a model.  The spans that carry the New
   World Computing logo (s02) and the Might and Magic VI title (s39) are remade as clean
   plates, with no lettering, no logo and no sword (the sword through the planet fades
   out with the logo, so it counts as part of it): the logo and title fade-ins are added
   in post-production.  Their keyframes are made from source frames that have lettering
   over them, so the prompt says to leave all lettering out.  s02 is split into s02a
   (the planet hangs among the stars, a slow push-in) and s02b (the sun rises behind it
   and the camera closes in until the planet fills the lower left, ending on s03a's
   framing).  s39 continues s38 in the same clip; the soft focus and the fade to black
   at its end are done in the assembly, not by the model (cut.json "defocus" and
   "fade_out", timed from the original).  A shot still marked upscale (method
   "upscale" in the shot list, or "upscale": true in cut.json) comes from the Topaz
   upscale (intro_hd/upscale/intro_upscale_2k.mp4), 4:3 in the middle of the 16:9 frame
   over a blurred, darkened copy of itself, cross-faded with the remade shots around it.
6. `assemble` trims every chosen take to its shot (intro_hd/remake/cut.json says which
   take, from where and at what speed), joins the shots with the original's cuts and
   dissolves, scales to 2560x1440 and lays the original audio (audio.flac) underneath.

    python tools/hd_intro_remake.py frames            # source frames -> WORK/frames
    python tools/hd_intro_remake.py boards            # reference boards -> remake/refs
    python tools/hd_intro_remake.py assemble          # remake/intro_remake_2k.mp4
    python tools/hd_intro_remake.py check SHOT TAKE   # original vs take, side by side
    python tools/hd_intro_remake.py canvas N [N ...]  # frame N centred on a 16:9 canvas
    python tools/hd_intro_remake.py stretch KF N      # was keyframe KF stretched from frame N?
    python tools/hd_intro_remake.py unstretch KF F    # keyframe stretched by F squeezed back, on a canvas

Everything it reads and writes is under intro_hd/ (ignored: derived from the game).

Cut notes
---------
The shot list follows the original's cuts, with these exceptions made for the remake:
s01 is split at its end keyframe (s01a flight, s01b planet), and so are s02 (s02a,
s02b) and s22 (s22a: the warrior woman climbs down past the camera; s22b: the camera
draws back to the others climbing down above her); s27 is split at the cross-dissolve
inside it (s27a bruiser at the cave mouth, s27b party with the gargoyle); s16 and s17
are generated as one clip (the fireball fills the screen and becomes the red flash),
and so are s38 and s39 (the night cliff; s39 starts 2.3 s into the clip, cut.json
"offset", so that its two big flashes fall in its first second as in the original).
s34 repeats the castle-window shot of s30 and reuses its clip.  Takes longer than their
shot are trimmed, or sped up where the action came late (cut.json "speed").

Style chosen
------------
High-end stylised 3D CGI as in a modern AAA game cinematic: the 1998 characters'
designs, costumes, colours and heroic proportions kept, rendered with physically based
materials, subsurface-scattered skin, global illumination and volumetric light.  Not
photographic live action (the characters would stop looking like themselves), not anime.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def main_checkout() -> Path:
    """The main checkout (not a worktree): intro_hd/ lives there, like game/ and extracted/."""
    common = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--path-format=absolute",
                             "--git-common-dir"], capture_output=True, text=True)
    return Path(common.stdout.strip()).parent if common.returncode == 0 else ROOT


MAIN = main_checkout()
INTRO = MAIN / "intro_hd"
REMAKE = INTRO / "remake"
SOURCE = INTRO / "source" / "intro_320.mp4"
AUDIO = INTRO / "source" / "audio.flac"
UPSCALE = INTRO / "upscale" / "intro_upscale_2k.mp4"
SHOTS = ROOT / "tools" / "hd_intro_shots.json"
FPS_IN = 50000 / 3333
FPS_OUT = 24
W, H = 2560, 1440

STYLE = ("High-end stylised 3D CGI like a modern AAA fantasy game cinematic; physically "
         "based materials, detailed textures, subsurface-scattered skin, soft global "
         "illumination, natural colour grading, crisp detail, slight cinematic depth of "
         "field. No text, no borders, no watermark.")

SHEET = ("Character design reference sheet for a modern high-quality remake of a 1998 "
         "fantasy game intro movie. The attached image is a board of frames from the "
         "original 1998 CG movie showing {who}. Redraw {them} {layout}, on a plain light "
         "grey studio background, evenly lit, no text, no labels, no frames. {desc} Keep "
         "faces, hair, costumes, colours and body proportions true to the original frames "
         "(the heroic, slightly stylised proportions of the 1998 models), but render them at "
         "modern quality: high-end stylised 3D CGI like a modern AAA fantasy game "
         "cinematic, physically based materials, subsurface-scattered skin, soft studio "
         "lighting, crisp detail. Not photographic live action, not anime, not flat cartoon.")

KEYFRAME = ("Image 1 is a frame of a 1998 CG fantasy game intro movie (4:3, low "
            "resolution). {refs} Recreate image 1 as one 16:9 frame of a modern high-quality "
            "remake of that movie: the very same shot - same camera position, angle and lens, "
            "same composition, the same characters in the same places and poses, the same "
            "set, the same lighting direction and time of day. Widen the view to 16:9 by "
            "showing more of the scene at the left and right; keep everything that is in "
            "image 1 inside the frame, nobody cropped. {desc} Style: " + STYLE)

CANVAS_KEYFRAME = ("Image 1 is a 16:9 layout guide: in its middle a low-resolution frame of a "
                   "1998 CG fantasy game intro movie (4:3), with flat grey bars at the left and "
                   "right. {refs} Paint a brand-new 16:9 frame of a modern high-quality remake "
                   "of that shot. Use the middle picture only for layout: the same camera "
                   "position, angle and lens, the same characters in the same places and "
                   "poses, at the same size and with normal proportions - nothing stretched or "
                   "squeezed, nobody wider than in image 1; round things stay round (planets, "
                   "the sun, the moon, shields, the well). Redraw the whole frame from scratch "
                   "in high resolution: none of the low-resolution pixels or blocky textures of "
                   "image 1 may remain, and there must be no visible box, seam or change of "
                   "style where the middle picture was. Where the grey bars are, continue the "
                   "same scene. {desc} Style: " + STYLE)

# For a keyframe whose middle is already right (a stretched keyframe squeezed back):
CANVAS_FILL = ("Image 1 is a 16:9 picture: its middle is a finished high-quality CGI frame, "
               "and at the left and right are two flat grey bars. Fill only the grey bars by "
               "continuing the same scene, with the same detail, light and density as in the "
               "middle. Keep the middle exactly as it is: do not move, redraw, stretch or "
               "squeeze anything in it; round things stay round. There must be no visible "
               "seam or box. No text, no borders, no grey bars, no watermark.")

# The video prompts follow Kling's guide: scene, action in order, camera, style, and
# what must not happen.  They end with:
VIDEO_TAIL = ("The characters look exactly as in the reference sheets. High-end stylised "
              "3D CGI like a AAA fantasy game cinematic. No morphing, no extra limbs, "
              "weapons stay in their hands, stable faces, no text.")


def run(cmd):
    print(" ".join(str(c) for c in cmd), file=sys.stderr)
    subprocess.run([str(c) for c in cmd], check=True)


def load_shots():
    return json.loads(SHOTS.read_text())["shots"]


def frames(work):
    out = Path(work) / "frames"
    out.mkdir(parents=True, exist_ok=True)
    run(["ffmpeg", "-v", "error", "-y", "-i", SOURCE, "-vsync", "0", out / "f%04d.png"])


def board(frame_numbers, dest, work, cols=3, w=640, h=480):
    from PIL import Image
    rows = (len(frame_numbers) + cols - 1) // cols
    img = Image.new("RGB", (cols * w, rows * h), "black")
    for i, f in enumerate(frame_numbers):
        im = Image.open(Path(work) / "frames" / f"f{f + 1:04d}.png")
        img.paste(im.resize((w, h), Image.LANCZOS), ((i % cols) * w, (i // cols) * h))
    img.save(dest)


BOARDS = {   # source frame numbers (from 0) per reference board
    "heroes": [765, 675, 990, 1005, 728, 705],
    "dragon": [825, 758, 525, 855, 810, 840],
}


def boards(work):
    (REMAKE / "refs").mkdir(parents=True, exist_ok=True)
    for name, fs in BOARDS.items():
        board(fs, REMAKE / "refs" / f"board_{name}.png", work)


def canvas(numbers, work):
    """Source frame N, enlarged unstretched to 1920x1440 and centred on a flat grey
    2560x1440 canvas -> remake/shots/canvas_fN.jpg, the input of a canvas keyframe."""
    from PIL import Image
    for n in numbers:
        im = Image.open(Path(work) / "frames" / f"f{int(n) + 1:04d}.png").convert("RGB")
        im = im.resize((H * 4 // 3, H), Image.LANCZOS)
        c = Image.new("RGB", (W, H), (128, 128, 128))
        c.paste(im, ((W - im.width) // 2, 0))
        dest = REMAKE / "shots" / f"canvas_f{n}.jpg"
        c.save(dest, quality=92)
        print(dest)


def unstretch(keyframe, factor):
    """A keyframe the model stretched sideways by `factor` (measure it: the width over the
    height of something round in it; a full 4:3 -> 16:9 stretch is 4/3), squeezed back by
    that much and centred on a flat grey canvas of the same size
    -> remake/shots/canvas_<name>_unstretched.jpg."""
    from PIL import Image
    im = Image.open(keyframe).convert("RGB")
    mid = im.resize((round(im.width / float(factor)), im.height), Image.LANCZOS)
    c = Image.new("RGB", im.size, (128, 128, 128))
    c.paste(mid, ((im.width - mid.width) // 2, 0))
    dest = REMAKE / "shots" / f"canvas_{Path(keyframe).stem}_unstretched.jpg"
    c.save(dest, quality=92)
    print(dest)


def stretch_scores(keyframe, n, h=180):
    """Correlate the edges of source frame n with the middle of the keyframe, as is
    ("kept": the 4:3 picture kept and sides added) and squeezed back by 3/4
    ("stretched": the picture pulled out to 16:9).  Best over small zooms."""
    import io
    import numpy as np
    from PIL import Image, ImageFilter

    png = subprocess.run(["ffmpeg", "-v", "error", "-i", SOURCE, "-vf", f"select='eq(n,{n})'",
                          "-frames:v", "1", "-f", "image2pipe", "-vcodec", "png", "-"],
                         capture_output=True, check=True, stdin=subprocess.DEVNULL).stdout

    def edges(im):
        a = np.asarray(im.filter(ImageFilter.GaussianBlur(1.5)), float)
        g = np.hypot(np.diff(a, axis=1)[:-1, :], np.diff(a, axis=0)[:, :-1])
        return (g - g.mean()) / (g.std() + 1e-6)

    o = edges(Image.open(io.BytesIO(png)).convert("L").resize((h * 4 // 3, h), Image.LANCZOS))
    k = Image.open(keyframe).convert("L")
    wide = round(h * 16 / 9)
    out = {}
    for label, sx in (("kept", 1.0), ("stretched", 4 / 3)):
        best = -1.0
        for z in (0.92, 0.96, 1.0, 1.04, 1.08):
            kk = k.resize((round(wide / sx * z), round(h * z)), Image.LANCZOS)
            cx, cy = kk.width // 2, kk.height // 2
            crop = kk.crop((cx - h * 2 // 3, cy - h // 2, cx - h * 2 // 3 + h * 4 // 3, cy - h // 2 + h))
            best = max(best, float((edges(crop) * o).mean()))
        out[label] = best
    return out


def stretch(keyframe, n):
    s = stretch_scores(keyframe, int(n))
    verdict = ("STRETCHED" if s["stretched"] > s["kept"] + 0.1 else
               "kept" if s["kept"] > s["stretched"] + 0.1 else "unclear (redrawn too freely to tell)")
    print(f"{keyframe}: kept {s['kept']:.2f}  stretched {s['stretched']:.2f}  -> {verdict}")


def segments():
    """Output frame ranges per shot, with the dissolve into each shot centred on its start."""
    shots = load_shots()
    total = round(2047 / FPS_IN * FPS_OUT)
    bounds = [round(s["start"] / FPS_IN * FPS_OUT) for s in shots] + [total]
    trans = [0] + [max(1, round(s.get("dissolve", 0) * FPS_OUT)) if s["in"] == "dissolve" else 1
                   for s in shots[1:]]
    segs = []
    for i, s in enumerate(shots):
        a = bounds[i] - trans[i] // 2
        if i + 1 < len(shots):
            b = bounds[i + 1] - trans[i + 1] // 2 + trans[i + 1]
        else:
            b = total
        segs.append(dict(shot=s, first=a, last=b, trans=trans[i]))
    return segs


def render_segment(seg, cut, tmp):
    s = seg["shot"]
    n = seg["last"] - seg["first"]
    dest = tmp / f"{s['id']}.mkv"
    choice = cut.get(s["id"])
    t0 = seg["first"] / FPS_OUT
    if choice is None or choice.get("upscale") or s["method"] == "upscale":
        src = UPSCALE if UPSCALE.exists() else SOURCE
        # 4:3 in the middle, over a blurred, darkened copy of itself, soft edges
        fc = (f"[0:v]trim=start={t0:.4f},setpts=PTS-STARTPTS,fps={FPS_OUT},split[a][b];"
              f"[b]scale={W}:{W * 3 // 4},crop={W}:{H},gblur=sigma=40,eq=brightness=-0.08:saturation=0.8[bg];"
              f"[a]scale={H * 4 // 3}:{H}:flags=lanczos,format=rgba,"
              f"geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='255*min(1,min(X,W-1-X)/120)'[fg];"
              f"[bg][fg]overlay=({W}-{H * 4 // 3})/2:0,format=yuv420p,"
              f"trim=end_frame={n},setpts=PTS-STARTPTS[v]")
        run(["ffmpeg", "-v", "error", "-y", "-i", src, "-filter_complex", fc, "-map", "[v]",
             "-c:v", "libx264", "-crf", "10", "-preset", "fast", dest])
        return dest
    clip = REMAKE / choice["clip"]
    offset = choice.get("offset", 0.0)          # seconds into the clip where the shot's first frame is
    speed = choice.get("speed", 1.0)            # >1 plays the clip faster
    widen = choice.get("widen", 1.0)            # >1 pulls the picture wider, cropping the sides
    lead = seg["first"] / FPS_OUT - s["start"] / FPS_IN   # negative: dissolve handle before the shot
    start = max(0.0, offset + lead * speed)
    post = ""
    # Times below are seconds from the shot's first frame; the segment starts at `lead`.
    if "defocus" in choice:     # [from, to, sigma]: the picture goes soft, the blur growing
        a, b, sigma = choice["defocus"]   # to sigma (pixels at 1440 lines), then staying
        cmds = []
        for i in range(n):
            k = min(1.0, max(0.0, (i / FPS_OUT + lead - a) / (b - a)))
            cmds.append(f"{i / FPS_OUT:.4f} gblur sigma {max(0.01, sigma * k * k):.3f};")
        cmd_file = tmp / f"{s['id']}_defocus.txt"
        cmd_file.write_text("\n".join(cmds) + "\n")
        post += f"sendcmd=f={cmd_file},gblur=sigma=0.01:steps=3,"
    if "fade_out" in choice:    # [from, to]: fade to black, black from `to` on
        a, b = choice["fade_out"]
        post += f"fade=t=out:st={a - lead:.4f}:d={b - a:.4f},"
    vf = (f"trim=start={start:.4f},setpts=(PTS-STARTPTS)/{speed},fps={FPS_OUT},"
          f"scale={round(W * widen / 2) * 2}:{H}:flags=lanczos,crop={W}:{H},"
          f"tpad=stop_mode=clone:stop_duration=10,"
          f"trim=end_frame={n},setpts=PTS-STARTPTS,{post}format=yuv420p")
    run(["ffmpeg", "-v", "error", "-y", "-i", clip, "-vf", vf, "-an",
         "-c:v", "libx264", "-crf", "10", "-preset", "fast", dest])
    return dest


def assemble(out, only=None):
    cut = json.loads((REMAKE / "cut.json").read_text())
    tmp = REMAKE / "segments"
    tmp.mkdir(exist_ok=True)
    segs = segments()
    files = []
    for seg in segs:
        if only and seg["shot"]["id"] not in only and (tmp / f"{seg['shot']['id']}.mkv").exists():
            files.append(tmp / f"{seg['shot']['id']}.mkv")
            continue
        files.append(render_segment(seg, cut, tmp))
    # join: xfade at every boundary (a one-frame blend stands for a cut)
    inputs = []
    for f in files:
        inputs += ["-i", f]
    chain, last = [], "[0:v]"
    for i in range(1, len(segs)):
        off = segs[i]["first"] / FPS_OUT
        d = segs[i]["trans"] / FPS_OUT
        lab = f"[x{i}]"
        chain.append(f"{last}[{i}:v]xfade=transition=fade:duration={d:.4f}:offset={off:.4f}{lab}")
        last = lab
    fc = ";".join(chain)
    run(["ffmpeg", "-v", "error", "-y", *inputs, "-i", AUDIO, "-filter_complex", fc,
         "-map", last, "-map", f"{len(segs)}:a", "-c:v", "libx264", "-crf", "16",
         "-preset", "slow", "-profile:v", "high", "-pix_fmt", "yuv420p", "-r", str(FPS_OUT),
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-movflags", "+faststart", out])


def check(shot_id, take, work):
    """Side-by-side sheet: original frames of the shot (top) and the take (bottom)."""
    from PIL import Image
    shots = {s["id"]: s for s in load_shots()}
    s = shots[shot_id]
    clip = REMAKE / take
    n = 6
    tmp = Path(work) / "check"
    tmp.mkdir(parents=True, exist_ok=True)
    dur = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                "-of", "csv=p=0", clip], capture_output=True, text=True).stdout)
    row_w, h = 400, 225
    img = Image.new("RGB", (row_w * n, h * 2), "black")
    for i in range(n):
        f = s["start"] + (s["end"] - 1 - s["start"]) * i // (n - 1)
        im = Image.open(Path(work) / "frames" / f"f{f + 1:04d}.png").resize((300, 225))
        img.paste(im, (i * row_w + 50, 0))
        t = dur * i / (n - 1) - (0.05 if i == n - 1 else 0)
        p = tmp / f"t{i}.png"
        run(["ffmpeg", "-v", "error", "-y", "-ss", f"{t:.3f}", "-i", clip, "-vframes", "1", p])
        img.paste(Image.open(p).resize((row_w, h)), (i * row_w, h))
    dest = tmp / f"{shot_id}_{Path(take).stem}.jpg"
    img.save(dest, quality=85)
    print(dest)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=["frames", "boards", "assemble", "check", "canvas", "stretch", "unstretch"])
    ap.add_argument("args", nargs="*")
    ap.add_argument("--work", default="/tmp/mm6_intro_remake")
    ap.add_argument("--out", default=str(REMAKE / "intro_remake_2k.mp4"))
    ap.add_argument("--only", nargs="*", help="re-render only these shots' segments")
    a = ap.parse_args()
    if a.cmd == "frames":
        frames(a.work)
    elif a.cmd == "boards":
        boards(a.work)
    elif a.cmd == "assemble":
        assemble(a.out, a.only)
    elif a.cmd == "check":
        check(a.args[0], a.args[1], a.work)
    elif a.cmd == "canvas":
        canvas(a.args, a.work)
    elif a.cmd == "stretch":
        stretch(a.args[0], a.args[1])
    elif a.cmd == "unstretch":
        unstretch(a.args[0], a.args[1])


if __name__ == "__main__":
    main()
