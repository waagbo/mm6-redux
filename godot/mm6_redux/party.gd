extends RefCounted
## The four members of the party in play, as MM6.exe keeps them: each one's member
## record and the numbers worked out from it (member.gd), their hit points and spell
## points, their conditions, which one is selected (the gold frame round a face, 0x4353f0),
## which are ready to act (their recovery has run out), and the danger the gem beside each
## ready face shows (0x401290, drawn at 0x486c06).  See docs/FORMATS.md, "The party in
## play", "The member record", "Fighting" and "Conditions".

const Member := preload("res://member.gd")
const ActiveSpells := preload("res://active_spells.gd")

const TICK := 1.0 / 128.0       # the game's clock, in seconds
const REAL_TIME := 128.0 / 60.0 # ticks per point of a delay in real time (the double 2.1333 at 0x4b9318)
const RED := 307.2          # game units: a hostile creature this near (to its rim) lights the red gem
const YELLOW := 5120.0      # and this near, the yellow one
const LOOK := 10240.0       # creatures further off are not looked at
const GREEN := 0
const NEAR := 1
const CLOSE := 2
const LEARNED_SKILL := 15   # Shift+K, the viewer's own: the skill it gives in each school and in Perception,
const LEARNED_SP := 2000    # the spell points it adds: ten times the dearest spell's cost,
const LEARNED_STATS := 50   # and what it adds to each of the seven statistics
const START_YEAR := 1165    # the clock's year at day 0
# The game's conditions of a member, by their number: each is kept with the clock's time
# when it began, 0 while the member does not have it (member + 0x1380 + 8 x n).  0x4458b7
# names them in this order from global.txt.  Weak, Asleep, Unconscious and Dead have their
# effects.  Of the others Afraid, Drunk, Insane, poison and disease change the member's
# statistics (member.gd) and nothing else, and the rest change nothing; the game's tests of
# them are in comments and in docs/FORMATS.md, "Conditions".
enum { CURSED, WEAK, ASLEEP, AFRAID, DRUNK, INSANE, POISONED_LIGHT, DISEASED_LIGHT,
	POISONED_MEDIUM, DISEASED_MEDIUM, POISONED_SEVERE, DISEASED_SEVERE, PARALYZED,
	UNCONSCIOUS, DEAD, STONED, ERADICATED }
const CONDITIONS := 17
const WORDS := ["cursed", "weak", "asleep", "afraid", "drunk", "insane", "poisoned", "diseased",
	"poisoned", "diseased", "poisoned", "diseased", "paralyzed", "unconscious", "dead", "stoned",
	"eradicated"]           # for logs and checks
const GOOD := Member.GOOD   # what worst() gives for a member without any (the game's "Good", 17)
# The worst first, as 0x484980 looks for the condition a face shows (the table at 0x4c276c).
const WORST_FIRST := [ERADICATED, STONED, DEAD, UNCONSCIOUS, ASLEEP, PARALYZED, DISEASED_SEVERE,
	POISONED_SEVERE, DISEASED_MEDIUM, POISONED_MEDIUM, DISEASED_LIGHT, POISONED_LIGHT, INSANE,
	DRUNK, AFRAID, WEAK, CURSED]
const ENDED_BY_REST := [UNCONSCIOUS, DRUNK, ASLEEP, AFRAID, WEAK]          # 0x484d40
# The letters of a creature's Pref column: the class it goes for first (0x4219b0), looked
# for in the order of their bits.  M and F (male, female) find Knights and Cavaliers: the
# game compares the wrong byte for them (0x421a69).  The starting party has neither.
const PREFER_ORDER := ["K", "P", "A", "D", "C", "S", "M", "F"]
const PREFERS := {K = "Knight", P = "Paladin", A = "Archer", D = "Druid", C = "Cleric", S = "Sorcerer",
	M = "Knight", F = "Cavalier"}

