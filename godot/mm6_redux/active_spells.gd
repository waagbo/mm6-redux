extends RefCounted
## The active spells on the party or on one member, as MM6.exe keeps them: a place for each,
## with the time it ends, its power and its caster's mastery (docs/FORMATS.md, "Active
## spells").  The party has one list (party.gd, `active`; 0x908e34) and each member another
## (its record's `active`; member + 0x1268).  What they are worth is member.gd's and
## combat.gd's to say; what casts them, spells.gd's.  Times are the clock's minutes.

## The places of the party's list.  (The game's place 9 is not known.)
enum Over {FIRE, COLD, ELECTRICITY, MAGIC, POISON, FEATHER_FALL, WATER_WALK, FLY, GUARDIAN_ANGEL, WIZARD_EYE = 10, TORCH_LIGHT}
## The places of a member's.
enum On {BLESS, HEROISM, HASTE, SHIELD, STONE_SKIN, LUCK, INTELLECT, PERSONALITY, ACCURACY, SPEED, MIGHT, ENDURANCE}

var _on := {}       # place -> {until, power, mastery}


func has(place: int) -> bool:
	return _on.has(place)


## The places taken, in the order of their numbers.
func places() -> Array:
	var out := _on.keys()
	out.sort()
	return out


## How strong the spell in `place` is; 0 without one.
func power(place: int) -> int:
	return _on[place].power if has(place) else 0


## The mastery (Member.Mastery) of who cast the spell in `place`; -1 without one.
func mastery(place: int) -> int:
	return _on[place].mastery if has(place) else -1


## Minutes the spell in `place` still lasts at `now`; 0 without one.
func left(place: int, now: float) -> float:
	return maxf(_on[place].until - now, 0.0) if has(place) else 0.0


## A spell is cast into `place`, to last until `until` (0x44a970).  It takes the place of one
## that ends earlier or at the same time, also of a stronger one; one that ends later stays as
## it is.
func begin(place: int, until: float, how_strong: int, by_mastery: int) -> void:
	if not has(place) or until >= _on[place].until:
		_on[place] = {until = until, power = how_strong, mastery = by_mastery}


## The spells whose time is up at `now` end (0x44ab00).  Returns their places.
func run_out(now: float) -> Array:
	var over := _on.keys().filter(func(place: int) -> bool: return _on[place].until < now)
	for place in over:
		_on.erase(place)
	return over


func end_all() -> void:
	_on.clear()
