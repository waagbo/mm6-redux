# Might and Magic VI: Redux (Godot 4.7)

A first-person walk-through of the game, played from the files decoded out of
your own copy. Nothing is redrawn or rewritten: geometry, textures, sprites, sky, scripts,
names and dialogue are the game's, converted by `tools/build_godot.py`. The project in
`godot/mm6_redux` is the engine side only; it is empty until that script has run.

Built by default: every map of the game, the 67 that MapStats lists (the fifteen outdoor
maps, the dungeons `d01` to `d20`, the temples `t1` to `t8`, the castles `cd1` to `cd3`, and
the other places, among them the Free Haven sewer, the Oracle, the Hive, the Arena and the
maps the game calls "pending" and never leads to). Shift+M goes straight to the start of
any of them. The party starts in New Sorpigal; the maps it reaches first, and how:

| Map | File | Reached from |
|---|---|---|
| New Sorpigal | `oute3` | start |
| Goblinwatch | `d01` | skull door in the hillside west of town (needs the key from the town hall) |
| Abandoned Temple | `d02` | island to the far west |
| Gharik's Forge | `d18` | its entrance on the New Sorpigal map |
| Misty Islands | `oute2` | the ship at the New Sorpigal dock |
| Silver Helm Outpost | `d07` | its entrance on the Misty Islands |
| Castle Ironfist | `outd3` | the coach at New Sorpigal's stables, or the ship at the Misty Islands dock |
| Shadow Guild Hideout | `d03` | its entrance on the Castle Ironfist map |
| Snergle's Caverns | `d05` | its entrance on the Castle Ironfist map |
| Dragoons' Caverns | `d06` | its entrance on the Castle Ironfist map |
| Corlagon's Estate | `d11` | its entrance on the Castle Ironfist map |
| Temple of Baa | `t1` | its entrance on the Castle Ironfist map |
| Silver Cove, Free Haven, Blackshire, Frozen Highlands | `outd1`, `outc2`, `outb2`, `outc1` | the Town Portal book (M), or on foot from the map beside |
| Sweet Water, Paradise Valley, Hermit's Isle, Kriegspire, Dragonsand, Mire of the Damned, Eel Infested Waters | `outa1`, `outa2`, `outa3`, `outb1`, `outb3`, `outc3`, `oute1` | on foot over the edge of the map beside, or the coaches and ships that go there |
| Bootleg Bay | `outd2` | the ship Zephyr at Castle Ironfist or the Adventure at the Misty Islands, to Bootleg Bay East |
| Hall of the Fire Lord | `d04` | its entrance on the Bootleg Bay map |
| Temple of the Fist | `t2` | its entrance on the Bootleg Bay map |
| Temple of Tsantsa | `t3` | its entrance on the Bootleg Bay map |
| Temple of the Sun | `t4` | its entrance on the Bootleg Bay map |

## Build and run

`make init build run` in the top folder does all of this (see `Makefile`). By hand:

    .venv/bin/python tools/extract.py                 # once, if extracted/ is missing
    .venv/bin/python tools/build_godot.py             # fills godot/mm6_redux/assets (about 15 min)
    ~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot --headless --path godot/mm6_redux --import
    ~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot --path godot/mm6_redux

