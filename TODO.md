# TODO

# Missing Features

What keeps each quest of the game's quest table (`quests.txt`, the 52 bits with a quest
text) from being solved in the viewer. Traced from the game's own data: who gives the quest
and who takes it back (the dialogue script `global.evt` and the people's topics), what that
person's script checks before it clears the quest (an item, a rescued person, a flag), and
where that comes from (a chest, the ground, a map's script, or nothing in the files, which
means a creature carries it). The maps built today are `oute3` New Sorpigal, `d01`
Goblinwatch, `d02` Abandoned Temple, `d18` Gharik's Forge, `oute2` Misty Islands, `d07`
Silver Helm Outpost and `outd3` Castle Ironfist.

## Quests

### Solvable, proven by `make quests`

- Quest #81 (show Sulman's letter to Andover Potbello)
- Quest #82 (bring the letter to Wilbur Humphrey)
- Quest #83 (the Goblinwatch combination)
- Quest #126 (the candelabra from the Abandoned Temple)
- Quest #139 (rescue Angela from the Abandoned Temple)

### Every map built, not yet proven

These need nothing the viewer lacks, as far as the scripts show. Add them to
`tests/quests_test.gd`.

- Quest #88 (rescue Melody Silver, return her to Wilbur Humphrey): she joins in `d07`
  Silver Helm Outpost (event 56), and Wilbur is in the Throne Room in `outd3`.
- Quest #110 (the Hourglass of Time for Albert Newton): it is in chest 5 of `d18`
  Gharik's Forge, and Albert is in the Throne Room in `oute2`.
- Quest #125 (evidence against the Silver Helms for the Constable of Mist): the Enemies
  List is in chest 3 of `d07`, and Charles D'Sorpigal is in the Town Hall in `oute2`.

### Blocked by a map that is not built

- Quest #84 (Chime of Harmony) lacks access to map `t1` Temple of Baa: the chime is in its
  chest 5. The entrance is on `outd3` Castle Ironfist, which is built.
- Quest #86 (Lord Kilburn's Shield) lacks access to map `outb2` Blackshire: the shield is in
  its chest 1.
- Quest #96 (the Third Eye) lacks access to map `oracle` Oracle of Enroth: the eye is in the
  well of `outd3` (event 231), but Nicolai only offers the quest after the Oracle has
  spoken (event 77).
- Quest #98 (capture the Prince of Thieves) lacks access to maps `outc1` Frozen Highlands
  (Lord Anthony Stone) and `sewer` Free Haven Sewer (the prince, event 8).
- Quest #105 (Stonecutter and Carpenter for Temple Stone) lacks access to maps `outc1`
  Frozen Highlands and `outc2` Free Haven (Temple Stone, event 19). It also needs hiring
  by profession (see Features).
- Quest #107 (the Sacred Chalice) lacks access to maps `t4` Temple of the Sun (the chalice,
  event 13; entrance on `outd2`), `outc2` Free Haven and `outc1` Frozen Highlands.
- Quest #111 (drink from the Fountain of Magic) lacks access to map `outd2` Bootleg Bay:
  the fountain is there. Albert Newton in `oute2` is built.
- Quest #112 (the Crystal of Terrax) lacks access to map `d11` Corlagon's Estate: the
  crystal is in its chest 9. The entrance is on `outd3`, which is built.
- Quest #113 (destroy the Devil's Outpost) lacks access to maps `zdwj02` Devil Outpost
  (entrance on `outb1`) and `outc2` Free Haven (Osric Temper). The Devil Plans are in no
  chest: a creature carries them (see Features: combat).
- Quest #114 (Chadwick's nomination) lacks access to map `outc2` Free Haven: both Osric
  Temper and Chadwick Blackpoole (Rockham's Pride tavern) are there.
- Quest #115 (defeat the Warlord) lacks access to maps `d16` Warlord's Fortress (the
  Discharge Papers, chest 11; entrance on `outd1`) and `outc2` Free Haven.
- Quest #116 (fix the prices of all 9 stables) lacks access to map `outd1` Silver Cove
  (Lady Fleise) and to the stables of every town. The flag it checks (bit 117, "visited
  all the stables") is set by no script (see Features: the game's own code).
- Quest #118 (Altar of the Sun) lacks access to map `outd1` Silver Cove (the altar, and
  Lady Fleise). It also needs the calendar and SpeakNPC (see Features).
- Quest #119 (Altar of the Moon) lacks access to maps `t5` Temple of the Moon (the altar,
  event 27; entrance on `outc2`) and `outd1` Silver Cove. It also needs the clock and
  SpeakNPC.
- Quest #120 (end winter for Lord Stromgard) lacks access to maps `outc1` Frozen Highlands
  (Stromgard) and `outb1` Kriegspire (the Hermit's Hut).
- Quest #121 (the Dragon Tower keys) lacks access to maps `d15` Icewind Keep (the keys,
  chest 5; entrance on `outc1`) and `outc1` Frozen Highlands.
