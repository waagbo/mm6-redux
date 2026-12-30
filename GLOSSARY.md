# mm6-redux

A walk-through of Might and Magic VI in Godot, built from the files of the user's own copy
of the game and behaving as the game's executable does.

## Language

### Time

**Clock**:
The game's time: game minutes since midnight before day 0, a Monday, 1 January 1165.
_Avoid_: game time, timer

**Calendar**:
The game's page of the book, opened by the frame's Calendar spine or T, that shows the
time and the part of the day, the date with its weekday, the phase of the moon and the
name of the map.
_Avoid_: date screen, clock page, time book

**Day counter**:
One of the six counts by which a script knows how long ago it set it, such as how long a quest
took. It counts the midnights since then, not the hours; one that is not set counts from day 0.
_Avoid_: timer (that runs by itself), deadline

**Night's share**:
How far night has come, from 0 by day to 1 in full night: it grows from 20:00 to 21:00 and
goes from 5:00 to 6:00.
_Avoid_: darkness, night factor, dusk level

**Held daylight**:
The light of 13:00 that the viewer's Shift+L keeps on the world while the clock goes on.
_Avoid_: day mode, no-night

**A map's sky**:
The one of the game's sixteen pictures of clouds that an outdoor map has from the party's
coming until it comes back on another day of the month. At night it is the same one, darker.
_Avoid_: weather, night sky (for the game's)

### Resting

**Rest screen**:
The game's screen, opened by the frame's tent (its Rest button, the picture BUTTCAMP) or
R, from which the party rests or waits.
_Avoid_: rest menu, camp screen, campfire (for the tent)

**Rest**:
Eight hours in which the party eats food and is healed: the game's "Rest & Heal 8 Hours".
The healing comes at once, at the start; the eight hours then pass. A trip by coach, ship
or on foot heals the party in the same way, but it is not a rest.
_Avoid_: sleep, camp, heal

**Encounter**:
A group of one of the map's kinds of creature that breaks a rest as it starts: it comes in
near the party, and one member wakes to it.
_Avoid_: ambush, random attack

**Wait**:
Time passing on the rest screen without healing: until dawn, an hour or five minutes.
_Avoid_: rest (for a wait), skip

**Recovery**:
The time a member must let pass after acting before it can act again.
_Avoid_: rest (for a member's recovery), cooldown

**Hunger**:
The days without a rest, counted since the party last rested or travelled, and what they do
to it, whether or not it has food. The game counts one as the clock passes 3:00. The second
makes the members Weak and eats a food a day, or takes hit points when there is none; from
the fourth, members may go Insane or die. Walking on without enough food makes them Weak too.
_Avoid_: starvation, tiredness

### Members

**Member record**:
What the game keeps of one member: class, stats, level, skills with their mastery, the
spells it knows, resistances, conditions and the items it wears. Hit points, armour
class and the rest are worked out from it.
_Avoid_: character record, character sheet, stats (for the whole record)

**Bonus**:
What is added to one of a member's numbers for a time, kept beside the base: a fountain's
+10 Might. The next rest or trip ends it, all but the age's. The game also calls what a
stat's value gives in a fight its bonus: say "Might bonus" for that.
_Avoid_: buff, boost, temporary stat

**Condition**:
A state of one member that the game keeps with the time it began: Weak, Asleep,
Unconscious, Dead and the game's others. The worst one shows on the member's face.
_Avoid_: status, state, down (for unconscious or dead)

### Creatures

**Creature kind**:
One sprite set of the game and its three tiers (Goblin, Goblin Shaman, Goblin King), shown
by one model with three skins. The male and the female Cannibal are two kinds with the
same names.
_Avoid_: monster type, species

**HD model**:
The 3D model of a creature that Meshy builds from the 4K sheet, the sprite's four views
redrawn. A creature kind counts as HD when that sheet is kept in the repository.
_Avoid_: high-res model, new model

**Old model**:
A creature model built from the sprite's own low-resolution views, before the 4K sheets.
_Avoid_: low-res model, legacy model

**Hand-built rig**:
A creature's skeleton and clips built by a script from numbers read off the model and the
sprite's frames, not made by Meshy's rigging service.
_Avoid_: hand rig, manual rig

**Hover**:
How high above the ground a flyer is drawn, as a share of its figure's height: its
sprites leave that much empty below the figure. Its ground is that far below its feet.
_Avoid_: lift, altitude, flying height

**Creature state**:
What a spell leaves a creature in until a time on the clock: Charmed, Cursed, Shrunk, Afraid,
Stone, Paralysed, Slow or Feebleminded. It can be in several at once. A member has conditions, not
states.
_Avoid_: condition (for a creature), debuff, effect, status

**Held**:
Stone or paralysed: said of a creature that does nothing, and whose time stands still, until the
state ends.
_Avoid_: frozen, stunned, stuck

**Raised**:
Said of a creature that was dead and got up again by Reanimate: whole, and as hostile or peaceful
as its kind.
_Avoid_: resurrected, revived (for a creature), undead, ally

### Magic

**Spellbook**:
The game's book of a member's spells, opened by the frame's Cast Spell button or C, with
a page for each school the member has, showing the spells it knows.
_Avoid_: spell list, magic book, grimoire

**School**:
One of the nine kinds of magic, each a skill: Fire, Air, Water, Earth, Spirit, Mind,
Body, Light and Dark. A school has eleven spells; a member casts only those of the
schools it has.
_Avoid_: element, magic type, discipline

**Mastery**:
How well a member has a skill, besides its level: Normal, Expert or Master. A spell's
spell points, recovery and power depend on its school's mastery.
_Avoid_: rank, tier, expertise level

**Spell points**:
What a member spends to cast a spell; they come back with a rest.
_Avoid_: mana, SP (in prose), magic points

**Quick spell**:
The one spell a member has set to cast without opening the Spellbook.
_Avoid_: ready spell, hotkey spell, favourite

**Active spell**:
A spell that lasts: it changes a member's or the whole party's numbers until the time on
the clock when it ends.
_Avoid_: buff, effect, enchantment (for a spell)

**Overlay**:
A small picture or animation of the game's that lies over the screen for a spell: the stars
of a cast on the faces it is for, or the icon of an active spell. (The code's `overlay.gd`
draws them, and the frame under them.)
_Avoid_: badge, status icon, sparkle

**Daily spell**:
A spell a member can cast only a few times a day, by its mastery, such as Armageddon. The
count begins anew when the clock passes 3:00 and after a trip.
_Avoid_: spell of the day, daily limit, charge

**Take hold**:
What a spell that changes a creature does or fails to do to it, by a roll against the creature's level
and its resistance to Magic. The caster's skill does not count.
_Avoid_: stick, succeed, land, hit (for such a spell)

**Shard**:
One of the seven missiles that Ice Blast's breaks into where it stops.
_Avoid_: splinter, fragment

**Look**:
How a missile or an explosion is shown: with the game's own picture, or in high resolution,
where it is an effect (fire, ice, lightning, smoke, poison, stars) or a redrawn picture (what has a
shape). Its size, its speed and how long it lasts are the same in every look. The stars of
a cast have both looks too; the icons of the active spells have only the game's.
_Avoid_: skin, style, graphics

**Book of Learning**:
An item that teaches a member one spell of a school it has.
_Avoid_: spellbook (for the item), tome

**Spell Scroll**:
An item that casts one spell once, by anyone, and is used up.
_Avoid_: scroll (alone), one-shot

### Maps over time

**Opening hours**:
The hours of the day in which a building lets the party in. A building with none, such as a
house, always does. Inside, the clock stands, so nobody is shown out at closing time.
_Avoid_: shop hours, business hours

**Timer**:
A line of a map's script that runs what follows it by the clock: every so often, each day at
an hour, or each week, month or year from the party's coming.
_Avoid_: scheduled event, cron

**Refill timer**:
A timer that also runs as the party comes to a map for the first time, after a day or more
away, or as the map refills: the wells that fill again.
_Avoid_: refill (for a well), respawn timer

**Refill**:
A map's creatures, and whatever else the game restores with them, coming back once the
map's Refill Days have passed since its last refill. The party's first visit counts as one; a
visit in between does not put the next one off.
_Avoid_: respawn, reset

### Quests

**Council quest**:
One of the eight quests that win the party the way to the Oracle: one for each of the six
lords with a seat on the High Council, and the two that expose the traitor among its members.
_Avoid_: main quest, lord's quest (the lords give promotion quests too)

**With the party**:
Said of a person whom a script has made join, such as a rescued prisoner, until a script takes them
away again. Any number of people can be along at once, and each stays whoever else joins or leaves.
_Avoid_: hired (the game's word for it, also for those one pays), follower, companion, member (one of
the four)

**Carried item**:
The one item that a creature placed on a map has with it, the same in every game. The party
gets it by searching the creature's body, or picks it up where the creature died if its kind
leaves no body.
_Avoid_: loot, drop, treasure (what a body gives by chance)

**Thing on the ground**:
An item that lies in the world and can be picked up. A map has its own, and a carried item becomes one
when a creature that leaves no body dies.
_Avoid_: loose object (the game's word, also for missiles and explosions), drop, pickup