## {name, cls, portrait, faces (picture by expression), and the record: cls_number, stats, bonus,
## level, born, skills, spells, resistances, worn (the build's party); worst, age, full_hp,
## full_sp, ac, endurance, melee, ranged, stun, struck (worked out, refresh()); quick (its quick
## spell's number, 0 for none; member + 0x152f), armageddons (how many it has cast since the
## day last counted, the byte at member + 0x1619), hp, sp,
## recovery (seconds, 0 = ready), conditions (the clock's time each began, by number, 0 =
## not held), bits (what scripts note of it), active (the active spells on it),
## party_active (the party's)}
var members: Array = []
var active := ActiveSpells.new()    # the active spells on the whole party (0x908e34)
## The tables the numbers are worked out from (world.json "party_rules"), set before setup().
var rules: Dictionary = {}
var year := START_YEAR      # the clock's year, which the members' ages are counted to
var _birth_roll := RandomNumberGenerator.new()  # its own, to leave the seeded global one alone
var selected := 0           # 1-4, or 0 while nobody is ready
var danger := GREEN         # what the gems show: GREEN, NEAR (yellow) or CLOSE (red)
var days_without_rest := 0  # the days counted since the party last rested or travelled (the byte 0x908d6c)
var rng := RandomNumberGenerator.new()      # the dice of day_passes(); a check may seed them
var _acted := [false, false, false, false]  # who has had a turn this round (0x970cfc)
var learned := -1           # the mastery Shift+K has given the members; -1: their records are their own


func setup(party: Array) -> void:
	members.clear()
	active.end_all()
	learned = -1
	days_without_rest = 0
	rng.randomize()
	_birth_roll.randomize()
	for p in party:
		var m: Dictionary = p.duplicate(true)
		m.born = int(p.born) - _birth_roll.randi() % Member.BORN_ROLL     # the game rolls it (0x483e4d)
		m.recovery = 0.0
		m.conditions = _no_conditions()
		m.bits = {}        # the PlayerBits scripts have set for it (member + 0x1530)
		m.exp = 0          # experience gained in play (the game starts each member at 251-350)
		m.quick = 0
		m.armageddons = 0
		m.active = ActiveSpells.new()
		m.party_active = active
		members.append(m)
		refresh(members.size())
		m.hp = int(m.full_hp)
		m.sp = int(m.full_sp)
	_acted = [false, false, false, false]
	selected = 1 if not members.is_empty() else 0      # New Game selects the first (0x485fae)


## Work member `n`'s numbers out again from its record (member.gd): each time something
## they depend on changes, here its condition and its age.
func refresh(n: int) -> void:
	Member.work_out(members[n - 1], rules, worst(n), year)


## The active spells whose time is up at the clock's time `now` end, once a frame
## (0x488973-0x488a1f).  A member whose Haste runs out is Weak from now, also one who was Weak
## already (0x4889c4).
func run_out(now: float) -> void:
	for n in range(1, members.size() + 1):
		var ended: Array = members[n - 1].active.run_out(now)
		if ended.has(ActiveSpells.OnMember.HASTE):
			set_since(n, WEAK, now)
		elif not ended.is_empty():
			refresh(n)
	active.run_out(now)


## Every active spell ends, the party's and the members', and nobody is Weak for it: a rest
## and a trip (0x484d40), and the party's fall (0x453e11, 0x453e52).
func end_spells() -> void:
	active.end_all()
	for n in range(1, members.size() + 1):
		members[n - 1].active.end_all()
		refresh(n)


## The clock's year is `y`: the members' ages count to it.
func age_to(y: int) -> void:
	if y == year:
		return
	year = y
	for n in range(1, members.size() + 1):
		refresh(n)


## Shift+K, the viewer's own, for trying spells and getting past what asks for Perception, which
## nothing in the viewer raises: the members learn Perception and every spell of the schools
## their classes can learn, at LEARNED_SKILL and Normal, the next time at Expert, then at
## Master, with LEARNED_SP more spell points and LEARNED_STATS more of every statistic.  The
## fourth time each has what it had before again.
func learn_next() -> void:
	if learned < Member.Mastery.MASTER:
		learn(learned + 1)
	else:
		forget()


