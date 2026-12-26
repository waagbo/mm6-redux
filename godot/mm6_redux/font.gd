extends RefCounted
## One of the game's fonts as tools/build_godot.py lays it out in res://assets/ui: an
## enlarged sheet of its letters and where each letter is.  Text is measured, wrapped and
## drawn in pixels of the game's 640x480 screen.  The letters are white with a black
## shadow; a tint colours the white, as the game's text routines do.

const DIR := "res://assets/ui/"

var tex: Texture2D
var height := 0.0       # of a letter; lines are `step()` apart
var glyphs := {}        # code -> [x, y, width, space before, space after] on the sheet
var k := 4.0            # how much the build enlarged the sheet


static func available(name: String) -> bool:
	return FileAccess.file_exists(DIR + name + ".json") and ResourceLoader.exists(DIR + name + ".png")


## `enlarged`: sheet pixels per pixel of the font, the build's enlargement.
func _init(name: String, enlarged: float) -> void:
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + name + ".json"))
	for code in src.glyphs:
		glyphs[int(code)] = src.glyphs[code]
	height = float(src.height)
	tex = load(DIR + name + ".png")
	k = enlarged


## How far apart the game puts lines of this font: three pixels less than its height.
func step() -> float:
	return height - 3.0


## How wide `s` is (0x442dd0): the space before its first letter does not count.  `starts` as
## for draw().
func width(s: String, starts := true) -> float:
	var w := 0.0
	for i in s.length():
		var g = glyphs.get(s.unicode_at(i))
		if g != null:
			w += g[2] + g[4] + (g[3] if i > 0 or not starts else 0)
	return w


## `s` broken into lines as the game breaks it (0x442f50): at its own line breaks, and where a
## letter would make the line as wide as `room`, at the last space before it, which goes; two
## spaces between sentences stay two.  The letter that is too much counts on the new line
## without the space after it (0x443178).  A word longer than `room` is not broken.
## `starts` as for draw().
func wrap(s: String, room: float, starts := true) -> PackedStringArray:
	var out := PackedStringArray()
	var from := 0           # where the line starts,
	var space := -1         # its last space, before `from` if it has none,
	var pen := 0.0          # and how far it has come
	for i in s.length():
		var g = glyphs.get(s.unicode_at(i))
		if s[i] == "\n":
			out.append(s.substr(from, i - from))
			from = i + 1
			pen = 0.0
		elif s[i] == " ":
			space = i
			pen += g[2]
		elif g != null:
			if pen + g[2] + g[3] + g[4] >= room and space >= from:
				out.append(s.substr(from, space - from))
				from = space + 1
				var first: Array = glyphs.get(s.unicode_at(from), g)
				pen = first[3] + width(s.substr(from, i - from + 1)) - g[4]
			else:
				pen += g[2] + g[4] + (g[3] if i > 0 or not starts else 0)
	out.append(s.substr(from))
	return out


## `s` from `at`, its left upper corner.  The space before a text's first letter is left out
## (0x443847, 0x4439a8); a line that goes on with a text (`starts` false) keeps it.
func draw(on: CanvasItem, s: String, at: Vector2, tint := Color.WHITE, starts := true) -> void:
	var x := at.x
	for i in s.length():
		var g = glyphs.get(s.unicode_at(i))
		if g == null:
			continue
		if i > 0 or not starts:
			x += g[3]
		# one pixel more on every side: the enlarged letter's soft edge
		on.draw_texture_rect_region(tex, Rect2(x - 1.0, at.y - 1.0, g[2] + 2.0, height + 2.0),
			Rect2((g[0] - 1.0) * k, (g[1] - 1.0) * k, (g[2] + 2.0) * k, (height + 2.0) * k), tint)
		x += g[2] + g[4]


## How far into `room` a line `s` in its middle starts (0x443bb3): never before it.
func middle(s: String, room: float) -> float:
	return maxf(floorf((room - width(s)) / 2.0), 0.0)


## Lines one under the other, each in the middle of the span from `x` that is `room` wide,
## `apart` from each other (step() if it is not given).
func draw_centred(on: CanvasItem, lines: PackedStringArray, x: float, room: float, y: float, tint := Color.WHITE, apart := step()) -> void:
	for i in lines.size():
		draw(on, lines[i], Vector2(x + middle(lines[i], room), y + i * apart), tint)