or open `godot/mm6_redux/project.godot` in the Godot editor and press F5.
Fewer maps: `tools/build_godot.py --maps oute3 d01 d02` (or `make build MAPS="oute3 d01
d02"`) builds only those, the party starting in the first. A script, a ship or a walk
that leads to a map that was not built says so. A map without a Party Start (Hermit's
Isle, the Dragon's Lair) begins where the game's events bring the party in.
A rebuild is made beside the old `assets` folder and swapped in when it is complete,
and keeps Godot's import settings, so a running viewer is not cut off and the import
step afterwards only redoes what changed.

| Key | Action |
|---|---|
| W A S D, Up / Down | move |
| mouse | look, while mouse look is on |
| Alt | mouse look on / off. Off, the mouse is the game's free pointer: what it is on is named in the status bar, E uses it, and the frame's buttons and faces can be clicked; the crosshair goes. A left click into the view, or Alt again, turns mouse look back on |
| Left / Right | turn, at the turn rate set on the Controls page |
| Esc | the game's menu: Resume Game, Controls, New Game, Load Game, Save Game, Quit |
| E / left click | use what the crosshair (with E, also the free pointer) names: doors, switches, chests, buildings, trees. An item on the ground is picked up, a hostile creature is attacked, a body searched, a peaceful creature stops and looks at you |
| Ctrl + click | on a living creature: the selected member casts its quick spell at it, if that is a spell aimed at a creature, and never attacks; on anything else as a click without Ctrl |
| Right button (held) | on a creature: the game's box with its picture, name and health bar (`info.gd`); on a spell in the Spellbook: what it does; with the free pointer, on a face: the member's hit points, spell points, condition, quick spell and active spells, and on the icons over the frame's lower right panel: the party's active spells (`active_box.gd`); let go, it closes |
| Q | the selected member attacks (the game's A, which strafes here): the creature in the crosshair, or else the nearest one in view; a blow if it is near, else a shot with a bow, else the member passes |
| F | the selected member casts its quick spell (the game's S, which walks back here); with none, or too few spell points for it, it attacks, as with Q |
| Esc, Y, N | inside a building: back, or out. Where the game asks "Enter ...?": Y or Enter goes in, N or Esc stays |
| M | the book of the Town Portal spell: click a town to go there; Esc, M or Exit closes it |
| R | the game's Rest screen, as the frame's tent opens it. On it: R Rest & Heal 8 Hours, D Wait until Dawn, H Wait 1 Hour, M Wait 5 Minutes; Esc or Exit Rest closes it |
| C | the selected member's Spellbook, as the frame's Cast Spell button opens it; Esc or the Exit tab closes it, Tab turns the page |
| T | the game's Calendar, as the frame's Calendar spine opens it; Esc or the Exit tab closes it (T does not, as in the game) |
| 1 - 4 | select that member of the party, if it is ready (a click on a face does the same, with the free pointer); while a spell asks for a member, cast it on that one (Esc casts nothing) |
| Tab | select the next member who is ready |
| Shift | run |
| Space | jump (up, when flying) |
| + / - | zoom the small map in the frame (or click the + and - on its arch while the menu is open) |
| F11 | fullscreen |

The viewer's own keys, which the game does not have, all go with Shift:

| Key | Action |
|---|---|
| Shift+M | list of the built maps, to jump straight to the start of one; Esc or Shift+M closes it |
| Shift+C | coaches and ships leave every day / on the days of their timetable (also with a stable's or dock's board open) |
| Shift+L | daylight, the light of 1 pm, whatever the hour / the light of the hour; the clock goes on either way |
| Shift+N | a sunset and stars in the sky at their hours / the game's sky, the day's clouds in the dark at night |
| Shift+F | fly through walls; Space goes up, X down |
| Shift+R | back to where you entered the map |
| Shift+Tab | the date and hour, gold, food, each member's stats, skills, spells and the numbers it fights with, what you carry, open quests |
| Shift+H | hide the text |
| Shift+U | the game's screen frame on / off (off: the world fills the window) |
| Shift+O | the game's original 4:3 screen in a wide window (bars beside it) / as wide as the window |
| Shift+P | music on / off |
| Shift+K | for trying spells: everyone knows every spell of the schools their class can learn, at skill 15 and Normal, and Perception, which the doors of the Superior Temple of Baa ask for, the same (every class can learn it), with 2000 spell points and 50 of every statistic more; again for Expert, for Master, and for what they had before |
| Shift+T | the high resolution textures, rooms and spells / the game's own |
| Shift+G | Outdoors: the high resolution ground / the game's own ground, on maps that have one |
| Shift+B | relief on walls, floors and ground off / on (see "Relief") |

Your position is shown top left in game coordinates. Fly (Shift+F) to cross a map quickly.
In a wide window the frame is as wide as the window (see "The screen frame").

## What works

The screen frame
- The game's own 640x480 screen, scaled to the window: the marble border, the four
  portraits, food and gold, the status bar, the compass and the small map. The world is
  drawn into the frame's opening. The pieces sit where they fit together in the art
  (see `docs/FORMATS.md`), and text is in the game's fonts.
- The portraits are the party a new game starts with, read out of `MM6.exe`: Roderick
  the Paladin, Alexis the Archer, Serena the Cleric and Zoltan the Sorcerer.
- The selected member has the game's gold frame round the face, its six pictures in
  turn. New Game selects the first; 1-4 or a click on a face (with the free pointer,
  Alt) chooses one, Tab the next. As in the game only a member who is ready can be
  chosen, and the one already selected stays so (the game opens its character screen,
  which the viewer does not have).
- The gem beside each face is the game's warning: green while no hostile creature is
  within 5120 game units (about 51 m), yellow when one is, red when one is within 307.2
  (3 m, a creature's reach), measured as the game does (`docs/FORMATS.md`). Which kinds
  are hostile comes from the game's creature table (Hst), written by the build into
  `world.json` as `creatures`. A member who is recovering, asleep, unconscious or dead has
  no gem.
- The health and spell bars beside each face are as tall as what is left, green, yellow
  or red as the game draws them. A face shows the member's worst condition as the
  game's does: weary when Weak, eyes closed when Asleep or Unconscious, the gravestone
  when dead.

Fighting
- In real time, by the game's rules, read out of `MM6.exe` (`docs/FORMATS.md`,
  "fighting in real time"; `combat.gd`). Each member is the game's member record: the
  Quick Start party's stats, level, skills with their mastery, the spells it knows,
  resistances and what it wears (`docs/FORMATS.md`, "the member record"). Its numbers
  are worked out in play by the program's routines (`member.gd`): 31, 31, 24 and 24 hit
  points, armour class 14 for Roderick in his chain mail and shield, a longsword, a hand
  axe and a crossbow, a mace and a dagger.
- Q, or a click (or E) on a hostile creature, makes the selected member attack: a blow
  within 4 m of the creature, else Alexis shoots her crossbow and the others pass. The
  game's roll to hit, the weapon's dice, the Might bonus for a blow, the creature's
  resistance; Show Damage on the Controls page puts "Roderick hits Goblin for 7 damage"
  in the status bar. The member then recovers for the game's time (2 s for Roderick, 1.7
  s for Alexis) and the gold frame moves to the next member who has not acted this round,
  or, when every ready one has, to the one with the highest Speed bonus.
- A hostile creature within 51 m comes for the party at twice its walking pace, straight
  from close by and in zig-zags from further, and strikes when it is within 3 m; the
  blow lands when its swing ends. Archers and casters of bolts shoot the game's missiles
  (arrows, fire, lightning, ...) whenever they see the party, and go round it while they
  recover. Each has its own sounds for attacking, being hit and dying.
- A creature that is hit turns hostile, and so does its kind around it; it staggers. Low
  on hit points the timid ones run. At none it dies and its body stays; click it (within
  5.12 m) to search it for the gold of the game's treasure dice and the item it carried.
  While it is still dying a click on it is an attack, on the nearest other creature in view.
  Thirteen creatures of the game carry one, such as the Queen Spider her heart; a body that
  is left unsearched keeps its item until the map refills. Devils, elementals of Air, Fire and
  Water, Patrol Units and Sea Serpents leave no body: they are gone once they have died, and what
  one carried falls to the ground, as the Devil of Baa's plans do.
- What lies on the ground can be picked up, from as near as a body is searched: herbs, potion
  bottles and the like that a map has there (345 of them on 26 maps, 42 in New Sorpigal), and what
  has fallen. The status bar names it from afar and says "Get Herb" from near. It is gone until the
  map refills.
- Members who are hit lose hit points and are stunned for a moment; below 1 they are
  Unconscious, and Dead once below minus their Endurance. Each member keeps the game's
  17 conditions with the time each began; an Unconscious or Dead member shows the face
  for it. If none can act the party wakes a week later in New Sorpigal where the game
  puts it, with 1 hit point each, no condition and its gold gone; a Guardian Angel saves
  half the gold, and an Expert's or a Master's some or all of the hit points.
- Models play their running, attack and flinch clips where they have them; the
  game's sprites play their attack, stagger, dying and dead pictures from every side.
- Not the game's: a model creature that is killed falls as a ragdoll instead of playing its
  death clip, from the pose it was in. Its bones go to Godot's physics
  (`PhysicalBoneSimulator3D`): the trunk and each long limb a capsule, joined at the joints,
  and what a hand holds a shape of its own, so that it lies on the ground and not in it.
  An explosion throws it with the game's push; any other death topples it away from the party.
  It comes to rest on the ground, walls and trees, is in nobody's way, and is searched
  where it lies. Once it lies still the physics lets go of it, and it lies the same when the
  party comes back to the map. It is dying for as long as its death clip runs.
  A devil that has a model falls like this too and is then gone; the game's pictures show it burn up.
  The death clip is still what these show: models without a skeleton (bat, cobra, dragon,
  drake) or with bones that have no length (Ooze, Ghost), a body that got through the ground
  or a wall, and one that was still falling when the party left the map.
- A creature's missile that stops (on the party, a wall or the ground) turns into its
  explosion, as in the game: fire, lightning, cold, poison, energy, magic and rock each
  have their own pictures. Arrows just stop.

The Spellbook
- C, or a click on the frame's Cast Spell button (left of the tent), opens the selected
  member's Spellbook, laid out as `MM6.exe` draws it (`docs/FORMATS.md`, "The
  Spellbook"): a tab for each school of magic the member has, and on a school's page its
  emblem and the spells the member knows, with their pictures and names. It opens at the
  first school's page, and again where it was left. It does not open for a member who
  still recovers. The world and its clock stand still while it is open, and in a wide
  window the book is in the middle of the opening, with black beside it, as the Rest
  screen is.
- A click on a spell selects it (its name turns red), a second one closes the book and
  casts it. What the mouse is on is named in the status bar: "Select Spirit Arrow", then
  "Cast Spirit Arrow". A click on a tab, or the Tab key, turns the page.
- The Set Quick Spell tab at its foot makes the selected spell the member's quick spell and
  closes the book: its name is blue from then on, and F or Ctrl+click casts it. A click on
  the school's emblem clears it. Nobody starts with one.
- The right button held on a spell shows the game's box about it: its picture, name and
  school, what it does and what Normal, Expert and Master add, and the spell points it
  costs at the member's mastery, all as `spells.txt` has them.
- The spells one can cast so far are Roderick's Spirit Arrow, Fire's eight attack spells,
  twenty-eight of the other schools, nineteen that last, thirteen that change a creature and
  Reanimate (see "Spells" below). But for Spirit Arrow and Serena's Meditation nobody knows them yet:
  press Shift+K to try them. For any other spell the status bar says that it is not part of
  the viewer yet; it costs nothing.
- A cast takes the spell's spell points and recovery by the member's mastery of its
  school, from the game's table: Spirit Arrow 1 and 90 (1.5 s, whatever the member's
  Speed). With too few points nothing is cast and the status bar says "Not enough spell
  points". As in the game, Dark spells take no spell points in the minute after midnight,
  every day, and Light spells none in the minute after noon; F still attacks if the member
  has fewer points than the spell costs at other times.
- Spirit Arrow flies at 40 m/s at the creature in the crosshair, or else the nearest one
  in view that is not peaceful, or straight ahead. It must roll to hit, as an arrow does, with the member's
  attack for a shot and 5 for each point of Spirit Magic, so it can miss; a hit does 1-6
  less the creature's Magic resistance.

Spells
- Fire's eight attack spells, by the game's rules (`docs/FORMATS.md`, "Spells"), with its
  missiles, explosions, lights and sounds. All but Flame Arrow always hit, and the
  creature's Fire resistance takes from what they do:

  | Spell | What it does | Damage |
  |---|---|---|
  | Flame Arrow | one missile, which must roll to hit as Spirit Arrow does | 1-8 |
  | Fire Bolt | one missile | 1-4 for each point of skill |
  | Fireball | one missile that bursts | 1-6 for each point |
  | Ring of Fire | everyone within 5 m of the party, 10 m from Expert, seen or not | 6 + the skill |
  | Fire Blast | 3, 5 or 7 missiles by mastery, fanned over 60 degrees about the way the party looks | 4 + 1-3 for each point, each |
  | Meteor Shower | 8, 12 or 16 meteors; outdoors only | 8 + the skill, each |
  | Inferno | everyone in view within 41 m; indoors only | 12 + the skill |
  | Incinerate | one missile | 15 + 1-15 for each point |

- The attack spells of the other schools that are one missile at one creature, by the same
  rules. All but Magic Arrow and Blades always hit, and the creature's resistance to the
  spell's kind takes from what they do:

  | Spell | School | Damage | Its kind |
  |---|---|---|---|
  | Static Charge | Air | 2-6 | Electricity |
  | Lightning Bolt | Air | 1-8 for each point of skill | Electricity |
  | Implosion | Air | 10 + 1-10 for each point | Physical |
  | Cold Beam | Water | 2-6 | Cold |
  | Ice Bolt | Water | 1-7 for each point | Cold |
  | Acid Burst | Water | 9 + 0-8 for each point | Poison |
  | Ice Blast | Water | 12 + 1-2 for each point, each shard | Cold |
  | Magic Arrow | Earth | 3-8 | Physical |
  | Deadly Swarm | Earth | 5 + 1-3 for each point | Physical |
  | Blades | Earth | 1-5 for each point | Physical |
  | Mass Distortion | Earth | 25% of the hit points it has left, and 2% for each point | Magic |
  | Mind Blast | Mind | 5 + 1-2 for each point | Magic |
  | Psychic Shock | Mind | 12 + 1-12 for each point | Magic |
  | Harm | Body | 8 + 1-2 for each point | Magic |
  | Flying Fist | Body | 30 + 1-5 for each point | Magic |
  | Destroy Undead | Light | 16 + 1-16 for each point | nothing resists it |
  | Toxic Cloud | Dark | 25 + 1-10 for each point | Poison |
  | Dragon Breath | Dark | 1-25 for each point | Poison |

- Ice Blast hurts nobody itself: where it stops it breaks into seven shards, which fly off
  level at 10 m/s and fall. Two of them hit the creature it stopped on.
- Destroy Undead only hurts Ghosts, Liches and Skeletons.
- Toxic Cloud drifts at 10 m/s, a quarter of most others' speed. Only a creature stops it: it
  flies through the ground and bounces off walls, and loses a tenth of its speed each time.
  A level floor soon stops it indoors; outdoors, on a building, it slides along it. After
  six seconds it is gone: with an explosion that hurts nobody if walls have kept it within
  50 m of where it started, else without one.
- Dragon Breath bursts as a Fireball does, and hurts the party too.
- The other schools' attack spells that go their own way, by the same rules. They always
  hit, and the creature's resistance to the spell's kind takes from what they do:

  | Spell | School | What it does | Damage | Its kind |
  |---|---|---|---|---|
  | Sparks | Air | 3, 5 or 7 missiles by mastery, fanned over 60 degrees about the way to the creature aimed at | 2 + the skill, each | Electricity |
  | Starburst | Air | 8, 12 or 16 stars that fall as Meteor Shower's do; outdoors only | 20 + the skill, each | Electricity |
  | Poison Spray | Water | 1, 3 or 5 missiles, fanned as Sparks' are | 2 + 1-2 for each point of skill, each | Poison |
  | Rock Blast | Earth | a rock thrown the way the party looks, that bursts | 1-8 for each point | Physical |
  | Death Blossom | Earth | one missile, up in an arc straight ahead, that bursts; outdoors only | 20 + the skill | Physical |
  | Prismatic Light | Light | everyone in view within 41 m; indoors only | 25 + the skill | Magic |
  | Sun Ray | Light | one missile; outdoors only, from 5:00 to 21:00 | 20 + 1-20 for each point | Fire |
  | Shrapmetal | Dark | 3, 5 or 7 missiles, fanned as Sparks' are | 6 + 1-6 for each point, each | Physical |
  | Moon Ray | Dark | everyone in view within 41 m; outdoors only, from 21:00 to 5:00 | 1-4 for each point | nothing resists it |
  | Armageddon | Dark | every creature on the map that is neither stone nor paralysed, and the party; outdoors only | 50 + the skill | Magic |

- Sparks and Rock Blast fall, and only a creature stops them: they roll along the ground,
  slower and slower, and bounce off walls. Sparks leap up from a level floor again and again
  and go out after six seconds. The rock bursts on a creature or after two seconds, and hurts
  the party too if it is near.
- Moon Ray takes the same number of hit points from everyone it strikes, and gives as many to
  every member who is not Dead or Eradicated, up to its full ones. A kill brings no
  experience.
- Armageddon shakes the ground for two seconds. Meanwhile the world is red, the view jerks
  about, creatures are thrown about, and fifty rocks leap out of the ground, whose bursts
  hurt nobody. Then its blow falls. A member can cast it once a day, twice as an Expert and
  three times as a Master; the count begins anew at 3:00 and after a trip.
- Nineteen spells last until a time on the clock (`active_spells.gd`; `docs/FORMATS.md`,
  "Active spells"). With s for the skill, and three values for Normal, Expert and Master:

  | Spell | School | What it does | Lasts | For |
  |---|---|---|---|---|
  | Protection from Fire, Electricity, Cold, Magic, Poison | Fire, Air, Water, Earth, Body | s, 2s or 3s more of that resistance | s hours | everyone |
  | Haste | Fire | 25 points less recovery after a blow or a shot; a Weak member gets none, and who has had it is Weak when it runs out | 64 + s minutes, Master 64 + 3s | one member, everyone from Expert |
  | Shield | Air | halves what creatures' arrows and laser bolts do | 64 + 5s minutes, Master 64 + 15s | one, everyone from Expert |
  | Stone Skin, Bless, Heroism | Earth, Spirit, Spirit | s + 5 more armour class, attack, damage of a blow | as Shield | one, everyone from Expert |
  | Lucky Day, Precision, Speed | Spirit, Mind, Body | 2s + 10, 3s + 10 or 3s + 10 more Luck, Accuracy, Speed | s hours | one, everyone at Master |
  | Meditation, Power | Mind, Body | as much more Intellect and Personality, Might and Endurance | s hours | one, everyone at Master |
  | Guardian Angel | Spirit | a party that falls keeps half its gold and wakes with 1 hit point, half of them or all | s hours | everyone |
  | Day of the Gods | Light | 2s + 10, 3s + 10 or 4s + 10 more of all seven statistics | 2s, 3s or 4s hours | everyone |
  | Hour of Power | Light | Bless, Heroism, Stone Skin, Shield and Haste | 64 + 10s, 15s or 60s minutes, its Haste 64 + 2s, 3s or 12s | everyone |
  | Day of Protection | Dark | 2s, 3s or 4s more of all five resistances | s + 4 hours | everyone |

- A spell for one member asks for it: "Select Target" stands in the status bar, the pointer is
  a cross, the world and its clock stand still, and a click on a face or 1 - 4 casts it; Esc
  casts nothing and costs nothing. As in the game the spell points are only looked at then, and the caster recovers
  for 300 ticks (2.3 s), a little longer than after a cast on everyone.
- Cast again, such a spell takes the place of the one there if it ends no sooner, also when
  it is weaker. All of them end with a rest, a trip and the party's fall.
- A cast shows stars on the faces of those it is for. While it lasts, Bless, Heroism, Haste,
  Shield and Stone Skin have an icon beside each face, the protections, Feather Fall and
  Wizard Eye one in the frame's right-hand panel, and a Guardian Angel hangs in the upper left
  corner. Of Day of Protection's Feather Fall and Wizard Eye only the icons are there yet.
- Spells that change a creature instead of hurting it (`creature_states.gd`; `docs/FORMATS.md`,
  "Creature states"). But for Finger of Death and Dark Containment they cost no hit points and
  anger nobody. Each first has to take hold, but for Turn Undead: the creature's level and its
  resistance to Magic are against it, the skill does not count.

  | Spell | School | What it does | Lasts |
  |---|---|---|---|
  | Turn to Stone | Earth | one missile: the creature does nothing, and no blow, arrow or spell hurts it but Moon Ray | 5s, 10s or 20s minutes |
  | Paralyze | Light | one missile: it does nothing | 3s minutes |
  | Charm | Mind | one missile: it is peaceful, until it is hit | 3s, 6s or 12s minutes |
  | Feeblemind | Mind | one missile: it casts no spells (nor does any creature here yet) | 5s minutes |
  | Slow | Light | one missile: it walks at half its speed and recovers in twice its time | 3s minutes |
  | Shrinking Ray | Dark | one missile: a half, a third or a quarter of its size, and its blows and missiles do as much less | 5s minutes |
  | Turn Undead | Spirit | the undead in view run from the party, until they are hit, whatever their resistance | 3s minutes |
  | Mass Fear | Mind | all others in view run | 3s minutes |
  | Mass Curse | Dark | half the blows, arrows and laser bolts of those in view fail | 2s, 3s or 4s minutes |
  | Dispel Magic | Light | ends every state of those in view, and nothing of the party's | |
  | Stun | Earth | one missile: pushes the creature, and its next attack comes later by 2s + 10 of the table's recovery, 4s + 10 from Expert | |
  | Finger of Death | Dark | one missile: kills in 3s, 4s or 5s of a hundred casts, for no experience | |
  | Dark Containment | Dark | one missile that bursts for 50 + s, and may leave the creature it stops on in any of the eight states | half a minute to 15 minutes |

- A creature that is stone or paralysed stands still in the first picture of what it was doing, a stone
  one in grey. The crosshair and the bursts of spells pass it over, but the party may not rest beside it. One that
  flies falls. The creature's box names its states.
- Reanimate (Dark) raises the nearest dead creature in view within 41 m, if its full hit points
  are at most 10s, 20s or 30s. It gets up where it lies, as its death run backwards, with all its
  hit points, and its body holds no gold any more. It is as its kind is, whatever it was when it
  died: a Peasant is peaceful, a Goblin hostile. It does not fight for the party. With nobody dead
  in view the points are gone, and the status bar says "No valid target exists!".
- Shift+K, the viewer's own, teaches the party them: the game's Zoltan starts with Fire
  Magic at 1 and Torch Light. It gives every member all spells of the schools its class
  can learn, at skill 15, 2000 more spell points, ten times what the dearest spell costs,
  and 50 more of each of the seven statistics, with the hit points that brings; each press
  goes on from Normal to Expert to Master and back to what they had, their quick spells too.
  Perception comes with the schools, at the same skill and mastery, to those whose class can
  learn it by the game's table (all six can): no trainer raises a skill in the viewer, and
  the doors of the Superior Temple of Baa ask for Perception 4 and 8 where the party has 1
  at best. The two other scripts that ask for it see it too: a chest of that temple
  (event 39 of `t7`) and a trap in the Temple of Baa (event 26 of `t1`). The fourth press gives back the skills it raised, and
  leaves any other that a script has taught since.
  The 50 are not kept with the bonuses, so a rest leaves them and a script that asks for a
  bonus, such as a fountain's, does not see them.
- A spell is cast at the creature in the crosshair, or else the nearest one in view that is not
  peaceful (Q strikes at a peaceful one too); with none, missiles fly straight ahead and the meteors fall 20 m before the
  party. They start 25 to 35 m above their target and fall through creatures to the ground.
- A Fireball, a meteor or Dragon Breath bursts: it hurts every creature within 5.12 m plus
  its own size that sees it and is neither stone nor paralysed, and every member not Dead, Stoned or Eradicated if the party is
  within 5.44 m: stand back. So do Starburst's stars, Rock Blast, Death Blossom and Dark Containment. A wall shields from
  it, the ground does not. Of the other spells only Armageddon hurts the party.
- An explosion pushes the creatures it hurts straight away from it, the harder the more of
  their hit points it took (up to 5 m/s, for about a metre), as the game does; they slide
  over the ground, stop at walls and fall off ledges.
- A spell cast where the game does not allow it, such as Inferno outdoors, only gets the
  game's line ("Can't cast Inferno outdoors!") and the sound of a failed spell, and costs
  nothing. At the wrong hour, or once too often in a day, the line is "Spell failed".
- Not the game's: a missile that does not fall stops at the ground outdoors; the game's
  flies on under it. And one that rolls down a steep slope and off it falls from there as if
  dropped; the game's already has some of a fall's speed.
- Not the game's: while an Armageddon shakes the ground, one who already looks further up or
  down than 22.5 degrees keeps to that; the game pulls the view back within them at once.
- Not the game's: Inferno, Prismatic Light and Moon Ray strike a creature whose middle can
  be seen; the game takes each that has a pixel in the picture.
- A model creature an explosion kills is thrown as a ragdoll with that push ("Fighting").
  Models without a skeleton (bat, cobra, dragon, drake) and the game's sprites play their
  dying pictures and slide with the push instead.

The creature's box
- Holding the right button on a creature (at the crosshair, or under the free pointer,
  as far as can be seen) opens the box the game shows (`info.gd`; `docs/FORMATS.md`,
  "the creature's box"): the parchment in its frame, 256 pixels square, 40 from the top,
  30 pixels right of the pointer on the left half of the screen and 286 left of it on
  the right half. On it the creature's own pictures from the front, at their own size
  and moved up or down as the game moves that kind: it fidgets first, then stands a
  second or two and attacks or fidgets, in turn. Over them its name in the game's comic
  font, and its health bar: as wide as its full hit points (25 to 200 pixels), green,
  yellow at two thirds, red at a third. A model creature shows its sprites here too, as
  the game has no other picture of it.
- With the Horn of Ros in the party it also says the hit points, as in the game. In its lower
  left corner stand the states that spells have left the creature in (Charmed, Slowed, ...). A creature that is someone (an NPC) would be named "Name the Profession" in
  the game; the maps' creatures here are none.
- Food and gold are the party's and change as scripts change them.
- The status bar names what the crosshair is on, as the game does for what the mouse is
  on, and shows one-line messages ("+1 food"). Longer text stays over the world.
- The compass strip turns with you. The small map is north up with an arrow for the
  party: outdoors a cut from the map's own picture, indoors the wall lines stored in
  the map file. It zooms in the game's three steps.
- Wide windows. The game's screen is 4:3. In a wider window the frame is made as wide
  as the window instead of leaving black bars: the opening for the world grows, the
  panel with the small map stays at the right edge, and the four portraits stay
  together under the middle of the opening. The room that opens up on either side of
  the portraits is closed with a pillar and a plate of the same marble without a
  portrait niche, and the top edge is drawn out. That is the viewer's own composition
  from the game's art, not a screen the game has (`docs/FORMATS.md` says what each part
  is made from). It applies from about 16:10 (a window at least 116 game pixels wider
  than 4:3) up to a little beyond 32:9 (3.7:1); windows between 4:3 and 16:10, and
  wider ones than that, keep bars. The menu sits in the middle of the wider opening.
  Shift+O switches the wide layout off and on: off, the screen keeps the game's 4:3 shape
  whatever the window, with the frame and without it.