## Every member knows every spell of its class's schools, each school at `skill` with `mastery`, and
## Perception at the same, and has all its spell points, until forget().  `stats` is added to each of its statistics,
## apart from its bonuses, which scripts ask for and a rest ends; what that adds to its full
## hit points it has too.
func learn(mastery: int, skill := LEARNED_SKILL, stats := LEARNED_STATS) -> void:
	for n in range(1, members.size() + 1):
		var m: Dictionary = members[n - 1]
		if learned < 0:
			m.own = {skills = m.skills.duplicate(true), spells = m.spells, quick = m.quick, sp = m.sp}
			m.bonus.sp += LEARNED_SP
		Member.learn(m, rules, skill, mastery)
		_raise(n, stats)
		m.sp = int(m.full_sp)
	learned = mastery


## Each member has the spells, quick spell, statistics and spell points it had before learn()
## again, and the skills that learn() gave it as they were; any other skill stays as it is now.
func forget() -> void:
	if learned < 0:
		return
	for n in range(1, members.size() + 1):
		var m: Dictionary = members[n - 1]
		for k in Member.taught(m, rules):
			m.skills[k] = m.own.skills[k]
		m.spells = m.own.spells
		m.quick = m.own.quick
		m.sp = m.own.sp
		m.erase("own")
		m.bonus.sp -= LEARNED_SP
		_raise(n, 0)
	learned = -1


## Member `n` has `stats` more of every statistic than its own.  Its hit points go up and down
## with its full ones, but that neither fells it nor brings it round.
func _raise(n: int, stats: int) -> void:
	var m: Dictionary = members[n - 1]
	var full := int(m.full_hp)
	m.raised = stats
	refresh(n)
	if int(m.hp) > 0:
		m.hp = clampi(int(m.hp) + int(m.full_hp) - full, 1, maxi(int(m.hp), int(m.full_hp)))


## Member `n`'s record for the party's list (Shift+Tab), in lines.
func describe(n: int) -> Array:
	return Member.describe(members[n - 1], rules)


## The time member `n` came into condition `c` (the clock's minutes), 0 if it is not in it.
func since(n: int, c: int) -> float:
	return float(members[n - 1].conditions[c])


## Member `n` is in condition `c`.
func has(n: int, c: int) -> bool:
	return since(n, c) != 0.0


## Condition `c` begins for member `n` at the clock's time `now`, unless the member has it
## already: the game sets a condition only while its time is 0 (0x47ff5e, 0x4887ad).
func begin(n: int, c: int, now: float) -> void:
	if not has(n, c):
		set_since(n, c, now)


## Condition `c` of member `n` begins at `now` whether or not it had it: a script's Set and
## Add write the clock over its time (0x440fc4, 0x441dc3).  The member's numbers follow its
## worst condition (member.gd, stat()).
func set_since(n: int, c: int, now: float) -> void:
	members[n - 1].conditions[c] = now
	refresh(n)


## Member `n` no longer has condition `c` (a script's Subtract, 0x442965).
func end(n: int, c: int) -> void:
	set_since(n, c, 0.0)


## Every condition of member `n` is gone (a script's Set or Add of MainCondition, 0x441025:
## the 0x24 dwords from member + 0x1380).
func cure(n: int) -> void:
	members[n - 1].conditions = _no_conditions()
	refresh(n)


## Whether a script's Compare of variable `v` with `value` is true for member `n` (the switch
## at 0x43fe68).
func passes(n: int, v: String, value: int) -> bool:
	var m: Dictionary = members[n - 1]
	match v:
		"HasFullHP":        # full or more, whatever the value (0x44009b)
			return int(m.hp) >= int(m.full_hp)
		"HasFullSP":        # (0x4400c5)
			return int(m.sp) >= int(m.full_sp)
		"PlayerBit":        # (0x44016e)
			return m.bits.has(value)
	return Member.read(m, rules, v) >= value


