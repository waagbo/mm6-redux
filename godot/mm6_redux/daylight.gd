extends RefCounted
## What the clock does to the light outdoors, as MM6.exe has it (docs/FORMATS.md, "Light by
## the hour"); only stars_and_sunsets() is the viewer's own.  Times are the clock's game minutes.

const HOUR := 60.0
const DAY := 1440.0
const DAWN := 5 * HOUR      # night ends in the hour from here,
const NOON := 13 * HOUR     # the sun is overhead
const DUSK := 20 * HOUR     # and falls in the hour from here
const NIGHT_SHADE := 27.0   # the shade of what is out of the party's sight at night


## The night's share of the light, 0 by day to 1 at night (0x47b910).
static func night(time: float) -> float:
	var minute := fposmod(time, DAY)
	if minute < DUSK:
		return clampf((DAWN + HOUR - minute) / HOUR, 0.0, 1.0)
	return clampf((minute - DUSK) / HOUR, 0.0, 1.0)


## Where the sun is, as a direction to it (0x47bfe0): in the east at 5:00, overhead at
## 13:00, in the west at 21:00, and on round under the ground.
static func sun(time: float) -> Vector3:
	var turn := PI * (fposmod(time, DAY) - DAWN) / (DUSK + HOUR - DAWN)
	return Vector3(cos(turn), sin(turn), 0.0)


## The game's name for the picture behind the small map at this hour (0x417960): the arch
## under a night sky, the dawn's, the day's or the dusk's.
static func arch(time: float) -> String:
	var hour := int(fposmod(time, DAY) / HOUR)
	match hour:
		5:
			return "tap3"
		20:
			return "tap1"
	return "tap2" if hour > 5 and hour < 20 else "tap4"


## How much light a shade of the game's leaves, 1 at shade 0: its palettes take 1/31 of the
## brightness on the screen for each (0x47c440), which the renderer has as an amount of light.
static func left_by(shade: float) -> float:
	var shown := 1.0 - shade / 31.0
	return Color(shown, shown, shown).srgb_to_linear().r


## The share of the daylight that reaches what is turned away from the sun: what the game's
## greatest shade of the hour leaves, 20 at 5:00 and 21:00 and 0 at 13:00 (0x68a444).
static func fill(time: float) -> float:
	var from_noon := absf(fposmod(time, DAY) - NOON)
	return left_by(minf(20.0 * from_noon / (NOON - DAWN), 20.0))


## The share of its light a thing `metres` from the party has at night: the game's shade grows
## with the distance to NIGHT_SHADE at 1024 of its units, and no further (0x46b760, 0x46b8f0).
static func left_at(metres: float) -> float:
	return left_by(NIGHT_SHADE * minf(metres / 10.24, 1.0))


## The viewer's own sky of the hour (Shift+N), which the game does not have: the parts it
## turns from and to, "stars", "sunset" or "day", and how far it has turned.  The stars come out
## and go in with the night's share; the hour on the day's side of it has the sunset.
static func stars_and_sunsets(time: float) -> Array:
	var hour := fposmod(time, DAY) / HOUR
	for turn in [[5.0, "stars", "sunset"], [6.0, "sunset", "day"], [19.0, "day", "sunset"], [20.0, "sunset", "stars"]]:
		if hour >= turn[0] and hour < turn[0] + 1.0:
			return [turn[1], turn[2], hour - turn[0]]
	return ["day", "day", 0.0] if hour >= 7.0 and hour < 19.0 else ["stars", "stars", 0.0]


## The share of its light the sky still has as night falls: at night the game draws its
## clouds at shade 27, as it does everything out of the party's sight (0x46b8f0).  Until 21:00
## it stops at shade 20 and then drops at once; here it goes on evenly.
static func sky(time: float) -> float:
	return left_by(NIGHT_SHADE * night(time))
