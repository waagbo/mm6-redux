# TODO

# Missing Features

What keeps each quest of the game's quest table (`quests.txt`, the 52 bits with a quest
text) from being solved in the viewer. Traced from the game's own data: who gives the quest
and who takes it back (the dialogue script `global.evt` and the people's topics), what that
person's script checks before it clears the quest (an item, a rescued person, a flag), and
where that comes from (a chest, the ground, a map's script, or nothing in the files, which
means a creature carries it). Every map of the game is built, the 67 that MapStats lists,
and the party walks from one outdoor map into the next over their edges, as in the game.

## Quests

Every quest given in New Sorpigal, Castle Ironfist, Mist and Bootleg Bay has a scenario in
`tests/quests_test.gd`, and so have some given further on (its `_table()` lists them all).
Those that cannot be solved yet are in its `BLOCKED` list, with the first thing in the way
below; `make quests` checks that each stops exactly there.

### Solvable, proven by `make quests`

- Quest #81 (show Sulman's letter to Andover Potbello)
- Quest #82 (bring the letter to Wilbur Humphrey)
- Quest #83 (the Goblinwatch combination)
- Quest #84 (the Chime of Harmony from the Temple of Baa)
- Quest #86 (Lord Kilburn's Shield from Blackshire: on foot from Castle Ironfist to Free
  Haven over the edges of Castle Ironfist and Bootleg Bay, then by coach)
- Quest #90 (entertain Nicolai: he slips away while the party rests)
- Quest #95 (find Nicolai and bring him back: at the Circus in Blackshire, which the party
  waits for on the Rest screen until day 84 of the year)
- Quest #98 (capture the Prince of Thieves for Lord Stone in the Frozen Highlands: he is in
  bed in the far west of the Free Haven Sewer, into which a house in Free Haven leads)
- Quest #111 (drink from the Fountain of Magic in Bootleg Bay, for Albert Newton)
- Quest #113 (destroy the Devil's Outpost for Osric Temper in Free Haven: by coach to
  Kriegspire, where the Devil of Baa in the outpost carries the Devil Plans, and back)
- Quest #116 (fix the prices of the nine stables for Lady Fleise in Silver Cove: round them
  all by coach, by ship and once on foot, and back to her)
- Quest #120 (end winter for Lord Stromgard: from Free Haven by coach to White Cap in the
  Frozen Highlands, then on foot over the western edge to the Hermit on his mountain in
  Kriegspire, and back)
- Quest #125 (the Enemies List from the Silver Helm Outpost, for the Constable of Mist)
- Quest #126 (the candelabra from the Abandoned Temple)
- Quest #128 (Andrew Besper's harp from the Dragoons' Caverns)
- Quest #130 (the spider queen's heart, which the Queen Spider in the Abandoned Temple
  carries, for Buford T. Allman)
- Quest #134 (destroy the evil crystal in the Temple of the Fist, for Winston Schezar)
- Quest #138 (rescue Sharry from the Shadow Guild Hideout)
- Quest #139 (rescue Angela from the Abandoned Temple)
- Quest #200 (a cure for Slicker Silvertongue, for Wilbur Humphrey, after #86: the Letter from
  Zenofex from the Superior Temple of Baa in Kriegspire, in a chest that takes the keys of two
  of its priests. The temple's doors ask for a Perception that no party can have yet, so the
  test presses Shift+K there; see Features)
- Quest #201 (the letter to the High Council in Free Haven, after #200)

### Every map built, not yet proven

These need nothing the viewer lacks, as far as the scripts show. Bootleg Bay is reached
by ship: the Zephyr from Castle Ironfist or the Adventure from the Misty Islands. Free
Haven is first reached on foot (the quest test of #86 shows the way), and from there by
coach or ship.

- Quests #107 (the Sacred Chalice, for Temple Stone in Free Haven; it is in the cabinet of
  `t4`, event 13), #114 (Chadwick's nomination, Osric Temper and Chadwick Blackpoole in
  Free Haven), #122 (reset the Dragon Towers of `oute3`, `oute2`, `outd1`, `outc2`, `outb2`
  and `outc1`) and #140 (Sherell, for Carlo Tormini in Free Haven; she joins on the floor
  of event 30 in `t3`) go through Free Haven. They have no test yet.