## Whether a script's CheckSkill of skill `k` at `mastery` and `level` is true for member `n`.
func skilled(n: int, k: int, mastery: int, level: int) -> bool:
	return Member.skilled(members[n - 1], k, mastery, level)


## A script's Set (`how` 0), Add (1) or Subtract (-1) of variable `v` with `value` on member
## `n`, at the clock's time `now` (the switches at 0x440834, 0x441303 and 0x44212f).
func change(n: int, v: String, how: int, value: int, now: float) -> void:
	var m: Dictionary = members[n - 1]
	match v:
		"HP":           # up to the full ones (0x441508); Subtract is a blow of no kind, which no resistance lowers (0x442518)
			if how < 0:
				hurt(n, value, now)
			else:
				m.hp = value if how == 0 else mini(int(m.hp) + value, int(m.full_hp))
		"SP":           # up to the full ones (0x441564), down to 0 (0x442525)
			m.sp = value if how == 0 else mini(int(m.sp) + value, int(m.full_sp)) if how > 0 else maxi(int(m.sp) - value, 0)
		"HasFullHP":    # filled by Set and Add, whatever the value (0x440aff, 0x44153f); Subtract does nothing
			if how >= 0:
				m.hp = int(m.full_hp)
		"HasFullSP":    # the same (0x440b25, 0x4415a4)
			if how >= 0:
				m.sp = int(m.full_sp)
		"AC":           # worked out (0x482700): nothing sets it
			pass
		"PlayerBit":    # noted by Set and Add (0x440cdb, 0x4417e7), forgotten by Subtract (0x442656)
			if how < 0:
				m.bits.erase(value)
			else:
				m.bits[value] = true
		_:
			Member.write(m, rules, v, how, value)
			refresh(n)


## Member `n`'s worst condition, the one its face shows (0x484980, in the order of the
## table at 0x4c276c); GOOD if it has none.
func worst(n: int) -> int:
	for c in WORST_FIRST:
		if has(n, c):
			return c
	return GOOD


## Member `n` (1-4) can act at all: not Asleep, Unconscious or Dead.  (0x4876e0 also stops
## one who is Paralyzed, Stoned or Eradicated.)
func able(n: int) -> bool:
	return n >= 1 and n <= members.size() and not has(n, ASLEEP) and not has(n, UNCONSCIOUS) and not has(n, DEAD)


## Member `n` can act now: able, and its recovery has run out.
func is_ready(n: int) -> bool:
	return able(n) and float(members[n - 1].recovery) <= 0.0


## Choose member `n` (the keys 1-4, a click on a face): only one that is ready.  The game's
## choice (0x42021e) tests only the recovery, and a member who cannot act (asleep,
## unconscious, dead) loses the selection at the next frame (0x488b42, tick()); the viewer
## refuses that member at once.  True if `n` is now the selected one.
func choose(n: int) -> bool:
	if is_ready(n):
		selected = n
	return selected == n


## Tab: the next ready member after the selected one, round the party (0x487940); the
## selection stays if nobody else is ready.
func cycle() -> void:
	for k in range(1, members.size() + 1):
		var n := (selected - 1 + k) % members.size() + 1 if selected > 0 else k
		if is_ready(n):
			selected = n
			return


## Time passes in the world (0x4880a0, each frame but on the Rest screen): recovery runs
## down (0x482bb0); when nobody can act, the first member who is Asleep wakes, the dead
## too (0x488ad9), one a frame; and when nobody is selected, or the selected one cannot
## act, the next ready member is (0x488b42).
func tick(delta: float) -> void:
	for m in members:
		m.recovery = maxf(float(m.recovery) - delta, 0.0)
	if all_down():
		for n in range(1, members.size() + 1):
			if has(n, ASLEEP):
				end(n, ASLEEP)
				break
	if selected == 0 or not able(selected):
		selected = next_up()


## Member `n` has acted: its recovery is `delay` (the game's points of delay), which must
## pass before it can act again; the frame moves on to whoever is next
## (SetRecoveryDelayRaw 0x482c80).
func recover(n: int, delay: float) -> void:
	members[n - 1].recovery = delay * REAL_TIME * TICK
	if n == selected:
		selected = next_up()


