# Architecture

The project turns the user's own copy of Might and Magic VI into a first-person walk-through in Godot. Python tools decode the game's files and build the viewer's assets from them. The viewer, written in GDScript, plays those assets by the rules of the game's executable.

![Architecture](architecture/architecture.drawio.svg)

## Parts

The viewer (`godot/mm6_redux`), one Godot process:

- **Main** (`main.gd`): what outlives a map: the clock, quest bits, items, each visited map's state, travel and the keys. It creates every other part of the viewer.
- **Screens** (`overlay.gd`, `house.gd`, `book_page.gd`, `rest.gd`, `menu.gd` and others): the game's frame, buildings, books, Rest screen and menu, drawn over a world that stands still.
- **Fighting** (`party.gd`, `member.gd`, `combat.gd`, `spells.gd`, `active_spells.gd`, `creature_states.gd`): the members in play, blows, missiles and spells.
- **Level** (`level.gd`, `creatures.gd`, `terrain_hd.gd`, `daylight.gd`): one map: its geometry, doors, creatures, light and timers.
- **Event scripts** (`events.gd`): runs the game's decoded scripts, both a map's own and the dialogue.

What it is made from:

- **Viewer assets** (`godot/mm6_redux/assets`, `terrain_hd`, `textures_bump`, and links into `assets/`): all that the viewer loads. Only the artwork in `assets/` is committed, with Git LFS.
- **Asset build** (`tools/build_godot.py`, `hd_terrain.py`, `bump_maps.py`, `model_bump.py`): writes the maps, `world.json`, pictures, sounds, high resolution ground and relief.
- **Decoder** (`tools/extract.py`, `tools/mm6`): reads the game's file formats and writes open ones to `extracted/`. The formats are in [FORMATS.md](FORMATS.md).
- **Game files** (`game/`): the user's own copy, with `MM6.exe`.
- **Artwork tools** (`tools/hand_rig`, `monster_skins.py`, `hd_textures.py`, `hd_houses.py` and others): prepare pictures for the AI services and finish what comes back: skins, rigs, clips and cut pictures.
- **AI services** (Meshy and ElevenLabs): make the models and upscale or widen the pictures. An agent or a person calls them; the tools never do.
- **FAQ** (`tools/build_faq.py`, `docs/faq`): a page that explains every map, apart from the viewer.

## Main flow

1. `make init` unpacks the game into `game/`, and the Decoder writes `extracted/`.
2. `make build` runs the Asset build, then Godot's import. `make hd` adds the high resolution ground and the relief.
3. `make run` starts Main, which reads `world.json` and builds the Level of the first map.
4. The player uses something; Main hands its event to the Event scripts, which change the Level, the members or the quests. As the party leaves, Main keeps the Level's state.

## Rules

- Nothing decoded from the game is committed: `make init`, `make build` and `make hd` make it again.
- The viewer follows `MM6.exe`, and [FORMATS.md](FORMATS.md) gives the address of each rule. A script's header says what is not the game's, such as the sun ([ADR 0001](adr/0001-light-by-the-games-hours-with-a-godot-sun.md)).
- The viewer's parts reach one another through Main, and every jump of the clock goes through its `pass_time()`.
- The viewer does not know how a model was rigged: every route ends in the same files ([ADR 0002](adr/0002-rig-creatures-by-hand.md)).
