#!/usr/bin/env python3
"""The game's introduction movie at 2K: the original, enlarged six times.

The intro (mm6intro.smk in Anims2.vid, extracted to extracted/videos) is 320 x 240 at
15 frames a second, 136.45 s, with two stereo sound tracks at 22 kHz.  This tool
makes a 1920 x 1440 copy of it that keeps the original's look, frame rate and sound:
every frame is enlarged four times by Topaz Video Upscale, model "Starlight Precise
2.6", run through ElevenLabs, and the last factor 1.5 by Lanczos.  Nothing is redrawn
or retimed.

    python tools/hd_intro.py source WORK   # WORK/source/intro_320.mp4, audio.flac, audio_track2.flac
    python tools/hd_intro.py split  WORK   # WORK/source/chunks/cN_FIRST-END.mp4: eight pieces
    ... upload each piece to ElevenLabs and run topaz-video-upscale-v2 on it with
        {"upscale_factor": 4, "model": "Starlight Precise 2.6"}; save the result
        (1280 x 960) under the piece's name in WORK/upscale/chunks/ ...
    python tools/hd_intro.py finish WORK   # WORK/upscale/intro_upscale_2k.mp4: the pieces joined, with the game's sound
    python tools/hd_intro.py finish WORK --stand-in   # the same, a missing piece enlarged by Lanczos

Factor 6 fails at the provider ("error generating the content", not charged), for
the whole movie and for every piece alike; factor 4 goes through.  The movie is sent
in pieces of 9 to 26 seconds, which can be redone one by one.  The pieces end at hard cuts
(and one in the still planet shot at 13 s), so the upscaler's handling of one piece
cannot show as a jump in the middle of a shot.

ElevenLabs' moderation blocked one piece, c2 (39-59 s, the town square: the Kreegan
and the heroes), as a possible breach of its terms, although ten seconds from its
middle (50-60 s) had gone through as the pilot.  It was not charged.  --stand-in fills
such a piece with the source enlarged by Lanczos and names it, so the movie is
whole; that span is visibly softer than the rest.

The source is decoded from the Smacker file itself, not from the MP4 that
tools/extract.py makes, and coded nearly losslessly (x264, CRF 4), so the upscaler sees
the palette images and not a second generation of compression artefacts.

Models compared on ten seconds of the town square (50-60 s), each x4:
Starlight Precise 2.6 is sharp and keeps the faces and armour as they are; Gaia HQ is
sharp but streaks the faces; Proteus is hardly better than Lanczos; Starlight HQ is
a little crisper on stone but smears the faces more than Precise.  Starlight is charged
about 180-380 credits per second of film (Gaia and Proteus 30), half or less of what
estimate_only says: the seven pieces that went through came to 29,997 credits
(the blocked one was not charged).

WORK is local data made from the game: the movie is copyrighted, keep it out of the
repository (intro_hd/ in the main checkout is ignored).
"""
import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SMK = ROOT / "extracted" / "videos" / "mm6intro.smk"
FPS = "50000/3333"  # the Smacker file's frame time, 66.66 ms
FRAMES = 2047
# first frame of each piece after the first: hard cuts found by ffmpeg's scene
# detection (38.996 s, 59.261 s, ...) and frame 195 (13 s) in the still planet shot
SPLITS = [195, 585, 889, 1148, 1371, 1644, 1906]


def run(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], check=True)


def source(work: Path):
    out = work / "source"
    out.mkdir(parents=True, exist_ok=True)
    if not SMK.exists():
        sys.exit(f"{SMK} is missing: run make init")
    run("-i", SMK, "-map", "0:v", "-c:v", "libx264", "-preset", "slow", "-crf", "4",
        "-pix_fmt", "yuv420p", "-r", FPS, out / "intro_320.mp4")
    run("-i", SMK, "-map", "0:a:0", "-c:a", "flac", out / "audio.flac")
    run("-i", SMK, "-map", "0:a:1", "-c:a", "flac", out / "audio_track2.flac")
    print(f"wrote {out}/intro_320.mp4, audio.flac, audio_track2.flac")