## Who is selected next (0x487780): the first ready member who has not had a turn this
## round; when all have, a new round starts.  Nobody new: of the ready ones the one with the
## highest Speed bonus, not Speed itself, the first of those who tie (0x487895).  Nobody
## ready: 0.
func next_up() -> int:
	for k in members.size():
		if not able(k + 1):
			_acted[k] = true
	var pick := 0
	for k in members.size():
		if not _acted[k] and is_ready(k + 1):
			_acted[k] = true
			pick = k + 1
			break
	if not _acted.slice(0, members.size()).has(false):
		_acted = [false, false, false, false]
	if pick == 0:
		for k in members.size():
			if is_ready(k + 1) and (pick == 0 or _speed_bonus(k + 1) > _speed_bonus(pick)):
				pick = k + 1
	return pick


func _speed_bonus(n: int) -> int:
	return int(members[n - 1].bonus.stats[Member.SPEED])


## Damage to member `n`, a blow at the clock's time `now` (DoDamage 0x47fee0).  It wakes
## the member (Asleep ends).  Hit points below 1 make it Unconscious; below 1 with its
## Endurance added, Dead, and an Unconscious it had stays.  A condition it has already
## keeps the time it began.  Hit points are not stopped at 0.
func hurt(n: int, damage: int, now: float) -> void:
	var m: Dictionary = members[n - 1]
	if has(n, DEAD):
		return
	end(n, ASLEEP)
	m.hp = int(m.hp) - damage
	if int(m.hp) < 1:
		# Dead also once the hit points are down to minus their full number (0x488793).
		var gone := int(m.hp) + int(m.endurance) < 1 or int(m.hp) <= -int(m.full_hp)
		begin(n, DEAD if gone else UNCONSCIOUS, now)
		m.recovery = 0.0
		if selected == n:
			selected = next_up()


## Member `n` gets `points` hit points back, up to its full ones, and an Unconscious one with
## more than 0 then comes round (0x47fb60).  Nothing heals the Dead and the Eradicated.
func heal(n: int, points: int) -> void:
	if has(n, DEAD) or has(n, ERADICATED):
		return
	var m: Dictionary = members[n - 1]
	m.hp = mini(int(m.hp) + points, int(m.full_hp))
	if int(m.hp) > 0:
		end(n, UNCONSCIOUS)


## A blow in melee stuns the member it hits for a moment (0x431be0).
func stun(n: int) -> void:
	var m: Dictionary = members[n - 1]
	m.recovery = maxf(float(m.recovery), float(m.stun) * REAL_TIME * TICK)


## Which member a creature hits (0x4219b0): one that can be hit, not Unconscious or Dead
## (the game also passes over the Paralyzed, Stoned and Eradicated, but not a sleeper), of
## the class its Pref column names first, else any.  0: nobody.
func target(prefers: String, rng: RandomNumberGenerator) -> int:
	var open: Array = []
	for k in members.size():
		if not has(k + 1, UNCONSCIOUS) and not has(k + 1, DEAD):
			open.append(k + 1)
	if open.is_empty():
		return 0
	var wanted := Array(prefers.to_upper().replace(" ", "").split(",", false))
	for letter in PREFER_ORDER:     # in the order of the bits, not as the column lists them
		if not wanted.has(letter):
			continue
		var cls: String = PREFERS.get(letter, "")
		var those := open.filter(func(n: int) -> bool: return members[n - 1].cls == cls)
		if not those.is_empty():
			return those[rng.randi() % those.size()]
	return open[rng.randi() % open.size()]


## A kill's experience (0x421520): shared equally among the members who are not
## Unconscious or Dead (the game also leaves out the Stoned and Eradicated).
func gain(exp: int) -> void:
	var sharing: Array = []
	for n in range(1, members.size() + 1):
		if not has(n, UNCONSCIOUS) and not has(n, DEAD):
			sharing.append(members[n - 1])
	if sharing.is_empty():
		return
	for m in sharing:
		m.exp = int(m.exp) + exp / sharing.size()