- Quest #122 (reset all the Dragon Towers) lacks access to maps `outd1` Silver Cove,
  `outc2` Free Haven, `outb2` Blackshire and `outc1` Frozen Highlands. The towers of
  `oute3` and `oute2` are built.
- Quest #124 (kill Snergle) lacks access to maps `d05` Snergle's Caverns (Snergle carries
  the axe; entrance on `outd3`) and `outc3` Mire of the Damned (Avinril Smythers). It also
  needs combat.
- Quest #128 (the harp for Andrew Besper) lacks access to map `d06` Dragoons' Caverns: the
  harp is in its chest 7. The entrance and Andrew are on `outd3`, which is built.
- Quest #129 (Ethric's skull) lacks access to maps `d14` Tomb of Ethric the Mad (Ethric
  carries it; entrance on `outc2`) and `outc2` Free Haven (Gabriel Cartman). It also
  needs combat.
- Quest #131 (deface the Monolith's altar) lacks access to maps `d13` The Monolith (the
  altar, event 24; entrance on `outd1`) and `outd1` Silver Cove.
- Quest #134 (destroy the crystal in the Temple of the Fist) lacks access to maps `t2`
  Temple of the Fist (event 9; entrance on `outd2`) and `outd2` Bootleg Bay.
- Quest #136 (rescue Emmanuel) lacks access to maps `t8` Temple of the Snake (event 25;
  entrance on `outb2`) and `outb2` Blackshire.
- Quest #137 (the lost artifact, Mordred) lacks access to maps `d10` Dragoons' Keep (chest
  10; entrance on `outc2`) and `outc2` Free Haven.
- Quest #138 (rescue Sharry) lacks access to map `d03` Shadow Guild Hideout: she joins
  there (event 22). The entrance is on `outd3`, and Frank Fairchild in `oute3`, both built.
- Quest #140 (rescue Sherell from the cannibals) lacks access to maps `t3` Temple of Tsantsa
  (event 30; entrance on `outd2`) and `outc2` Free Haven.
- Quest #141 (destroy the werewolves' altar) lacks access to maps `d17` Lair of the Wolf
  (event 54; entrance on `outb2`) and `outb2` Blackshire.
- Quest #143 (the Pearl of Putrescence for the Ghost of Balthasar) lacks access to map
  `d17` Lair of the Wolf. The pearl is in no chest (a creature carries it), and the ghost
  only speaks through SpeakNPC. It needs combat and SpeakNPC.
- Quest #144 (the jewelled egg) lacks access to maps `cd3` Castle Kriegspire (chest 2;
  entrance on `outb1`) and `outb1` Kriegspire (Emil Lime).
- Quest #145 (unward the Fire Lord's doors) lacks access to map `d04` Hall of the Fire Lord
  (entrance on `outd2`). The Lord of Fire only speaks through SpeakNPC.
- Quests #162, #163, #164, #165 (the four memory crystals) lack access to maps `oracle`
  Oracle of Enroth (entrance on `outc2`), `t6` Supreme Temple of Baa, `cd1` Castle Alamos,
  `cd2` Castle Darkmoor and `cd3` Castle Kriegspire.
- Quest #166 (the Control Cube) lacks access to maps `pyramid` Tomb of VARN (chest 1;
  entrance on `outb3` Dragonsand) and `oracle`.
- Quest #200 (a cure for Slicker Silvertongue) lacks access to map `t7` Superior Temple of
  Baa: the Letter from Zenofex is in its chest 7, and the entrance is on `outb1`. Wilbur
  Humphrey in `outd3` is built.
- Quest #201 (the letter to the High Council) lacks access to maps `t7` and `outc2` Free
  Haven (Slicker Silvertongue in the High Council).
- Quest #204 (destroy the Book of Liches) lacks access to maps `cd2` Castle Darkmoor (event
  34; entrance on `outc3`) and `outc3` Mire of the Damned (Terry Ros).
- Quest #219 (Twillen's statuettes) lacks access to maps `outb2` Blackshire (Twillen),
  `outa1` Sweet Water, `outb1` Kriegspire, `outb3` Dragonsand, `outc3` Mire of the Damned
  and `outd2` Bootleg Bay (one statuette each).
- Quest #235 (Arcane Magic from Archibald) lacks access to map `oracle`: the Oracle gives the
  quest (event 77). Archibald in the King's Library in `outd3` is built.

### Blocked by a missing feature only

- Quest #89 (slay Longfang Witherhide) lacks combat. The Dragon Claw is in no chest:
  Longfang carries it, in `zddb01` Dragon's Lair (entrance on `outc3`), which is not
  built either.
- Quest #90 (entertain Nicolai) and quest #95 (find him and bring him back) lack the
  clock and resting. Nicolai slips away "while you were resting": event 20 is started
  by the game's own code, not by any script. The Circus (house 166), where he is found,
  stands in `outb2` Blackshire and the other circus towns on given days of the year.
