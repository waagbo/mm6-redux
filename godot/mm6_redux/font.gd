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


func width(s: String) -> float:
	var w := 0.0
	for i in s.length():
		var g = glyphs.get(s.unicode_at(i))
		if g != null:
			w += g[2] + g[3] + g[4]
	return w


## `s` broken into lines no wider than `room`, at spaces and at its own line breaks.
func wrap(s: String, room: float) -> PackedStringArray:
	var out := PackedStringArray()
	for part in s.split("\n"):
		var line := ""
		for word in part.split(" ", false):
			var longer := word if line == "" else line + " " + word
			if line != "" and width(longer) > room:
				out.append(line)
				line = word
			else:
				line = longer
		out.append(line)
	return out


func draw(on: CanvasItem, s: String, at: Vector2, tint := Color.WHITE) -> void:
	var x := at.x
	for i in s.length():
		var g = glyphs.get(s.unicode_at(i))
		if g == null:
			continue
		x += g[3]
		# one pixel more on every side: the enlarged letter's soft edge
		on.draw_texture_rect_region(tex, Rect2(x - 1.0, at.y - 1.0, g[2] + 2.0, height + 2.0),
			Rect2((g[0] - 1.0) * k, (g[1] - 1.0) * k, (g[2] + 2.0) * k, (height + 2.0) * k), tint)
		x += g[2] + g[4]


## Lines one under the other, each in the middle of the span from `x` that is `room` wide,
## `apart` from each other (step() if it is not given).
func draw_centred(on: CanvasItem, lines: PackedStringArray, x: float, room: float, y: float, tint := Color.WHITE, apart := step()) -> void:
	for i in lines.size():
		var spare := maxf(floorf((room - width(lines[i])) / 2.0), 0.0)
		draw(on, lines[i], Vector2(x + spare, y + i * apart), tint)