The Escape menu and its Controls page
- Esc opens the game's menu over the world, which stands still meanwhile, and frees the
  mouse. The pictures are the game's; the buttons, the lit choices, the ticks and the
  slider knobs sit where `MM6.exe` puts them (see `docs/FORMATS.md`). A button shows
  its pressed picture while the mouse is down and acts when it is let go on it. Esc
  again, on either page, goes back to the game. Without the frame (Shift+U) the menu is
  shown in the middle of the window.
- Resume Game goes back. Quit and New Game ask first with the game's own line ("Are
  you sure?  Click again to quit") and act on the second click. New Game forgets
  everything the party has done and puts it at the first map's start marker; the game
  goes on to party creation, which the viewer does not have.
- Controls has the game's settings under the game's names and starting values. Five
  of them act on the viewer:
  - Sound Volume: how loud the sound effects are, in the same ten steps. As in the
    game, every click on a volume lets you hear it: a church bell for the sound, a harp
    for the music, a voice for the voices (the last two not at the bottom step).
  - Walksound: footsteps on or off.
  - Music Volume: ten steps with the game's own loudness table; the bottom step is
    silence.
  - Turn Rate: how Left / Right turn. 16x and 32x turn a 16th or a 32nd of a turn per
    step, as in the game, Smooth turns evenly. The game's default is 32x on a fast
    computer. How often a step repeats while a key is held (16 times a second) and
    how fast Smooth turns (half a turn a second) are the viewer's choices.
  - Graphics Detail: the game's three steps, laid onto what costs the viewer most.
    High is the viewer as it was. Medium halves the smoothing of edges and the reach
    of the sun's shadows and drops the shading of corners. Low has no smoothing and no
    shadows.
