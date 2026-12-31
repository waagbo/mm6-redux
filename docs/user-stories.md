# User stories

What users can do, what is built, and which tests cover it. The test types are those of [testing.md](testing.md). A test is named by the fixed part of its line in the output, so a search in its file finds it.

## Player

### US-1: Play from their own copy of the game

As a player, I want to make the viewer from the copy of the game I own, so that I can walk through it without anyone sharing the game's files.

**Status:** implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| `make init` unpacks the GOG installer, or takes an installed game's folder, and decodes it | yes | none |
| Without a game, `make init` says where to put one | yes | none |
| `make build` makes every map of the game, each with a place to start | yes | Self-test: `every built map has a place to start` |
| `make run` opens the viewer in New Sorpigal | yes | Self-test: `stands on the ground at the start marker` |

### US-2: Explore a map

As a player, I want to walk about a map and use what I find, so that I can see the game's world from inside it.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| The party walks, climbs steps up to 0.55 m and slopes up to 50 degrees, and gets on evenly along a wall | yes | Self-test: `walks forward (`; Focused tests: `stairs_test.gd`, `slope of`, `into the wall` |
| A closed door blocks the way, and lets the party through once it is opened | yes | Self-test: `the closed door blocks the way`, `the open door lets the player through` |
| Switches, teleporters and floor plates do what the game's scripts say | yes | Self-test: `switch event 20 moved doors 55 and 56`, `the teleporter moves the player inside the map`, `stepping on the trigger floor runs its event` |
| A chest gives its named items, once | yes | Self-test: `chest 1 gives up its named item`, `the chest is empty the second time` |
| The compass and the small map show where the party is and which way it faces | yes | Self-test: `the party starts facing north`, `indoors the small map has the map's wall lines` |
| An item that lies on the ground can be picked up, and lies there again after the refill | yes | Self-test: `a herb that the map's file put on the ground is picked up from 511 units away`, `the dead are dead, the chest is empty and the herb is gone`, `its herb back on the ground` |
| A door that asks for a skill opens when the selected member has it, and stays shut for anyone else | yes | Self-test: `for Serena with Perception, level and mastery`, `the selected member counts, not the best of the four`; Quest tests: `Find a cure for Slicker Silvertongue` |
| Traps hurt the party | no | none |

### US-3: Travel between maps

As a player, I want to go from one map to another the ways the game has, so that the whole world is open to me.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| A dungeon's doorway asks first, leads in, and its exit leads back out | yes | Self-test: `with the key the game asks before going in`, `the exit door leads back to the town map` |
| Coaches and ships leave on the days of the game's timetable and take its days | yes | Self-test: `the Odyssey does not sail: the board says so in the game's words`, `the coach arrives at outd3` |
| Past the edge of an outdoor map the party can walk on to the next, for five days and their food | yes | Self-test: `past the northern border of New Sorpigal it asks to walk on to`, `yes: five days later, a food a day eaten` |
| M opens the Town Portal book, and a click on a town goes there | yes | Self-test: `M opens the book in the frame over a world that stands still`, `a click on Mist closes the book with the game's sound` |
| Shift+M lists every map to jump to, and Shift+F flies through walls | yes | Self-test: `Shift+M opens the viewer's list of the`, `with Shift they work: F flies and lands` |
| A passage costs gold, and a portal needs its spell and spell points | no | none |

### US-4: Solve the game's quests

