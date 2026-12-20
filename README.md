# Might and Magic VI: Redux

A first-person re-imagination of Might and Magic VI in Godot 4.7, built from the files of
your own copy of the game.

**Important!** No game files are included.<br>
We recommend that you purchase the original game from [GOG.com](https://www.gog.com/en/game/might_and_magic_6_limited_edition)

## Setup

You need Python 3, [Godot 4.7](https://godotengine.org/), `innoextract` and `git-lfs`.
`ffmpeg` is optional: with it, the game's videos are also converted to MP4.
On macOS: `brew install innoextract git-lfs ffmpeg`.

    git lfs install
    git clone https://github.com/waagbo/mm6-redux.git && cd mm6-redux
    cp <path>/setup_mm6_2.1.0.42.exe assets/   # the GOG offline installer
    make init     # venv, unpack the game into game/, decode it into extracted/ (about 2 min)
    make build    # the Godot project's assets, then Godot's import
    make hd       # optional: high resolution terrain and relief maps
    make run

If you have the game installed instead of the installer, copy its folder to `game/`
(or use `make init GAME=<folder>`). If Godot is not at
`~/Applications/Godot_4.7.2.app`, use `make GODOT=<path to the Godot binary> ...`.

The viewer, its keys and its tools are described in [godot/README.md](godot/README.md),
the game's file formats in [docs/FORMATS.md](docs/FORMATS.md).

`make faq` writes an interactive FAQ of the whole game from your copy: every map with its
people, buildings, secrets, triggers and traps marked and explained. Open
`docs/faq/index.html` (see [docs/faq/README.md](docs/faq/README.md)).

## License

The source code in this repository is licensed under the GNU General Public License (GPL), version 3 or later. See LICENSE for the full text.

### Upscaled and reimagined game assets 

The upscaled and reimagined assets in this project are derivative works based on the original Might and Magic VI assets.<br>
They are not covered by the GPL, and this project grants no license to them.

The maintainers believe these assets fall within fair use, and they are meant only for people who already own a legitimate copy of Might and Magic VI. This project does not include the original game data. You need your own copy of the game to use it.

### Original game

Might and Magic VI: The Mandate of Heaven and all of its original assets are © Ubisoft Entertainment. All rights reserved. Might and Magic, Ubisoft and the Ubisoft logo are trademarks of Ubisoft Entertainment in the US and/or other countries.

This project is not affiliated with, endorsed by or sponsored by Ubisoft.