- The settings are kept between runs in `user://options.cfg` (Godot's folder for the
  project's own data). The self-test runs neither read nor write that file.

The Town Portal book
- M opens the book of the Town Portal spell, the game's map of its six towns: New
  Sorpigal, Mist, Silver Cove, Free Haven, Blackshire and White Cap. It is laid out as
  `MM6.exe` draws it (`docs/FORMATS.md`, "Town Portal"), with the game's pictures, the
  title in the game's book font, and the towns' click boxes from the game. The world
  stands still meanwhile, and the frame is switched on while the book is open, also
  when U has turned it off. In a wide window the book is in the middle of the opening.
- Pointing at a town says "Town Portal to ..." in the status bar. A click takes the
  party to the game's place and facing for that town, on its map; on the map one is in
  it only moves the party. The book opens and closes with the game's sounds; Esc, M
  and the Exit tab close it.
- Not as in the game: M opens it without casting the spell (Water Magic at Master),
  and a town costs no spell points (the game takes 20). The standard build has all six
  towns' maps (`oute3 oute2 outd1 outc2 outb2 outc1`); in a build with fewer, a town
  whose map is not part of it says so and the book stays open. Shift+M has the
  viewer's list of built maps.

The Rest screen
- R, or a click on the frame's tent, opens the game's Rest screen, laid out as `MM6.exe`
  draws it (`docs/FORMATS.md`, "Resting and waiting"): the marble, the landscape of the
  time of day, the turning hourglass, the time and the date, and the food a rest takes,
  in the game's words and font. The world and its clock stand still while it is open,
  and the frame is switched on, also when U has turned it off. In a wide window the
  marble is in the middle of the opening, with black beside it, as a building's room
  is without its wide picture.
- As in the game it does not open in the air ("You can't rest here!") nor with a hostile
  creature within 2560 game units indoors or 5120 outdoors ("There are hostile enemies
  near!").
- A rest takes the food the game takes: indoors 2; outdoors by the ground under the
  party (grass 1, snow 3, desert 5, cooled lava and badlands 4, swamp 3, anything else
  and anything built 2). Rest & Heal 8 Hours eats it, every member who is not dead gets
  full hit points and spell points, and everyone falls asleep, the dead too: their faces
  close their eyes, nobody has a gem, and the gold frame stays where it was. Eight hours
  later everyone wakes and the screen closes by itself; Exit Rest and Esc wake them
  too. Wait until Dawn (to 5:00), Wait 1 Hour and Wait 5 Minutes move the clock on
  without healing, and the screen stays open. The time runs on the screen, six minutes
  a drawn frame, as in the game. A rest refuses a wait, and a rest or a wait a rest
  ("You are already resting!"), with the game's sound; so does a rest without the food.
  Exit Rest and Esc close the screen, passing what is left of a rest or a wait at once.
- An encounter can break a rest as it starts, as often as the map's "Enc" in MapStats says
  (10 times in 100 in New Sorpigal): the screen closes with "Encounter!" and the game's
  sound, a group of one of the map's three kinds stands near the party, 5 to 15 m away
  outdoors and 2.5 to 7.7 m indoors, and an hour and up to five minutes have passed. One
  member is awake; the others sleep on until a blow wakes them or nobody else can act.
  No food is eaten and nobody is healed. As in the game none comes where the map has no
  living creature but peasants, nor outdoors away from everything built.
- Days without a rest wear the party down, as in the game (`docs/FORMATS.md`, "Days
  without rest"). A day counts as the clock passes 3:00, in the world, during a wait or
  during a rest. The first changes nothing. From the second on everyone is Weak, and each
  day the party eats one food, or without any loses hit points (31 go to 11, then to 3).
  From the fourth on each member may die (5 times in 100 for each day) or go Insane (10
  times in 100 for each). A rest that no encounter breaks starts the count again as it
  begins, and so does a trip by coach, ship or on foot. A new game starts with one day
  counted, so its party is Weak at the first 3:00 unless it has rested.
- Prince Nicolai, once the party has sneaked him out of the castle (quest 90), is gone when
  the Rest screen closes, or at the end of a trip by coach, ship or on foot, as in the game
  (`docs/FORMATS.md`, "Nicolai slips away"): the party has quest 95, to find him, and he is
  at the Circus. As in the game it is enough to open the screen and close it again.
- The buttons and the tent show their pressed pictures with the game's sounds.

The Calendar
- T, or a click on the frame's Calendar spine (the right-hand one of the four books),
  opens the game's Calendar, a page of the book laid out as `MM6.exe` draws it
  (`docs/FORMATS.md`, "The Calendar"): under the title, in the game's words, fonts and
  places, the time with the part of the day (night, dawn, day or dusk), the day of the
  month with its weekday, the month with its name, the year, the phase of the moon with
  its picture, and the name of the map. The moon follows the game's table of the 28
  days of a month: new on the 1st, full from the 15th to the 17th. The world and its
  clock stand still while it is open, and the frame is switched on, also when U has
  turned it off. In a wide window the book is in the middle of the opening, with black
  beside it, as the Rest screen is.
- It opens and closes with the book's sounds, and the spine shows pressed as it opens.
  Esc and the Exit tab close it; over the tab the status bar says so. T, R and the
  other keys do nothing on it, as in the game, nor does a click on the page or on the
  frame.

Light by the hour
- Outdoors the light follows the clock, however it moves: in the world, over a rest or a
  wait, a trip, a new game. When night falls and how dark it gets are the game's
  (`docs/FORMATS.md`, "Light by the hour"); a sun of the viewer's own renders it
  (`docs/adr/0001-light-by-the-games-hours-with-a-godot-sun.md`), in `daylight.gd` and `level.gd`.
- The sun is in the east at 5:00, overhead at 13:00 and in the west at 21:00, and casts
  shadows. Low in the sky it is warmer. It stands in the sky where its light comes from, in
  front of the clouds, and fades as night falls; the game has a picture of a sun (`LUN-SUN`)
  and never draws it. On the sea it glints in small pieces, on the ripples (`shaders/water.gdshader`,
  `shaders/water_hd.gdshader`). What is turned away from it is darker the further it
  is from 13:00, as the game's shades are.
- Night comes from 20:00 to 21:00 and goes from 5:00 to 6:00. There is no sun then, and the
  party's own light shows what is near; from 1024 game units (10 m) on, everything has 13 % of
  its daylight, the haze and the sky with it. (The game stops at 35 % while night falls and
  drops the rest at 21:00 at once; here it gets dark evenly.) Fires and torches stay bright. Trees and
  creatures shown as sprites take no light and are given the hour's, by their distance from
  the party.
- The arch over the small map has the hour's sky, indoors too: stars at night, a red dawn, the
  day, a lilac dusk. Nothing else changes indoors, as in the game.
- An outdoor map has the game's first sky (`sky01`) when the party first comes to it or it
  refills, and another of the game's sixteen on a return on another day of the month, one time in
  five one of the seldom ones, most of them heavy clouds.
- Shift+L holds the light of 1 pm, for whoever wants to see the world at night. Shift+N shows
  a sunset and stars in the evening, at night and at dawn: the game has the pictures
  (`sky_sns1`, `sky_nit1`) and never shows them, so this is off from the start.

Buildings
- Using a building's door opens the game's own screen for it, laid out as `MM6.exe`
  draws it (`docs/FORMATS.md`, "The screen inside a building"): the room's video plays
  in the opening of the frame, with the video's own sound, and the right-hand panel is
  covered by the room's board with the building's name, the portraits of the keeper
  and of everybody who is there, and the Exit button. The frame is switched on while
  the screen is open, also when U has turned it off.
- Buildings keep the game's opening hours (`docs/FORMATS.md`, "Opening hours"): shops,
  most guilds, stables and ships shut for the night, taverns only from 2 to 5, the
  thieves' and the Dark guilds by day, and the town halls let nobody in but from 10 to 14.
  The door of a shut one does not open, and the status bar gives its hours, "This place is
  open from 10am to 2pm". Houses, throne rooms and dungeons are always open.
- A click on a portrait turns to that person: the topics appear in the game's list,
  and the status bar names what the mouse is on in the game's words. Choosing a topic
  runs the game's dialogue script: the reply is written on the leather strip that
  rises from the bottom of the room, and quests, items, gold and awards change as the
  script says. Topics change afterwards where the script changes them. Exit or Esc
  goes back to the room, and from there out.
- The keepers of weapon, armour, magic and general stores list what the game lists
  (Buy, Sell, Identify, Repair, Special); the lines only say that trade is not
  implemented.
- Docks and stables list the routes of the game's timetable in the game's words ("3
  days to Mist"), read from `MM6.exe` (`docs/FORMATS.md`, "Travel by coach and ship"):
  only the ones that leave today, and of those only the ones whose quest bit is set (the
  Adventure goes to Silver Cove once the party has been there, the Queen Catherine only
  after the traitor is exposed). On a day with none the keeper's board says "Sorry, come
  back another day". A route to a built map takes the days it takes, at the same hour,
  and the party arrives where the game puts it (by the stables or the dock), facing the
  game's way; a route within the map one is in only moves the party. Shift+C, a switch
  of the viewer's, lets every coach and ship leave on any day (the quest bits still
  count, and at night the stables and docks are shut all the same); it works with a board
  open too, which then lists its routes again.
- While Lady Fleise's quest to fix the stable prices is open, the keeper of each stable has one
  more line below the coaches, "Price Fixing", also on a day when none leaves
  (`docs/FORMATS.md`, "Stable prices"). A click on it, and this keeper agrees and has it no
  longer. Lady Fleise pays when all nine have agreed: 25,000 gold up to 30 midnights after
  she gave the quest, then 5,000.
- The game's clock: a new game starts at 9 in the morning of Monday 1 January 1165, and
  time runs as in the game, thirty times as fast as in the room (a day in 48 minutes),
  while no building, menu, book, Rest screen or Calendar is open. Travel and walking on
  add their days and, as in the game, heal the party as a rest does and end every
  member's recovery; a week passes when every member is unconscious or dead. Months have 28 days, so
  every month starts on a Monday. Shift+Tab shows the date and the hour. Scripts that ask for
  the hour, the day of the year, the weekday or the month get them (the circus is in
  town on its days of the year, a shrine blesses in its month).
- On foot from one outdoor map to the next, as in the game (`docs/FORMATS.md`, "Travel
  on foot"): the fifteen outdoor maps lie in a grid of five columns and three rows, and
  past 22528 game units from a map's middle (about 225 m), north, south, east or west,
  the game's screen asks "It will take 5 days to travel to Misty Islands. Do you wish to
  leave New Sorpigal?". Yes lets five days go by and eats a food a day (without food
  enough everyone is Weak afterwards), and the party arrives on the ground of the map
  beside, as far back across the line as it was past it, facing as it did; at a corner it goes to the map diagonally beside. No leaves it at
  the border. Where there is no map, at the edge of the world, the party stops at the
  border. Not while flying (Shift+F).
- A doorway to a dungeon asks first, as in the game: the dungeon's picture, its name,
  the game's description of the place, and Yes and Cancel. Ways out of a dungeon ask
  "Do you wish to leave ...?" on the same board, with the world still in view. A
  castle's gate asks and then leads into the throne room.
- Some buildings lead on from inside: a picture of the way hangs beside the people, and a click
  on it asks "Enter ...". The High Council's, to the Oracle, is there only once the
  party has done all eight council quests, and the one behind the Oracle, to the Control Center,
  once she has given the party access; the six houses over the Free Haven Sewer always show theirs
  (`docs/FORMATS.md`, "The screen inside a building").
- In a wide window the board moves out with the right-hand panel and the leather strip
  runs the whole width. The room fills the wider opening with its wide, high
  resolution picture ("Wide rooms" below); with the game's own textures (Shift+T) the video
  keeps its shape in the middle, black beside it.
- A build made before this screen existed has no pictures for it: `tools/build_godot.py
  --houses-only` adds them (about two minutes; it needs `ffmpeg` for the videos, and
  without it the rooms stay black).
- The party has gold, food, a list of carried items and a quest list. Item checks are
  real: Goblinwatch stays locked until the town hall clerk has given you its key.

Outdoors
- Decorations with an event can be used: fruit trees give food and change their picture,
  wells and fountains run their scripts, chests hand over their named items once.
- What a script gives or takes goes to the members it chooses, mostly the selected one: hit
  points, spell points, statistics, resistances, level, armour class, age and skills. The
  fountain of Might in New Sorpigal makes the blows of the one who drinks harder, a
  resistance halves what a creature's attack of that kind or a burst does to the one who
  has it, up to four times, and whether a sword in a stone gives way depends on the Might
  of the one who pulls. What is
  only for a time ends with the next rest or trip, or on the fourth day without one; some
  fountains that raise a statistic for good help each member once.

Dungeons
- Doors slide the way the map file says (direction, distance, speed), block you while
  closed, and keep their texture aligned the way the game computes it.
- Switches (including ones that move several doors and change their own picture),
  chests, teleporters, exits, floor and wall triggers, and scripts that run on
  entering a map. A map remembers its doors, switches and script variables until it
  refills.
- Timers run a map's scripts by the game's clock (`docs/FORMATS.md`, "Timers"), outdoors
  too: every so many half minutes, each day at an hour from the day after the party came, or
  each week, month or year. A rest, a wait or a trip counts, once it is over; the clock and
  the timers stand still in a building or a menu. Wells with so many drinks are full the first
  time the party comes to a map, and fill again when it has been away for a day. What a timer's
  script says shows in the status bar for two seconds, unless a chest's contents or the party's
  list are showing.
- Lights sit where the map puts them; the party carries its own light. Scripts
  switch them off and on (the Temple of the Sun puts out two of its lights for the night
  when it is entered), and the map remembers it.
- Scripts can make a face see-through or let the party pass through it (the lifts of
  the Dragoons' Caverns do that with the seam at their top), and faces the map marks as
  passed through from the start, such as stair risers, are not solid.
- Decorations the map hides until a script shows them, such as the barrels of the Shadow
  Guild Hideout once Sharry is free, are neither seen nor in the way until then.
- Random gold and food (gold veins, Snergle's Caverns) are 1 up to the script's amount,
  as `MM6.exe` rolls them.

Creatures
- A map holds the creatures stored with it plus what its spawn points produce. The
  spawn points are filled when you first enter a map, by the game's own rules: group
  size from the map's "Appear #" range, each member's strength rolled with the odds of
  the map's "Dif" setting, the first member on the spawn point and the others around it
  (0.64 m indoors, 1.28 m outdoors). So a fresh map differs from run to run; once
  rolled it keeps its creatures until it refills. Scripts that summon creatures
  use the same rules.
- A map refills when its Refill Days have gone by since it last did, the first visit
  counted as the first time (`docs/FORMATS.md`, "Refills"): as the party comes to it, its
  creatures are rolled again, its chests are full, its doors, switches and script variables
  are as they were at first, and its wells are full. New Sorpigal takes 168 days, most
  maps 672, the Arena one. It never happens under the party's feet.
- Coming back to a map before that, everyone alive but those a spell holds is back where they started, with their
  full hit points, and the angered ones are peaceful again if their kind is; the dead stay
  dead. The same happens round the party when more than four hours pass at once: when Exit
  or Esc ends a long rest or wait early, and when the whole party falls in New Sorpigal.
- Creatures are put down where the game's movement would leave them: lifted onto the
  ground if stored below it, dropped onto what is under them if stored in the air,
  flyers left at their height. Members of a group that overlap step apart once, since
  the viewer's creatures keep out of each other's way but do not push.
- Creatures walk about by the rule the game has for its peaceful ones (read from
  `MM6.exe`; `docs/FORMATS.md`, "Creatures that wander"). When one has finished what it
  was doing it stands for a second or two, one time in four, or else walks: towards the
  place it started from, give or take 22.5 degrees, for a quarter of the time its
  distance from there plus a random share of its range would take. So it goes to and
  fro through its starting place. Range and speed are the monster table's: a peasant
  strays up to 51 m at 1.4 m a second, a goblin 26 m at 1.6. Only the 30 creatures
  nearest to you within 102.4 m do this, as in the game; the others stand.
- Nobody walks through a wall or a closed door, up a ledge higher than 0.3 m, off a
  drop higher than 0.5 m, up a steep slope, into another creature or into you, and
  outdoors nobody walks into water. Flying creatures keep their height and rise with
  the ground. One that meets a wall walks along it, or stops.
- A creature keeps the heading it walked in; it does not turn to you by itself. Point
  at one and its name shows, as the game names what the mouse is on; use it (E or a
  click) and it stops, turns to you and looks at you for four seconds, or until you are
  8 m away. Then it goes back to its own business.
- A creature listed in `models/monsters.json` is shown as its 3D model, wearing the
  texture of its strength tier and scaled to the height of its sprite's drawn figure.
  It plays its walking clip while it walks, faster for a faster creature, and its
  fidget clip half the times it stops, where the model has them; a model without a
  walking clip (bat, cobra) glides. Any other creature is the game's sprite,
  seen from the side it turns to you: the build writes the game's eight views of it,
  standing and walking (five drawn, three mirrored).
- Not the game's: the game turns every creature that stands or fidgets towards the
  party. A turn takes a moment instead of none, a creature at its starting place sets
  off in any direction, and the game fidgets only creatures that are hostile or far
  away. How creatures avoid walls, drops, water and each other is the viewer's own; the
  game has its own collision code for that.
- `-- --calm` starts with calm creatures: everyone stands exactly where they were put,
  does not wander, fidget or turn to look at you, and leaves the party alone; hit, they
  still stagger and die. The quest tests run that way (`Creatures.calm` in
  `creatures.gd`). The self-test keeps a truce instead (`Creatures.truce`): hostile
  creatures wander like the others, except during its fighting checks.

Music
- Each map plays the track the game's map table gives it ("Redbook Track"), from the
  game's own MP3 files: New Sorpigal and the Misty Islands share track 2, Goblinwatch
  has 8, the Abandoned Temple 9, the forge, the outpost, four of Castle Ironfist's
  dungeons and the Hall of the Fire Lord 7, the Temple of Baa and the three temples of
  Bootleg Bay 14. A track repeats, and it
  carries on when the next map plays the same one. Switching the music off and on
  again (Shift+P) starts the track from its beginning. The self-test runs are silent.

Sound effects
- The sounds are the game's own, and each is played where the game's code plays it
  (the addresses are in `docs/FORMATS.md`):
  - Interface: the chime with the menu's two questions; a door falling shut when you
    quit (the viewer waits for it before it closes); the click of the small map's + and
    - buttons; the three volume samples. The rest of the menu is silent in the game too.
  - Footsteps: outdoors the sound of the ground under you, by map square (grass, dirt,
    mud, road, water, snow, desert, swamp, cooled lava, badlands), with the running set when you run
    (Shift); on anything built, and everywhere indoors, wood. The game listens for
    steps again half a second after you stood still, so the first step can be that late.
  - Doors: each dungeon has its door sound (Goblinwatch, the forge, the Temple of Baa,
    the Temple of the Fist and the Temple of Tsantsa stone, the other dungeons wood). It goes round while the door moves and comes from the door;
    when the door arrives the game's latch or thud follows. Doors the map marks as
    silent make no sound.
  - Buildings, chests, scripts: the two door sounds on entering and leaving a building,
    the greeting of the people inside (each kind of room has its voice), a temple's
    farewell, a shopkeeper's to a party with more than 10000 gold, the click of the
    Exit, Yes and Cancel buttons, the chest's creak, the jingle when gold is found, the chime when a script gives a
    quest, an award, experience or food (or takes them), the teleport sound when a
    script moves you within a map, and any sound a script plays itself.
  - Decorations that have a sound in the game's table are heard near them: campfires
    and cooking fires, fountain statues, ships.
- Not the game's: how far a sound in the world carries (full strength within 4 m, gone
  at 45 m) and that it comes from its direction. Indoors the game uses a splashing
  step on water floors; the viewer does not know those floors and uses wood.
- The self-test runs make no noise; they note what would have sounded and check that.

## What does not

- Of the 99 spells 70 can be cast: Spirit Arrow, Fire's eight attack spells, twenty-eight
  attack spells of the other schools, nineteen spells that last, thirteen that change a
  creature and Reanimate. There are no items in hand and no statistics screen. Creatures cast no spells (one whose roll
  picks its spell makes its first attack), and their special attacks (curses, poison,
  sleep, weakness, broken items) do nothing. Of the
  members' conditions Weak, Asleep, Unconscious and Dead have effects: a Weak member's
  blows, arrows and spells on creatures do half, and a sleeper cannot act until a blow
  or the end of the rest wakes it (when nobody else can act, the first sleeper wakes).
  Scripts give and end every condition as the game's do, so the stat fountains of
  Blackshire, the Frozen Highlands, Kriegspire and Dragonsand leave the drinker
  diseased, Dead or Eradicated, as `MM6.exe` reads their scripts (`docs/FORMATS.md`,
  "Conditions"). Of the others, Afraid, Drunk, Insane, poison and disease change the
  member's statistics as in the game and nothing else (after a rest the game keeps back
  part of the points of one who is poisoned, diseased or Insane; here a rest gives them
  all); Cursed, Paralyzed, Stoned and Eradicated change nothing. All of them show the
  face of one at ease, and such a member still acts. There are no temples to heal. Nobody gains levels: a
  kill's experience is shared and kept, but not shown. Searching a body gives its gold and
  the item it carries; the random item of its Treasure is not rolled. An item on the ground lies
  where it would fall at once, and the party cannot put one down. The members' faces do not change when they are
  hit or miss. Each member's random ring from the Quick Start is not rolled, and the
  Books of Learning it packs (each magic school's second spell) are left out: there are
  no packs. Enchanted items and hired people, which the game's routines
  add to the members' numbers, count nothing yet, and nothing breaks an item. A blow
  does not roll a second weapon in the off hand, a dagger at Master does not triple one
  blow in ten, and no weapon slays a kind of creature: nobody has those yet. Turn-based
  mode is not there.
- The Spellbook: opening it does not stop the sounds that are playing, as the game does,
  and the frame's button shows pressed for a tenth of a second, where the game shows it
  for a frame. A member whose quick spell is set says nothing (there are no voices).
  A cursed caster casts as well as any.
- An arrow of the party's is harder to hit with from 10.24 m on, and harder again from
  25.6 m: in the game the distance does not count for the party (`docs/FORMATS.md`,
  "the missile of Spirit Arrow").
- When the whole party is down the game first plays its "losegame" video; the viewer
  does not (the week that passes, it does).
- In the Escape menu, Load Game and Save Game say that they are not implemented: there
  are no saved games. On the Controls page, Char. Voice Volume can be set and is kept,
  but has nothing to act on yet (no voices).
- The frame is a display. Its books and buttons do nothing but Cast Spell, the tent and the
  Calendar's spine, and a portrait cannot be opened. The two windows for hired people
  stay empty, and somebody who is with the party still shows in the building they came from, where
  the game leaves them out. The small map shows a whole map from the start; the game reveals it
  as you explore.
  Indoors, lines far above or below you are dimmed by a rule of the viewer's own.
- Inside buildings only talking and travelling work. Shops, temples, training, taverns,
  banks and guilds say that their service is not implemented, and of their keepers'
  own menus only the shops' lines are shown. At the door of a shut building the selected
  member says nothing (no voices). The shopkeepers' lines for a party that bought or
  sold something are never heard. The Exit, Yes and Cancel buttons do not show their
  pressed picture.
- The list of maps (Shift+M) is the viewer's own plain panel over the darkened world, not
  one of the game's screens: outdoors, dungeons, temples, castles and other places, each
  in the game's order and going to the start of its map. It scrolls when the maps do not
  fit the window, and opens on the map the party is in.
- The Rest screen: hired people do not lower the food a rest takes. Indoors an encounter
  comes in where the party could see it, on a floor no higher than its own; the game takes
  any place in the party's sector with a floor within 1024 units, up or down. A pressed
  button shows for a tenth of a second, where the game shows it for a frame. A refusal has no
  word from the active member (the game's speech 13: there are no voices), and opening
  the screen does not stop the sounds that are playing, as the game does. There is no
  turn-based mode to refuse a rest in, and no Water Walk to refuse it over water.
- The Calendar: opening it does not stop the sounds that are playing, as the game does,
  and its spine shows pressed for a tenth of a second, where the game shows it for a
  frame.
- No fog: on some days the game has one on an outdoor map by day, with chances of the map's
  own (`docs/FORMATS.md`, "Light by the hour"). A map entered outdoors from 21:00 plays its own
  music, where the game plays the CD's track 13. The Torch Light spell does not make the
  party's light reach further.
- Travel is instant and free: the game takes gold for the passage and shows the
  journey for a moment while a member of the party speaks. Hired people who shorten a
  journey in the game (a navigator, a horseman; a guide, tracker or pathfinder on foot)
  do not here. Routes whose map is not built say so.
- Townsfolk in the street cannot be talked to: one that is used stops and looks at
  you, and that is all.
- Item spawn points (loot lying about) are not filled, neither on a first visit nor when a
  map refills, and the decorations that the game then gives something to find have nothing.
- Indoors the game keeps a group inside the spawn point's sector; the viewer has no
  sector lookup and asks for a clear line to the spawn point instead.
- Script effects with nothing to show are skipped or reported as a line of text: traps,
  damage, summoned objects, sounds, random items. A door of the Superior Temple of Baa that
  refuses the party says "You take 50 damage." and takes no hit points. The traps and the damage that a timer brings
  every few seconds are skipped without a word.
- Light radius is a guess from an undocumented field; walls do not block lamp light.
- Nothing is saved between runs.

## What the build step changes

- Textures and sprites are enlarged 4x with a Lanczos filter. This smooths them; it
  adds no detail. Terrain tiles are padded with their neighbours' pixels first.
- The terrain gets smooth vertex normals; buildings and dungeon walls keep flat faces.
- Faces that can change (door parts, switches, anything that starts an event) are left
  out of the static mesh and written one by one into `assets/<map>/scene.json`.
- Buildings, people, topics and the dialogue script go into `assets/world.json`.
- The screen frame is put together from its six pieces into one picture, with the
  opening for the world and the colour-keyed opening of the small map made see-through.
  It, the portraits, the small pictures drawn on it, the two fonts and each outdoor
  map's picture are enlarged like the textures and go into `assets/ui` and
  `assets/<map>/minimap.png`. The pictures of the Escape menu and its Controls page go
  into `assets/ui/menu`, with the two lines of `global.txt` the menu asks with. The Rest
  screen's pictures go into `assets/ui/rest`: the marble, the pressed buttons and tent
  enlarged, the 240 landscapes of the times of day at their own size in `terra/`, the
  hourglass in `hglas/`, and `rest.json` with its lines of `global.txt`. The Calendar's
  page, its moons and the pressed spine go into `assets/ui/calendar`, with
  `calendar.json`: its lines of `global.txt`, and from `MM6.exe` the phase of the moon of
  each day of the month and the part of the day of each hour; its font `book` into
  `assets/ui`. The Spellbook's page, its nine schools' emblems, spells and tabs and the
  pressed Cast Spell button go into `assets/ui/spellbook`, with `spellbook.json`: its
  lines of `global.txt`, from `MM6.exe` the place of every picture and name, and from
  `spells.txt` what each spell does and costs, for the box about it; its font
  `spell` into `assets/ui`. What every spell is called, costs, shoots and sounds of is
  in `assets/world.json`, "spells". The Town Portal book's pictures go into `assets/ui/book`, with
  `portal.json`: its texts and its six towns, each with its click box, name, map, place and facing, read from `MM6.exe`. The
  three gems and the six pictures of the gold frame round the selected face
  (`aframe1`-`aframe6`, from the sprites), the three health bars, the gravestone and the
  members' faces for at ease, Weak, Asleep and Unconscious (`world.json` names them
  by expression, as the game's DPFT table does) go into `assets/ui` as well, and the creature's box (its
  parchment, frame and health bar, with the line "Hit Points") into `assets/ui/info`,
  its font `comic` into `assets/ui`. `tools/build_godot.py --ui-only` makes `assets/ui`
  and `assets/sky` again in a build that is already there (half a minute).
- `world.json` holds what all maps share: buildings, people, the dialogue script, the
  party as the game's member records (`party`, from the Quick Start party) and the
  tables in `MM6.exe` its numbers are worked out from (`party_rules`), the game's
  creature table (`creatures`, from `monsters.txt`: number, name, level, hit points, armour class, hostility, speed, recovery, attacks with their
  dice and missile, treasure, resistances, by picture name), the missiles (`missiles`:
  speed, lifetime and pictures from the object list) and the lines of `global.txt` a
  fight shows. `tools/build_godot.py --world-only` writes it again in a build that is
  already there. A creature shown as a sprite also gets its attack, stagger, dying and
  dead pictures from every side, and every creature its four sounds; the fight's sounds
  (blows, the bow, a member being hit) go into `assets/sounds`. Every creature's record
  has the front of its attack and fidget (`front`) for the box of a right click, and
  each kind in `creatures` how far its picture is moved there (`lower`), and whether it leaves
  no body (`bodiless`: the game's files lack the picture of a dead one).
- The music is not changed: the tracks the built maps play are copied from
  `game/Sounds` to `assets/music`, with `tracks.json` saying which map plays which.
  Godot does not import that folder; the viewer reads the MP3 files directly.
  `tools/build_godot.py --music-only` adds the music to a build that is already there.
- What the screen inside a building is drawn from goes into `assets/ui` (the fonts
  `arrus` and `create`, `house/` with the boards, buttons, the leather strip and the
  pictures of ways, `faces/` with the portraits of everybody in the built maps'
  buildings), enlarged like the textures. The room videos (114 for all the maps) go
  into `assets/rooms`: each video's frames, unchanged, side by side in one lossless
  WebP picture, its sound as a WAV file, and `rooms.json` with frame counts and
  speeds. Godot does not import that folder. `ffmpeg` reads the game's video format.
- The sound effects the viewer plays and the voices of the buildings the maps lead into
  (512 for all the maps) go into `assets/sounds` as
  `<number>.wav`, numbered as in the game's sound table, with `names.json`. The game
  stores them as 4-bit ADPCM, which Godot does not read; they are decoded to the same
  samples at 16 bits (checked against ffmpeg's decoder: no difference). Each outdoor
  map's `scene.json` gets the footstep sound of every map square, each dungeon's its
  door sound, and decorations and doors their sound or silence. Each outdoor map's
  `scene.json` also gets the food a rest takes on every square (`rest_food`) and the
  circle round each of its models (`model_circles`), and every map's the chances of an
  encounter that breaks a rest (`rest_encounter`) and the items on its ground with their
  pictures (`loose`).
  `tools/build_godot.py --sounds-only` makes `assets/sounds` again.
- The arch of the small map is written once for each part of the day (`assets/ui/arch`), cut
  from the frame put together with it, and the skies once for all maps (`assets/sky`). Which
  skies are common and which seldom is read from `MM6.exe` into `world.json` (`skies`).
- For wide windows two blank marble plates, their end and a pillar go into `assets/ui`
  (`plate_l`, `plate_r`, `plate_end`, `pillar`): rims and sill from the portrait plate,
  the stone from the Load Game screen's list.

Added by the viewer, not in the game: the sun in the sky, its colours, its shadows and its glints on the sea, sunsets and stars
(Shift+N), ambient occlusion, haze, a moving two-layer water surface, open sea beyond the map edge, the map list, mouse look
(Alt).

`assets/` and `.godot/` hold converted game data.

## Upscaled textures

The world textures that have an upscaled version in `assets/textures_hd`
(`tools/hd_textures.py`) are shown with it from the start. Shift+T switches to the game's own
pictures (enlarged with a plain filter) and back; `-- --original-textures` starts with
those.

## Wide rooms

The game's room videos are 460 x 344 and fill the opening of a 4:3 screen. For each of
103 of the 114 rooms the maps lead into (all but those of the maps built last),
`assets/houses_hd` has one still picture, 3618 x
1548: the video's first frame enlarged four times by a learned upscaler (Topaz "Low
Resolution V2"), and the room continued to the left and right by an image model
(Gemini "nano banana 3"), both run through ElevenLabs by `tools/hd_houses.py` (its
header has the steps and the prompts: a dungeon's doorway is continued as a wall seen from
outside, not as a room). **What lies beyond the video's edges is invented
by the image model; it is not in the game.**

With the upscaled textures on (the default; T outside a building switches), a room is
shown with its picture, 804 pixels of the game's screen wide: enough for a 21:9 window,
and in a 16:9 or 4:3 one the middle of it. The video still plays: where its frame
differs from its first frame the video shows, elsewhere the still, lit as the frame is
(`room.gdshader`). So people move at the video's resolution in a room that is sharp.
In a window wider than the picture the room is mirrored at the picture's ends and goes
dark. With the game's own textures the video is shown alone, as the game shows it.

The Escape menu and its Controls page use the same upscaler's enlargements of all
their pictures (`assets/houses_hd/menu`), with the same switch. The menu's background
has no widened version: ElevenLabs refused to make one (its moderation blocked the
picture, which carries the game's logo), so in a wide window the world still shows
beside the menu.

The pictures are read as they are; Godot does not import that folder.

## High resolution spells

What the built spells send and leave behind, their missiles, explosions and shards, has a high
resolution look, which the viewer starts with; Shift+T switches it with the textures, also for
what is in the air (`missile.gd`). There are two kinds:

- **Drawn by a shader** (`shaders/spell.gdshader`): fire, ice, lightning, smoke and
  poison, which have no shape of their own, and stars. `EFFECTS` in `missile.gd` has a line for each of
  the game's animations: what it is (a ball, a cloud, a flame, rays, a splash, stars), its colours, taken
  from the game's pictures, and a few settings. How far on it is follows from which of the
  game's pictures is due, and its height and place from what is drawn in that picture (but for
  three in which the build measured a stray speck too; `EFFECTS` says how large those are).
- **Redrawn pictures** (`assets/spells_hd`, 66 of them): arrows, the gauntlet, the boulder and the
  stones it bursts into, blades, swarms and swirls, which have one. The game's are 30 to 200 pixels wide
  and grainy, so an upscaler has nothing to go by; an image model (Gemini "nano banana 3",
  through ElevenLabs) draws them anew over the game's, up to 36 on a sheet. `tools/hd_spells.py`
  makes the sheet and its prompt, and cuts the pictures out of the answer. **The detail in
  them is the image model's; it is not in the game.**

Before and after: `docs/spells_hd.png` (a Fireball, its explosion, Sun Ray's star, a Cold Beam and
Rock Blast's boulder in the self-test; the game's pictures above, the high resolution look below).

Neither changes how large a missile or explosion is, how fast it goes, how long it lasts or whom it
reaches. An animation with no line in `EFFECTS` and no redrawn picture is shown with the game's,
as are a bow's arrow, a creature's own missiles that no built spell shares, and the redrawn ones
in a checkout without `assets/spells_hd`. Prismatic Light shows nothing, as in the game.

The stars that a spell that lasts shows on the faces are drawn anew too (`overlay.gd`): the build
measures where each star of the game's pictures is, how far its points reach and its colours
(`tools/build_godot.py`, `glints`), and the viewer draws a sharp star there that swells up and fades
where the game changes pictures. The icons of the active spells are the game's, enlarged as the rest of the
frame is.

To give another spell its look, add its animation to `EFFECTS`, or to `SHEETS` in
`tools/hd_spells.py`.

## High resolution terrain

    .venv/bin/python tools/hd_terrain.py --map oute3      # fills godot/mm6_redux/terrain_hd/oute3
    Godot --headless --path godot/mm6_redux --import

The viewer shows this ground on every map that has one; Shift+G switches to the game's own
ground and back where you stand, and `-- --original-terrain` starts on the game's
(`--map oute2` starts in another map of the build). In both, buildings, scripts
and creatures are the same in both. `terrain_hd/` lies outside `assets/`, so a rebuild
keeps it. Before and after: `docs/new_sorpigal_terrain_hd.png`,
`docs/bootleg_bay_terrain_hd.png` and `docs/castle_ironfist_terrain_hd.png` (the game's
ground above, the high resolution one below). `make hd` makes it for the maps in
`HD_MAPS`: New Sorpigal, Misty Islands, Bootleg Bay, Castle Ironfist.

Each map gets its own folder. The ground materials and the shaders' patterns are the same
for every map and lie once in `terrain_hd/materials/`; the tool makes only those that are
missing and leaves the rest alone (`--remake-textures` makes them again). `--check` only
says whether a map can be done. The whole procedure, with what to look for in the result,
is the project skill `.claude/skills/hd-terrain`.

The game holds the ground as 128 x 128 heights, 5.12 m apart in steps of 0.32 m, with one
picture per square. The high resolution ground is made from the same data, held differently:

- Heights every 1.28 m, on a curve through the game's heights that keeps level ground
  level. The terraces of the 0.32 m rounding are taken out (no height moves more than
  half a step for this), except under and around buildings and along the coast, where
  every stored height is kept. Slopes get a little unevenness (up to about 30 cm on the
  steepest); level ground gets next to none.
- What the ground shows is a map with a value every 32 cm: how much of the map's two
  other kinds of ground (two of grass, volcanic rock, tropical leaves and swamp) and of cobbles,
  the rest being earth. It is read from the game's squares, including
  the outlines drawn in its transition squares. The shader mixes four materials by it,
  lets the one that stands higher win where two meet, and shifts the outlines by up to
  1.5 m so the square grid does not show. What grows (grass, tropical leaves, the
  swamp's moss) gives way on cliffs and at the water and has drier and lusher patches;
  cliffs show earth read from the side instead of a picture stretched down the face.
  The swamp's pools lie flat between the moss and shine.
- Which four materials a map uses is in its `terrain.json` (`layers`; without it: earth,
  grass, rock, cobbles); the pictures are shared. They are the game's own squares (the
  upscaled ones of `assets/textures_hd` where they exist): colour, and a relief worked out from
  their brightness for surface direction and roughness. A material made before its square was
  upscaled (the tropical one, before 2026-12-20) is kept; the tool says so, and
  `--remake-textures` makes the shared pictures again. Cobbles exist only as a strip in the
  road squares; the strip is cut out and laid beside its mirror image.
- Lighting uses the lie of the ground every 32 cm, a baked map of how much sky each spot
  sees (hills and buildings shut it out) and a soft shade under trees and rocks.
- The water line is the game's own: the ragged outline drawn in its shore squares, kept
  at their resolution (4 cm), with the blue-grey wet rim those squares have on the land
  side (20 cm wide, its colour measured from them) and a thin line of foam on the water
  side. The mesh is far too coarse to follow that line, so the shaders draw it: for
  every square of the map they know which kind of shore square it is, and for every kind
  how far each of its pixels is from the water.
- The corners of the coast's 5 m staircase are rounded a little: the line is moved by up
  to about a metre at a corner and not at all along a straight shore, and keeps its
  ragged edge and rim while it moves. `ROUNDING` in `tools/hd_terrain.py` sets how much
  (1.2 m; 0 leaves the game's line exactly where it is; the line moves 1.28 m at most).
- The sea bed lies 3 cm under the surface for two metres out from any land, then falls
  away to about 4 m instead of lying level with the beach. The water is clear over the
  shallows and dark over the deep; its ripples and the light on the sea bed are the
  game's water square.

- Buildings: with this ground on, the buildings that need it are drawn in a shape made
  for it (`terrain_hd/<map>/buildings.gltf`, by `tools/hd_buildings.py`, which the
  terrain tool runs). What the game builds on a circle keeps its shape with no sharp
  corners: with up to eight sides (towers, lighthouses, fountains, the pillars of the
  town gate) the sides stay flat and the corners between them are rounded, so what is
  set into a side (the dragon tower's button and keyhole) stays where it was; with more
  (wells) it is drawn round. And a wall whose
  foot the game leaves in the air, up to a metre above the ground or the water, is
  continued down into the ground with its own texture (the end of New Sorpigal's town
  wall, houses on a slope), but not under what stands on wheels (Bootleg Bay's circus
  wagons stay open underneath). Square buildings keep their corners. What one walks into
  and clicks on stays the game's own model, and Shift+G gives the game's shapes back with
  its ground.

Not the game's: all of the above except the ragged water line is derived, none of it is in the
files. Known limits: grass is still a flat picture, the sea is still walked on as before,
the west edge of New Sorpigal still ends in a drop, and the tool reads only earth, grass,
volcanic rock, tropical ground, swamp, cobbled road, shore and water. That covers New
Sorpigal, Misty Islands, Bootleg Bay, Castle Ironfist, `oute1`, `outd1` and `outc3`; a map
with snow, sand or cracked earth is refused until that ground is added
(`.claude/skills/hd-terrain/references/new-ground.md`).

## Relief

    .venv/bin/python tools/bump_maps.py                   # fills godot/mm6_redux/textures_bump
    Godot --headless --path godot/mm6_redux --import

The viewer shows the relief from the start; Shift+B switches it off and on, and `-- --no-bump`
starts without. Off, the world is drawn as before; nothing of the pictures themselves
is changed, and `textures_bump/` lies outside `assets/`, so a
rebuild keeps it. The tool makes only the maps that are missing (`--remake` makes all
again); run it after building maps that bring new textures.

- Walls, floors and the game's own ground: each texture gets a map worked out from how
  light the picture is, dark counting as low. Red and green hold the lie of the surface
  (a normal map), so sun and lamps catch the edges of stones and planks; blue holds a
  shade for joints and cracks, which also shows on walls no light falls on directly.
  The same map serves the original and the upscaled texture set.
- The high resolution ground has such relief built into its four materials already; with
  relief on it stands out four times as far (`RELIEF_BUMP` in `terrain_hd.gd`).
- Strength: `BUMP` in `level.gd` for walls and floors, `DEPTH` in the tool.

Known limits: the height is a guess from brightness, so light mortar between dark bricks
or a painted highlight stands out where it should lie back; the surface is only lit
differently, a wall seen along its length is still flat; and with the viewer's even
daylight the effect is plain in the sun and near lamps and slight in shade.

    Godot --path godot/mm6_redux --resolution 1280x720 --always-on-top -- --map oute3 --bump-shots <dir>

saves the same views without and with relief (`flat_<view>.png`, `bump_<view>.png`) and
checks that every textured surface of the map has its map.

## Creature models

`godot/mm6_redux/models` holds the model files (links into `assets/models`) and
`monsters.json`, which maps each model to the game's monster names and tier textures.
The viewer reads that file at start; it expects models whose front faces +Z. After
adding or changing models, run the `--import` line above once. Remove an entry from
that file to get the sprite back.

## Self-test

    make selftest      # screenshots in /tmp/mm6_selftest-<checkout folder>, or SHOTS=<dir>
    # or: Godot --path godot/mm6_redux --resolution 1280x720 --always-on-top -- --shots <dir>

`make selftest`, `make quests`, `make build` and `make hd` wait their turn in a queue
that every session shares, in this checkout and in any worktree of it (`tools/queue.py`; `make queue` shows it):
two runs at a time, one window at a time, and only while there is memory to spare and
room on the disk. A run that takes far too long is stopped as hung.

plays a fixed route through the maps (the town hall shut a minute before 10:00, with its
hours in the status bar, `00_shut.png`; it, a tavern, a house and the dock tried at the hours they
open and shut; the key quest in the town hall, doors, a
switch, a chest, a fruit tree, the forge, the ship, the outpost, the coach to Castle
Ironfist, which heals the party as a rest does and ends its recovery, and back; on the way the timetable: on the first Monday the ship to Mist does
not sail and the board says so, Shift+C on the board and off again, the clock standing
while the board is open, the calendar scripts read, a day's wait; the passage of three
days, which heals a party Weak from two days without a rest, and where each journey lands
the party; the islands' boat with its three routes on
a Friday and the quest bit Silver Cove needs; the ships to and from Bootleg Bay on the
days they sail or with Shift+C, and the Tsunami, which only moves the party along the
coast of the map it is on), prints PASS/FAIL per check, saves screenshots to `<dir>` and exits non-zero on a failure. The engine stops drawing a window that is covered or on another desktop; the test then
draws each frame it photographs itself, so the pictures are made all the same. `-- --creatures <dir>` instead saves one picture of each kind of creature in
every map and prints how many of each it rolled. Add `--disable-vsync` before the `--`
for frame times that are not capped by the display. The runs show the bare world; the
first one switches the frame on at the start to check it (layout, party, compass,
status bar, the members' records on Shift+Tab and that the whole list fits the picture,
small map; after the Spellbook the boxes the right button shows on a face and on the party's icons,
empty and with every spell in them, `00_active_member.png` and `00_active_party.png`, and the
icons and stars in the frame, `00_active_icons.png` and `00_active_icons_original.png`) and saves `00_frame.png`, `00_frame_entrance.png`, `00_party_list.png`,
`00_party_list_original.png` and `02_d01_frame.png`. Early on a Fireball, its explosion and Rock
Blast's boulder hang still before the party, high in the air, in high resolution and, after
Shift+T, as the game's pictures (`00_spell_fireball_hd.png`, `00_spell_fireball_original.png`
and so on): both are equally large on the screen, to a third. With the frame on it also fights a little (`00_combat_arrow.png`,
`00_combat_down.png`): the party's numbers as worked out in play (hit points, spell
points, armour class, recovery, the blow and the shot), a blow with Q and its recovery, a
goblin killed, a click on it while it is dying, which does not search it, and its body searched,
an arrow from Alexis, a goblin striking back, members
falling Unconscious or Dead with the time of the blow, and the party waking in New
Sorpigal without any condition. Then it holds the right button on a goblin
(`00_creature_info.png`): where the box opens, its name, the bar's width and colours,
its pictures in turn, the Horn of Ros line and the names of its states
(`00_creature_states.png`). It walks past New Sorpigal's borders
(`00_on_foot.png`, `00_on_foot_arrived.png`): north it is asked about the Misty Islands
and answers no, east it only stops, and west it walks on to Castle Ironfist, five days
and five food later, healed as by a rest, and back again short of food, everyone Weak.
It rests (`00_rest.png`, `00_rest_original.png`):
R refused near a hostile creature and in the air; R at the start marker opening the
screen with the tent's click, its time, date, landscape, hourglass and food, the clock
standing, as wide as the opening and in 4:3; each button clicked where the game has it, with
the food, hit points, spell points and conditions checked after each, the waits moving
the clock six minutes a drawn frame without healing, a rest refused
during a wait and without food, a rest eating the food, healing the hurt and the
Unconscious, ending the conditions the game's rest ends but not the dead's, putting
everyone to sleep with the game's faces (`00_rest_asleep.png`) and nobody to be chosen,
and closing eight hours later with everyone awake; Exit and Esc, also during a rest,
waking everyone; the tent; M
on the screen. An encounter breaks a rest, the dice seeded for it (`00_encounter.png`):
the screen closed, the words and the sound, 60 to 65 minutes, nothing eaten, nobody
healed, one member awake, and a group of the map's kinds on the ground near the party;
a dozen more of them; and none with only peasants left on the map or in open country. In
Goblinwatch one comes too. Then the conditions' effects: scripts giving, ending and comparing
conditions for the member ForPlayer picks (the current one, one, all, one at random),
a Weak member's face and halved blows and arrows, a blow waking a sleeper, and with the
others dead the first sleeper waking on the same day; and Insane changing a member's
statistics. Then days without a rest, waited until dawn on the Rest screen: the first
changing nothing, the second leaving everyone Weak from 3:00 (`00_rest_weak.png`) and
eating a food, a rest starting the count again, without food the hit points falling to
the game's numbers, a seeded fourth day killing one member and driving one Insane, and no
day counted from the 28th to the 1st when Exit passes the wait at once. Scripts of its own
then read and change the members' numbers, and ask for a skill at a level and a mastery, for one
member, all, the selected one and one at random: hit points and spell points up to the full ones and down, a member knocked
down, statistics, resistances, level, armour class, age and skills, each with what follows
from it in the full points, the blows and the party's list; New Sorpigal's fountain of
Might helps the selected member once; what a script notes of one member it does not find
of another; and a rest and the fourth day without one end what was for a time. It opens the Calendar (`00_calendar.png`, `00_calendar_original.png`,
`00_calendar_1166.png`) with T and with a click on the frame's spine, with the book's
sound and the spine pressed, the clock standing, as wide as the opening and in 4:3; at
9:00 on the first Monday of 1165, at 12:05 pm on 16 May and at 8:15 pm on 12 October
1166 it checks every line and the moon against values worked out by hand; T, R and a
click on the page leave it open; the status bar names the Exit tab, and the tab and Esc
close it. It checks the timers, by five maps' own scripts: one of 7 and a half minutes over two
waits and a rest, one of each day over midnight and over a wait until dawn, one of 12:00 on
the day the party comes and the day after, one of each week, and New Sorpigal's well of Luck on
a first visit and after 23 and 24 hours away. Nicolai joins the party and slips away: not
in the world nor while the Rest screen is open, but once it has closed, though no time has
passed, and at the end of a trip by coach; also with Angela along, who stays; not with only
somebody else along, nor without his quest, nor where the game refuses to open the screen, nor for
a rest before he joined. The Prince of Thieves and Sharry are along together: handing over one
leaves the other, and who asks for one of them hears of that one alone. The stable prices are
fixed for Lady Fleise: each of the nine keepers has the topic on every weekday while her quest is
open, until this one has agreed, and none of the eleven ships' captains has it; what a keeper said
is gone from the strip in the next building; eight who agreed are not enough and the ninth is,
whichever is the last; the longest lists fit the board in both shapes of the screen
(`00_stable_coaches.png`, `00_stable_no_coach.png`, `00_stable_agreed.png`, each also with
`_original`); and she pays 25,000 gold after 30 midnights and 5,000 after 31, by dates and hours
either side of each. Add and Subtract of a day counter, which no script uses, go by the game's
rule. The High Council shows the way to the Oracle with quest bit 167 and not without it, also once
Slicker Silvertongue has left (`00_council_door.png` and `00_council_door_original.png`), and
whichever of the council quests is rewarded last, the way is there after that and not before; the
Oracle shows the way to the Control Center with bit 169 only, and the six houses over the Free Haven
Sewer show theirs without any. New Sorpigal refills: a dead creature, a hurt and angry one led away from its place, an
emptied chest, a picked apple, a herb taken from the ground, the sky and the well of Luck are looked at on the last day before
it is due, just after midnight on the day it is, 168 days after that, and with Shift+G on such a
day, and a door of Goblinwatch on the last day before that refills and on the day itself. Who
goes back is looked at after a whole rest, a wait of an hour and a rest cut short, a Town Portal
and a ship within the map, the fall of the whole party, and Shift+G just as the party comes, after
which the things on the ground still lie there too, on the ground that is shown.
Thirteen creatures of all the maps carry an item, and no other does. Longfang's body, left
unsearched for 671 days, gives nothing from 513 units away and its gold and the Dragon Claw from
511, once; the refill brings him back with his claw; another Red Dragon's body gives gold alone.
Seven kinds of creature leave no body. The Devil of Baa is gone once it has died, its plans lie there
and the other devils leave nothing; the plans are still there on the last day before the refill,
and are picked up from 511 units away and not from 513, once (`00_devil_plans.png`). After the
refill the devil lives and has them again. In the Superior Temple of Baa two doors that ask for
Perception stay shut for the party as the game starts it, with the script's line of damage and no
hit points taken; one opens for 8 and not for 7, the other for 4 and not for 3, and it is the
selected member who counts. The chest with the letter stays shut without its two keys and with
either alone, and with both gives the letter and takes them. A herb of New Sorpigal is picked up in the same way
(`00_herb.png`), but not through a creature that stands in front of it.
It checks the light of the hour: the night's share, the sun and the arch at hours worked out
from the game's rules, Shift+L at midnight, then in the world the sun's place and colour, how dark the ground, the haze, the sky and the trees get and what the
party's own light does, and a wait until dawn on the Rest screen, which the light follows; it
saves the same view of New Sorpigal at four hours (`00_light_dawn.png`, `00_light_noon.png`,
`00_light_dusk.png`, `00_light_night.png`). Then the sky by the day: the first one, the same
again on the day the map was left and on that day of another month, another roll on any
other day, a map left by ship on the day it sails; and Shift+N (`00_light_sunset.png`,
`00_light_stars.png`). But for these checks the test runs, the quest runner among them,
hold daylight, so that their pictures show the world. It opens the Spellbook
(`00_spellbook.png`, `00_spellbook_original.png`,
`00_spellbook_selected.png`, `00_spellbook_water.png`) with C and with a click on the
frame's Cast Spell button, on Roderick and on Zoltan: the tabs at the game's places, the
spells each knows, what the status bar says over them, selecting a spell, turning the
page with a tab and with the Tab key, the Exit tab and Esc; and it stays shut for a
member who still recovers. The Set Quick Spell tab and the emblem say what they do, and
the quick spell's name changes its colour (`00_spellbook_quick.png`,
`00_spellbook_quick_selected.png`); the right button shows a spell's box at the game's
place, with its texts where the game writes them (`00_spellbook_description.png`,
`00_spellbook_description_low.png`). Three presses of Shift+K must then give each member the tabs of
its class's schools and Perception at the schools' skill and mastery, but no Perception to a class
that the game's table says cannot learn it (none is such, so the check strikes the Cleric's from the
table), and Zoltan a full page of Fire (`00_spellbook_full.png`), and leave the
party's list on the picture in both shapes (`00_party_list_full.png`,
`00_party_list_full_original.png`); a fourth must bring the starting records back. Outside those checks the creatures keep
a truce (`Creatures.truce`). It then goes through the Escape menu and the Controls page, clicking
every control where the game has it (`00_menu.png`, `00_menu_pressed.png`,
`00_controls.png`, `00_controls_set.png`, `00_menu_no_frame.png`), and ends that part
with New Game, after which Lady Fleise counts the days anew. The frame's layout is also checked for five window shapes from 4:3 to
48:9. After that come the sound effects: the test is silent, and checks what would
have sounded for the menu, the frame, walking, scripts, buildings, a door and a chest.
The building screen is checked in the town hall (video, board, topics, the strip, a
click on Exit; `01_town_hall.png`, and `01_town_hall_original.png` with the game's
video alone), at Goblinwatch's doorway (`01_goblinwatch_door.png`:
Cancel, then Yes), on the way out of the dungeon, on the ship and at Castle Ironfist's
gate (`16_throne_room.png`). The Town Portal book is opened with M in New Sorpigal
(`12_town_portal.png`): its towns, the status bar over them, that every town's map is
built, a town that is not (Free Haven, left out of the map list for one click), a
click on Mist that arrives at the game's place there, Mist again from Mist, Esc, Exit
and Shift+M, then Silver Cove, Free Haven, Blackshire and White Cap, each at the
game's place and facing (`12_town_portal_outd1.png` and so on), and New Sorpigal to go
home. Before that, on the Misty Islands, Shift+M opens the viewer's list of maps
(`12_map_list.png`: every built map, outdoors first, the one the party is in marked, the
world standing still) and its New Sorpigal button takes the party home; the viewer's
keys are then pressed without Shift (nothing happens) and with it (Shift+F flies and
lands, Shift+U switches the frame, Shift+Tab lists the party's gold). At the Goblinwatch
entrance Alt switches mouse look off and on: with it off, the free pointer in the middle
of the view finds the entrance as the crosshair does, and a pointer off the world
finds nothing; with it off again, a click into the view turns it back on without using
the entrance. Alt and the click go in through Godot's input (`Input.parse_input_event`),
as a player's do.
From Castle Ironfist it goes through the doorway of each of its five dungeons and out
again, checking where the exit puts the party, the creatures and the frame time
(`17_d03_start.png` and so on), and in each what it adds: the six barrels the Shadow
Guild Hideout keeps hidden, Sharry joining the party, and the barrels shown and in the
way on the next visit; a gold vein of Snergle's Caverns paying out or caving in, then
mined out; the lift of the Dragoons' Caverns starting at the top, where the map keeps it, and
its lever sending it down and making the seam at the top passable, and back; the Crystal of Terrax in Corlagon's Estate; the four doors
of the Temple of Baa zapping when used out of turn and opening in the order of the
seasons.
From Castle Ironfist the Zephyr takes it to Bootleg Bay on the Tuesday after (`18_outd2_start.png`, `18_outd2_above.png`),
where the Circus has moved on out of its season and the Fountain of Magic marks Albert
Newton's quest done and gives him his next topic, and it goes through the doorways of its
four dungeons the same way (`19_d04_start.png` and so on): a warded door of the Hall of
the Fire Lord staying shut and one of its teleporters; the evil crystal of the Temple of
the Fist destroyed; the cell of the Temple of Tsantsa locked and Sherell joining the
party; the Temple of the Sun with two lights out and the night sky, as its script has it
on entering, and the Sacred Chalice in its cabinet. The Tsunami takes it along the
coast to Bootleg Bay West, the Valkyrie back to Castle Ironfist, and on that Wednesday
the coach home.
In New Sorpigal it watches the creatures for six seconds: that the 30 nearest walk about
and nobody further off sets out, that nobody is faster than its kind, strays beyond its
range, walks into water or ends up in the air, and that they do not turn to the party.
Then it uses one and checks that it is named, stops and turns to look, and goes back to
its business (`00_creature_walking.png`, `00_creature_fidget.png` where a model has the
clip, `00_creature_used.png`). In the forge it turns a sprite creature in eighths and
checks the side it shows, and uses the lever of the laboratory's door without its key (the
door stays shut) and with it. The test's pictures of single creatures are taken after using
them, so they face the camera there.

`-- --terrain <dir>` saves the same views of the start map (`--map <name>` for another)
with the game's ground and with the high resolution one, and checks that the high resolution ground can be stood and walked
on, that its collision shape follows its heights, that creatures rest on it and
return to their places when it is switched off, and that the buildings made for it are
shown in their new shape and walked into in the game's own. One of each kind of those
buildings is photographed too (`game_b_<kind>.png`, `hd_b_<kind>.png`);
`--only <start of a view's name>` takes just those views, e.g. `--only b_`. With `--headless` in front of `--path`
the checks run without a window (and without pictures).

    Godot --headless --path godot/mm6_redux -s tests/stairs_test.gd

walks the player up and down test staircases with steps from 0.04 m to 0.7 m and fails
if a step of up to 0.55 m (the climbing limit) is not taken, or a higher one is. Then it
sends players side by side up slopes laid in triangles as the game's outdoor ground is, and
fails if one of up to 50 degrees holds any of them, or a steeper one lets one up. It
sends players up ramps along a wall, and fails if the wall slows them by more than what goes
into it, or makes them hop. Last it sends players creeping, walking and running over gaps in a floor
from 0.04 m to 1.2 m wide, some with a floor 0.1 or 0.2 m higher or lower on the far side, and fails if one
falls into a gap that the rule of the quest tests' bot (`carries()`) allows, or if the rule refuses a level
one of up to 0.45 m. Add `-- fast` to do all of it at running speed.

    Godot --headless --path godot/mm6_redux -s tests/music_test.gd

enters every built map and fails if one does not play its track, if a track shared by
two maps starts again between them, or if the music cannot be switched off and on.
Headless, it makes no sound.

    Godot --path godot/mm6_redux -s tests/sun_test.gd
    Godot --path godot/mm6_redux -s tests/sun_test.gd -- --original-terrain

looks at the sun over New Sorpigal and fails if none stands in the sky where the light comes
from, in the light's colour, at five hours of the day and in each of the game's sixteen skies; if
it does not fade as night falls and come back as it ends; or if a low one is a white column on the sea in place of small
glints, on the high resolution water and, with `--original-terrain`, on the game's own. It needs
its window, but the window may be covered.

    Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/spells_test.gd

casts the 70 spells that are built from the Spellbook, with C and clicks, in New Sorpigal
and Goblinwatch (about three minutes) and fails unless Shift+K teaches everyone what it should;
each of the attack spells costs its spell points and recovery at each mastery, sends its
missiles, hurts whom it should and nobody else, does its damage, and none to a creature
immune to its kind; Magic Arrow and Blades roll to hit; Mass Distortion takes its share of
the hit points a creature has left; Destroy Undead hurts Ghosts, Liches and
Skeletons that are immune to Magic, and nobody else; Ice Blast breaks into seven shards on a creature and on the ground;
Toxic Cloud flies through the ground, slides along a building's level floor, bounces off a wall
of Goblinwatch, comes to lie on its floor and hurts nobody where it ends; Dragon Breath hurts the party near its burst, and no
missile flies on once the party has fallen; the fans of Sparks, Poison Spray and Shrapmetal
spread about the way to the creature aimed at; Sparks and Rock Blast roll on the ground until
they lie still, and Sparks leap up from a level floor; Moon Ray gives the members what it
takes; Armageddon shakes for two seconds, strikes the whole map and can be cast as often in a day
as it should, and a party that leaves the map meanwhile finds its creatures on the ground when it
comes back; each spell for outdoors, indoors, the day or the night is refused elsewhere and
at other hours; Dark spells are free in the minute after midnight and Light spells in the one
after noon, and only then; a Fireball flies at
its speed, bursts on the creature with its explosion and sounds, does its damage and
pushes the creature away; it and its explosion are drawn in high resolution, by the game's
pictures after Shift+T, and in high resolution again, and everything else the built spells show has such a look too; one that kills a model throws it down as a ragdoll that keeps
its size, comes to rest on the ground and can be searched; a blow that kills one makes it a
ragdoll too, which falls away from the party and lies the same when the party comes back to
the map, and one that gets under the ground lies where it was; a Fireball bursting near the
party hurts every member, and one it takes below 1 hit point falls Unconscious or Dead at
the time of the burst; a Weak caster's Fireball does a creature half the same roll;
Meteor Shower drops 16 meteors that fall and burst on the ground; a creature's fire bolt
turns into its explosion; and Roderick casts Spirit Arrow, which costs 1 spell point and a
recovery of 90, hits and misses about as often as the game's roll does, does 1-6 with the
game's line, nothing to a creature immune to Magic, and with no spell points left is
refused with the game's line. Set as his quick spell it is what F casts until his points are
gone, and then F is his attack, as it is for a member with no quick spell; Ctrl+click casts
it at the creature clicked, and does nothing with a spell that is not aimed at one, such as
Armageddon; and F and Ctrl+click cast the attack spells of the other schools as quick spells
(all but Prismatic Light and Moon Ray, which New Sorpigal by day refuses). Each of the
nineteen spells that last, from the Spellbook and with F at each mastery, costs what it should, asks
for a member or not, changes the numbers of those it is for by what it should, and nobody
else's, and is all there a minute before its time is up and gone a minute after; while it asks,
the world stands still and only a face, its key and Esc do anything; a rest, a wait, a trip and the
party's fall end them as in the game; Shield halves arrows and laser bolts; a Guardian Angel
saves half the gold; and the stars and icons are where the game has them. Each of the
thirteen spells that change a creature, from the Spellbook and with F at each mastery, costs
what it should, reaches whom it is for, leaves its state for the time it should and hurts and
angers nobody, and does nothing to one that resists it; Dark Containment leaves all eight states and bursts for damage,
Finger of Death kills as often as it should, and Dispel Magic ends every state and nothing of the
party's. A creature that is stone or paralysed does nothing and cannot be attacked, a charmed one
is peaceful, half a cursed one's blows fail, a slow one takes twice as long, one that is afraid
runs, and a shrunk one does less, is drawn small and sounds high; stone is grey, on a model and on a sprite.
Reanimate raises the nearest dead creature in view if its hit points are not too many, and says so when
there is none; whom it raises is whole and as its kind is, so a Peasant leaves the party in peace and a
Goblin attacks it, and is still there when the party comes back to the map; and a body gets up from as it
lies without a jump, a sprite by its dying pictures backwards.
`-- --only spirit_arrow,indoors` runs some of its parts (their names are in its PARTS), to
run them side by side. With a window instead of
`--headless` and `-- --pictures <dir>` it saves pictures of the spells and the ragdoll.

## Quests

    make quests        # or: Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/quests_test.gd

plays the first quests a new party meets, each from New Game, and fails if one cannot
be solved. `tools/quests.py` shares them out among four Godot processes (`JOBS=6` for
more), the longest first by how long each took here the last time, and shows each
result as it comes; a full run of its 26 quests and the council's door (167) takes
about 20 minutes in two processes (`JOBS=2`), most of it walking and
loading maps. Every process keeps its whole log in `godot/mm6_redux/.godot/quests/`;
the log of a quest that fails is shown at the end.

- `make quests QUESTS="83 126"` plays only those.
- `make quests WHERE="d06 house:49"` plays the quests that go through those maps or
  buildings, for a change that touches only them. `tests/quest_maps.json` records where
  each quest goes; every run brings it up to date for the quests it played, so commit it
  with a scenario that changes it. A quest without a record is always played. Castle
  Ironfist is the hub (21 of the 27 go through `outd3`); a dungeon or a building picks
  one or a few. Changes to what every quest uses (the player, `level.gd`, the bot) want
  the full run.

A quest that follows another (82 after 81, 84 after 83, 86 after 82, 95 after 90, 112 after 111, 200 after 86, 201 after 200,
96 after all eight council quests)
starts from a party that has solved the earlier one: the dialogue scripts that give it
and take it back run as they do in play, and in between the party gets what it fetches, whom it
brings along or the quest bit it earns
(`SOLVED` in `tests/quests_test.gd`). The earlier quest is played by its own row of the
table; everything the later one needs is walked, used and travelled. Only quests the run
proves are taken as solved: one that follows a blocked quest (89 after 88)
plays it. When that one was blocked in the same process, the later one
stops at the same place: it is reported blocked without being played again (`AFTER`),
and `tools/quests.py` puts the two in the same process.

The creatures are calm for the whole run (see Creatures, `--calm`): they stand where
they were put and leave the party alone, so a quest fails only for what the quest needs,
and nothing it needs walks off or hides. The test checks that: the first time the party
walks in a map it notes where every creature stands and which way it faces, and fails
when one has moved or turned by the end of a walk. Which creatures a map rolls is still
chance, from one seed for the whole run, the same in every process. The first line of
the output gives the seed, e.g. `QUESTS seed=655024`, and `make quests QUESTS="83
seed=655024"` plays that quest again with the same creatures: a map's creatures depend
only on the seed and the map (`Level.dice` in `level.gd`).

| Quest | Given by | Solved by |
|---|---|---|
| 81 Show Sulman's letter to Andover Potbello | a new party has it | showing the letter at the A Lonely Knight inn |
| 82 Bring Sulman's letter to Wilbur Humphrey | Andover, after 81 | the coach to Castle Ironfist, the letter to the regent in the throne room |
| 83 Find the Goblinwatch combination | Janice at the town hall, with the key | the Goblinwatch Code from its chest in Goblinwatch, back to Janice |
| 84 Get the Chime of Harmony | Janice, after 83 | in the Temple of Baa: the statue's key, the keys behind each other's locked doors, the room of four doors opened in the order of the seasons, the chime from its chest; back to Janice |
| 126 Retrieve the candelabra | Andover's second topic | the candelabra from its chest in the Abandoned Temple, back to Andover |
| 130 Kill the Queen of the Spiders | Buford T. Allman in his house | the Queen Spider in the Abandoned Temple killed with plain blows and her body searched for the heart, back to Buford |
| 128 Retrieve Andrew Besper's harp | Andrew in his house in Castle Ironfist | the harp from its chest in the Dragoons' Caverns (down a lift shaft), back to Andrew |
| 138 Rescue Sharry | Frank Fairchild at the town hall | the Guild Key from its chest in the Shadow Guild Hideout, Sharry behind its door, back to Frank |
| 139 Rescue Angela | Violet Dawson in her house | finding Angela in the Abandoned Temple, back to Violet |
| 110 Find the Hourglass of Time | Albert Newton in Mist | the Key to Gharik's Laboratory from its chest in the Silver Helm Outpost; in Gharik's Forge, down into the pit of the hall of levers, where one lever moves the bridge and another opens the door to it, up again by the tile there, over the bridge and down with the lift; the laboratory's door takes the key, the hourglass from its chest; back to Albert |
| 111 Drink from the Fountain of Magic | Albert Newton in Mist | the Adventure from Mist to Bootleg Bay, the fountain, back by way of Castle Ironfist |
| 134 Destroy the crystal in the Temple of the Fist | Winston Schezar in his house in Bootleg Bay | the Zephyr from Castle Ironfist; in the temple a door, the flickering torch, the switch, then the crystal; back to Winston, who leaves |
| 125 Find evidence against the Silver Helms | Charles D'Sorpigal at Mist's town hall | the boat from New Sorpigal to the Misty Islands, the Enemies List from its chest in the Silver Helm Outpost, back to Charles |
| 90 Entertain Nicolai | Nicolai in the throne room in Castle Ironfist | a rest outside the castle, after which he is gone |
| 95 Find and return Prince Nicolai | 90, when he slips away | on foot to Free Haven as in 86, the coach to Blackshire, in open country beside it day after day on the Rest screen until the Circus comes on day 84 of the year; Nicolai at the Circus, by coach back, and in at the castle's gate |
| 86 Find Lord Kilburn's Shield | Wilbur Humphrey, after 82 | on foot to Free Haven, as a party first gets there: over the bridge west of the castle and north off the map into Bootleg Bay, then west past its village off that map; the coach to Blackshire, the shield from its chest, by coach back to Wilbur |
| 120 End winter for Lord Stromgard | Erik Von Stromgard in his castle in the Frozen Highlands | on foot to Free Haven as in 86, the coach to White Cap, on foot to the castle; then west over the edge into Kriegspire and up the mountain to the Hermit in his hut, and back to Stromgard the same way |
| 98 Capture the Prince of Thieves | Anthony Stone in his castle in the Frozen Highlands | on foot to Free Haven as in 86, the coach to White Cap and back for the quest; a house in the south of Free Haven leads down into the sewer, where the Prince is in bed in the far west; with him by coach back to Stone |
| 116 Fix the prices of the nine stables | Loretta Fleise in her castle in Silver Cove | on foot to Free Haven as in 86, the coach to Silver Cove; then her stable, Free Haven's two with Darkmoor, White Cap and Kriegspire between them, over the southern edge to Blackshire, Castle Ironfist and New Sorpigal, each by coach; and by ship back to her by way of Mist. It takes more than 30 days, so she pays 5,000 gold |
| 113 Destroy the Devil's Outpost | Osric Temper in his castle in Free Haven | on foot to Free Haven as in 86, the coach to Kriegspire, the Devil of Baa in the outpost killed with plain blows and the plans picked up from the ground where it died; by coach back to Temper |
| 200 Find a cure for Slicker Silvertongue | Wilbur Humphrey, after 86, when Slicker on the High Council has refused the party | on foot to Free Haven as in 86, to Slicker and by coach back to Wilbur; by coach to Kriegspire and into the Superior Temple of Baa, whose doors open for the Perception of one press of Shift+K; two of its priests killed with plain blows and searched for the keys, the Letter from Zenofex from the chest they open; by coach back to Wilbur |
| 201 Bring the letter of his treason to the High Council | Wilbur, after 200 | on foot to Free Haven as in 86, the letter to Slicker, who flees |
| 167 Go through the council's door to the Oracle (no quest of the game's list, but the quest bit that the council quests set together) | the High Council, after 86, 98, 110, 113, 116, 120, 200 and 201 | on foot to Free Haven as in 86, with seven of the eight taken as solved and the Devil Plans (113) in hand: the High Council shows no way on; the plans to Temper in his castle there; back at the High Council the way is there, and leads into the Oracle |

Every quest given in New Sorpigal, Castle Ironfist, Mist and Bootleg Bay has a scenario, and
so have some given further on. Those that cannot be solved yet are listed in `BLOCKED` in the
test, each with what is in the way, as `TODO.md` gives it; the run plays them as far as they
go and reports them as `BLOCKED`:

| Quest | Stops at |
|---|---|
| 88 Rescue a damsel in distress, 89 Slay Longfang Witherhide (after 88) | the stairs to Melody Silver in the Silver Helm Outpost, whose steps come out of the wall as the party climbs: the bot does not climb them yet |
| 96 Find the Third Eye | the Oracle, where the party gets by the council's door: she sends it to Nicolai only after her own quests (162 to 166), which have no scenario yet |
| 112 Retrieve the Crystal of Terrax | Corlagon's Estate, where the way to the chest crosses teleport pads that send the party back and forth: the bot does not walk round them yet |

A blocked quest has to stop there: if it stops anywhere else, a step before has broken,
and the run fails. If it gets through, the run fails too and says so: it is solvable now,
and comes off the list (and moves to the proven quests in `TODO.md`).

Writing a new scenario: `docs/QUEST_TESTS.md` collects what the last ones taught (the
timetable's quest bits, how to block a quest, what the bot cannot do yet, and why a run
can fail for reasons outside your change).

Each step is checked against what the game's scripts promise: the quest appears in the
party's list, the item is carried, the gold and the award arrive, the quest leaves the
list. Apart from the earlier quests taken as solved, the Devil Plans that the council's door (167)
starts with, and one press of Shift+K in the Superior
Temple of Baa (200), taken back as the party leaves it, nothing is reached by flying,
teleporting, running an event directly or a skill the party does not have: the test plays through `tests/party_bot.gd`,
which

- walks with the player's own movement (the same capsule, steps and slopes) along a path
  on a navigation mesh baked from the map's collision as it stands, doors included, for a
  body a little wider than the party (0.4 m) that climbs at most the player's 0.55 m;
- runs (Shift) where the path goes on straight for more than 3 m, and walks round its
  turns, off its ledges and over its last metre; a walk that has stuck twice goes on at
  walking pace;
- keeps the mesh while nothing it is made from has changed (doors, faces a script made
  passable, decorations that appeared), and indoors bakes it with coarse height samples:
  the Temple of Baa, after a door, in under a second instead of eight;
- uses things the way E does: from a spot within reach, with the crosshair on them and no
  creature before them;
- goes into buildings through their doors (a ship at its dock is a decoration: it walks up
  to it, as to any decoration it uses: the evil crystal of the Temple of the Fist), talks
  to the people listed inside and chooses topics as the panel does, goes on from inside by the
  way the board shows (the houses over the Free Haven Sewer, the High Council), and
  travels by the routes of docks and stables, choosing the route on the keeper's board, where it
  also chooses what else a keeper has to say (the stable prices);
  where it does not leave today, it goes out, presses R and clicks Wait until Dawn on the
  game's Rest screen until the route leaves, then Exit Rest, and goes back in. At the door of
  a building that is shut it does the same until it opens, with Wait 1 Hour where that is
  sooner than dawn, and uses the door again. Where the
  game will not open the screen there (a hostile creature near), it walks into the open,
  away from the creature, and tries once more. Every wait it notes is checked against the
  date the Rest screen showed as it closed. While a day without a rest is counted, as at
  the start of a game, it clicks Rest & Heal before a wait that passes 3:00, so that no second one
  makes the party Weak; when an encounter breaks the rest it walks
  away from the group that came, presses R and lies down again. Where it has weeks to wait
  (the Circus of #95) it first walks into open country, where nothing breaks a rest, and
  rests and waits there from dawn to dawn. A quest fails if its
  party ever goes two days without a rest. Each quest's party sets out with 1000 food,
  so that a rest never runs short;
- kills a creature that carries something the quest needs: walks up to it, strikes it with Q each
  time the selected member can act until it dies, and searches its body with E, or picks up what
  lies on the ground if it leaves none;
- when what it needs is out of reach, uses the nearest door or switch it can reach that it
  has not used yet (plain doors before switches that also close something, and those
  before tiles that move the party elsewhere in the map), uses a decoration that opens the
  way (a torch that is pulled), or steps on a floor that moves doors, and looks again,
  until it can get there or nothing is left to try. It leaves
  alone a locked door it has no key for, one that hurts the party when it is used out of turn (the four
  doors of the Temple of Baa), and one that asks for a skill the selected member does not have (the
  Superior Temple of Baa); a quest that needs keys fetches them itself, in order;
- indoors, steps off ledges where the way needs it, as a player may (one-way links from
  the edge of the mesh to the floor below, up to 8 m down, each counted as 20 m more of
  walking so it walks round where that is not much longer), and walks over a narrow gap in a floor
  the same way, where the party's body finds a hold all the way over, so that it cannot fall in;
- rides a lift: walks onto it, uses its lever from there and checks that the party has come along;
- outdoors, bakes only the box around the party and the goal, 60 m larger than the two and
  not beyond the map's edge, in squares of 51.2 m that the navigation server joins: one
  bake a few hundred metres wide outgrows the baker's 16-bit counts and loses parts of the
  mesh without a word. A square stays while the map is shown, so a walk bakes only the
  squares it has not been in. Where the box holds no way, it first looks further round
  (120 m, then 240 m). Where that holds none either, as when a square's edge does not join
  (the server warns about such edges), it walks as far as the mesh leads and looks again,
  or lays the squares a quarter or half a square elsewhere. Every quest starts from the
  first layout, so it plays the same alone as in a full run.

A quest that cannot be solved is reported with the last step taken and why the next one
failed, e.g. `the chest with the Goblinwatch Code cannot be reached in d01: no door or
switch left to try (used [2, 1])`. Floors with events fire as the party walks over them,
as in play. `--fixed-fps 60` keeps the physics steps of normal play but does not wait for
the clock, so a minute of walking takes a few seconds.
