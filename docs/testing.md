# Testing

Before a merge, run the checks that the change touches, as [CLAUDE.md](../CLAUDE.md) lists them: `make selftest` for the viewer, `make quests` as well for anything a quest goes through. Each must pass, but for the [known failures](#known-failures). There is no CI: a person or an agent starts every run on a machine that has the game.

![Testing](testing/testing.drawio.svg)

## Test types

`<godot>` is `python3 tools/queue.py -- ~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot`: every run waits its turn in the queue that all sessions share. `make queue` shows who runs and who waits.

| Type | Command | Runs | Catches | Fakes |
| ---- | ------- | ---- | ------- | ----- |
| Self-test (`selftest.gd`) | `make selftest` | before a merge that changes the viewer or a tool feeding the build; its window must stay visible | a rule, a screen or a number that no longer matches the game | the party is put in place, the clock and dice are set, creatures keep a truce, sounds are noted and not played |
| Quest tests (`tests/quests_test.gd`) | `make quests`; a few with `QUESTS="83 126"` or `WHERE="d06"` | before a merge that touches scripts, buildings, doors, travel, collision or the party's start | a quest that a player can no longer walk through from New Game to its end | creatures stand still and are peaceful, the party has 1000 food, an earlier quest is taken as solved, for the council's door (167) the party has the Devil Plans of #113 from the start, and in the Superior Temple of Baa (#200) Shift+K gives the party the Perception its doors ask for |
| Focused tests (`tests/`) | `<godot> --headless --fixed-fps 60 --path godot/mm6_redux -s tests/spells_test.gd`; `<godot> --headless --path godot/mm6_redux -s tests/stairs_test.gd`, the same with `music_test.gd`; in a window, so with `--window` after `queue.py`, `<godot> --path godot/mm6_redux -s tests/sun_test.gd` and the same with `-- --original-terrain` | by hand, after a change to spells, to the player's walking or the way the bot of the quest tests judges a gap in a floor, to the music, or to the sun, the sky or the sea | a wrong cost, missile or damage of a spell; a step or a slope that cannot be climbed, a wall that holds the party back, a gap that the rule of the bot (`carries()`) takes for safe and the party falls into; a map with the wrong track; a sun that is not where the light comes from, or a white column under it on the sea | the caster, its target and its dice are set up; the stairs, slopes, walls and gaps are built by the test; the hour and the place it looks from are set |
| Ground checks (`selftest.gd`) | `<godot> --headless --path godot/mm6_redux -- --map oute3 --terrain <folder>`; for relief, `--bump-shots <folder>` in place of `--terrain <folder>`. Without `--headless` they also save pictures | after `make hd`, or a change to the ground or relief | high resolution ground that one falls through or that moves creatures; a surface without relief | nothing |
| Creature checks (`.claude/skills/sprite-to-3d/scripts`) | `.venv/bin/python <scripts>/check_model.py goblin`, then `clip_hits.py` and `clip_skin.py` the same way | after a creature's model, rig or clip changes | a missing clip, a length unlike the sprite's, a weapon through the body, a torn skin | nothing: they read the model files, without the viewer. `clip_hits.py` and `clip_skin.py` list findings to look at and never fail |

## Coverage

| Part | Self-test | Quest tests | Other tests | By hand | Not covered |
| ---- | --------- | ----------- | ----------- | ------- | ----------- |
| Main | clock, timetable, coach, ship and foot travel, Town Portal, New Game, the viewer's keys | trips over several maps | music on every built map | | coach and ship routes that no test takes |
| Screens | places, words and buttons of every screen, in wide and 4:3 windows | talking to people, going on from inside a building, waiting on the Rest screen | the Spellbook, as spells are cast from it | | how they look: the self-test saves a picture of each, and no step asks anyone to open them |
| Fighting | members' numbers, blow, shot, death, what a body gives, who leaves none, conditions, days without rest | a creature killed with plain blows, its body searched or what it carried picked up | the spells that are built, bursts, ragdolls, the states a spell leaves a creature in, a creature that flees, one that is raised | | how a spell or a state looks, beyond its size, its colours and that it has a look; a flyer killed over lower ground: one without a ragdoll (Ghost, bat, dragon, drake) stays in the air there; a body that never comes to lie still, for which the bot (`slay()`) would wait without end, as it would (`_find_spot()`) for a party of which nobody is ever ready to act |
| Level | doors, one that asks for a skill, one that asks for a key, switches, chests, things on the ground, timers, refills, light, sky, how creatures walk and are rolled; it goes to 27 maps, to four of them only by Town Portal | walking and finding the way on 23 maps, riding a lift | steps, slopes, walls and gaps in a floor; the high resolution ground; relief; the sun in New Sorpigal's sky and on its sea | the look of the ground | 37 of the 67 maps are entered neither by the self-test nor by a quest test; the frame time is printed, not judged |
| Event scripts | members' numbers, skills and conditions, dates, the days a quest took, quests, items, the people with the party | dialogue of the quests played | | | what the viewer cannot do is skipped with a note in the log, and no test counts the notes; a script's damage is a line of text, and only that line is checked |
| Viewer assets | each picture, sound and list a check needs is there | | relief for every surface of a map | | |
| Asset build, Decoder | only through what the viewer shows | | | | neither has a test of its own. The build leaves out what the game does not let the party pick up from the ground (`NO_ITEM`): that is proven by reading only, since no file of a map has such a thing |
| Artwork tools | | | clips, collisions, skin | each clip against its sprite; its shading and its death in the viewer | the tools' own code: how a rig is built (`tools/hand_rig`), only the models that come out. `clip_skin.py` takes a limb as one part, so it misses a limb that folds into itself |
| FAQ | | | | | nothing checks that its texts are true or that the page opens |

Nobody listens either: every test is silent, so a sound that is played but wrong to the ear goes unnoticed.

## Known failures

These fail on `main` too, while the high resolution ground of New Sorpigal is missing (`make hd` makes it). Anything else that fails is new.

| Test | When | What fails |
| ---- | ---- | ---------- |
| Self-test | without the high resolution ground of New Sorpigal | "20 m from a hostile Goblin R does not open the Rest screen", and "where the game refuses R, near a hostile creature, he stays" |

Two checks of the self-test also fail once in a while, by chance: "a standing creature makes its gesture" and "every creature has ground or floor under it". Run it again: a failure that stays is real.

## Manual checks

### The ground looks right

When: the high resolution ground of a map is made or changed.

1. Follow step 4 of the [hd-terrain skill](../.claude/skills/hd-terrain/SKILL.md): it saves each view with both grounds and stacks them with `compare.py`.
2. It passes when nothing in the skill's list of faults shows: the shore keeps its ragged outline, land and water are where the game has them, and nothing floats or is buried.

### The sun on the sea looks right

When: `water.gdshader`, `sky.gdshader` or the light by the hour is changed. `sun_test.gd` counts white pixels on New Sorpigal's open sea; it does not judge colours and sees no shore, lake or pond. Without high resolution ground both its runs look at the game's own water.

1. Start a map with the game's own water, with the light of the clock: `<godot> --path godot/mm6_redux -- --map outd1 --original-terrain`, with `--window` after `queue.py`. Look at a shore by day, towards a low sun, and at night; then at the lake of `outb1`.
2. It passes when the water has the colours of the game's tile and drifts as it does, no line shows where a shore or a lake meets the open sea, and the glints are small.

### A creature matches its sprite

When: a creature's model, rig or clip is made or changed.

1. Follow step 5 of the [sprite-to-3d skill](../.claude/skills/sprite-to-3d/SKILL.md): it makes one sheet for each clip, the sprite's frames above the model's. Read the columns between the sprite's frames too: a fault can show there only.
2. It passes when the skill's four criteria hold in every sheet: true to the original, every pose there, nothing collides, and an archer fetches its arrow.

### A creature looks right in the viewer

When: a creature's model, rig or clip is made or changed. The sheets come from Blender, which shades a stretched skin better than Godot does and knows no ragdoll.

1. Start a map that has the creature: `<godot> --path godot/mm6_redux -- --map d06`, with `--window` after `queue.py`.
2. Go up to one of each kind. Let it come and strike, hit it, and kill it.
3. It passes when it stands on the ground (or hovers as the sprite does) at the size of the sprite, its skin is smooth and shaded as the sheets show it, and its body lies on the ground when it is dead.
