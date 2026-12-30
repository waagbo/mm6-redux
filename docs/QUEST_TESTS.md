# Quest tests: lessons learned

Notes for whoever writes the next quest scenarios in `godot/mm6_redux/tests/quests_test.gd`.
They come from the work that gave every quest of New Sorpigal, Castle Ironfist, Mist and
Bootleg Bay a scenario (PR #37). How the test and the bot work is in `godot/README.md`
(Quests); what each unsolved quest is waiting for is in `TODO.md`.

## Where things stand

The game has 52 quests (`quests.txt`, the quest bits with a text). 26 have a scenario:
22 are solved, and 4 are `BLOCKED`, each stopping where `TODO.md` says. The run also plays the
council's door to the Oracle, by the number of its quest bit, 167. Every map is
built; the next ones, which need nothing the viewer lacks as far as the scripts show, are
#107, #114, #122, #140 and #219, then those through the maps built last
(`TODO.md`). Most go through Free
Haven, which a party first reaches on foot: `_walk_to_free_haven()` takes the way #86
proves, over the edges of Castle Ironfist and Bootleg Bay.

## Running the checks

- `make quests` and `make selftest` queue with every other session's runs (two at a
  time, see CLAUDE.md): `queue: waiting` means queued, not stuck. `make queue` shows who
  runs and who waits. A quest run takes one place, with its four processes, and waits
  for 40% of memory to be free.
- `make quests` takes about 20 minutes in two processes (`JOBS=2`), less in four. For a
  first look, play only some (`QUESTS="111 134"`) or those through the maps and
  buildings you changed (`WHERE="t2 house:58"`, from `tests/quest_maps.json`), and judge
  a change by the full run. Quest #139 played alone always gets stuck at the temple
  step: that is old, and not caused by your change.
- The first line of the output gives the seed (`QUESTS seed=762473`). Add `seed=<n>` to
  play the same creatures again (`make quests QUESTS="84 seed=155223"`), in any process.
- A new scenario: run it once with the others, so that `tests/quest_maps.json` gets its
  line and `.godot/quest_times.json` its time; commit the first. A quest that plays a
  blocked one first goes into `AFTER`.
- Ten seeds do not make ten different walks. The seed picks the creatures, and they stand
  still, so every run takes the same steps: #120 was solved with ten seeds, 2452 m each
  time, while the party got stuck on the same mountain from five of nine other places. For
  ground that no quest has crossed yet, also send the bot over it from several places, in a
  script (`main.enter(...)`, put the party down, `bot.enter_house(...)`).
- **After a rebase that touches `tools/`, `rm godot/mm6_redux/assets/.complete` before
  `make build`.** Otherwise the build keeps the old assets and the checks fail for no
  reason in your change. This happened twice: after #32, dates read "month 1"; after #31,
  world.json had no creature table and the self-test's gem check failed.
- After main changes creature models: `git lfs pull`, then `make import`.
- `make selftest` opens a window that must stay visible and untouched. On one base, three
  runs each failed different checks of keys and position (Esc, 1–4, Tab, the crosshair
  name, where the coach puts the party). Each check passed in another run. If a failure
  moves from run to run, suspect the window, not the code.
- A built worktree is about 6 GB, and the disk had under 10 GB free.

## Writing a scenario

- **Who gives and takes the quest:** the people's topics run the dialogue events in
  world.json (`dialogue`). Use `_ask(npc, topic)` in the scenario. `_quest(n)` says
  whether quest bit n is set. Check what the script promises: the quest given, the item
  carried, the gold and the award, and the quest gone at the end.