def pieces():
    bounds = [0, *SPLITS, FRAMES]
    return [f"c{i}_{a:04d}-{b:04d}.mp4" for i, (a, b) in enumerate(zip(bounds, bounds[1:]))], bounds


def split(work: Path):
    src = work / "source" / "intro_320.mp4"
    out = work / "source" / "chunks"
    out.mkdir(parents=True, exist_ok=True)
    names, bounds = pieces()
    for name, a, b in zip(names, bounds, bounds[1:]):
        run("-i", src, "-vf", f"select='between(n,{a},{b - 1})',setpts=N/FRAME_RATE/TB",
            "-an", "-r", FPS, "-c:v", "libx264", "-preset", "slow", "-crf", "4",
            "-pix_fmt", "yuv420p", out / name)
    print(f"wrote {len(names)} pieces to {out}")


def frame_count(f: Path) -> int:
    r = subprocess.run(["ffprobe", "-v", "error", "-count_frames", "-show_entries",
                        "stream=nb_read_frames", "-of", "csv=p=0", str(f)],
                       capture_output=True, text=True, check=True)
    return int(r.stdout.strip())


def finish(work: Path, stand_in: bool):
    names, bounds = pieces()
    ups = [work / "upscale" / "chunks" / n for n in names]
    audio = work / "source" / "audio.flac"
    for f, a, b in zip(ups, bounds, bounds[1:]):
        if not f.exists() and stand_in:
            # the source's frames a..b-1, enlarged by Lanczos to the upscaler's 1280 x 960
            f = f.with_name(f.stem + "_lanczos.mp4")
            run("-i", work / "source" / "intro_320.mp4",
                "-vf", f"select='between(n,{a},{b - 1})',setpts=N/FRAME_RATE/TB,"
                       "scale=1280:960:flags=lanczos",
                "-an", "-r", FPS, "-c:v", "libx264", "-crf", "10", "-pix_fmt", "yuv420p", f)
            ups[ups.index(f.with_name(f.name.replace("_lanczos", "")))] = f
            print(f"stand-in: {f.name} (Lanczos, not upscaled)")
    for f in (*ups, audio):
        if not f.exists():
            sys.exit(f"{f} is missing")
    for f, a, b in zip(ups, bounds, bounds[1:]):
        if frame_count(f) != b - a:
            sys.exit(f"{f} has {frame_count(f)} frames, not {b - a}")
    out = work / "upscale" / "intro_upscale_2k.mp4"
    # The pieces are decoded and joined (the concat filter, as a stand-in is H.264
    # and the upscaler's pieces HEVC), enlarged from 1280 x 960 to 1920 x 1440
    # (Lanczos) and coded as H.264; the game's first sound track is added as AAC.
    n = len(ups)
    graph = "".join(f"[{i}:v]setsar=1[v{i}];" for i in range(n))
    graph += "".join(f"[v{i}]" for i in range(n)) + f"concat=n={n}:v=1:a=0,"
    graph += "scale=1920:1440:flags=lanczos[v]"
    inputs = [x for f in ups for x in ("-i", f)]
    run(*inputs, "-i", audio, "-filter_complex", graph, "-map", "[v]", "-map", f"{n}:a",
        "-r", FPS, "-c:v", "libx264", "-preset", "slow", "-crf", "14", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", out)
    print(f"wrote {out}")


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("step", choices=["source", "split", "finish"])
    p.add_argument("work", type=Path, help="work folder, e.g. intro_hd in the main checkout")
    p.add_argument("--stand-in", action="store_true",
                   help="finish: enlarge a piece the upscaler did not deliver by Lanczos")
    a = p.parse_args()
    if a.step == "finish":
        finish(a.work, a.stand_in)
    else:
        {"source": source, "split": split}[a.step](a.work)


if __name__ == "__main__":
    main()