- Quest #219 (Twillen's statuettes): Twillen in `outb2` Blackshire gives it (event 351);
  the statuettes are in chest 7 of Blackshire (event 73), and each goes on its pedestal
  in `outa1` Sweet Water, `outb1` Kriegspire, `outb3` Dragonsand, `outc3` Mire of the
  Damned and `outd2` Bootleg Bay.

- Quest #112 (the Crystal of Terrax): Albert Newton offers it after #111; the crystal is
  in chest 9 of `d11` Corlagon's Estate (the self-test takes it). Its test stops in `d11`:
  the bot's way to the chest crosses the teleport pads of events 69 and 70, which send the
  party back and forth, and it does not walk round them yet.
- Quest #88 (rescue Melody Silver, return her to Wilbur Humphrey): she joins in `d07`
  Silver Helm Outpost (event 56), and Wilbur is in the Throne Room in `outd3`. Its test
  stops in `d07`: the bot does not climb the stairs to her yet. Their steps start inside
  the wall and come out as the party climbs (the switch, event 21, brings out the first
  three; each step's plate, events 22 to 42, the next; event 46 at the foot takes them all
  back).
- Quest #89 (slay Longfang Witherhide) starts with #88 and stops there too. It needs nothing
  else: Longfang, in `zddb01` Dragon's Lair (entrance on `outc3` Mire of the Damned), carries
  the Dragon Claw.
- Quest #110 (the Hourglass of Time for Albert Newton): the Key to Gharik's Laboratory is
  in chest 1 of `d07`, the hourglass in chest 5 of `d18` Gharik's Forge behind the lever
  that takes the key (event 16), and Albert is in the Throne Room in `oute2`. Its test
  stops in `d18`: the levers are on a lower level, reached by the tile of event 43, which
  lies behind doors 41 to 53; buttons (events 33 to 40) move them in pairs, and the bot
  does not solve that yet.

### Through maps built last, no test yet

The maps these quests go through were the last to be built; as far as the scripts show,
nothing else stands in their way unless said. They have no test yet.

- Quest #115 (defeat the Warlord): the Discharge Papers are in chest 11 of `d16`
  Warlord's Fortress (entrances on `outd1` and `outc2`).
- Quest #119 (Altar of the Moon): the altar is in `t5` Temple of the Moon (event 27;
  entrance on `outc2`), Lady Fleise in `outd1`. It also needs SpeakNPC (see Features).
  The party can wait for midnight on the Rest screen.
- Quest #121 (the Dragon Tower keys): the keys are in chest 5 of `d15` Icewind Keep
  (entrance on `outc1`).
- Quest #124 (kill Snergle): Snergle, in `d05` Snergle's Caverns (entrance on `outd3`),
  carries the axe. Avinril Smythers in `outc3` Mire of the Damned asks to see it.
- Quest #129 (Ethric's skull): Ethric carries it, in `d14` Tomb of Ethric the Mad
  (entrance on `outc2`, where Gabriel Cartman is).
- Quest #131 (deface the Monolith's altar): the altar is in `d13` The Monolith (event 24;
  entrance on `outd1`).
- Quest #136 (rescue Emmanuel): he is in `t8` Temple of the Snake (event 25; entrance on
  `outb2`).
- Quest #137 (the lost artifact, Mordred): it is in chest 10 of `d10` Dragoons' Keep
  (entrance on `outc2`).
- Quest #141 (destroy the werewolves' altar): the altar is in `d17` Lair of the Wolf
  (event 54; entrance on `outb2`).
- Quest #143 (the Pearl of Putrescence for the Ghost of Balthasar): the Werewolf Leader in
  `d17` Lair of the Wolf carries the pearl. The ghost only speaks through SpeakNPC, which
  the viewer lacks (see Features).
- Quest #144 (the jewelled egg): it is in chest 2 of `cd3` Castle Kriegspire (entrance on
  `outb1` Kriegspire, where Emil Lime is).
- Quests #162, #163, #164, #165 (the four memory crystals) go through `oracle` Oracle of
  Enroth, `t6` Supreme Temple of Baa, `cd1` Castle Alamos, `cd2` Castle Darkmoor and `cd3`
  Castle Kriegspire. The Oracle has no way in yet (see #96).
- Quest #166 (the Control Cube) goes through `pyramid` Tomb of VARN (chest 1; entrance on
  `outb3` Dragonsand) and `oracle`.
