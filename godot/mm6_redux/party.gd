extends RefCounted
## The four members of the party in play, as MM6.exe keeps them: which one is selected
## (the gold frame round a face, 0x4353f0), which are ready to act (their recovery has run
## out), and the danger the gem beside each ready face shows (0x401290, drawn at 0x486c06).
## See docs/FORMATS.md, "The party in play".

const RED := 307.2          # game units: a hostile creature this near (to its rim) lights the red gem
const YELLOW := 5120.0      # and this near, the yellow one
const LOOK := 10240.0       # creatures further off are not looked at
const GREEN := 0
const NEAR := 1
const CLOSE := 2

var members: Array = []     # {name, cls, portrait, recovery}: recovery in seconds, 0 = ready
var selected := 0           # 1-4, or 0 while nobody is ready
var danger := GREEN         # what the gems show: GREEN, NEAR (yellow) or CLOSE (red)


func setup(party: Array) -> void:
	members.clear()
	for p in party:
		members.append({name = p.name, cls = p.cls, portrait = p.portrait, recovery = 0.0})
	selected = 1 if not members.is_empty() else 0


## Member `n` (1-4) can act: its recovery has run out.
func is_ready(n: int) -> bool:
	return n >= 1 and n <= members.size() and float(members[n - 1].recovery) <= 0.0


## Choose member `n` (the keys 1-4, a click on a face): only one that is ready, as the
## game has it (0x42021e).  True if `n` is now the selected one.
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


## The gem beside member `n`'s face: "" while it recovers (the game draws none), else
## "gem" (green), "gem_yel" or "gem_red" for the danger.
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
		if herd.hostility(c) == 0:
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