- Quest #130 (the spider queen's heart) lacks combat, although its maps are built. The
  heart is in no chest: the Queen Spider in `d02` Abandoned Temple carries it.

## Features

- **Combat: killing creatures and taking what they carry.** Creatures cannot be fought.
  Quests #89, #113, #124, #129, #130 and #143 need an item that only a creature has.
- **What creatures carry.** `tools/extract.py` does not decode the item a map's creature
  holds (the map files' creature records), so the Spider Queen's Heart, the Dragon Claw,
  Snergle's Axe, Ethric's Skull, the Devil Plans and the Pearl of Putrescence appear
  nowhere in `extracted/`. Needed before those quests can be checked at all.
- **SpeakNPC opens a conversation.** The viewer only says "X speaks to you." The game
  shows that person with their topics. Quests #118 and #119 are handed in this way
  (Loretta Fleise by telepathy, NPCs 305 and 306), #143 is given and handed in this way
  (Ghost of Balthasar), and so is #145 (Lord of Fire).
- **Hired people as the game keeps them.** The viewer holds `NpcHired` as one number: a
  second rescue replaces the first, and `Compare NpcHired` asks "at least this number",
  not "is this person with the party". Rescues and escorts that depend on it: #88, #95,
  #98, #136, #138, #139 and #140. The two hire windows of the frame stay empty, so a hired
  person cannot be talked to (Nicolai at the Circus, #95).
- **Hiring by profession.** Townsfolk in the street cannot be talked to or hired, and
  `HasNpcProfession` is not checked. Quest #105 needs a Stonecutter (63) and a Carpenter
  (64) with the party at Temple Stone (`outc2` event 19).
- **Clock, calendar and resting.** There is no time. The scripts compare `DayOfYear` (the
  Altar of the Sun on days 76, 161, 247 and 329, #118; where the Circus stands, #95),
  `Hour` (the Altar of the Moon at midnight, #119) and `Month`. The game compares
  `DayOfYear` as "equal": the viewer's "at least" would open the Altar of the Sun on every
  day after day 76. Maps also refill after their "Refil Days".
- **What the game does in its own code.** Two quest steps are in no script: bit 117
  ("visited all the stables", #116), and event 20 (Nicolai leaves while the party rests,
  #95). Both have to be found in `MM6.exe`.
- **Promotions and character classes.** The promotion quests (#111, #114, #118, #119 and
  others) can be finished without them: a party member of the wrong class gets the
  "Honorary" award. A real promotion needs classes and statistics, which the viewer does
  not have.

## Maps not built, by the quests they block

| Map | Quests |
|---|---|
| `outc2` Free Haven | #98 (via the sewer), #105, #107, #113, #114, #115, #122, #129, #137, #140, #201; the entrances to `t5`, `d10`, `d14`, `oracle` |
| `outd1` Silver Cove | #116, #118, #119, #122, #131; the entrances to `d13`, `d16` |
| `outb2` Blackshire | #86, #122, #136, #141, #219; the entrances to `t8`, `d17` |
| `outc1` Frozen Highlands | #98, #105, #107, #120, #121, #122; the entrance to `d15` |
| `outd2` Bootleg Bay | #111, #134, #219; the entrances to `t2`, `t3`, `t4`, `d04` |
| `outb1` Kriegspire | #120, #144, #219; the entrances to `t7`, `cd3`, `zdwj02` |
| `outc3` Mire of the Damned | #124, #204, #219; the entrances to `cd2`, `zddb01` |
| `oracle` Oracle of Enroth | #96, #162–#166, #235 |
| `d17` Lair of the Wolf | #141, #143 |
| `t7` Superior Temple of Baa | #200, #201 |
| `cd3` Castle Kriegspire | #144, #165 |
| `cd2` Castle Darkmoor | #164, #204 |
| `t1` Temple of Baa (entrance on `outd3`) | #84 |
| `d03` Shadow Guild Hideout (entrance on `outd3`) | #138 |
| `d05` Snergle's Caverns (entrance on `outd3`) | #124 |
| `d06` Dragoons' Caverns (entrance on `outd3`) | #128 |
| `d11` Corlagon's Estate (entrance on `outd3`) | #112 |
| `outa1` Sweet Water, `outb3` Dragonsand | #219; `outb3` also #166 (`pyramid`) |
| `t2`, `t3`, `t4`, `t5`, `t6`, `t8`, `d04`, `d10`, `d13`, `d14`, `d15`, `d16`, `cd1`, `pyramid`, `sewer`, `zdwj02`, `zddb01` | one quest each, listed above |

Five unbuilt dungeons have their entrance on `outd3`, which is built: `t1`, `d03`, `d05`,
`d06` and `d11`. Building them is the cheapest next step. It would open quests #84, #112,
#128 and #138 (and #124 once Mire of the Damned and combat are there).
