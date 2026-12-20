# The interactive FAQ

A walkthrough-style FAQ of the whole game in the manner of the plain-text FAQs of the
1990s: a 79-column document with a table of contents and search codes, one section per
area, and an index of people and one of quests. Each area's section has a live map:

- **Outdoors**, the game's own map picture of the area; **indoors**, the lines the game
  draws on its own map, with the floors colored by height (and buttons for one level at a
  time where floors lie above each other).
- **Marks** for every building and the people who live there, every scripted secret,
  trigger and trap, the chests, the ways in and out, and (switched off at first) the
  ordinary doors, the creatures, the spawn points and the items lying about.
- **Every trigger explained.** `tools/build_faq.py` follows each event script of a map
  through every branch and writes one line for each way through it: what it tests ("the
  first time", "while uses are left (8 each month)", "with the quest ...", "you answer
  ...") and what it does (opens doors, casts a spell at the party, summons creatures, +2
  Luck permanently, ...). The script itself is under each entry.
- Clicking a switch, teleporter, ambush or spell trap draws lines to the doors it moves,
  where it sends the party, where the creatures appear or where the spell comes from.

## Making it

    make faq          # after make init; writes docs/faq/data (about 2 seconds)

then open `docs/faq/index.html` in a browser. It needs no server. `index.html?map=d01`
shows one area alone, and `#d01-S8` opens an area's map at one of its entries.

## What is in the repository

Only the page: `index.html`, `faq.css` and `faq.js`. Everything it shows (names, texts,
map pictures, portraits, map lines) is decoded from your own copy of the game and written
to `docs/faq/data`, which git ignores, like `extracted/`.

## How the explanations are made

`tools/build_faq.py` reads `extracted/` and the maps in the game's `Games.lod`:

- **Where things are.** An event sits on the faces of a map (indoors), the faces of the
  buildings (outdoors) or on decorations; its marks are the centers of those, with near
  ones taken as one place. People are placed through the building whose door enters their
  house (`NPCdata.txt` names it), through scripts that move them (`MoveNPC`), and through
  map events where they join the party or speak.
- **What an event does.** Every way from where the event starts (a click or step, entering
  the map, a timer) to its end, keeping track of what each `Compare` assumed and what the
  script has written since, so impossible branches are dropped and later tests that the
  script itself decided are not told as conditions. Ways that end alike are merged where
  the merged condition stays true. An event with more than 16 ways through is told as a
  list of what it can do.
- **Bookkeeping** (a timer that only resets a variable, a map load that only puts the
  looks of switches back) is left out of the lists; the events it serves say what it
  means ("the first time each week").

What the game's code decides outside the scripts (which spells a trap's skill level
allows, what a damage type is) is not guessed at: the FAQ says what the script says.