## After every member was Unconscious or Dead (0x453e3d): every condition and every active
## spell gone, spell points as they were, the first member selected, no days without a rest
## (0x453d8d).  Each has 1 hit point; if a Guardian Angel was with the party, cast by an
## Expert, half of its full ones, by a Master all of them (0x453e65).
func revive() -> void:
	days_without_rest = 0
	var angel := active.mastery(ActiveSpells.OnParty.GUARDIAN_ANGEL)
	end_spells()
	for n in range(1, members.size() + 1):
		var m: Dictionary = members[n - 1]
		cure(n)
		m.hp = 1
		if angel == Member.Mastery.EXPERT:
			m.hp = int(m.full_hp) / 2
		elif angel == Member.Mastery.MASTER:
			m.hp = int(m.full_hp)
		m.recovery = 0.0
	_acted = [false, false, false, false]
	selected = 1 if not members.is_empty() else 0


## Member n is Dead, Stoned or Eradicated: no rest heals it (0x484d40), and the days without
## one do it no more harm (0x48830c).
func beyond_rest(n: int) -> bool:
	return has(n, DEAD) or has(n, STONED) or has(n, ERADICATED)


## What for a time raised member `n`'s numbers ends: every bonus of its record but the age's
## (0x484520).  The spell points Shift+K adds stay while it is on.
func end_bonuses(n: int) -> void:
	var bonus: Dictionary = members[n - 1].bonus
	for k in bonus:
		if bonus[k] is Array:
			bonus[k].fill(0)
		elif k != "age":
			bonus[k] = LEARNED_SP if k == "sp" and learned >= 0 else 0
	refresh(n)


## Rest and heal (0x484d40, a rest at its start, and every trip through 0x496180): every
## active spell and every member's bonuses end, and each who is not Dead, Stoned or Eradicated
## loses Unconscious, Drunk, Asleep, Afraid and Weak, and has its full hit points and spell points.  (The game
## then keeps back part of the points of a member who is poisoned, diseased or insane; here it
## gets them all.)  The days without a rest are counted from here again (0x485113).
func rest_and_heal() -> void:
	days_without_rest = 0
	end_spells()
	for n in range(1, members.size() + 1):
		end_bonuses(n)
		if beyond_rest(n):
			continue
		var m: Dictionary = members[n - 1]
		for c in ENDED_BY_REST:
			end(n, c)
		m.hp = int(m.full_hp)
		m.sp = int(m.full_sp)


## A day counts, at the clock's time `now` (0x48824d; main.gd _count_day says when), and the
## daily spells begin anew.  The first since the party rested or travelled changes nothing
## else.  From the second on everyone becomes Weak, the dead too, and the party eats one of
## its `food`; without any, every member's hit points become hp / (days + 1) + 1 (0x4882d3).
## From the fourth on every member's bonuses end (0x488317), and each living one may die, 5
## times in 100 for each day, without hit points or spell points, or else go Insane, 10 times
## in 100 for each (0x48830c).  Returns the food left.
func day_passes(now: float, food: int) -> int:
	_new_day()
	days_without_rest += 1
	if days_without_rest < 2:
		return food
	for n in range(1, members.size() + 1):
		begin(n, WEAK, now)
	if food <= 0:
		for m in members:
			m.hp = int(m.hp) / (days_without_rest + 1) + 1
	if days_without_rest > 3:
		for n in range(1, members.size() + 1):
			end_bonuses(n)
			if beyond_rest(n):
				continue
			if rng.randi() % 100 < 5 * days_without_rest:
				begin(n, DEAD, now)
				members[n - 1].hp = 0
				members[n - 1].sp = 0
			elif rng.randi() % 100 < 10 * days_without_rest:
				begin(n, INSANE, now)
	return maxi(food - 1, 0)


## The party has walked on without the food for it (0x42c180-0x42c1b5): every member, the
## dead too, is Weak from `now`, whether or not it was, and a day without a rest counts.
func go_short(now: float) -> void:
	for n in range(1, members.size() + 1):
		set_since(n, WEAK, now)
	days_without_rest += 1


