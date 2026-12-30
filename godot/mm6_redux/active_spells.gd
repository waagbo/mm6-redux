extends RefCounted
## The active spells on the party, on one member or on a creature, as MM6.exe keeps them: a
## place for each, with the time it ends, its power and its caster's mastery (docs/FORMATS.md,
## "Active spells" and "Creature states").  The party has one list (party.gd, `active`;
## 0x908e34), each member another (its record's `active`; member + 0x1268) and each creature a
## third (creatures.gd, `states`; creature + 0xc4).  What they are worth is member.gd's,
## combat.gd's and creatures.gd's to say; what casts them, spells.gd's.  Times are the clock's
## minutes.

## The places of the party's list.  (The game's place 9 is not known.)
enum OnParty {FIRE, COLD, ELECTRICITY, MAGIC, POISON, FEATHER_FALL, WATER_WALK, FLY, GUARDIAN_ANGEL, WIZARD_EYE = 10, TORCH_LIGHT}
## The places of a member's.
enum OnMember {BLESS, HEROISM, HASTE, SHIELD, STONE_SKIN, LUCK, INTELLECT, PERSONALITY, ACCURACY, SPEED, MIGHT, ENDURANCE}
## And the places of a creature's: the states a spell can leave it in.  (The game's place 0 is
## not known.)
enum OnCreature {CHARMED = 1, CURSED, SHRUNK, AFRAID, STONED, PARALYSED, SLOWED, FEEBLEMINDED}

var _spells := {}       # place -> {until, power, mastery}


func has(place: int) -> bool:
	return _spells.has(place)


## The places taken, in the order of their numbers.
func places() -> Array:
	var out := _spells.keys()
	out.sort()
	return out


## How strong the spell in `place` is; 0 without one.
func power(place: int) -> int:
	return _spells[place].power if has(place) else 0


## The mastery (Member.Mastery) of who cast the spell in `place`; -1 without one.
func mastery(place: int) -> int:
	return _spells[place].mastery if has(place) else -1


## Minutes the spell in `place` still lasts at `now`; 0 without one.
func left(place: int, now: float) -> float:
	return maxf(_spells[place].until - now, 0.0) if has(place) else 0.0


## A spell is cast into `place`, to last until `until` (0x44a970).  It takes the place of one
## that ends earlier or at the same time, also of a stronger one; one that ends later stays as
## it is.
func begin(place: int, until: float, how_strong: int, by_mastery: int) -> void:
	if not has(place) or until >= _spells[place].until:
		_spells[place] = {until = until, power = how_strong, mastery = by_mastery}


## The spells whose time is up at `now` end (0x44ab00).  Returns their places.
func run_out(now: float) -> Array:
	if _spells.is_empty():
		return []
	var ended := _spells.keys().filter(func(place: int) -> bool: return _spells[place].until < now)
	for place in ended:
		_spells.erase(place)
	return ended


## The spell in `place` ends before its time (0x44aa60), if there is one.
func end(place: int) -> void:
	_spells.erase(place)


func end_all() -> void:
	_spells.clear()
