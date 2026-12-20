#!/usr/bin/env python3
"""The game's introduction movie at 2K: the original, enlarged six times.

The intro (mm6intro.smk in Anims2.vid, extracted to extracted/videos) is 320 x 240 at
15 frames a second, 136.45 s, with two stereo sound tracks at 22 kHz.  This tool
makes a 1920 x 1440 copy of it that keeps the original's look, frame rate and sound:
every frame is enlarged six times by Topaz Video Upscale, model "Starlight Precise
2.6", run through ElevenLabs.  Nothing is redrawn or retimed.

    python tools/hd_intro.py source WORK   # WORK/source/intro_320.mp4, audio.flac, audio_track2.flac
    ... upload intro_320.mp4 to ElevenLabs and run topaz-video-upscale-v2 on it with
        {"upscale_factor": 6, "model": "Starlight Precise 2.6"}; save the result as
        WORK/upscale/topaz_x6.mp4 ...
    python tools/hd_intro.py finish WORK   # WORK/upscale/intro_upscale_2k.mp4: the result with the game's sound

The source is decoded from the Smacker file itself, not from the MP4 that
tools/extract.py makes, and coded nearly losslessly (x264, CRF 4), so the upscaler sees
the palette images and not a second generation of compression artefacts.

Models compared on ten seconds of the town square (50-60 s), each x4:
Starlight Precise 2.6 is sharp and keeps the faces and armour as they are; Gaia HQ is
sharp but streaks the faces; Proteus is hardly better than Lanczos.  Starlight is charged
about 182 credits per second of film (Gaia and Proteus 30), whatever the factor: the
whole intro at x6 cost 23,937 credits (the estimate said twice that).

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


def finish(work: Path):
    up = work / "upscale" / "topaz_x6.mp4"
    audio = work / "source" / "audio.flac"
    for f in (up, audio):
        if not f.exists():
            sys.exit(f"{f} is missing")
    out = work / "upscale" / "intro_upscale_2k.mp4"
    # The upscaler's HEVC stream is kept as it is; the game's first sound track is
    # added as AAC.  hvc1 lets QuickTime and browsers play it.
    run("-i", up, "-i", audio, "-map", "0:v", "-map", "1:a", "-c:v", "copy",
        "-tag:v", "hvc1", "-c:a", "aac", "-b:a", "256k", "-shortest",
        "-movflags", "+faststart", out)
    print(f"wrote {out}")


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("step", choices=["source", "finish"])
    p.add_argument("work", type=Path, help="work folder, e.g. intro_hd in the main checkout")
    a = p.parse_args()
    {"source": source, "finish": finish}[a.step](a.work)


if __name__ == "__main__":
    main()
