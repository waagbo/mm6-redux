extends RefCounted
## The box the game shows while the right button is held (0x40f710): its parchment, tiled
## from the box's corner, in its frame, at any size.  The creature's box (info.gd), a
## spell's description (spellbook.gd) and the boxes of the active spells (active_box.gd) lie
## on it.  Places are in pixels of the game's 640x480 screen.

const DIR := "res://assets/ui/info/"
const PICS := ["parchment", "cornr_ul", "cornr_ur", "cornr_ll", "cornr_lr", "edge_top", "edge_btm", "edge_lf", "edge_rt"]
const TILE := 256.0         # the parchment's side
const CORNER := 32.0        # the frame's corners, and its edges (cut to the box)
const EDGE := 10.0

var k := 4.0                # how much the build enlarged the pictures
var _pic := {}


## False for a build made before the creature's box was part of it.
static func available() -> bool:
	return ResourceLoader.exists(DIR + "parchment.png")


func _init() -> void:
	for n in PICS:
		_pic[n] = load(DIR + n + ".png")
	k = _pic.parchment.get_width() / TILE


## The box on `on`: the parchment, the corners, then the edges between them, cut.
func draw(on: CanvasItem, box: Rect2) -> void:
	for y in range(0, ceili(box.size.y), int(TILE)):
		for x in range(0, ceili(box.size.x), int(TILE)):
			var from := Vector2(x, y)
			part(on, _pic.parchment, Rect2(Vector2.ZERO, (box.size - from).min(Vector2(TILE, TILE))), box.position + from)
	var corner := Rect2(0.0, 0.0, CORNER, CORNER)
	var far := box.end - corner.size
	part(on, _pic.cornr_ul, corner, box.position)
	part(on, _pic.cornr_ll, corner, Vector2(box.position.x, far.y))
	part(on, _pic.cornr_ur, corner, Vector2(far.x, box.position.y))
	part(on, _pic.cornr_lr, corner, far)
	var along := Rect2(0.0, 0.0, box.size.x - 2.0 * CORNER, EDGE)
	part(on, _pic.edge_top, along, box.position + Vector2(CORNER, 0.0))
	part(on, _pic.edge_btm, along, Vector2(box.position.x + CORNER, box.end.y - EDGE))
	var down := Rect2(0.0, 0.0, EDGE, box.size.y - 2.0 * CORNER)
	part(on, _pic.edge_lf, down, box.position + Vector2(0.0, CORNER))
	part(on, _pic.edge_rt, down, Vector2(box.end.x - EDGE, box.position.y + CORNER))


## A part of one of the build's enlarged pictures (in the game's pixels), put at a place.
func part(on: CanvasItem, tex: Texture2D, region: Rect2, to: Vector2) -> void:
	on.draw_texture_rect_region(tex, Rect2(to, region.size), Rect2(region.position * k, region.size * k))