- **Real mechanics only** (walk, run, use, travel). A quest that builds on another starts
  from the earlier one taken as solved (`_assume(n)`). This works only for quests that
  the run proves, which are listed in `SOLVED`. A quest after a blocked one plays that
  quest itself (`await _quest_88()`), and it stops where that quest stops.
  - `_assume_council()` takes all eight council quests as solved, for what lies behind the council's
    door: the Oracle and her quests (#162 to #166, #96 and #235). `_council_door()` (167) proves the
    door. It takes seven as solved and hands in the eighth, the plans of #113, to Temper, who lives in
    Free Haven too, and looks at the council's board before and after. Slicker Silvertongue has to be
    gone before: while he is there, the six councillors fill the board, and a missing door proves nothing.
  - **One exception: Shift+K in the Superior Temple of Baa (#200).** All ways on from the
    entrance of `t7` are doors that ask the selected member for Perception 4 or 8. A new party
    has 1 at best, and nothing in the viewer raises a skill. The scenario presses Shift+K once
    at the temple (`bot.learn()`) and takes it back on leaving (`bot.forget()`), so the rest of
    the quest is played by the party as it was. The key gives more than Perception: the spells,
    2000 spell points and 50 of every statistic, so the two priests with the keys fall to
    fewer blows than they would. Do not press it anywhere else.
- **Plan the trip from the timetable first.** In world.json, `houses[*].routes` gives
  each coach's or ship's routes, with `week` (the days it leaves) and `qbit`. The bot
  waits for a route's day on the Rest screen, a dawn at a time. `houses[*].hours` gives a
  building's opening hours (0 and 0: none). The bot waits at a shut door too, but the
  clock goes on while it waits: a quest from a town hall (10 to 14) that takes until the
  afternoon ends the next day. It cannot wait for a quest bit:
  - Bit 178 is "has been in Free Haven", set when `outc2` loads (event 212). Royal Lines
    in Castle Ironfist needs it.
  - Bit 179 is the same for Silver Cove (`outd1` event 223). The Adventure from Mist
    needs it.
  - To find what sets a bit, search `extracted/scripts/*.json` for
    `op: Set, var: 16, value: <bit>`.
- `_travel(map)` finds a dock or stable in the current map with a route to `map`.
  `_coach(map)` is the New Sorpigal coach.
- **BLOCKED:** the reason is a piece of the failure message, and it must name the first
  thing in the way, not the last missing map:
  - Where the viewer lacks a feature, stop the scenario with
    `bot.fail("the viewer lacks …")`.
  - When something earlier starts to block, every quest that comes after it gets a new
    reason. After #32, for example, #96 stopped at the coach to Free Haven before it
    reached the Oracle.
  - An UNBLOCKED quest fails the run on purpose: take it off the list.
- A scenario that fails inside a building used to leave the panel open, and every later
  quest then failed at its first step. The run now closes the panel and the Rest screen
  between quests. If you add another kind of screen, close it there too.

## What the bot can and cannot do

It can:
- open doors and use switches;
- use decorations: ships at their docks, the torch in the Temple of the Fist, the evil
  crystal;
- use teleport tiles (click faces that move the party within the map) and step on floor
  plates (touch faces that move doors);
- step off ledges, and fetch keys in order;
- walk over a narrow gap in a floor, where the mesh ends on both sides of it: the 16 units at each end of
  the bridge in Gharik's Forge (#110). It asks the party's own body (`carries()`): put down anywhere on
  the way over, or 15 cm to either side, it has to come to rest at once on something it can stand on. So
  the party cannot fall in, however slowly it walks. The bot looks for floor 1 m out from the mesh, so it
  finds the way over gaps up to about 0.4 m wide. A gap whose far side is 0.2 m higher or lower it leaves
  alone, though the party gets over a narrow one. `tests/stairs_test.gd` checks `carries()` on such gaps
  and wider ones, and #110 that the bot finds the way over the two at the bridge;
- use levers in an order that the scenario writes down, as the four doors of the Temple of Baa (#84) and the
  hall of levers in Gharik's Forge (#110);
- ride a lift (`ride(door, event, name)`): walk onto its floor, use its lever from there, and check that the
  party has come along to the other end (#110);
- use a thing only from where no creature stands before it: E would strike the creature and leave the thing
  alone. A Sorcerer can stand in the middle of the lift in Gharik's Forge;
- open a door that asks for a skill, when the selected member has it (`may_open(event)`). It
  counts that member alone, as the script does, and leaves the door alone otherwise: the
  script would hurt the party;
- go on from inside a building by the way its board shows beside its people (`go_on_from()`):
  the six houses over the Free Haven Sewer, and the High Council's door to the Oracle. The viewer puts
  the party down in one place whichever of the six it takes; 290 is the one the game has there (`TODO.md`);
- choose any other line of a keeper's board by its words (`choose_line()`), as the stable
  prices (#116), and stay at the board to travel on from it (`sail()`);
- wait for a coach's or ship's day: out of the building, R, Wait until Dawn until the
  route leaves, Exit Rest, and back in;
- wait for a building to open, the same way, by the hour where that is sooner than dawn
  (`wait_for()`). Where a hostile creature keeps the Rest screen from opening at the door,
  it walks into the open, away from it, first;
- kill a creature with plain blows (`slay(c)`: Q each time the selected member can act) and search
  its body (`search_body(c)`: E). `carrier(item)` finds the creature that carries an item;
  `_take_from_carrier(item, name, unidentified)` in the scenario does all of it. For a creature
  that leaves no body the scenario says so (`false` as the last argument): the item is then picked up
  from the ground, and the test fails if there is a body. All creatures are calm here, so none
  strikes back;
- pick up an item that lies on the ground (`pick_up(item)`: E);
- rest where it stands (`rest()`), and wait for days of the year, a dawn at a time with a
  rest in between, as for the Circus (`wait_for_season(first, last)`, #95). For that it
  walks into open country first (`_to_open_country()`): near anything built an encounter breaks one rest
  in ten in Blackshire, and each group that comes stays and keeps the Rest screen shut. Two
  months take about a minute;
- walk from one outdoor map into the next over the edge between them
  (`cross_edge(map, along)`). Pick the crossing from the game's map picture
  (`assets/<map>/minimap.png`, 32 game units to a pixel, the edge 22528 from the
  middle): where a road crosses the edge, the way to it is open.

Each of these ways is tried once, nearest first. That greedy search is not enough for:
- **#88 and #89, the stairs in `d07`.** The switch (event 21) brings out three steps.
  Each step's plate (events 22 to 42) brings out the next step and takes in the ones
  behind it. The bot would have to walk up as the steps come out.
- **#112, the teleport pads in `d11`.** Events 69 and 70 lie on the way to chest 9, and
  the bot walks over them. Its path should go round in-map teleport faces unless they are
  the goal.

**Outdoors, "cannot be reached" can be the bot's own limit.** #86 stopped on the high
resolution ground of Castle Ironfist, on the castle's height, though a player walks down
from it there, and the mesh had the way down without a gap.
- **The cause: the path search gave up.** `NavigationServer3D.map_get_path()` looks at 4096
  polygons, then answers with the way to the nearest place found by then, as if the mesh
  ended there. The high resolution ground has about 1.6 times as many polygons as the
  game's own, and its way down is longer: the game's west slope is 49 to 50 degrees where
  the party climbs 50, and the finer ground curves it, up to 58 in its middle. The bot took
  the answer for the end of the mesh and walked to the edge of the height nearest the goal.
  Now the search has no limit (`_path()` in `party_bot.gd`).
- **Why it did not find its way back: the box was too small.** From that edge it laid the
  squares elsewhere, which throws away those baked on the way up, and baked only a box 60 m
  larger than the party and the goal. The way down lies outside it. Now it bakes further
  round (120 m, 240 m) before it walks to where the mesh ends (`_look_further()`). The same
  happens without the first fault when a door or a script changes the map while the party is
  up there, since that bakes the mesh anew.

The high resolution ground does differ in one way there. A player walks down that west slope
on both grounds, but up it only on the game's own: of three places tried, two were climbed
on the game's ground and none on the high resolution one. The way up is on the east side,
on both. No quest needs the slope.

When it happens again, look at the ground and at the mesh apart: send the real player along the
way (`auto_walk`, in a script), and draw the polygons of the bot's squares from above, in
one colour for all that the party can get to.

## Viewer bugs the tests found

Treat a scenario that fails strangely as a possible viewer bug before you blame the bot:
- **Doors that start open.** The `.dlv` state of a door (0 closed, 1 opening, 2 open,
  3 closing) was ignored, and every door started closed. The stairs in `d07` and the lift
  in `d06` start open.
- **The house panel when a person leaves.** A topic with `MoveNPC` (Winston Schezar's
  last one) crashed the panel at `house.gd:319`.
- **Routes to maps that are not built.** The bot refuses them, as the keeper's board
  greys them out.
- **Slopes that held the party.** The party climbs ground of up to 50 degrees, but going
  straight up one of 48 or more it could stop dead, on the way to the Hermit's hut (#120).
  Its foot touched the slope and also the seam to the next triangle, at an angle a few
  degrees steeper than either, and Godot stops a body on the floor at such a contact as at a
  wall. `player.gd` (`_climb()`) looked only at the first contact and saw floor. Now a party
  that the ordinary move got nowhere steps over the seam as over a low ledge. Looking at all
  contacts for a steep one was not the way: a wall the party walks along up a ramp is one too,
  and it then ran at less than half its speed. `tests/stairs_test.gd` has such slopes and such
  walls.

- **Rooms that share space, still open.** In the Free Haven Sewer (#98) the bot found its way
  to the Prince from 16 of 18 places. One of the others lies behind a locked door. The other is
  the ladder of event 21: the ramp up from the low room there runs through the space of that
  room, whose ceiling cuts it (`TODO.md`). Look for this when a way that is plainly there ends
  in the middle of a floor.

## Finding out why a scenario stops

- The log names each step ("use the door of …", "travel to …", "wait 2 days", "wait 1
  hour") and ends with `FAILED: …`. "cannot be reached" lists the events the bot used, in
  order.
- A map's events are in `extracted/scripts/<map>.json` (`records`: event, op, values),
  with their hints in `g.level.info.events`.
- A short headless script helps. Load a map with `main.go(...)`, then print the party's
  position, the nearby faces with events, and their flags (`click`, `touch`). For a
  picture, take a screenshot from where the bot stood. Keep such scripts in the
  scratchpad, not in the repository.