- Quest #204 (destroy the Book of Liches): the book is in `cd2` Castle Darkmoor (event 34;
  entrance on `outc3` Mire of the Damned, where Terry Ros is).
- Quest #235 (Arcane Magic from Archibald): the Oracle gives it (event 77), and Archibald
  is in the King's Library in `outd3`. The Oracle has no way in yet (see #96).

### Blocked by a missing feature only

- Quest #96 (the Third Eye) lacks a way into `oracle` Oracle of Enroth: the eye is in the
  well of `outd3` (event 231), but Nicolai only offers the quest after the Oracle has
  spoken (event 77). Event 153 of `outc2` Free Haven leads in (MoveToMap to `Oracle.Blv`,
  house 170), but no face or decoration of the map starts it, while faces start events 150
  to 152 beside it. Its test walks to Free Haven and stops there.
- Quest #105 (Stonecutter and Carpenter for Temple Stone) lacks hiring by profession (see
  Features). Its maps, `outc1` Frozen Highlands and `outc2` Free Haven (Temple Stone,
  event 19), are built.
- Quest #118 (Altar of the Sun) lacks SpeakNPC (see Features). The altar and Lady Fleise
  are in `outd1` Silver Cove, which is built; the altar answers on days 76, 161, 247 and
  329 of the year, which the party reaches by waiting on the Rest screen.
- Quest #145 (unward the Fire Lord's doors) lacks SpeakNPC (see Features): the Lord of
  Fire gives the quest and takes it back only through it. The Hall of the Fire Lord
  (`d04`) is built: its two wards each take an Amber (item 482) once quest bit 41 is set.

## Features

- **What creatures carry.** A body gives its gold, and the item that a map file gives the
  creature. The random item of the Treasure column (`+L6`, `5%+L1`) is not rolled
  (`docs/FORMATS.md`, "What a body gives"). No quest needs one.
- **The rest of what the game does with things on the ground** (`docs/FORMATS.md`, "Things on the
  ground"). Items there can be picked up. The party cannot put one down, count two of a kind,
  look at one with the right button or fetch it with Telekinesis. The items that the game rolls at
  a map's spawn points (0x455ed0) are not there. No quest needs any of this.
- **A script's damage is only a line.** Where a script hurts the party (DamagePlayer: a trap, a
  door that refuses it), the viewer says "You take 50 damage." and takes no hit points, on every
  map. What a timer does every few seconds is skipped without a word. No quest needs it.