As a player, I want to take a quest, do what it asks and hand it in, so that the story moves on as it does in the game.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| People in buildings give a quest and what it needs, and take it back with its reward | yes | Self-test: `her first topic hands over the key and says something`; Quest tests: `Find the Goblinwatch combination` |
| Items are found in dungeons and brought back | yes | Quest tests: `Retrieve the candelabra from the Abandoned Temple`, `Get the Chime of Harmony from the Temple of Baa` |
| A prisoner who is found joins the party until brought home | yes | Quest tests: `Rescue Sharry from the Shadow Guild Hideout`, `Rescue Angela from the Abandoned Temple` |
| Everyone who joins stays until brought home, however many there are | yes | Self-test: `with the Prince of Thieves along Sharry joins too`, `a script that asks for one person hears of that one alone`, `Nicolai slips away after a rest with Angela along as well` |
| Quests that take journeys and waiting can be finished | yes | Quest tests: `Drink from the Fountain of Magic`, `Find and return Prince Nicolai` |
| The party's list (Shift+Tab) shows the open quests | yes | none |
| A person whom a script lets speak, such as a rescued captive, opens a conversation (#79) | no | none |
| Every quest of the game can be solved ([TODO.md](../TODO.md) has what stops the others) | no | none |

### US-5: Visit buildings

As a player, I want to go into a building and use what it offers, so that towns are more than scenery.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| Inside, the game's room plays and the people there can be talked to | yes | Self-test: `the room's video plays in the frame's opening`, `a click on the clerk's portrait turns to her, and her topics stand in the game's list` |
| A building lets the party in only in its opening hours, and says what they are | yes | Self-test: `at 9:59 the town hall is shut, and no time passes at its door`, `the status bar gives its hours in the game's words` |
| A building that leads on from inside shows the way beside its people. The High Council's and the Oracle's show only once their quest bit is set | yes | Self-test: `the High Council shows no way on, also when Slicker Silvertongue has left, until quest bit 167 is set`, `the Oracle shows the way to the Control Center only with quest bit 169`, `the six houses over the Free Haven Sewer show their way down without any quest bit`; Quest tests: `Go through the council's door to the Oracle` |
| Shops buy, sell, identify and repair | no | none |
| Temples heal, halls train, and taverns, banks and guilds give their service | no | none |

### US-6: Fight creatures

As a player, I want to fight the creatures that attack me, so that a map is as dangerous as it is in the game.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| Q or a click strikes a near creature, or shoots a far one with a bow, by the game's numbers | yes | Self-test: `Q: Roderick strikes the Goblin in front`, `Q with Alexis twenty metres off` |
| Hostile creatures come for the party and strike it | yes | Self-test: `a hostile Goblin next to the party strikes it` |
| A killed creature falls to the ground, and its body can be searched for its gold | yes | Focused tests: `a blow that kills a model creature makes it a ragdoll at once`, `using the body where it lies searches it` |
| Searching a creature's body gives the item it carried | yes | Self-test: `thirteen creatures carry an item, and no other does`, `Longfang's body, left unsearched for 671 days, gives the gold of his Treasure`; Quest tests: `Kill the Queen of the Spiders` |
| What a creature that leaves no body carried lies on the ground and can be picked up | yes | Self-test: `the Devil of Baa is gone once it has died, not while it dies`, `the plans, left for 671 days, still lie there`; Quest tests: `Destroy the Devil's Outpost` |
| Members fall Unconscious or die, and a party that has fallen wakes a week later in New Sorpigal | yes | Self-test: `below 1 hit point a member is unconscious`, `a party in which nobody can act wakes a week later` |
| The right button on a creature shows its name and health | yes | Self-test: `the right button on a Goblin opens its box at the game's place` |
| Creatures leave items found by chance, cast spells and poison, curse or put to sleep | no | none |

### US-7: Cast spells

As a player, I want to cast my members' spells, so that magic is worth choosing.

**Status:** partly implemented (#55)

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| C opens the selected member's Spellbook with the spells it knows, and a second click on one casts it | yes | Self-test: `C opens the Spellbook in the frame`; Focused tests: `a second click closes the book and casts it` |
| The right button on a spell shows what it does and costs | yes | Self-test: `held on Spirit Arrow it shows a box` |
| F and Ctrl+click cast the member's quick spell | yes | Focused tests: `F casts it: 7 spell points to`, `Ctrl+click casts Roderick's Spirit Arrow at the creature clicked` |
| 69 of the 99 spells cost and do what they do in the game: 37 that attack, 19 that last a while on a member or the party, and 13 that change a creature | yes | Focused tests: `it always hits, armour class 200 or not`, `with no spell points nothing is cast and nothing spent`, `its cost and sound, whom it is for, what it adds`, `a rest ends every active spell`, `puts the creature it is cast at into its state`, `reaches at once whom it is for`, `Dispel Magic ends all eight states` |
| A creature that is stone, paralysed, charmed, cursed, shrunk, slow or afraid acts so, and its box says what it is | yes | Focused tests: `it cannot be hit, but it is alive and in view`, `is peaceful while charmed`, `of 200 blows, arrows and fire bolts of a cursed creature`, `a shrunk one's blow and its fire bolt`, `a slow Goblin walks`, `runs from the party`; Self-test: `it names the states a creature is in` |
| Reanimate raises a dead creature that is not too strong, whole and as hostile or peaceful as its kind | yes | Focused tests: `Reanimate raises a dead Goblin of up to 10, 20 or 30 hit points`, `with nobody dead in view`, `is as hostile as its kind again`, `leaves the party in peace`, `gets up from as it lies` |
| The other 29 spells work: healing, sight, flight, and the rest | no | none |
| Members learn spells from Books of Learning and cast from Spell Scrolls | no | none |

### US-8: Rest and wait

As a player, I want to rest or let time pass where it is safe, so that the party heals and arrives when it should.

**Status:** implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| R or the frame's tent opens the Rest screen with the time, the date and the food a rest takes | yes | Self-test: `R opens it in the frame with the click of the tent` |
| A rest eats the food, heals the party and ends eight hours later | yes | Self-test: `Rest eats the food the ground takes`, `the screen closes by itself, everyone wakes` |
| The three waits move the clock on without healing | yes | Self-test: `Wait 1 Hour: the clock runs on the screen`, `Wait until Dawn: to 5:00 the next morning` |
| The screen does not open in the air or near a hostile creature | yes | Self-test: `in the air, near the creature or not`, `R does not open the Rest screen` ([fails without New Sorpigal's high resolution ground](testing.md#known-failures)) |
| An Encounter can break a rest | yes | Self-test: `an encounter breaks a rest: the screen closes and the world goes on` |
| Days without a rest make the party Weak, and worse | yes | Self-test: `the second makes everyone Weak at 3:00`, `on the fourth, by these dice, Serena dies at 3:00` |

### US-9: See time pass

As a player, I want the world to follow the clock, so that the hour and the day matter.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| T or the frame's spine opens the Calendar with the time, the date and the moon | yes | Self-test: `T opens it in the frame, with the book's sound`, `on Monday 1 January 1165 at 9:00 am it writes the game's lines` |
| Outdoors the sunlight moves from east to west, night falls and the party's own light shows what is near | yes | Self-test: `the sun shines from where the clock has it`, `at midnight there is no sun` |
| The sun itself stands in the sky, where the light comes from | yes | Focused tests: `the sun stands in the sky where the light comes from`, `it comes as the night ends, and is not there yet at 5:00`, `it fades as night falls, and is gone at 21:00`, `it shows in each of the game's` |
| The sea shows a low sun as small broken glints | yes | Focused tests: `the sun glints in small pieces on the`, `the sea does not mirror the sun in the sky besides`; by hand: [The sun on the sea looks right](testing.md#the-sun-on-the-sea-looks-right) |
| An outdoor map's sky changes from day to day | yes | Self-test: `New Sorpigal has the game's first sky when the party first comes to it`, `on another day it is chosen again` |
| Timers run by the clock, and wells fill again after a day away | yes | Self-test: `a timer of each day has not fired at 23:59`, `the well of Luck is full on a first visit` |
| A map refills when its Refill Days have passed, and before that its living creatures are back where they started | yes | Self-test: `it refills 168 days after the refill, not before`, `back on the last day before a refill, the dead are dead, the chest is empty and the herb is gone` |
| Some days have the game's fog, and the night its music | no | none |

### US-10: Look after the party

As a player, I want to see how my members are and choose who acts, so that I can keep them alive and make them stronger.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| The frame shows the four members, and a face shows its worst condition | yes | Self-test: `the portraits are the game's starting party`, `its face is the game's of expression 3` |
| 1 to 4, Tab or a click on a face selects a member who is ready | yes | Self-test: `a new party has the first member selected; 2, Tab and a click on the fourth face choose` |
| The gem beside a face warns of hostile creatures | yes | Self-test: `the gems: red 2 m from a hostile` |
| Shift+Tab lists each member's stats, skills and spells, and the right button on a face shows its condition and the spells on it | yes | Self-test: `Shift+Tab lists each member's record`, `with everything on him Roderick's box lists ten spells` |
| Fountains and scripts change a member's numbers for a time or for good | yes | Self-test: `drinks from New Sorpigal's fountain of Might`, `a rest as it begins takes the bonuses away` |
| Players create their party, equip and enchant items, and members gain levels | no | none |

### US-11: Set up and restart a game

As a player, I want the game's menu and its settings, so that the viewer plays the way I like and I can start over or carry on.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| Esc opens the game's menu while the world stands still | yes | Self-test: `Escape opens the menu and the world stands still` |
| Controls sets sound, music, footsteps, turning and graphics detail | yes | Self-test: `graphics detail Low: no smoothing of edges and no shadow from the sun`, `music volume: the arrow takes a step off`, `turn rate 16x turns a sixteenth of a turn` |
| The settings are kept between runs | yes | none |
| New Game asks first, then starts over from the first map | yes | Self-test: `New Game asks first, in the game's words`, `clicked again it starts over: the first map` |
| Save Game and Load Game keep a game and carry it on | no | none |

### US-12: Choose the game's look or a sharper one

As a player, I want to see the world in high resolution and switch back to the game's own pictures, so that I can enjoy one and compare it with the other.

**Status:** partly implemented (#54)

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| Creatures that have a 3D model are shown as it, the others as the game's sprites | yes | Self-test: `creatures with a model are 3D` |
| Shift+T switches textures, rooms and spells between high resolution and the game's | yes | Self-test: `with the upscaled textures the room is its wide, high resolution picture`, `with the game's own textures (T) it is the game's video alone, and back`, `is shown in high resolution, and with Shift+T as the game's picture` |
| Shift+G switches four outdoor maps between the high resolution ground and the game's | yes | Ground checks: `switching back puts every creature where it was`, `the ground's collision shape follows its heights` |
| Shift+B switches the relief on walls, floors and ground | yes | Ground checks: `the map's textures have relief maps`, `surfaces carry a normal map` |
| The game's screen fills a wide window, or keeps its 4:3 shape with Shift+O | yes | Self-test: `a 16:9 window is filled: the opening grows by`, `the game's 4:3 can be kept in a wide window (O)` |
| Every creature of Bootleg Bay, Castle Ironfist and their dungeons is an HD model | no | none |

### US-13: Hear the game

As a player, I want the game's music and sounds where the game plays them, so that the world feels alive.

**Status:** partly implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| Each map plays the game's track for it, and a shared track carries on | yes | Focused tests: `plays track`, `carries on from` |
| Footsteps follow the ground, and doors are heard where they move | yes | Self-test: `the ground at the start has its own footsteps`, `the door is heard on its way and when it arrives` |
| Buildings and menus have the game's sounds | yes | Self-test: `a building is entered and left with the game's two door sounds`, `in the menu only a question is heard: the game's chime` |
| The members speak | no | none |

### US-15: Win the High Council's support

As a player, I want to earn each lord's support and expose the traitor, so that the council lets me in to the Oracle.

**Status:** implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| Wilbur Humphrey (#86, Lord Kilburn's Shield), Erik Von Stromgard (#120, an end to winter), Anthony Stone (#98, the Prince of Thieves), Loretta Fleise (#116, the stable prices), Osric Temper (#113, the Devil's Outpost) and Albert Newton (#110, the Hourglass of Time) give their quest and take it back with its reward | yes | Quest tests: `Find Lord Kilburn's Shield`, `End winter for Lord Stromgard`, `Capture the Prince of Thieves`, `Fix the prices of the nine stables`, `Destroy the Devil's Outpost`, `Find the Hourglass of Time` |
| The keepers of the nine stables agree to Loretta Fleise's prices one by one, and she pays more to a party that is back within 30 days | yes | Self-test: `a stable's keeper has the topic only while Lady Fleise's quest is open`, `eight keepers who agreed leave Lady Fleise's bit 117 unset and the ninth sets it`, `30 midnights after she gave the quest Lady Fleise pays 25000 gold`; Quest tests: `Fix the prices of the nine stables` |
| The laboratory with the Hourglass of Time opens only for its key | yes | Self-test: `without its key it says that the door is locked`; Quest tests: `Find the Hourglass of Time` |
| The letter from the Superior Temple of Baa exposes the traitor. The temple's doors ask for more Perception than a party can have, so only Shift+K lets it through | yes | Self-test: `the letter's chest stays shut without the two keys`, `with both it gives the Letter from Zenofex`; Quest tests: `Find a cure for Slicker Silvertongue`, `Bring the letter of Silvertongue's treason to the High Council` |
| The door to the Oracle shows once all eight quests are done, and leads in | yes | Self-test: `the High Council shows no way on, also when Slicker Silvertongue has left, until quest bit 167 is set`, `whichever of the council quests is the last`; Quest tests: `Go through the council's door to the Oracle` |

### US-16: Earn promotions

As a player, I want to do the promotion quests of every class, so that my members rise to the higher classes and grow stronger.

**Status:** partly implemented (#79)

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| The Sorcerers' first quest, the Fountain of Magic, can be done from New Game until Albert Newton takes it back | yes | Quest tests: `Drink from the Fountain of Magic` |
| The other 11 can too: the Sorcerers' second, and two each for Knights, Paladins, Archers, Clerics and Druids | no | none |
| A member of the quest's class takes the next class, with its name and its extra hit points and spell points per level | no | none |
| Every other member gets the honorary title instead | no | none |
| Each member keeps their own awards, and the party's list (Shift+Tab) shows them | no | none |

## FAQ reader

### US-14: Look up a map

As someone playing the game, I want a page that explains every map, so that I can find a person, a secret or a way past a trap.

**Status:** implemented

| Criterion | Built | Tests |
| --------- | ----- | ----- |
| `make faq` writes the page from the reader's own copy of the game | yes | none |
| Each map is drawn with its people, buildings, chests, secrets and traps marked, and every trigger explained | yes | none |
| `index.html?map=d01` shows one map alone | yes | none |