## Every member falls Asleep at the clock's time `now`, the dead too, whether or not it was
## asleep: as a rest starts (0x42c6b6) and again after its heal (0x42c87b).
func fall_asleep(now: float) -> void:
	for n in range(1, members.size() + 1):
		set_since(n, ASLEEP, now)


## Every member wakes (Asleep ends): a rest or a wait on the Rest screen is over (0x41d3d1),
## or Exit or Esc ends one (0x42bb97).
func wake() -> void:
	for n in range(1, members.size() + 1):
		end(n, ASLEEP)


## A trip by coach, ship or on foot ends every member's recovery and begins its daily spells
## anew (0x496180 sets the word at member + 0x137c and the dword at + 0x1618 to 0).
func after_trip() -> void:
	for m in members:
		m.recovery = 0.0
	_new_day()


## The daily spells may be cast again (the dword at member +
## 0x1618: 0x4883d8 as a day counts, 0x4962d6 after a trip).
func _new_day() -> void:
	for m in members:
		m.armageddons = 0


## The nearest hostile creature of `herd` that keeps the Rest screen from opening for the
## party at `at` (metres) (0x42a680): one that is alive and not friendly with its middle
## within `reach` game units of the party's feet, by the game's quick measure (0x445420);
## null if there is none.
func enemy_near(herd: Node, at: Vector3, reach: float):
	var nearest = null
	var best := reach
	for c in herd.all:
		var middle: Vector3 = c.place + Vector3(0.0, float(c.rec.height) / 2.0, 0.0)
		var d := distance((middle - at) * 100.0)
		if herd.hostility(c) != 0 and herd.alive(c) and d < best:
			nearest = c
			best = d
	return nearest


## Nobody can act.
func all_down() -> bool:
	for k in members.size():
		if able(k + 1):
			return false
	return true


## The party is lost (0x4880a0, then 0x488b1b): nobody can act, and nobody is asleep to be
## woken.
func lost() -> bool:
	return all_down() and range(1, members.size() + 1).all(func(n: int) -> bool: return not has(n, ASLEEP))


## The damage member `n` does: half while it is Weak (a blow 0x430f24, an arrow or other
## missile 0x4315ba, a spell 0x4318d4).
func weakened(n: int, damage: int) -> int:
	return damage >> 1 if has(n, WEAK) else damage


## The gem beside member `n`'s face: "" while it recovers or cannot act (the game draws
## none), else "gem" (green), "gem_yel" or "gem_red" for the danger.
func gem(n: int) -> String:
	if not is_ready(n):
		return ""
	return ["gem", "gem_yel", "gem_red"][danger]


## The game's quick measure of a distance (0x445420): the longest of the three sides,
## 11/32 of the middle one and a quarter of the shortest.
static func distance(d: Vector3) -> float:
	var s := [absf(d.x), absf(d.y), absf(d.z)]
	s.sort()
	return s[2] + s[1] * 11.0 / 32.0 + s[0] / 4.0


## Look at the creatures of `herd` (creatures.gd) around `at` (the party, in metres) for
## the gems: red for a hostile one within RED of its rim, yellow within YELLOW, else green
## (0x401290).
func look(herd: Node, at: Vector3) -> void:
	danger = GREEN
	for c in herd.all:
		if herd.hostility(c) == 0 or not herd.alive(c):
			continue
		var d := distance((c.place - at) * 100.0)
		if d > LOOK:
			continue
		d -= float(c.rec.radius) * 100.0
		if d < RED:
			danger = CLOSE
			return
		if d < YELLOW:
			danger = NEAR


## A condition's word for logs and checks ("good" for GOOD).
static func word(c: int) -> String:
	return WORDS[c] if c != GOOD else "good"


## A member's conditions while it has none: every time 0.
static func _no_conditions() -> Array:
	var out: Array = []
	out.resize(CONDITIONS)
	out.fill(0.0)
	return out