- **Raising a skill.** No teacher and no trainer raises one, so a member keeps the skills it
  starts with. The doors of the Superior Temple of Baa ask for Perception 4 and 8, which no
  party can reach (#200). Shift+K, the viewer's own, gives it.
- **SpeakNPC opens a conversation.** The viewer only says "X speaks to you." The game
  shows that person with their topics. Quests #118 and #119 are handed in this way
  (Loretta Fleise by telepathy, NPCs 305 and 306), #143 is given and handed in this way
  (Ghost of Balthasar), and so is #145 (Lord of Fire).
- **The people with the party in the frame.** The frame's two hire windows stay empty, so
  somebody who is with the party cannot be seen or talked to there. They still show in the
  building they came from, where the game leaves them out (Nicolai in the throne room during
  #90; `docs/FORMATS.md`, "People with the party").
- **The six ways into the Free Haven Sewer.** Six houses lead down into it, each by its own
  ladder. The viewer sets the party down at the foot of the same one, whichever house it goes in
  by; the game has a place for each (`docs/FORMATS.md`, the way on from inside a building).
- **Rooms that share space.** A room of a dungeon can run through the space of another, and the
  viewer makes every wall of both solid. In the Free Haven Sewer the ceiling of the low room at the
  ladder of event 21 cuts through the ramp that leads up from it, so from there the party is
  stopped half-way and does not get to the rest of the sewer. Nothing a quest needs lies there. The
  map files say which room each face belongs to; the viewer does not use it.
- **The snow of the Frozen Highlands.** The game lets snow fall there until the Hermit ends
  the winter (`SetSnow`, #120). The viewer shows none and notes the step as not acted on, so
  the quest is solved without a change that one can see.
- **Hiring by profession.** Townsfolk in the street cannot be talked to or hired, and
  `HasNpcProfession` is not checked. Quest #105 needs a Stonecutter (63) and a Carpenter
  (64) with the party at Temple Stone (`outc2` event 19).
- **Resting, and the rest of the calendar.** The game's clock runs (from 9:00 on Monday
  1 January 1165, a game day in 48 minutes, travel adds its days), coaches and ships keep
  their timetable, and scripts compare `Hour`, `DayOfYear`, `DayOfWeek` and `Month` for
  equality, as the game does. The Rest screen rests and waits as the game does (R, or
  the frame's tent), and the quest runner waits on it for a route's day, as a player
  does. An encounter can break a rest, and days without one make the party Weak, and
  worse. The Calendar shows the date (T). The Rest screen
  has no hirelings lowering the food. The light, the sky and the small map's arch follow the
  hour; the game's fog and its music of the night are not built. Buildings keep their
  opening hours, and the quest runner waits at a shut door. Timers run by the clock, the
  wells that fill again do, and maps refill after their "Refil Days" (issue #52).
- **Promotions and character classes.** The promotion quests (#111, #114, #118, #119 and
  others) can be finished without them: a party member of the wrong class gets the
  "Honorary" award. A real promotion needs classes and statistics, which the viewer does
  not have.

## Creatures to make in HD: Castle Ironfist and its dungeons

What the coverage report of the `sprite-to-3d` skill lists as not an HD model yet
(`coverage.py outd3`; issue #54). Each wants an HD model with a rig and all six clips. An old
model is redone, rig and clips included. Bodies the rigging service cannot take (Bat, Cobra)
get a hand-built rig from `tools/hand_rig`. It can do legs, as the Spider's, and
wings, as the Blood Sucker's, a body without limbs, as the Ooze's, and a shroud with nobody in
it, as the Ghost's; a snake's body is to be added with the creature.

| Creatures (the three tiers) | Kind | Shown as | Where |
|---|---|---|---|
| Bat, Giant Bat, Vampire Bat | `Bat` | old model, HD pending; no rig, so no walking, running or attack | `d05` Snergle's Caverns |
| Dwarf, Dwarf Warrior, Dwarf Lord | `Dwarf` | old model, HD pending | `d05`: Snergle is a Dwarf Lord, and his door (event 9) calls up more |
| Fighter, Soldier, Veteran | `FighterChain` | old model, HD pending | `d06` |
| Thug, Ruffian, Brigand | `FighterLeath` | old model, HD pending | `d03`, `d06` |
| Skeleton, Skeleton Knight, Skeleton Lord | `Skeleton` | old model, HD pending | `d11`; `t1`, also called up by its locked doors and chests (events 5, 6, 9, 10, 23) and by the hundred of event 52 |

Things the party uses that are still pictures:

- `d03`: the campfire (`CampfireOn`, event 26: an item, once).
- `t1`: the torch on the wall (`TorcH2`, event 53: 5000 gold, once).
- `t1`: the Temple Gong lying on the floor (an item, shown as its picture).

The kegs of `d05` (events 21 to 23) and the barrels already use the keg and barrel models.
Everything else the party uses in these dungeons (doors, levers, switches, chests, gold
veins, the statue, the fountain, the signs) is part of the map's own geometry.

The Temple of Baa is the slowest map to draw: about 34 ms a frame at its entrance in the
self-test, where the other dungeons take 8 to 9 ms and the towns up to 14. It has 254
lights and 382 sprites, most of them torches.

## Creatures to make in HD: Bootleg Bay and its dungeons

The same for `outd2` and its four dungeons (`coverage.py outd2`).

| Creatures (the three tiers) | Kind | Shown as | Where |
|---|---|---|---|
| Cobra, King Cobra, Queen Cobra | `Cobra` | old model, HD pending; no rig, so no walking, running or attack | `t3` Temple of Tsantsa |
| Defender, Sentinel, Guardian of VARN | `Jackalman` | old model, HD pending | `d04` Hall of the Fire Lord (one placed) |
| Minotaur, Minotaur Mage, Minotaur King | `Minotaur` | old model, HD pending | `t4` |
| Ogre, Ogre Raider, Ogre Chieftain | `Ogre` | old model, HD pending | `d04` |
| Cannibal, Head Hunter, Witch Doctor (the men) | `PeasantM4` | old model, HD pending | `outd2` Bootleg Bay, `t3` |
