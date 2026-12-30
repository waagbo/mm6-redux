extends RefCounted
## Armageddon (docs/FORMATS.md, "Spells"), from the cast (MM6.exe 0x4299e1) until its blow
## (0x4017d4): for SHAKES seconds the ground shakes, and then it hurts every creature on the
## map that is not held and every member of the party.  spells.gd starts it and says who may; combat.gd, whose
## missiles its rocks are, keeps it and lets its time run.

const SPELL := 98
const SHAKES := 2.0         # seconds (256 ticks, 0x429a58)
const ROCKS := 50           # that leap out of the ground at the cast (0x429a89): each is Rock Blast's
const ROCK := 4070          # missile, thrown by nobody
const ROCKS_REACH := 2048   # units from the party they come up at most, either way
const ROCK_UP := 0.16       # metres above the ground they start (16 units), and
const ROCK_SPEED := 500     # units a second, up to as much again
const JERK := 16            # each frame of the game turns the view by up to half of this, in 2048ths of a turn, and
const TILT := PI / 8.0      # it looks at most this far up or down meanwhile (128 of them, 0x401830)

var game: Node
var _left := 0.0            # seconds it still shakes
var _beat := 0.0            # seconds until the game's next frame
var _skill := 0             # its caster's


func setup(g: Node) -> void:
	game = g


## The ground is shaking.
func is_on() -> bool:
	return _left > 0.0


## A caster with `skill` has cast it.
func start(skill: int) -> void:
	_left = SHAKES
	_beat = 0.0
	_skill = skill
	game.redden(true)
	var rng: RandomNumberGenerator = game.combat.rng
	for k in ROCKS:
		var beside := Vector3(float(rng.randi() % (2 * ROCKS_REACH) - ROCKS_REACH), 0.0, float(rng.randi() % (2 * ROCKS_REACH) - ROCKS_REACH)) / 100.0
		var from: Vector3 = game.player.global_position + beside
		var ground: Dictionary = game.level.ground_over(from - Vector3(0.0, 50.0, 0.0), 150.0)
		if not ground.is_empty():
			from = ground.position
		from.y += ROCK_UP
		game.combat.launch(ROCK, from, from + Vector3.UP, {harmless = true}, float(ROCK_SPEED + rng.randi() % ROCK_SPEED) / 100.0)


## It is over, without its blow: the party leaves the map (0x454abb).
func stop() -> void:
	if is_on():
		_left = 0.0
		game.redden(false)


## `delta` seconds pass in the world.
func tick(delta: float) -> void:
	if not is_on():
		return
	_left -= delta
	_beat -= delta
	while _beat <= 0.0:
		_beat += 1.0 / game.level.herd.FRAMES
		_shake()
	if _left <= 0.0:
		_left = 0.0
		game.redden(false)
		_strike()


## A frame of the game while the ground shakes: the view jerks (0x4017ec), and every creature
## that can be hurt is thrown about (0x4619ae).
func _shake() -> void:
	var rng: RandomNumberGenerator = game.combat.rng
	var view: Node3D = game.player.camera
	game.player.rotation.y += _jerk(rng)
	var tilt := maxf(TILT, absf(view.rotation.x))      # one who looks further up or down is not pulled back at once: the viewer's own
	view.rotation.x = clampf(view.rotation.x + _jerk(rng), -tilt, tilt)
	var herd: Node = game.level.herd
	for c in herd.all:
		if herd.hittable(c):
			herd.throw_about(c, Vector3(float(rng.randi() % 100) - 50.0, float(rng.randi() % 100) - 20.0, float(rng.randi() % 100) - 50.0) / 100.0,
				float(rng.randi() % 32 - 16) / 2048.0 * TAU)


static func _jerk(rng: RandomNumberGenerator) -> float:
	return float(rng.randi() % JERK - JERK / 2) / 2048.0 * TAU


## The blow (0x40188c): the spell's damage to every creature of the map, less what its
## resistance takes away, Weak caster or not, and with no line about it; one left with less
## than 0 hit points brings experience, one with exactly 0 none (0x401a31).  And to every
## member who is not Dead, Stoned or Eradicated.
func _strike() -> void:
	var combat: Node = game.combat
	var herd: Node = game.level.herd
	var team: RefCounted = game.team
	var damage: int = game.spells.damage(SPELL, _skill, 0)
	var type: String = game.spells.entry(SPELL).resistance
	for c in herd.all.duplicate():
		if not herd.hittable(c):
			continue
		var much: int = combat.resisted(damage, combat.resistance(herd.kind(c), type))
		if much > 0 and herd.wound(c, much) and c.hp < 0:
			team.gain(int(herd.kind(c).get("exp", 0)))
	for n in range(1, team.members.size() + 1):
		if not team.beyond_rest(n):
			team.hurt(n, combat.on_member(n, damage, type), game.time)
	if team.lost():
		combat.party_down()
