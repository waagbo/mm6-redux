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

**Wait**:
Time passing on the rest screen without healing: until dawn, an hour or five minutes.
_Avoid_: rest (for a wait), skip

**Recovery**:
The time a member must let pass after acting before it can act again.
_Avoid_: rest (for a member's recovery), cooldown

**Hunger**:
Time passing for a party without the food it needs, which makes its members Weak.
_Avoid_: starvation

### Members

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

### Maps over time

**Opening hours**:
The hours of the day in which a building lets the party in.
_Avoid_: shop hours, business hours

**Timer**:
A map's script that runs at a time of the day, week or year, or every so often.
_Avoid_: scheduled event, cron

**Refill**:
A map's creatures, and whatever else the game restores with them, coming back once the
map's Refill Days have passed since the party's last visit.
_Avoid_: respawn, reset
