extends SceneTree
## Casts the spells that are built from the Spellbook, as a player does, in New Sorpigal and
## in Goblinwatch, and checks what the game makes of them (spells.gd; combat.gd, "spells";
## docs/FORMATS.md, "Spells").  First what Shift+K teaches the members.  Then, with Zoltan a
## Master of Fire at 10: a Fireball bursts on the creature it is cast at, hurts it and pushes
## it away, and hurts the party too when it bursts near it; an explosion that kills a model
## creature throws it down as a ragdoll that comes to rest on the ground and can be
## searched; one that a blow kills falls as a ragdoll too, away from the party, and lies the same
## when the party comes back to the map; a Meteor Shower drops 16 meteors that fall through creatures and burst on the
## ground; what each of Fire's eight attack spells costs at each mastery, what flies, whom
## it hurts and how much, and where the game refuses it.  The same of the eighteen spells of
## the other schools that are one missile at one creature, which Zoltan and Serena cast, also
## as quick spells: Ice Blast's shards, whom Destroy Undead hurts, and where Toxic Cloud
## goes.  Then the ten that go their own way: the fans of Sparks, Poison Spray and
## Shrapmetal, how Sparks and Rock Blast roll, Starburst, Death Blossom, Prismatic Light, Sun
## Ray and Moon Ray at their hours, and Armageddon, which strikes the whole map; and the
## minute after midnight, when Dark spells are free, and after noon, when Light spells are.  And
## Roderick's own Spirit Arrow, what it does, and what stops it; the same as his quick spell,
## set in the Spellbook, which F casts until his points are gone and Ctrl+click casts at a
## creature; and a creature's fire bolt that hits the ground.  And that everything these spells
## show has a look in high resolution, which Shift+T switches also in the air (missile.gd).
##
## The nineteen spells that last on the party or its members come after them (the parts
## "protections" to "active_look"): each from the Spellbook and as quick spell at each
## mastery, what it costs, whom it is for, which numbers it changes by how much and for how
## long; the question for one member; what ends them; what Shield and a Guardian Angel do;
## and the stars and icons on the frame.
##
## Then those that change a creature (the parts "state_missiles" to "dispel_magic"): each at each
## mastery, what it costs, on whom it takes hold, which state it leaves for how long, and that it hurts
## and angers nobody.  And what a state does (the parts "held" to "state_look_of_sprites"), to a creature
## that wants to fight, while the party is away, and to how it looks and sounds.  Last Reanimate (the
## parts "reanimate" to "rising_look"): whom it raises, that whoever it raises is as hostile as its
## kind, and how a body gets up.
##
##   Godot --headless --fixed-fps 60 --path godot/mm6_redux -s tests/spells_test.gd [-- --pictures <dir>] [--only <parts>]
##
## `--only` runs some of its parts, by the names in PARTS with commas between, for a first
## look or to run the parts side by side; each starts from the same random seed.
## With a window instead of --headless and `--pictures <dir>` it also saves pictures of the
## fireball, the explosion, the ragdoll, the meteors and a body that gets up.  Exits non-zero if
## a check fails.

const Level := preload("res://level.gd")
const Creatures := preload("res://creatures.gd")
const Member := preload("res://member.gd")
const Missile := preload("res://missile.gd")
const OnCreature := preload("res://active_spells.gd").OnCreature
const PARTS := ["learning", "fireball", "hd_look", "weak_caster", "ragdoll", "blast", "meteors", "bolt", "spirit_arrow", "refusals",
	"costs", "other_costs", "flame_arrow", "magic_arrow_and_blades", "one_target", "one_target_air_water", "one_target_others", "mass_distortion",
	"destroy_undead", "dragon_breath", "ice_blast", "toxic_cloud", "ring", "fire_blast", "aimed_fans", "fan_hits",
	"rock_blast", "sparks", "starburst", "death_blossom", "sun_ray", "moon_ray", "armageddon", "left_in_armageddon",
	"free_spells", "quick_spell", "quick_attack_spells", "ctrl_click", "struck_down", "party_falls",
	"protections", "bracing", "raising", "whole_party", "asking", "running_out", "shield", "guardian_angel", "active_look",
	"state_missiles", "stun", "finger_of_death", "dark_containment", "strikes_that_change", "dispel_magic",
	"held", "charmed", "cursed_and_shrunk", "slow", "afraid", "away", "state_look", "state_look_of_sprites",
	"reanimate", "risen", "rising_look", "indoors"]
const ZOLTAN := 4           # the Sorcerer: Fire at 1, Normal, and Torch Light, until Shift+K
const RODERICK := 1         # the member who starts with Spirit Arrow, and with 7 spell points
const SERENA := 3           # the Cleric: Mind and Body, which Zoltan cannot learn
const ALEXIS := 2           # the Archer: Wizard Eye, and a bow
const SPIRIT_ARROW_AT := Vector2(245.0, 57.0)      # the middle of its picture on the Spirit page (195, 27, 100 x 60; MM6.exe 0x4bc75c)
const QUICK_TAB := Vector2(328.0, 340.0)    # the middle of the Set Quick Spell tab (301, 332, 55 x 17; MM6.exe 0x40ce30)
const WIZARD_EYE_AT := Vector2(248.0, 62.0)    # the middle of its picture on the Air page (0x4bc75c, 0x4bc90c)
const BLESS_AT := Vector2(378.0, 62.0)      # the middle of its picture on the Spirit page (0x4bc75c, 0x4bc90c)
const TORCH_LIGHT_AT := Vector2(248.0, 62.0)   # and of Torch Light's on the Fire page
const EMBLEM := Vector2(111.0, 59.0)        # the middle of the Spirit page's emblem (48, 18, 126 x 82; 0x40ce30)
const MASTERIES := ["Normal", "Expert", "Master"]
const TAB := Vector2(435.0, 30.0)       # the middle of the first school's tab (410, 13, 50 x 34; MM6.exe 0x40ceef);
const TAB_STEP := Vector2(0.0, 35.0)    # each of the next is this much lower
# The spells that Zoltan and Serena cast (_cast): the name; the middle of its picture on its
# school's page (100 x 60; MM6.exe 0x4bc75c, 0x4bc90c); and [spell points, recovery] at
# Normal, Expert and Master (0x4bdd6e).
const SPELLS := {
	2: ["Flame Arrow", Vector2(363.0, 62.0), [[2, 100], [1, 90], [0, 80]]],
	4: ["Fire Bolt", Vector2(233.0, 137.0), [[4, 110], [4, 100], [4, 90]]],
	6: ["Fireball", Vector2(118.0, 212.0), [[8, 110], [8, 100], [8, 90]]],
	7: ["Ring of Fire", Vector2(248.0, 212.0), [[10, 110], [10, 100], [10, 90]]],
	8: ["Fire Blast", Vector2(362.0, 212.0), [[15, 110], [15, 90], [15, 70]]],
	9: ["Meteor Shower", Vector2(106.0, 284.0), [[20, 120], [20, 110], [20, 100]]],
	10: ["Inferno", Vector2(248.0, 287.0), [[25, 140], [25, 120], [25, 100]]],
	11: ["Incinerate", Vector2(378.0, 287.0), [[30, 150], [30, 130], [30, 110]]],
	13: ["Static Charge", Vector2(378.0, 61.0), [[2, 100], [2, 90], [0, 90]]],
	15: ["Sparks", Vector2(248.0, 133.0), [[4, 110], [4, 100], [4, 90]]],
	18: ["Lightning Bolt", Vector2(235.0, 212.0), [[10, 110], [10, 100], [10, 90]]],
	20: ["Implosion", Vector2(116.0, 285.0), [[20, 120], [20, 110], [20, 100]]],
	22: ["Starburst", Vector2(378.0, 285.0), [[30, 150], [30, 130], [30, 110]]],
	24: ["Cold Beam", Vector2(347.0, 61.0), [[2, 90], [1, 80], [0, 80]]],
	26: ["Poison Spray", Vector2(243.0, 135.0), [[4, 110], [4, 100], [4, 90]]],
	28: ["Ice Bolt", Vector2(100.0, 212.0), [[8, 110], [8, 100], [8, 90]]],
	30: ["Acid Burst", Vector2(375.0, 212.0), [[15, 110], [15, 100], [15, 90]]],
	32: ["Ice Blast", Vector2(238.0, 287.0), [[25, 120], [25, 100], [25, 80]]],
	35: ["Magic Arrow", Vector2(352.0, 62.0), [[2, 100], [1, 90], [0, 80]]],
	37: ["Deadly Swarm", Vector2(212.0, 134.0), [[4, 110], [4, 100], [4, 90]]],
	39: ["Blades", Vector2(108.0, 212.0), [[8, 110], [8, 100], [8, 90]]],
	41: ["Rock Blast", Vector2(377.0, 212.0), [[15, 110], [15, 100], [15, 90]]],
	43: ["Death Blossom", Vector2(247.0, 287.0), [[25, 120], [25, 110], [25, 100]]],
	44: ["Mass Distortion", Vector2(358.0, 287.0), [[30, 140], [30, 120], [30, 100]]],
	58: ["Mind Blast", Vector2(118.0, 137.0), [[3, 110], [3, 100], [3, 90]]],
	65: ["Psychic Shock", Vector2(247.0, 288.0), [[25, 130], [25, 120], [25, 110]]],
	70: ["Harm", Vector2(248.0, 137.0), [[4, 110], [4, 100], [4, 90]]],
	76: ["Flying Fist", Vector2(247.0, 287.0), [[25, 130], [25, 120], [25, 110]]],
	82: ["Destroy Undead", Vector2(372.0, 137.0), [[40, 120], [40, 110], [40, 100]]],
	84: ["Prismatic Light", Vector2(238.0, 212.0), [[50, 150], [50, 135], [50, 120]]],
	87: ["Sun Ray", Vector2(248.0, 287.0), [[65, 180], [65, 165], [65, 150]]],
	96: ["Moon Ray", Vector2(374.0, 212.0), [[90, 150], [90, 140], [90, 130]]],
	90: ["Toxic Cloud", Vector2(364.0, 62.0), [[30, 120], [30, 110], [30, 100]]],
	92: ["Shrapmetal", Vector2(233.0, 137.0), [[50, 100], [50, 90], [50, 80]]],
	97: ["Dragon Breath", Vector2(98.0, 285.0), [[100, 160], [100, 140], [100, 120]]],
	98: ["Armageddon", Vector2(238.0, 287.0), [[150, 250], [150, 250], [150, 250]]],
	3: ["Protection from Fire", Vector2(118.0, 137.0), [[3, 120], [3, 120], [3, 120]]],
	5: ["Haste", Vector2(378.0, 137.0), [[5, 120], [5, 120], [5, 120]]],
	14: ["Protection from Electricity", Vector2(117.0, 134.0), [[3, 120], [3, 120], [3, 120]]],
	17: ["Shield", Vector2(118.0, 212.0), [[8, 120], [8, 120], [8, 120]]],
	25: ["Protection from Cold", Vector2(114.0, 137.0), [[3, 120], [3, 120], [3, 120]]],
	36: ["Protection from Magic", Vector2(96.0, 134.0), [[3, 120], [3, 120], [3, 120]]],
	38: ["Stone Skin", Vector2(378.0, 137.0), [[5, 120], [5, 120], [5, 120]]],
	46: ["Bless", Vector2(378.0, 62.0), [[2, 100], [2, 100], [2, 100]]],
	48: ["Lucky Day", Vector2(248.0, 137.0), [[4, 120], [4, 120], [4, 120]]],
	50: ["Guardian Angel", Vector2(118.0, 210.0), [[8, 120], [8, 120], [8, 120]]],
	51: ["Heroism", Vector2(248.0, 212.0), [[10, 120], [10, 120], [10, 120]]],
	56: ["Meditation", Vector2(248.0, 62.0), [[1, 120], [1, 120], [1, 120]]],
	59: ["Precision", Vector2(236.0, 136.0), [[4, 120], [4, 120], [4, 120]]],
	69: ["Protection from Poison", Vector2(118.0, 137.0), [[3, 120], [3, 120], [3, 120]]],
	73: ["Speed", Vector2(245.0, 209.0), [[10, 120], [10, 120], [10, 120]]],
	75: ["Power", Vector2(118.0, 287.0), [[20, 120], [20, 120], [20, 120]]],
	83: ["Day of the Gods", Vector2(111.0, 210.0), [[45, 500], [45, 500], [45, 500]]],
	85: ["Hour of Power", Vector2(377.0, 212.0), [[55, 250], [55, 250], [55, 250]]],
	94: ["Day of Protection", Vector2(118.0, 212.0), [[70, 500], [70, 500], [70, 500]]],
	34: ["Stun", Vector2(248.0, 61.0), [[1, 80], [1, 80], [1, 80]]],
	42: ["Turn to Stone", Vector2(118.0, 286.0), [[20, 130], [20, 130], [20, 130]]],
	52: ["Turn Undead", Vector2(378.0, 212.0), [[15, 140], [15, 120], [15, 100]]],
	61: ["Charm", Vector2(118.0, 212.0), [[8, 100], [8, 100], [8, 100]]],
	62: ["Mass Fear", Vector2(230.0, 212.0), [[10, 100], [10, 90], [10, 80]]],
	63: ["Feeblemind", Vector2(365.0, 209.0), [[15, 110], [15, 100], [15, 90]]],
	80: ["Dispel Magic", Vector2(118.0, 137.0), [[30, 120], [30, 110], [30, 100]]],
	81: ["Slow", Vector2(248.0, 137.0), [[35, 120], [35, 100], [35, 80]]],
	86: ["Paralyze", Vector2(118.0, 287.0), [[60, 160], [60, 140], [60, 120]]],
	89: ["Reanimate", Vector2(248.0, 62.0), [[20, 100], [20, 100], [20, 100]]],
	91: ["Mass Curse", Vector2(111.0, 137.0), [[40, 120], [40, 120], [40, 120]]],
	93: ["Shrinking Ray", Vector2(378.0, 137.0), [[60, 120], [60, 120], [60, 120]]],
	95: ["Finger of Death", Vector2(245.0, 212.0), [[80, 130], [80, 130], [80, 130]]],
	99: ["Dark Containment", Vector2(378.0, 287.0), [[200, 300], [200, 300], [200, 300]]],
}
# The spells that last, at skill 10 and Normal, Expert, Master, worked out by hand from
# docs/FORMATS.md, "Active spells": what each adds to a member's numbers (_numbers), the
# minutes it lasts, and the mastery from which it is for everyone and not for one member.
const LASTING := {
	3: {adds = {Fire = [10, 20, 30]}, minutes = [600, 600, 600], for_all = 0},
	14: {adds = {Electricity = [10, 20, 30]}, minutes = [600, 600, 600], for_all = 0},
	25: {adds = {Cold = [10, 20, 30]}, minutes = [600, 600, 600], for_all = 0},
	36: {adds = {Magic = [10, 20, 30]}, minutes = [600, 600, 600], for_all = 0},
	69: {adds = {Poison = [10, 20, 30]}, minutes = [600, 600, 600], for_all = 0},
	94: {adds = {Fire = [20, 30, 40], Electricity = [20, 30, 40], Cold = [20, 30, 40], Magic = [20, 30, 40], Poison = [20, 30, 40]},
		minutes = [840, 840, 840], for_all = 0},
	5: {adds = {blow_delay = [-25, -25, -25], shot_delay = [-25, -25, -25]}, minutes = [74, 74, 94], for_all = 1},
	17: {adds = {}, minutes = [114, 114, 214], for_all = 1},
	38: {adds = {ac = [15, 15, 15]}, minutes = [114, 114, 214], for_all = 1},
	46: {adds = {blow = [15, 15, 15], shot = [15, 15, 15]}, minutes = [114, 114, 214], for_all = 1},
	51: {adds = {damage = [15, 15, 15]}, minutes = [114, 114, 214], for_all = 1},
	48: {adds = {Luck = [30, 40, 40]}, minutes = [600, 600, 600], for_all = 2},
	56: {adds = {Intellect = [30, 40, 40], Personality = [30, 40, 40]}, minutes = [600, 600, 600], for_all = 2},
	59: {adds = {Accuracy = [30, 40, 40]}, minutes = [600, 600, 600], for_all = 2},
	73: {adds = {Speed = [30, 40, 40]}, minutes = [600, 600, 600], for_all = 2},
	75: {adds = {Might = [30, 40, 40], Endurance = [30, 40, 40]}, minutes = [600, 600, 600], for_all = 2},
	50: {adds = {}, minutes = [600, 600, 600], for_all = 0},
	83: {adds = {Might = [30, 40, 50], Intellect = [30, 40, 50], Personality = [30, 40, 50], Endurance = [30, 40, 50],
		Accuracy = [30, 40, 50], Speed = [30, 40, 50], Luck = [30, 40, 50]}, minutes = [1200, 1800, 2400], for_all = 0},
	85: {adds = {ac = [15, 15, 15], blow = [15, 15, 15], shot = [15, 15, 15], damage = [15, 15, 15],
		blow_delay = [-25, -25, -25], shot_delay = [-25, -25, -25]}, minutes = [164, 214, 664], for_all = 0},
}
# The same at skill 4, so that a sum with a wrong share of the skill cannot pass by chance: what
# is added to each number LASTING names (but for Haste's 25, which no skill changes), and the minutes.
const AT_FOUR := {
	3: [[4, 8, 12], [240, 240, 240]], 14: [[4, 8, 12], [240, 240, 240]], 25: [[4, 8, 12], [240, 240, 240]],
	36: [[4, 8, 12], [240, 240, 240]], 69: [[4, 8, 12], [240, 240, 240]], 94: [[8, 12, 16], [480, 480, 480]],
	5: [[-25, -25, -25], [68, 68, 76]], 17: [[], [84, 84, 124]], 38: [[9, 9, 9], [84, 84, 124]],
	46: [[9, 9, 9], [84, 84, 124]], 51: [[9, 9, 9], [84, 84, 124]],
	48: [[18, 22, 22], [240, 240, 240]], 56: [[18, 22, 22], [240, 240, 240]], 59: [[18, 22, 22], [240, 240, 240]],
	73: [[18, 22, 22], [240, 240, 240]], 75: [[18, 22, 22], [240, 240, 240]],
	50: [[], [240, 240, 240]], 83: [[18, 22, 26], [480, 720, 960]],
}
# The spells whose missile puts a creature into a state: the state, its object and how fast that
# flies (metres a second), the minutes it lasts for each point of skill at Normal, Expert and
# Master, and how strong it is at each (docs/FORMATS.md, "Creature states").
const STATES := {
	42: [OnCreature.STONED, 4080, 40, [5, 10, 20], [0, 0, 0]],
	61: [OnCreature.CHARMED, 6050, 40, [3, 6, 12], [0, 0, 0]],
	63: [OnCreature.FEEBLEMINDED, 6070, 40, [5, 5, 5], [0, 0, 0]],
	81: [OnCreature.SLOWED, 8030, 40, [3, 3, 3], [0, 0, 0]],
	86: [OnCreature.PARALYSED, 8080, 30, [3, 3, 3], [0, 0, 0]],
	93: [OnCreature.SHRUNK, 9040, 25, [5, 5, 5], [2, 3, 4]],
}
const STATISTICS := ["Might", "Intellect", "Personality", "Endurance", "Accuracy", "Speed", "Luck"]
const RESISTANCES := ["Fire", "Electricity", "Cold", "Magic", "Poison"]
const ASKED := 140.625      # points of recovery after a spell on a chosen member: 300 ticks, more than the 100 or 120 of its table
# How many missiles a cast sends at each mastery, where it is not one.
const MISSILES := {7: [0, 0, 0], 8: [3, 5, 7], 9: [8, 12, 16], 10: [0, 0, 0], 15: [3, 5, 7], 22: [8, 12, 16], 26: [1, 3, 5], 84: [0, 0, 0], 92: [3, 5, 7], 96: [0, 0, 0], 98: [50, 50, 50]}
const FLIGHT := 480       # frames: longer than any missile flies, 768 ticks or 6 seconds, and its explosion lasts
const POINT := 128.0 / 60.0 / 128.0     # seconds of recovery for each point of a delay (0x4b9318)

var g: Node
var herd: Node
var cb: Node
var failed := 0
var passed := 0
var shots := ""
var parts: Array = PARTS
var broken := ScriptErrors.new()


## Counts the script errors: one ends its part in the middle, and the checks left in it would be missed by nobody.
class ScriptErrors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1


func _initialize() -> void:
	OS.add_logger(broken)
	Creatures.calm = true       # nobody walks off or comes for the party; hit, they still stagger, die and are pushed
	var args := OS.get_cmdline_user_args()
	var k := args.find("--pictures")
	if k >= 0 and k + 1 < args.size():
		shots = args[k + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	k = args.find("--only")
	if k >= 0 and k + 1 < args.size():
		parts = Array(args[k + 1].split(","))
	seed(11)
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	_run()


func _run() -> void:
	await process_frame
	g.testing = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE      # the game took it as it started: a window leaves the real one alone
	g.daylight_held = true       # its pictures show the world at every hour
	g.set_music(false)
	if g.sounds != null:
		g.sounds.silent = true
	create_timer(900.0).timeout.connect(func() -> void:
		print("SPELLS timed out")
		quit(2))
	var waited := 0
	while (g.level == null or not g.level.populated) and waited < 600:
		await physics_frame
		waited += 1
	herd = g.level.herd
	cb = g.combat
	var does := {learning = _learning, fireball = _fireball, hd_look = _hd_look, weak_caster = _weak_caster, ragdoll = _ragdoll, blast = _party_in_blast,
		meteors = _meteors, bolt = _creature_missile, spirit_arrow = _spirit_arrow, refusals = _refusals,
		costs = _costs, other_costs = _other_costs, flame_arrow = _flame_arrow,
		magic_arrow_and_blades = _magic_arrow_and_blades, one_target = _one_target,
		one_target_air_water = _one_target_air_water, one_target_others = _one_target_others,
		mass_distortion = _mass_distortion, destroy_undead = _destroy_undead, dragon_breath = _dragon_breath,
		ice_blast = _ice_blast, toxic_cloud = _toxic_cloud, ring = _ring, fire_blast = _fire_blast, aimed_fans = _aimed_fans, fan_hits = _fan_hits,
		rock_blast = _rock_blast, sparks = _sparks, starburst = _starburst, death_blossom = _death_blossom,
		sun_ray = _sun_ray, moon_ray = _moon_ray, armageddon = _armageddon,
		left_in_armageddon = _left_in_armageddon, free_spells = _free_spells,
		quick_spell = _quick_spell, quick_attack_spells = _quick_attack_spells, ctrl_click = _ctrl_click,
		struck_down = _struck_down, party_falls = _party_falls, protections = _protections, bracing = _bracing, raising = _raising,
		whole_party = _whole_party, asking = _asking, running_out = _running_out, shield = _shield,
		guardian_angel = _guardian_angel, active_look = _active_look, state_missiles = _state_missiles,
		stun = _stun, finger_of_death = _finger_of_death, dark_containment = _dark_containment, strikes_that_change = _strikes_that_change,
		dispel_magic = _dispel_magic, held = _held_still, charmed = _charmed, cursed_and_shrunk = _cursed_and_shrunk, slow = _slow,
		afraid = _afraid, away = _away, state_look = _state_look, state_look_of_sprites = _state_look_of_sprites,
		reanimate = _reanimate, risen = _risen, rising_look = _rising_look, indoors = _indoors}
	for part in parts:
		cb.rng.seed = 5
		await does[part].call()
	if broken.count > 0:
		_check("no part breaks off with a script error (%d)" % broken.count, false)
	print("SPELLS %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(what: String, ok: bool) -> bool:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _snap(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await process_frame
	g.get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))


## The same, of creature `c` from 3 m off; the party is back where it was afterwards.
func _snap_close(name: String, c: RefCounted) -> void:
	var from: Transform3D = g.player.global_transform
	var look: Vector3 = g.player.camera.rotation
	_stand_at(g.level.on_ground(c.place + (from.origin - c.place).normalized() * 3.0), c)
	await _snap(name)
	g.player.global_transform = from
	g.player.camera.rotation = look
	g.player.reset_physics_interpolation()


func _key(code: Key, shift := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.shift_pressed = shift
	e.pressed = true
	return e


## Click the Spellbook at a point of the game's screen, as the window hands the click over.
func _click_book(at: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = g.spellbook.origin + at * g.spellbook.unit
	g.spellbook._gui_input(click)


## The members know their schools' spells at `mastery`, 0 Normal, 1 Expert or 2 Master, at skill
## 10, with Shift+K's spell points but their own statistics; -1: they have the record they
## started with.
func _learn(mastery: int) -> void:
	if mastery < 0:
		g.team.forget()
	elif g.team.learned != mastery:
		g.team.learn(mastery, 10, 0)


## Shift+K: each press teaches every member all the spells of the schools its class can
## learn, and Perception, at skill 15, Normal, then Expert, then Master, with 2000 spell points and 50 of every
## statistic more; the fourth brings back the record the game starts with.
func _learning() -> void:
	var own: Array = g.team.members.map(func(m: Dictionary) -> Dictionary: return m.duplicate(true))
	# Which schools (0 Fire ... 8 Dark) a Paladin, an Archer, a Cleric and a Sorcerer can learn.
	var schools := [[4, 5, 6], [0, 1, 2, 3], [4, 5, 6, 7, 8], [0, 1, 2, 3, 7, 8]]
	# The full points 50 of every statistic give them: 8 or 7 steps of the game's table of
	# bonuses, times what their class has of them a level.
	var more_hp := [24, 24, 16, 16]
	var more_sp := [8, 8, 21, 21]
	for press in 3:
		g._unhandled_input(_key(KEY_K))
		var word: String = MASTERIES[press]
		var right := true
		for n in 4:
			var m: Dictionary = g.team.members[n]
			for school in 9:
				var can: bool = schools[n].has(school)
				right = right and m.skills[12 + school].map(func(v) -> int: return int(v)) == ([15, press] if can else [0, 0])
				for k in range(1, 12):
					right = right and m.spells.has(school * 11 + k) == can
			right = right and m.skills[Member.PERCEPTION] == [15, press]
			for k in range(12) + range(21, 26) + range(27, 31):
				right = right and m.skills[k] == own[n].skills[k]
		_check("press %d of Shift+K: every member knows Perception and all the spells of its class's schools at %s 15, no other skill has changed, and the status bar says so (%s)" % [
			press + 1, word, g.last_message], right and g.last_message.contains(word + " 15"))
		_check("and has 50 more of every statistic, and with that and 2000 more its full spell points and hit points (%s; %s)" % [
			g.team.members.map(func(m: Dictionary) -> Array: return [m.sp, m.hp]), g.team.describe(1)[1]], range(4).all(func(n: int) -> bool:
				var m: Dictionary = g.team.members[n]
				return (range(7).all(func(k: int) -> bool: return Member.stat(m, g.team.rules, k) == Member.stat(own[n], g.team.rules, k) + 50)
					and int(m.full_sp) == int(own[n].full_sp) + 2000 + more_sp[n] and int(m.sp) == int(m.full_sp)
					and int(m.full_hp) == int(own[n].full_hp) + more_hp[n] and int(m.hp) == int(m.full_hp))))
	g.team.members[0].hp = 1        # one it leaves on its feet, though he loses more than he has
	g._unhandled_input(_key(KEY_K))
	_check("the fourth press brings back the record they started with, and fells nobody (%s)" % g.last_message, range(4).all(func(n: int) -> bool:
		return ["skills", "spells", "bonus", "full_sp", "sp", "full_hp"].all(func(k: String) -> bool: return g.team.members[n][k] == own[n][k]))
		and g.team.members.map(func(m: Dictionary) -> int: return int(m.hp)) == [1, int(own[1].hp), int(own[2].hp), int(own[3].hp)])
	g.team.members[0].hp = own[0].hp


## A living creature of the game's kind `kind` shown as a model with a skeleton, with a
## clear view from `metres` away towards the party's side, or null.
func _model(kind: String, metres: float, used: Array, room := 3.0) -> RefCounted:
	var all: Array = herd.all.filter(func(c) -> bool:
		return c.kind.get("name", "") == kind and herd.alive(c) and c.sprite == null and not used.has(c))
	all.sort_custom(func(a, b) -> bool: return a.place.distance_to(g.player.global_position) < b.place.distance_to(g.player.global_position))
	for c in all:
		if not c.clips.has("flinch"):       # its standing model has no skeleton; its clips' do
			continue
		for turn in 8:
			var away := Vector3(sin(turn * TAU / 8.0), 0.0, cos(turn * TAU / 8.0))
			var spot: Vector3 = g.level.on_ground(c.place + away * (metres + c.radius))
			if absf(spot.y - c.place.y) < 1.5 and g.level.sees(spot + Vector3(0.0, 1.0, 0.0), herd.middle(c)) \
					and _alone(c, spot, room):
				_stand_at(spot, c)
				return c
	return null


## Nobody else within `room` metres of the creature, near `spot`, or in the way between them.
func _alone(c, spot: Vector3, room := 3.0) -> bool:
	for o in herd.all:
		if o == c or not herd.alive(o):
			continue
		var line := Geometry3D.get_closest_point_to_segment(o.place, spot, c.place)
		if o.place.distance_to(c.place) < room or o.place.distance_to(spot) < 4.0 or o.place.distance_to(line) < 1.5:
			return false
	return true


func _stand_at(spot: Vector3, c) -> void:
	var to: Vector3 = c.place - spot
	g.player.global_position = spot + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(-to.x, -to.z), 0.0)
	g.player.camera.rotation = Vector3(-atan2(1.0, Vector2(to.x, to.z).length()), 0.0, 0.0)
	g.player.reset_physics_interpolation()


func _ready_party() -> void:
	for m in g.team.members:
		m.hp = m.full_hp
		m.conditions.fill(0.0)
		m.recovery = 0.0
		m.armageddons = 0
	g.team.choose(4)


## Everyone lives through the spells of the checks that follow.
func _sturdy() -> void:
	for c in herd.all:
		if herd.alive(c):
			c.hp = 5000
	for m in g.team.members:
		m.hp = 5000


## The school of `spell`: 0 Fire ... 8 Dark, eleven spells each.
func _school(spell: int) -> int:
	return (spell - 1) / 11


## Who casts `spell` here: Serena those of Spirit, Mind and Body, Zoltan the others.
func _caster(spell: int) -> int:
	return SERENA if _school(spell) in [4, 5, 6] else ZOLTAN


## The caster of `spell`, ready and with all its spell points, or `points` of them, casts it
## as a player does: C, a click on the tab of the spell's school, and two on the spell.
func _cast(spell: int, points := -1) -> void:
	var m: Dictionary = g.team.members[_caster(spell) - 1]
	m.sp = m.full_sp if points < 0 else points
	m.recovery = 0.0
	g.team.choose(_caster(spell))
	g.sounds.heard.clear()
	g.last_message = ""
	g._unhandled_input(_key(KEY_C, false))
	_click_book(TAB + TAB_STEP * _school(spell))
	_click_book(SPELLS[spell][1])
	_click_book(SPELLS[spell][1])


## One missile is in the air: `object`, at `speed` metres a second.
func _one_flies(object: int, speed: float) -> bool:
	return cb.missiles.size() == 1 and int(cb.missiles[0].object) == object and absf(cb.missiles[0].velocity.length() - speed) < 0.01


## Wait until the missiles of the cast are gone and their explosions shown; the objects
## of every explosion that appeared, with where.
func _until_quiet(limit: int, each := Callable()) -> Array:
	var seen := {}
	var out: Array = []
	var waited := 0
	while (not cb.missiles.is_empty() or not cb.bursts.is_empty()) and waited < limit:
		for b in cb.bursts:
			if is_instance_valid(b.node) and not seen.has(b.node):
				seen[b.node] = true
				out.append(b.node.global_position)
				if each.is_valid():
					each.call(b.node.global_position)
		await physics_frame
		waited += 1
	return out


func _fireball() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(12.0, [])
	if gob == null:
		return
	gob.hp = 500        # it lives through it, to be pushed
	var was: Vector3 = gob.place
	var from: Vector3 = g.player.global_position
	_cast(6)
	var flying: bool = cb.missiles.size() == 1 and int(cb.missiles[0].object) == 1050
	var speed: float = cb.missiles[0].velocity.length() if flying else 0.0
	await _frames(6)
	await _snap("spells_fireball")
	var booms := await _until_quiet(FLIGHT)
	await _snap("spells_fireball_burst")
	_check("Zoltan casts a Fireball: object 1050 flies at 40 m/s (%.1f) with the spell's sound 10050" % speed,
		flying and absf(speed - 40.0) < 0.01 and g.sounds.heard.has(10050))
	_check("it bursts on the Goblin: explosion 1051 there, with sound 10051 (%s)" % [booms],
		booms.size() == 1 and booms[0].distance_to(herd.middle(gob)) < 1.5 and g.sounds.heard.has(10051))
	var lost: int = 500 - gob.hp
	_check("it takes 1-6 for each point of skill, 10-60 (%d), and the line says so (%s)" % [lost, g.last_message],
		lost >= 10 and lost <= 60 and g.last_message.begins_with("Fireball hits"))
	await _frames(90)
	var moved: Vector3 = gob.place - was
	var away: Vector3 = Vector3(was.x - from.x, 0.0, was.z - from.z).normalized()
	_check("the burst pushes it away from the party and the push dies away: %.2f m on, %.2f m aside, push now %.2f m/s" % [
		moved.dot(away), (moved - away * moved.dot(away)).length(), gob.push.length()],
		moved.dot(away) > 0.3 and moved.dot(away) < 2.0 and gob.push.length() < 0.1)
	_check("it stands on the ground again (%.2f m above it)" % _over_ground(gob.place), absf(_over_ground(gob.place)) < 0.15)


## How missile or explosion `node` is shown: "GAME", "REDRAWN" or "EFFECT".
func _look_of(node: Node3D) -> String:
	return Missile.Look.keys()[node.look]


## The look of `node` in high resolution, after Shift+T, and after Shift+T again.
func _looks(node: Node3D) -> Array:
	var out := [_look_of(node)]
	for press in 2:
		g._unhandled_input(_key(KEY_T))
		await process_frame
		await process_frame
		out.append(_look_of(node))
	return out


## Spells are shown in high resolution from the start, and Shift+T switches them to the
## game's own pictures and back along with the textures, also what is in the air.  A Fireball
## and its explosion are drawn as fire, and the explosion lasts the game's 6 pictures of 8
## ticks; Rock Blast's boulder has redrawn pictures.  A crossbow's arrow has neither and stays
## the game's.
func _hd_look() -> void:
	_ready_party()
	_learn(2)
	if await _place_goblin(12.0, []) == null:
		return
	_check("the viewer starts in high resolution", Level.hd_textures)
	_cast(6)
	await _frames(2)
	var looks := await _looks(cb.missiles[0].node)
	_check("a Fireball in the air is drawn as fire, by the game's picture after Shift+T, and as fire again (%s)" % [looks],
		looks == ["EFFECT", "GAME", "EFFECT"])
	while cb.bursts.is_empty() and not cb.missiles.is_empty():
		await process_frame
	var lasts: float = cb.bursts[0].left
	looks = await _looks(cb.bursts[0].node)
	_check("and so is its explosion (%s)" % [looks], looks == ["EFFECT", "GAME", "EFFECT"])
	_check("which lasts the game's 48 ticks (%.3f s)" % lasts, absf(lasts - 0.375) < 0.02)
	await _until_quiet(FLIGHT)
	_cast(41)
	await _frames(2)
	looks = await _looks(cb.missiles[0].node)
	_check("Rock Blast's boulder has redrawn pictures, and the game's after Shift+T (%s)" % [looks], looks == ["REDRAWN", "GAME", "REDRAWN"])
	cb.clear()
	g.team.choose(2)
	g._unhandled_input(_key(KEY_Q, false))
	await _frames(2)
	looks = await _looks(cb.missiles[0].node)
	_check("the arrow of Alexis's crossbow stays the game's (%s)" % [looks], looks == ["GAME", "GAME", "GAME"])
	cb.clear()
	_every_look()


## Everything the built spells send and leave behind, their shards too, has a look in high
## resolution, at every moment of its animation and from every side; but Prismatic Light
## shows nothing, and what strikes at once sends nothing.
func _every_look() -> void:
	var plain: Array = []
	var seen := 0
	for spell in g.spells.BUILT:
		if g.spells.BUILT[spell].get("cast") == g.spells.Cast.ACTIVE:       # it lasts, and sends nothing
			continue
		# Armageddon's own object is never seen; the rocks it throws up are Rock Blast's.
		var objects: Array = [int(g.spells.entry(spell).object) if spell != 98 else cb.Armageddon.ROCK, g.spells.shard(spell)]
		for object in objects.duplicate():
			objects.append(int(cb._object(object).get("explosion", 0)))
		for object in objects:
			var listed: Dictionary = cb._object(object)
			if listed.is_empty() or listed.views[0][0].is_empty():
				continue
			seen += 1
			var node := Missile.new()
			node.setup(listed, g.level)
			node.position = g.player.global_position + Vector3(0.0, 1.0, -3.0)
			g.level.add_child(node)
			for side in 8:
				for k in ceili(node.lasts() / 0.0625):
					node.turn(Vector3.FORWARD.rotated(Vector3.UP, side * TAU / 8.0), 0.0625)
					if _look_of(node) == "GAME" and not plain.has([g.spells.entry(spell).name, node.picture]):
						plain.append([g.spells.entry(spell).name, node.picture])
			node.free()
	_check("all %d things the built spells show have a look in high resolution (without: %s)" % [seen, plain], seen > 60 and plain.is_empty())


## A Weak caster's Fireball does a creature half the damage of the same roll (0x4318d4).
func _weak_caster() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(12.0, [], 8.0)     # nobody else in the burst, whose dice would come first
	if gob == null:
		return
	var spot: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var look: Vector3 = g.player.camera.rotation
	var done: Array = []
	for weak in [false, true]:
		if weak:
			g.team.begin(4, g.team.WEAK, g.time)
		gob.hp = 500
		g.player.global_position = spot
		g.player.rotation = turn
		g.player.camera.rotation = look
		g.player.reset_physics_interpolation()
		await _frames(3)
		cb.rng.seed = 21
		_cast(6)
		await _until_quiet(FLIGHT)
		done.append(500 - int(gob.hp))
	_check("Weak, Zoltan's Fireball does the %s half the damage of the same roll (%d, then %d)" % [gob.title, done[0], done[1]],
		done[0] >= 10 and done[1] == done[0] / 2)
	_ready_party()


## A Goblin, or a Peasant where no Goblin will do, shown as a model `metres` away with nobody
## else within `room` metres of it; none of `used`, and the one a spell cast now goes to.
func _place_goblin(metres: float, used: Array, room := 3.0) -> RefCounted:
	var tried := used.duplicate()
	var gob = null
	while true:
		gob = _model("Goblin", metres, tried, room)
		if gob == null:
			gob = _model("Peasant", metres, tried, room)
		await _frames(3)
		if gob == null or cb.picked() == gob:
			break
		tried.append(gob)       # a cast would go to another in view, who is nearer
	_check("New Sorpigal has a creature shown as a model with a skeleton, alone, to cast at", gob != null)
	return gob


## A Goblin `metres` away that the party, once it stands still, aims at and has a clear
## shot at from where its missiles start, with nobody in the way and the ground well below.
## (Others may stand beside it: the Goblins here keep together.)
func _place_target(metres: float) -> RefCounted:
	var low := Vector3(0.0, cb.PARTY_HEIGHT / 3.0, 0.0)
	for gob in herd.all.filter(func(c) -> bool: return c.kind.get("name", "") == "Goblin" and herd.alive(c)):
		for turn in 16:
			var away := Vector3(sin(turn * TAU / 16.0), 0.0, cos(turn * TAU / 16.0))
			var spot: Vector3 = g.level.on_ground(gob.place + away * metres)
			if absf(spot.y - gob.place.y) > 1.0 or not _clear_shot(spot + low, gob):
				continue
			_stand_at(spot, gob)
			await _frames(30)
			# Once more from where the party came to stand: a little beside the spot another of
			# the camp can be in the way.
			if g.player.global_position.distance_to(spot) < 0.3 and cb.picked() == gob and _clear_shot(cb.party_shoots_from(), gob):
				_check("New Sorpigal has a Goblin in the clear to shoot at, %.1f m off" % g.player.global_position.distance_to(gob.place), true)
				return gob
	_check("New Sorpigal has a Goblin in the clear to shoot at", false)
	return null


## Everyone but `who` is far under the ground, where nothing meets or sees them: the places they had,
## for _put_back().
func _only(who: Array) -> Dictionary:
	var homes := {}
	for c in herd.all:
		if not c in who:
			homes[c] = c.place
			c.place.y -= 500.0
	return homes


func _put_back(homes: Dictionary) -> void:
	for c in homes:
		c.place = homes[c]


## A place 1.5 m behind `was`, as seen along `ahead`, or beside it where a wall would shield who
## stands there from what bursts on the one at `was`.
func _behind(was: Vector3, ahead: Vector3) -> Vector3:
	var burst := was - ahead * 0.5 + Vector3(0.0, 0.8, 0.0)
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var spot := was + ahead.rotated(Vector3.UP, turn) * 1.5
		if g.level.sees(burst, spot + Vector3(0.0, cb.BLAST_SIGHT, 0.0), true):
			return spot
	return was + ahead * 1.5


## A missile from `from` reaches creature `c`: no wall, no bank and nobody else is in its way.
func _clear_shot(from: Vector3, c: RefCounted) -> bool:
	var to: Vector3 = herd.middle(c)
	return g.level.sees(from, to) and herd.aimed(from, to) == c and _clears_ground(from, to)


## The ground stays 0.2 m below the line a-b, looked at from above: a level ray goes
## through a steep bank of the high-resolution ground (level.sees() does), and a missile
## then stops inside it.
func _clears_ground(a: Vector3, b: Vector3) -> bool:
	var steps := ceili(a.distance_to(b) / 0.5)
	for i in steps:
		var p := a.lerp(b, float(i) / steps)
		var under: Dictionary = g.level.ray(p + Vector3(0.0, 8.0, 0.0), p - Vector3(0.0, 8.0, 0.0))
		if not under.is_empty() and under.position.y > p.y - 0.2:
			return false
	return true


func _ragdoll() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(10.0, [])
	if gob == null:
		return
	gob.hp = 1
	var gold := int(g.party.get("Gold", 0))
	_cast(6)
	await _until_quiet(FLIGHT)
	var thrown: bool = gob.ragdoll != null and gob.trunk != null and not herd.alive(gob)
	var start: Vector3 = gob.trunk.global_position if thrown else Vector3.ZERO
	await _frames(20)
	await _snap("spells_ragdoll_flying")
	if not _check("the Fireball kills it, and it falls as a ragdoll, not with its death clip (body %s)" % gob.body, thrown):
		return
	var rested: float = await _at_rest(gob)
	await _snap("spells_ragdoll_lying")
	var trunk: Vector3 = _bone_at(gob, "Hips")
	var high := _over_ground(trunk)
	_check("the ragdoll is thrown away from the burst and comes to rest on the ground (after %.1f s): trunk %.2f m above it, %.2f m from where it was" % [
		rested, high, Vector2(trunk.x - start.x, trunk.z - start.z).length()],
		rested > 0.0 and high < 0.6 and high > -0.2)
	_check("it is dead, and where it lies is where its trunk is (%.2f m apart)" % Vector2(gob.place.x - trunk.x, gob.place.z - trunk.z).length(),
		gob.state == herd.DEAD and Vector2(gob.place.x - trunk.x, gob.place.z - trunk.z).length() < 0.5)
	var size: Array = _leg(gob)
	_check("its limbs keep their length under the model's scale (thigh and shin %.3f of %.3f)" % [size[0], size[1]],
		size[1] > 0.0 and absf(size[0] - size[1]) < size[1] * 0.1)
	# Searched where it lies: the party walks up to it and clicks it, from 3 m.
	var away := Vector3(1.0, 0.0, 0.0)
	var spot: Vector3 = g.level.on_ground(gob.place + away * 3.0)
	g.player.global_position = spot + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(away.x, away.z), 0.0)
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _frames(3)
	var eye: Vector3 = g.player.camera.global_position
	var aim: Vector3 = gob.place + Vector3(0.0, 0.3, 0.0)
	g.player.camera.rotation.x = -atan2(eye.y - aim.y, Vector2(eye.x - aim.x, eye.z - aim.z).length())
	await _frames(2)
	await _snap("spells_ragdoll_close")
	g.use()
	_check("using the body where it lies searches it (%+d gold) and the body is gone" % (int(g.party.get("Gold", 0)) - gold),
		not herd.all.has(gob))


## A creature that no explosion kills falls as a ragdoll too.  Near the last of the parts, for it
## leaves two bodies and goes to another map and back, after which others stand elsewhere.
func _struck_down() -> void:
	_ready_party()
	var gob = await _place_target(3.0)
	if gob == null:
		return
	var party: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var stood: Vector3 = gob.place
	var long: float = herd._length(gob, "death", "die")
	herd.wound(gob, 9999)
	_check("a blow that kills a model creature makes it a ragdoll at once, dying for as long as its death clip (%.2f s of %.2f)" % [gob.left, long],
		gob.ragdoll != null and gob.trunk != null and gob.state == herd.DYING and gob.left == long and gob.body != "death")
	await _frames(20)
	await _snap("spells_struck_down_falling")
	var rested: float = await _at_rest(gob)
	await _snap("spells_struck_down_lying")
	var head: Vector3 = _bone_at(gob, "Head")
	_check("it comes to rest (after %.1f s) lying on the ground: its head %.2f m above it" % [rested, _over_ground(head)],
		rested > 0.0 and gob.state == herd.DEAD and _over_ground(head) < 0.6)
	var away := Vector3(stood.x - party.x, 0.0, stood.z - party.z).normalized()
	_check("it fell away from the party (its head %.2f m that way)" % away.dot(head - stood), away.dot(head - stood) > 0.0)
	var lowest := _held_over_ground(gob)
	_check("the scimitar in its hand lies on the ground, not in it (its lowest point %.2f m above it)" % lowest, lowest > -0.2 and lowest < 0.6)
	# The physics has let go of it, and nothing moves it any more.
	await _frames(60)
	_check("it lies still, and the physics has let go of it (%.3f m)" % _bone_at(gob, "Head").distance_to(head),
		gob.ragdoll == null and gob.trunk == null and _bone_at(gob, "Head").distance_to(head) < 0.001)
	# One that falls through the ground lies where it was, as its death clip ends.
	var lost = await _place_goblin(3.0, [gob])
	if lost != null:
		herd.wound(lost, 9999)
		await _frames(10)
		var last: Vector3 = lost.place
		# All of it: the trunk alone would be pulled back up by its limbs.
		for pb: PhysicalBone3D in lost.ragdoll.get_children():
			var under := Transform3D(pb.global_basis, pb.global_position - Vector3(0.0, 4.0, 0.0))
			PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, under)
		await _frames(5)
		_check("one whose body gets under the ground lies where it was, as its death clip ends (body %s, %.2f m off)" % [lost.body, lost.place.distance_to(last)],
			lost.ragdoll == null and lost.body == "death" and lost.place.distance_to(last) < 0.3)
	var entry: Array = gob.entry
	await _go_to("d01")
	await _go_to("oute3")
	var back = herd.of(entry)
	if back == null:        # the entry is made anew for the same kept record
		for c in herd.all:
			if is_same(c.kept, entry[2]):
				back = c
	if _check("the party comes back to the map: the body is there", back != null and back.state == herd.DEAD and back.ragdoll == null):
		_check("and it lies as it was left (its head %.3f m from where it was)" % _bone_at(back, "Head").distance_to(head),
			_bone_at(back, "Head").distance_to(head) < 0.02)
	_everyone_home(party, turn)
	_ready_party()


## Wait until the ragdoll of creature `c` has come to rest: the seconds that took, or -1.
func _at_rest(c) -> float:
	var waited := 0
	while c.ragdoll != null and waited < 720:
		await physics_frame
		waited += 1
	return c.limp_for if c.kept.has("lies") else -1.0


## Where the bone of creature `c` whose name ends so is.
func _bone_at(c, named: String) -> Vector3:
	var sk: Skeleton3D = herd._skeleton(c, c.body)
	for b in sk.get_bone_count():
		if sk.get_bone_name(b).ends_with(named):
			return sk.global_transform * sk.get_bone_global_pose(b).origin
	return Vector3.INF


## How far the lowest point of what the hands of creature `c` hold is above the ground there; INF
## if they hold nothing.
func _held_over_ground(c) -> float:
	var sk: Skeleton3D = herd._skeleton(c, c.body)
	var held: Dictionary = herd._hands.get(c.clips[c.body].scene, {})
	var lowest := INF
	for bone: int in held:
		for p: Vector3 in held[bone]:
			var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(bone) * p
			lowest = minf(lowest, _over_ground(at))
	return lowest


## The length of a thigh and a shin of creature `c` as it is shown, and at rest in the model.
func _leg(c) -> Array:
	var sk: Skeleton3D = herd._skeleton(c, c.body)
	var up := -1
	var low := -1
	for b in sk.get_bone_count():
		if sk.get_bone_name(b).ends_with("LeftUpLeg"):
			up = b
		elif sk.get_bone_name(b).ends_with("LeftLeg"):
			low = b
	if up < 0 or low < 0:
		return [0.0, 0.0]
	var foot: int = sk.get_bone_children(low)[0]
	var long := func(at: Callable) -> float:
		return (at.call(up).origin.distance_to(at.call(low).origin) + at.call(low).origin.distance_to(at.call(foot).origin)) * sk.global_basis.get_scale().x
	return [long.call(sk.get_bone_global_pose), long.call(sk.get_bone_global_rest)]


func _party_in_blast() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(2.0, [])
	if gob == null:
		return
	gob.hp = 500
	var t: RefCounted = g.team
	for m in t.members:
		m.hp = 200      # they live through it, so what it takes shows
	t.members[3].hp = 1     # but the fourth falls
	var cast: float = g.time
	_cast(6)
	await _until_quiet(FLIGHT)
	var hurt: Array = t.members.slice(0, 3).map(func(m: Dictionary) -> int: return 200 - int(m.hp))
	_check("a Fireball that bursts 2 m from the party hurts every member too (%s)" % [hurt],
		hurt.all(func(h: int) -> bool: return h >= 10 and h <= 60))
	var fell: int = t.worst(4)
	var when: float = t.since(4, fell) if fell != t.GOOD else 0.0
	_check("the member it takes below 1 hit point falls Unconscious or Dead at the clock's time of the burst (%s at %.2f; cast at %.2f, now %.2f)" % [
		t.word(fell), when, cast, g.time], fell in [t.UNCONSCIOUS, t.DEAD] and when >= cast and when <= g.time)
	# Serena resists Fire: of twenty bursts she takes a quarter, more or less (0x47f670).
	_ready_party()
	t.members[2].resistances[g.team.rules.resistances.find("Fire")] = 255
	for m in t.members:
		m.hp = 5000
	for k in 20:
		cb._burst({object = 1050, spell = 6, skill = 10, member = ZOLTAN}, gob.place)
	var lost: Array = t.members.map(func(m: Dictionary) -> int: return 5000 - int(m.hp))
	_check("with Fire resistance 255 Serena takes less than half of what each of the others does from twenty bursts (%s)" % [lost],
		lost[2] > 0 and [0, 1, 3].all(func(k: int) -> bool: return lost[k] >= 200 and lost[k] <= 1200 and lost[2] * 2 < lost[k]))
	# Nor does a burst touch those a rest cannot help (0x430c73).
	_ready_party()
	t.begin(1, t.STONED, g.time)
	t.begin(2, t.ERADICATED, g.time)
	for m in t.members:
		m.hp = 5000
	cb._burst({object = 1050, spell = 6, skill = 10, member = ZOLTAN}, gob.place)
	lost = t.members.map(func(m: Dictionary) -> int: return 5000 - int(m.hp))
	_check("a burst hurts neither a Stoned member nor an Eradicated one (%s)" % [lost], lost[0] == 0 and lost[1] == 0 and lost[2] > 0 and lost[3] > 0)
	cb.clear()
	_ready_party()


func _meteors() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_goblin(30.0, [])
	if gob == null:
		return
	gob.hp = 5000
	var hp: int = gob.hp
	_cast(9)
	var count: int = cb.missiles.filter(func(mi) -> bool: return int(mi.object) == 1080).size()
	var high: float = cb.missiles.map(func(mi) -> float: return mi.at.y - gob.place.y).min() if count > 0 else 0.0
	var falling := false
	await _frames(30)
	await _snap("spells_meteors")
	for mi in cb.missiles:
		falling = falling or mi.velocity.y < -10.0
	# From each burst to the edge of its reach, from the Goblin then; below 0 within it.  A wall
	# shields it from any (it may stand by a house).
	var gaps: Array = []
	var booms := await _until_quiet(600, func(at: Vector3) -> void:
		var sees: bool = cb._sees_burst(gob.place + Vector3(0.0, cb.BLAST_SIGHT, 0.0), at)
		gaps.append(herd.middle(gob).distance_to(at) - 5.12 - float(gob.radius) if sees else INF))
	await _snap("spells_meteors_burst")
	_check("Meteor Shower: a Master's 16 meteors (object 1080), from at least 25 m above the target (%d, lowest %.1f m), with sound 10080" % [count, high],
		count == 16 and high >= 24.5 and g.sounds.heard.has(10080))
	_check("they fall faster on their way (gravity: more than 10 m/s down after half a second)", falling)
	var on_ground := booms.filter(func(p: Vector3) -> bool: return absf(_over_ground(p)) < 0.6)
	var near := booms.filter(func(p: Vector3) -> bool: return Vector2(p.x - gob.place.x, p.z - gob.place.z).length() < 8.0)
	_check("all 16 burst on the ground (%d), around the target (%d within 8 m), each with sound 10081" % [on_ground.size(), near.size()],
		booms.size() == 16 and on_ground.size() == 16 and near.size() == 16 and g.sounds.heard.has(10081))
	# (Each hit pushes it, so whether one at the very edge of the reach counts is not sure.)
	var inside := gaps.filter(func(gap: float) -> bool: return gap < -0.5).size()
	var edge := gaps.filter(func(gap: float) -> bool: return gap < 0.5).size()
	_check("the Goblin under them is hurt, 18 for each meteor that bursts within its reach and sight (%d, %d within it, %d more at its edge)" % [hp - gob.hp, inside, edge - inside],
		inside > 0 and (hp - gob.hp) % 18 == 0 and hp - gob.hp >= 18 * inside and hp - gob.hp <= 18 * edge)
	# With nobody in view they fall 2048 units before the party, though it looks at the sky.
	_ready_party()
	g.player.camera.rotation.x = 1.4
	await _frames(3)
	var nobody: bool = cb.picked() == null
	_cast(9)
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var first: Vector3 = cb.missiles[0].at - g.player.global_position if not cb.missiles.is_empty() else Vector3.ZERO
	_check("cast at nobody they fall 20.48 m before the party (%.2f m, %.2f m aside)" % [first.dot(ahead), (first - ahead * first.dot(ahead)).x],
		nobody and absf(first.dot(ahead) - 20.48) < 0.01 and Vector2(first.x, first.z).distance_to(Vector2(ahead.x, ahead.z) * 20.48) < 0.01)
	await _until_quiet(600)


func _creature_missile() -> void:
	var gob = herd.all.filter(func(c) -> bool: return herd.alive(c))[0]
	# Down onto the ground 4 m before the party, clear of its body (a bolt that meets the
	# party bursts there instead).
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var high: Vector3 = g.player.global_position + Vector3(ahead.x, 0.0, ahead.z).normalized() * 4.0 + Vector3(0.0, 2.0, 0.0)
	var wall: Dictionary = g.level.ray(high, high + Vector3(0.0, -10.0, 0.0))
	cb.launch(520, high, wall.get("position", high - Vector3(0.0, 10.0, 0.0)), {creature = gob, index = 0})
	var booms := await _until_quiet(FLIGHT)
	_check("a creature's fire bolt (520) that hits the ground turns into its explosion (521) there (%s)" % [booms],
		booms.size() == 1 and booms[0].distance_to(wall.get("position", Vector3.INF)) < 0.5)


## Roderick, who starts with Spirit Arrow alone, casts it as a player does: C opens the
## Spellbook at the Spirit page, a click selects the spell, the next one casts it.
func _spirit_arrow() -> void:
	_ready_party()
	_learn(-1)
	var gob = await _place_target(8.0)
	if gob == null or not _check("the build has the Spellbook", g.get("spellbook") != null):
		return
	gob.hp = 500
	var m: Dictionary = g.team.members[RODERICK - 1]
	m.sp = 7
	g.team.choose(RODERICK)
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_C, false))
	_check("C opens the Spellbook at %s's %s page, which shows %s; the world stands still" % [
		m.name, g.spellbook.school_name(), g.spellbook.shown()],
		g.spellbook.visible and g.spellbook.school_name() == "Spirit" and g.spellbook.shown() == ["Spirit Arrow"]
		and g._world.process_mode == Node.PROCESS_MODE_DISABLED)
	_click_book(SPIRIT_ARROW_AT)
	_check("a click on Spirit Arrow selects it: the book stays open and nothing is cast",
		g.spellbook.visible and g.spellbook.selected == 45 and cb.missiles.is_empty() and int(m.sp) == 7)
	_click_book(SPIRIT_ARROW_AT)
	_check("a second click closes the book and casts it: 7 spell points to %d, recovery of %.0f" % [m.sp, m.recovery / POINT],
		not g.spellbook.visible and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and int(m.sp) == 6 and is_equal_approx(m.recovery / POINT, 90.0))
	_check("object 5000 flies, at 40 m/s, with the spell's sound 14000 (%s)" % [g.sounds.heard],
		_one_flies(5000, 40.0) and g.sounds.heard.has(14000))
	await _until_quiet(FLIGHT)
	# What it does to the Goblin, over many casts: AC 6, no resistance.  Roderick's Accuracy
	# 15 and Spirit Magic 1 hit it with 22 of 38 rolls from this near.
	var was: Vector3 = gob.place
	var hits: Array = []
	var misses := 0
	var said := true
	var sounded := true
	var booms := 0
	for i in 40:
		booms += (await _cast_at(gob, was)).size()
		var lost: int = 500 - gob.hp
		sounded = sounded and g.sounds.heard.has(14001)
		if lost > 0:
			hits.append(lost)
			said = said and g.last_message == "Spirit Arrow hits Goblin for %d points" % lost
		else:
			misses += 1
			said = said and g.last_message == ""
	_check("of 40, %d hit and %d miss (22 in 38 should hit)" % [hits.size(), misses], hits.size() >= 13 and hits.size() <= 33)
	_check("a hit does 1-6 (%s), and the status bar says so in the game's words; a miss does and says nothing" % [hits],
		hits.min() == 1 and hits.max() == 6 and said)
	_check("wherever it stops it is gone with sound 14001, and no explosion (%d)" % booms, sounded and booms == 0)
	var resist: Dictionary = herd.kind(gob).resist
	resist.magic = 200
	var hurt := 0
	for i in 12:
		await _cast_at(gob, was)
		hurt += 500 - gob.hp
	_check("a creature immune to Magic takes nothing (%d in 12 casts)" % hurt, hurt == 0 and g.last_message == "")
	resist.magic = 100
	hurt = 0
	for i in 24:
		await _cast_at(gob, was)
		hurt += 500 - gob.hp
	# Each hit is halved up to four times, each time with 100 rolls in 130: 16 on average, where 49 is without.
	_check("a resistance of 100 takes most of it away (%d in 24 casts)" % hurt, hurt > 0 and hurt < 35)
	resist.magic = 0
	# From afar it hits as often: the game's range classes are not for the party's spells.
	gob = await _place_target(30.0)
	if gob == null:
		return
	was = gob.place
	var far := 0
	for i in 16:
		await _cast_at(gob, was)
		far += int(gob.hp < 500)
	_check("from 30 m it hits as often as from 8 m (%d of 16)" % far, far >= 4 and far <= 14)


## Roderick, ready and with his 7 points, casts Spirit Arrow from the Spellbook at `gob`,
## which has 500 hit points and stands at `place`; wait until it has landed.  The places of
## the explosions, if any.
func _cast_at(gob: RefCounted, place: Vector3) -> Array:
	gob.place = place
	gob.push = Vector3.ZERO
	gob.hp = 500
	_cast_with(7)
	return await _until_quiet(FLIGHT)


## What stops a cast from the Spellbook, and what one costs at each mastery.
func _refusals() -> void:
	_ready_party()
	_learn(-1)
	var m: Dictionary = g.team.members[RODERICK - 1]
	# [mastery of Spirit Magic, spell points before, after, recovery]: MM6.exe's table (0x4bdd6e)
	for row in [[0, 1, 0, 90.0], [1, 7, 6, 80.0], [2, 0, 0, 80.0]]:
		m.skills[16] = [1, row[0]]
		_cast_with(row[1])
		_check("at %s it costs %d spell points and a recovery of %.0f" % [MASTERIES[row[0]], row[1] - m.sp, m.recovery / POINT],
			cb.missiles.size() == 1 and int(m.sp) == row[2] and is_equal_approx(m.recovery / POINT, row[3]))
		await _until_quiet(FLIGHT)
	m.skills[16] = [1, 0]
	_cast_with(0)
	_check("with no spell points nothing is cast and nothing spent, and the status bar says \"%s\" (%d points, recovery %.0f)" % [
		g.last_message, m.sp, m.recovery / POINT],
		not g.spellbook.visible and cb.missiles.is_empty() and int(m.sp) == 0 and m.recovery == 0.0
		and g.team.selected == RODERICK and g.last_message == "Not enough spell points" and not g.sounds.heard.has(14000))
	m.sp = 7
	for who in [["recovering", -1, 1.0], ["asleep", g.team.ASLEEP, 0.0], ["unconscious", g.team.UNCONSCIOUS, 0.0],
			["dead", g.team.DEAD, 0.0]]:
		g.team.cure(RODERICK)
		if who[1] >= 0:
			g.team.begin(RODERICK, who[1], g.time)
		m.recovery = who[2]
		g.team.selected = RODERICK
		g._unhandled_input(_key(KEY_C, false))
		_check("a member who is %s cannot cast: the Spellbook stays shut" % who[0],
			not g.spellbook.visible and not g.spells.member_casts(RODERICK, 45) and cb.missiles.is_empty() and int(m.sp) == 7)
	_ready_party()
	# Zoltan's Torch Light, the first spell of the Fire page (198, 32), is not built yet.
	var zoltan: Dictionary = g.team.members[3]
	zoltan.sp = 22
	g.team.choose(4)
	g._unhandled_input(_key(KEY_C, false))
	_click_book(Vector2(248.0, 62.0))
	_click_book(Vector2(248.0, 62.0))
	_check("a spell the viewer does not have yet costs nothing and says so (%s)" % g.last_message,
		not g.spellbook.visible and int(zoltan.sp) == 22 and zoltan.recovery == 0.0 and g.last_message.begins_with("Torch Light"))


## The sound of `spell` when it is cast; the next one is its missile's where it stops.
func _sound(spell: int) -> int:
	return 10000 + 1000 * _school(spell) + 10 * ((spell - 1) % 11)


## What `spell` costs its caster at `mastery`, and how many missiles it sends.
func _cost(spell: int, mastery: int) -> void:
	_learn(mastery)
	_cast(spell)
	var m: Dictionary = g.team.members[_caster(spell) - 1]
	var costs: Array = SPELLS[spell][2][mastery]
	var sends: int = MISSILES.get(spell, [1, 1, 1])[mastery]
	_check("%s at %s costs %d spell points and a recovery of %.0f, with %d missiles and sound %d" % [SPELLS[spell][0],
		MASTERIES[mastery], m.full_sp - m.sp, m.recovery / POINT, cb.missiles.size(), _sound(spell)],
		int(m.full_sp) - int(m.sp) == costs[0] and is_equal_approx(m.recovery / POINT, costs[1])
		and cb.missiles.size() == sends and g.sounds.heard.has(_sound(spell)))


## What each of Fire's attack spells and Starburst costs at each mastery, and that Inferno is
## refused outdoors (its costs are _indoors()').
func _costs() -> void:
	_ready_party()
	for spell in [2, 4, 6, 7, 8, 9, 11, 22]:
		for mastery in 3:
			_sturdy()
			_cost(spell, mastery)
			await _until_quiet(600)
	_refused(10, "Can't cast Inferno outdoors!")
	_refused(84, "Can't cast Prismatic Light outdoors!")
	_ready_party()


## What each spell outside Fire whose missiles leave the party costs at each mastery, and from
## how high they leave: half of the party's 1.75 m for five of them (0x42322d, 0x4294e0), a
## third for the others.
func _other_costs() -> void:
	_ready_party()
	for spell in [13, 15, 18, 20, 24, 26, 28, 30, 32, 35, 37, 39, 41, 43, 44, 58, 65, 70, 76, 82, 87, 90, 92, 97]:
		var high := 0.875 if spell in [30, 39, 76, 90, 92] else 0.5833
		var from: Array = []
		for mastery in 3:
			_cost(spell, mastery)
			from += cb.missiles.map(func(mi) -> float: return mi.at.y - g.player.global_position.y)
			cb.clear()
		_check("%s leaves from %.2f m above the party's feet (%s)" % [SPELLS[spell][0], high, from],
			from.size() >= 3 and from.all(func(h: float) -> bool: return absf(h - high) < 0.001))
	_ready_party()


## Zoltan's `spell` is refused with `line` and the sound of a failed spell, and costs nothing.
func _refused(spell: int, line: String) -> void:
	_cast(spell)
	var m: Dictionary = g.team.members[ZOLTAN - 1]
	_check("%s is refused (%s) with sound 209, and costs neither spell points nor recovery" % [SPELLS[spell][0], g.last_message],
		g.last_message == line and g.sounds.heard.has(209) and not g.sounds.heard.has(_sound(spell))
		and cb.missiles.is_empty() and cb.bursts.is_empty() and int(m.sp) == int(m.full_sp) and m.recovery == 0.0)


## Flame Arrow, Magic Arrow and Blades must roll to hit, as Spirit Arrow does.  The two
## arrows do the same whatever the skill.
func _flame_arrow() -> void:
	await _rolls_to_hit([[2, 1010, 35, 1, 8, "fire"]])


func _magic_arrow_and_blades() -> void:
	await _rolls_to_hit([[35, 4010, 35, 3, 8, "phys"], [39, 4050, 30, 10, 50, "phys"]])


## Each spell of `rows` is one missile that must roll to hit and is gone where it stops:
## [spell, object, metres a second, what it does at skill 10: least, most; its kind of damage].
func _rolls_to_hit(rows: Array) -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	_sturdy()
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	for r in kind.resist:
		kind.resist[r] = 0
	var was: Vector3 = gob.place
	for row in rows:
		var name: String = SPELLS[row[0]][0]
		# Zoltan's Accuracy 13 adds nothing and his skill 50: 65 of 90 rolls hit armour class 60.
		kind.ac = 60
		var hits: Array = []
		var misses := 0
		var flew := true
		for i in 40:
			gob.place = was
			gob.hp = 5000
			_cast(row[0])
			flew = flew and _one_flies(row[1], row[2])
			flew = (await _until_quiet(FLIGHT)).is_empty() and flew and g.sounds.heard.has(_sound(row[0]) + 1)
			if gob.hp < 5000:
				hits.append(5000 - int(gob.hp))
			else:
				misses += 1
		_check("%s is object %d at %d m/s, and is gone where it stops with sound %d and no explosion" % [name, row[1], row[2], _sound(row[0]) + 1], flew)
		_check("of 40 at armour class 60, %d hit and %d miss (65 in 90 should hit)" % [hits.size(), misses], hits.size() >= 20 and misses >= 3)
		var mean: float = hits.reduce(func(a: int, b: int) -> int: return a + b, 0) / maxf(hits.size(), 1.0)
		var middle: float = (row[3] + row[4]) / 2.0
		# (That is three standard deviations of the average of twenty hits.)
		_check("a hit does %d-%d at skill 10 (%s, %.1f on average)" % [row[3], row[4], hits, mean],
			not hits.is_empty() and hits.min() >= row[3] and hits.max() <= row[4] and absf(mean - middle) <= maxf(middle * 0.1, 1.2))
		kind.ac = 0
		await _spares(row[0], gob, was, row[5])
	kind.merge(keep, true)
	_ready_party()


## `spell` hurts `gob`, at `place`, but once it is immune to the spell's `damage_kind` the
## same casts do nothing to it.
func _spares(spell: int, gob: RefCounted, place: Vector3, damage_kind := "fire") -> void:
	var resist: Dictionary = herd.kind(gob).resist
	var lost: Array = []
	for much in [0, 200, 200]:
		resist[damage_kind] = much
		gob.place = place
		gob.hp = 5000
		_cast(spell)
		await _until_quiet(600)
		lost.append(5000 - int(gob.hp))
	_check("%s does nothing to a creature immune to its kind, %s (%d before it was, then %d and %d)" % [SPELLS[spell][0], damage_kind, lost[0], lost[1], lost[2]],
		lost[0] > 0 and lost[1] == 0 and lost[2] == 0)
	resist[damage_kind] = 0


## Fire Bolt and Incinerate: one missile that always hits, and hurts the one creature it
## stops on.  And neither they nor a Fireball or a meteor hurt a creature immune to Fire.
func _one_target() -> void:
	await _hit_one([[4, 1030, 40, 10, 40, 25.0, true, "fire"], [11, 1100, 40, 25, 165, 95.0, false, "fire"]], [6, 9])


## The spells of the other schools that do as Fire Bolt does, with the damage of 0x47f0a0.
func _one_target_air_water() -> void:
	await _hit_one([[13, 2010, 40, 2, 6, 4.0, true, "elec"], [18, 2060, 40, 10, 80, 45.0, true, "elec"],
		[20, 2080, 40, 20, 110, 65.0, true, "phys"], [24, 3010, 40, 2, 6, 4.0, true, "cold"],
		[28, 3050, 40, 10, 70, 40.0, true, "cold"], [30, 3070, 40, 9, 89, 49.0, true, "poison"]])


func _one_target_others() -> void:
	await _hit_one([[37, 4030, 40, 15, 35, 25.0, true, "phys"], [58, 6020, 40, 15, 25, 20.0, true, "magic"],
		[65, 6090, 40, 22, 132, 77.0, true, "magic"], [70, 7030, 40, 18, 28, 23.0, false, "magic"],
		[76, 7090, 40, 40, 80, 60.0, false, "magic"], [90, 9010, 10, 35, 125, 80.0, true, "poison"]])


## Each spell of `rows` is one missile that always hits, and hurts the one creature it stops
## on: [spell, object, metres a second, what it does at skill 10: least, most, on average;
## its explosion shows; its kind of damage].  Those and the spells `too` do nothing to a
## creature that is immune to their kind.
func _hit_one(rows: Array, too: Array = []) -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var beside: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.ac = 200
	for r in kind.resist:
		kind.resist[r] = 0
	var was: Vector3 = gob.place
	var ahead: Vector3 = -g.player.global_transform.basis.z
	for row in rows:
		var did: Array = []
		var flew := true
		var shown := true
		_sturdy()
		for i in 12:
			gob.place = was
			gob.hp = 5000
			beside.place = _behind(was, ahead)
			beside.hp = 5000
			_cast(row[0])
			flew = flew and _one_flies(row[1], row[2])
			var booms := await _until_quiet(FLIGHT)
			shown = shown and booms.size() == int(row[6]) and (booms.is_empty() or booms[0].distance_to(herd.middle(gob)) < 1.5)
			did.append(5000 - int(gob.hp))
		var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / 12.0
		_check("%s is object %d at %d m/s; where it stops it %s, with sound %d" % [SPELLS[row[0]][0], row[1], row[2],
			"turns into its explosion" if row[6] else "is gone without an explosion", _sound(row[0]) + 1],
			flew and shown and g.sounds.heard.has(_sound(row[0]) + 1))
		# (Fifteen in a hundred is at least three standard deviations of the average of twelve casts.)
		_check("it always hits, armour class 200 or not, and does %d-%d at skill 10 (%s, %.1f on average)" % [row[3], row[4], did, mean],
			did.min() >= row[3] and did.max() <= row[4] and absf(mean - row[5]) <= maxf(row[5] * 0.15, 1.3))
		_check("the creature behind it and the party are unhurt", beside.hp == 5000
			and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
	for row in rows:
		await _spares(row[0], gob, was, row[7])
	for spell in too:
		await _spares(spell, gob, was)
	kind.merge(keep, true)
	_ready_party()


## Mass Distortion takes a share of the hit points a creature has now: at skill 10 45 in a
## hundred (0x47f37d).
func _mass_distortion() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.ac = 200
	kind.resist.magic = 0
	_sturdy()
	var was: Vector3 = gob.place
	var left: Array = []
	for i in 3:
		gob.place = was
		_cast(44)
		if i == 0:
			_check("Mass Distortion is object 4100 at 40 m/s", _one_flies(4100, 40.0))
		var booms := await _until_quiet(FLIGHT)
		left.append([int(gob.hp), booms.size()])
	_check("three casts take 45 in a hundred of the hit points the creature has left each time: 5000 to 2750, 1513 and 833, with an explosion each (%s)" % [left],
		left == [[2750, 1], [1513, 1], [833, 1]] and g.sounds.heard.has(_sound(44) + 1))
	await _spares(44, gob, was, "magic")
	kind.merge(keep, true)
	_ready_party()


## Destroy Undead hurts Ghosts, Liches and Skeletons of every tier and nobody else
## (0x45cf61), and no resistance lowers it (0x4318f3).  It shows its explosion on anyone.
func _destroy_undead() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	_sturdy()
	var was: Vector3 = gob.place
	var own: Dictionary = gob.kind
	var did: Array = []
	var shown := true
	# Undead, one after the other, in the Goblin's place, immune to Magic.
	for name in ["ghosta", "ghostb", "ghostc", "licha", "lichb", "lichc", "skeletona", "skeletonb", "skeletonc"]:
		gob.kind = g.world.creatures[name].duplicate(true)
		gob.kind.ac = 200
		gob.kind.resist.magic = 200
		for i in 2:
			gob.place = was
			gob.hp = 5000
			_cast(82)
			shown = shown and _one_flies(8040, 40.0)
			shown = (await _until_quiet(FLIGHT)).size() == 1 and shown and g.sounds.heard.has(_sound(82) + 1)
			did.append(5000 - int(gob.hp))
	var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / float(did.size())
	_check("Destroy Undead does 26-176 at skill 10 to each Ghost, Lich and Skeleton, immune to Magic or not (%s, %.1f on average)" % [did, mean],
		did.min() >= 26 and did.max() <= 176 and absf(mean - 101.0) < 15.0)
	var spared: Array = []
	for name in ["goblina", "elemearthb", "elemfireb"]:
		gob.kind = g.world.creatures[name].duplicate(true)
		gob.kind.resist.magic = 0
		gob.place = was
		gob.hp = 5000
		_cast(82)
		shown = (await _until_quiet(FLIGHT)).size() == 1 and shown and g.sounds.heard.has(_sound(82) + 1)
		spared.append([gob.kind.name, 5000 - int(gob.hp)])
	_check("it does nothing to one that is not undead (%s)" % [spared], spared.all(func(each: Array) -> bool: return each[1] == 0))
	_check("it is object 8040 at 40 m/s and turns into its explosion on either, with sound %d" % (_sound(82) + 1), shown)
	gob.kind = own
	_ready_party()


## Dragon Breath bursts as a Fireball does (0x45d4dd): it hurts everyone near, the party too.
func _dragon_breath() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var beside: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.ac = 200
	kind.resist.poison = 0
	var was: Vector3 = gob.place
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var did: Array = [[], []]
	var shown := true
	_sturdy()
	for i in 12:
		gob.place = was
		gob.hp = 5000
		beside.place = _behind(was, ahead)
		beside.hp = 5000
		_cast(97)
		shown = shown and _one_flies(9080, 40.0)
		shown = (await _until_quiet(FLIGHT)).size() == 1 and shown and g.sounds.heard.has(_sound(97) + 1)
		did[0].append(5000 - int(gob.hp))
		did[1].append(5000 - int(beside.hp))
	var all: Array = did[0] + did[1]
	var mean: float = all.reduce(func(a: int, b: int) -> int: return a + b, 0) / 24.0
	_check("Dragon Breath is object 9080 at 40 m/s, and turns into its explosion with sound %d" % (_sound(97) + 1), shown)
	_check("it does 10-250 at skill 10 to the Goblin and to the one behind it (%s, %.1f on average)" % [did, mean],
		all.min() >= 10 and all.max() <= 250 and absf(mean - 130.0) < 19.5)
	_check("the party, 8 m off, is unhurt", g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
	await _spares(97, gob, was, "poison")
	g.player.global_position = g.level.on_ground(was - ahead * 2.0)
	await _frames(3)
	_sturdy()
	_cast(97)
	await _until_quiet(FLIGHT)
	var lost: Array = g.team.members.map(func(m: Dictionary) -> int: return 5000 - int(m.hp))
	_check("bursting 2 m from the party it hurts every member (%s)" % [lost], lost.all(func(l: int) -> bool: return l > 0 and l <= 250))
	kind.merge(keep, true)
	_ready_party()


## Wait until the cast's one missile has broken into others; those, as they leave: {from,
## turn (degrees to the left of `ahead`), speed, up (of its speed), object}.
func _shards(ahead: Vector3) -> Array:
	for i in FLIGHT:
		if cb.missiles.is_empty() or int(cb.missiles[0].object) == 3092:
			break
		await process_frame
	return cb.missiles.map(func(mi) -> Dictionary:
		var v: Vector3 = mi.velocity
		return {from = mi.at, turn = fposmod(rad_to_deg(ahead.signed_angle_to(Vector3(v.x, 0.0, v.z), Vector3.UP)), 360.0),
			speed = v.length(), up = v.y, object = int(mi.object)})


## Ice Blast's missile does no hit of its own (0x45caa9): where it stops it breaks into seven
## shards, at every 45 degrees from its flight but straight on, that leave level at 10 m/s
## and fall.  Each does 22-32 at skill 10 to the one it stops on (0x45cb71).  The two to
## either side of its flight have the middle of a creature it met before them, and stop on
## it at once (0x45ef1e); the others leave it.
func _ice_blast() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var beside: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.ac = 200
	kind.resist.cold = 0
	var was: Vector3 = gob.place
	var ahead: Vector3 = (was - g.player.global_position) * Vector3(1.0, 0.0, 1.0)
	ahead = ahead.normalized()
	# Someone 2 m to the side of where it breaks, on the side with nothing in the way.
	var side := ahead.cross(Vector3.UP)
	var high := Vector3(0.0, 0.8, 0.0)
	var there: Vector3 = was
	for way in [side, -side]:
		there = g.level.on_ground(was - ahead * 0.5 + way * 2.0)
		if absf(there.y - was.y) < 0.5 and g.level.sees(was - ahead * 0.5 + high, there + high):
			break
	_sturdy()
	beside.place = there
	var homes := _only([gob, beside])       # another would catch the shard that is for the one beside it
	_cast(32)
	_check("Ice Blast is object 3090 at 40 m/s, with sound 12090", _one_flies(3090, 40.0) and g.sounds.heard.has(12090))
	var shards := await _shards(ahead)
	var turns: Array = shards.map(func(each: Dictionary) -> int: return roundi(each.turn))
	turns.sort()
	_check("where it stops it breaks into seven shards, at every 45 degrees but straight on (%s), with sound 12091" % [turns],
		turns == [45, 90, 135, 180, 225, 270, 315] and g.sounds.heard.has(12091))
	_check("they leave level at 10 m/s, from the Goblin's edge, which the missile itself does not hurt (%s)" % [shards.slice(0, 1)],
		shards.size() == 7 and gob.hp == 5000 and shards.all(func(each: Dictionary) -> bool:
			return each.object == 3092 and absf(each.speed - 10.0) < 0.05 and absf(each.up) < 0.2 and each.from.distance_to(herd.middle(gob)) < 1.0))
	await _snap("spells_ice_blast")
	var fell := 0.0
	for i in FLIGHT:
		if cb.missiles.is_empty() and cb.bursts.is_empty():
			break
		beside.place = there        # it does not walk off before the shard is there
		for mi in cb.missiles:
			fell = minf(fell, mi.velocity.y)
		await process_frame
	var lost := [5000 - int(gob.hp), 5000 - int(beside.hp)]
	_check("they fall on their way (%.1f m/s), and the one 2 m to the side is hurt by one: 22-32 (%d)" % [fell, lost[1]],
		fell < -0.9 and lost[1] >= 22 and lost[1] <= 32)
	_check("the Goblin it stopped on is hurt by two of them: 44-64 (%d); the party is not" % lost[0], lost[0] >= 44 and lost[0] <= 64
		and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
	var two: Array = []
	for i in 8:
		gob.place = was
		gob.hp = 5000
		_cast(32)
		await _until_quiet(FLIGHT)
		two.append(5000 - int(gob.hp))
	var mean: float = two.reduce(func(a: int, b: int) -> int: return a + b, 0) / 16.0
	_check("a shard does 27 on average (%s by two each time, %.1f)" % [two, mean], absf(mean - 27.0) <= 1.2)
	await _spares(32, gob, was, "cold")
	# Cast at the ground it breaks there, and each shard turns into its explosion, 3091.
	g.player.camera.rotation.x = deg_to_rad(-80.0)
	await _frames(3)
	var nobody: bool = cb.picked() == null
	_cast(32)
	shards = await _shards(ahead)
	var booms := await _until_quiet(FLIGHT)
	_check("on the ground it breaks as well: %d shards, and %d explosions where they stop" % [shards.size(), booms.size()],
		nobody and shards.size() == 7 and booms.size() == 7)
	_put_back(homes)
	kind.merge(keep, true)
	_ready_party()


## A Dragon Breath that bursts by the party fells everyone, and an Ice Blast stops in the same
## moment: the party wakes in New Sorpigal and no missile is left, none of its shards either.
func _party_falls() -> void:
	_ready_party()
	_learn(2)
	for m in g.team.members:
		m.hp = 1
	var from: Vector3 = g.player.global_position + Vector3(0.0, 1.5, 0.0)
	for spell in [97, 32]:
		cb.launch(int(g.spells.entry(spell).object), from, from + Vector3.DOWN, {member = ZOLTAN, spell = spell, skill = 60, mastery = 2})
	var fell := false
	for i in 30:
		await process_frame
		if g.last_message.begins_with("Once again you"):
			fell = true
			break
	_check("a burst fells the party as an Ice Blast stops: it wakes, and nothing flies on (%d missiles; %s)" % [cb.missiles.size(), g.last_message],
		fell and cb.missiles.is_empty())
	cb.clear()


## Toxic Cloud meets nothing but creatures (0x45cffe).  Outdoors the ground does not stop it.
func _toxic_cloud() -> void:
	_ready_party()
	_learn(2)
	var began: Vector3 = g.player.global_position
	_check("New Sorpigal has ground with nobody near and nothing under it", await _above_nothing())
	var nobody: bool = cb.picked() == null
	_cast(90)
	await _frames(90)
	var at: Vector3 = cb.missiles[0].at if not cb.missiles.is_empty() else Vector3.INF
	var under: float = g.level.on_ground(Vector3(at.x, g.player.global_position.y, at.z)).y - at.y if at != Vector3.INF else 0.0
	var booms := await _until_quiet(FLIGHT)
	_check("Toxic Cloud cast at the ground outdoors flies on through it (%.1f m under it after 1.5 s), and is gone after its 60 m without an explosion (%d)" % [under, booms.size()],
		nobody and under > 5.0 and booms.is_empty())
	g.player.global_position = began        # a model is near there
	# A level floor of a model, unlike one indoors, makes it slide (0x46296e).
	if await _on_model_floor():
		_cast(90)
		var before: Vector3 = cb.missiles[0].velocity
		await _frames(12)
		var after: Vector3 = cb.missiles[0].velocity
		_check("cast at a model's level floor outdoors it slides along it (%s, then %s)" % [before, after], before.y < -8.0
			and after.y == 0.0 and absf(after.length() - 0.8926 * Vector2(before.x, before.z).length()) < 0.02)
	cb.clear()
	g.player.global_position = began
	g.player.reset_physics_interpolation()
	g.player.camera.rotation.x = 0.0
	_ready_party()


## The party stands on the ground 20 m or more from everyone, since those that earlier spells
## have angered come after it, and looks steeply down with nobody to aim at, where no model,
## whose faces would turn what roams, reaches below the ground.
func _above_nothing() -> bool:
	var middle: Vector3 = g.player.global_position
	for i in 160:
		var spot: Vector3 = middle + Vector3(10.0 * (1 + i / 8), 0.0, 0.0).rotated(Vector3.UP, i * TAU / 8.0)
		spot = g.level.floor_at(spot.x, spot.z)
		if maxf(absf(spot.x), absf(spot.z)) > 200.0 or not g.level.on_terrain(spot):       # the border asks
			continue
		if herd.all.any(func(c) -> bool: return herd.alive(c) and c.place.distance_to(spot) < 20.0):
			continue
		g.player.global_position = spot + Vector3(0.0, 0.05, 0.0)
		g.player.reset_physics_interpolation()
		await _frames(30)
		if g.player.global_position.distance_to(spot) > 0.3:        # it slid down a bank
			continue
		g.player.camera.rotation.x = deg_to_rad(-70.0)
		var from: Vector3 = cb.party_shoots_from(0.5)
		for turn in 16:
			g.player.rotation.y = turn * TAU / 16.0
			var way: Vector3 = Basis.from_euler(Vector3(deg_to_rad(-70.0), turn * TAU / 16.0, 0.0)) * Vector3.FORWARD
			if g.level.ray(from, from + way * 62.0, true).is_empty() and not g.level.ray(from, from + way * 3.0).is_empty():
				await _frames(2)
				if cb.picked() == null:         # from a hill it sees who is down below
					return true
	return false


## The party stands on a level floor of one of New Sorpigal's models and looks down at it,
## with nobody to aim at.
func _on_model_floor() -> bool:
	var middle: Vector3 = g.player.global_position
	for i in 1600:
		var x := middle + Vector3(i % 40 - 20, 0.0, i / 40 - 20) * 3.0
		var floor_at: Dictionary = g.level.ray(x + Vector3(0.0, 40.0, 0.0), x - Vector3(0.0, 5.0, 0.0), true)
		if floor_at.is_empty() or floor_at.normal.y < 0.9999:
			continue
		var ahead: Dictionary = g.level.ray(floor_at.position + Vector3(0.8, 1.0, 0.0), floor_at.position + Vector3(0.8, -1.0, 0.0), true)
		if ahead.is_empty() or absf(ahead.position.y - floor_at.position.y) > 0.01:
			continue
		g.player.global_position = floor_at.position
		g.player.rotation = Vector3(0.0, -PI / 2.0, 0.0)
		g.player.camera.rotation.x = deg_to_rad(-60.0)
		g.player.reset_physics_interpolation()
		await _frames(20)
		if g.player.global_position.distance_to(floor_at.position) > 0.1 or cb.picked() != null:
			continue
		return true
	return _check("New Sorpigal has a model with a level floor to stand on", false)


## Indoors it bounces off walls (0x463491).  A level floor does not turn it: it meets the
## floor again and again (0x46344a), each time with 0.893 of its speed (0x463761), and under
## 0.2 m/s it lies still.  When its time is over it shows its explosion where it is, with
## sound 8, and hurts nobody.
func _toxic_cloud_indoors() -> void:
	for c in herd.all:      # nobody is in its way
		c.place.y -= 500.0
	var half := Vector3(0.0, 0.875, 0.0)
	var spot: Vector3 = g.player.global_position
	var wall := {}
	for turn in 32:
		var way := Vector3(sin(turn * TAU / 32.0), 0.0, cos(turn * TAU / 32.0))
		wall = g.level.ray(spot + half, spot + half + way * 12.0)
		if not wall.is_empty() and absf(wall.normal.y) < 0.01 and absf(wall.normal.dot(way)) > 0.3 and absf(wall.normal.dot(way)) < 0.95 \
				and wall.position.distance_to(spot) > 1.5:
			g.player.rotation = Vector3(0.0, atan2(-way.x, -way.z), 0.0)
			break
		wall = {}
	if not _check("Goblinwatch has a wall to cast at aslant", not wall.is_empty()):
		return
	for row in [["a wall", 0.0], ["the floor", -40.0]]:
		g.player.camera.rotation = Vector3(deg_to_rad(row[1]), 0.0, 0.0)
		await _frames(10)
		_sturdy()
		_cast(90)
		var before: Vector3 = cb.missiles[0].velocity if not cb.missiles.is_empty() else Vector3.ZERO
		var after := before
		for i in FLIGHT:
			if cb.missiles.is_empty() or not cb.missiles[0].velocity.is_equal_approx(before):
				break
			await process_frame
		if not cb.missiles.is_empty():
			after = cb.missiles[0].velocity
		if row[1] == 0.0:
			var n: Vector3 = wall.normal
			_check("cast at a wall it bounces off, as steeply as it came, and flies at 8.93 m/s (%s, then %s)" % [before, after],
				absf(before.length() - 10.0) < 0.01 and absf(after.length() - 8.926) < 0.01 and before.dot(n) < 0.0
				and absf(after.dot(n) + 0.8926 * before.dot(n)) < 0.02)
		else:
			_check("cast at the floor it goes on as it came, slower (%s, then %s)" % [before, after],
				before.y < -5.0 and after.distance_to(before * 0.8926) < 0.02)
			var touched: Vector3 = cb.missiles[0].at if not cb.missiles.is_empty() else Vector3.INF
			await _frames(150)
			var lies: bool = cb.missiles.size() == 1 and cb.missiles[0].velocity == Vector3.ZERO
			_check("and by 2.5 s later it lies still, %.2f m on" % (touched.distance_to(cb.missiles[0].at) if lies else -1.0),
				lies and touched.distance_to(cb.missiles[0].at) < 1.0)
		var booms := await _until_quiet(FLIGHT)
		_check("when its time is over it turns into its explosion there, with sound 8 (%d)" % booms.size(),
			booms.size() == 1 and g.sounds.heard.has(8) and not g.sounds.heard.has(_sound(90) + 1))
	g.player.camera.rotation = Vector3.ZERO


## Ring of Fire strikes everyone within 512 units of the party at Normal and 1024 from
## Expert, seen or not, for 6 + the skill, and not the party.
func _ring() -> void:
	_ready_party()
	var near = await _place_target(8.0)
	if near == null:
		return
	var kind: Dictionary = herd.kind(near)
	var keep := kind.duplicate(true)
	kind.resist.fire = 0
	var others: Array = herd.all.filter(func(c) -> bool: return c != near and herd.alive(c) and herd.kind(c) == kind)
	var behind: RefCounted = others[0]
	var far: RefCounted = others[1]
	var party: Vector3 = g.player.global_position
	var ahead: Vector3 = -g.player.global_transform.basis.z
	for mastery in 3:
		_learn(mastery)
		_sturdy()
		behind.place = g.level.on_ground(party - ahead * 3.5)
		near.place = g.level.on_ground(party + ahead * 7.0)
		far.place = g.level.on_ground(party + ahead * 13.0)
		_cast(7)
		var lost := [behind, near, far].map(func(c) -> int: return 5000 - int(c.hp))
		var hurt: Array = herd.all.filter(func(c) -> bool: return herd.alive(c) and c.hp < 5000)
		var at: Array = cb.bursts.map(func(b) -> Vector3: return b.node.position)
		_check("Ring of Fire at %s does 16 to the one 3.5 m behind the party and %s to the one 7 m ahead, not to the one 13 m ahead (%s)" % [
			MASTERIES[mastery], "16" if mastery > 0 else "nothing", lost], lost == [16, 16 if mastery > 0 else 0, 0])
		_check("an explosion shows at each of the %d it strikes, 0.8 of its height up, and the party is unhurt" % hurt.size(),
			at.size() == hurt.size() and hurt.all(func(c) -> bool: return at.any(func(p: Vector3) -> bool:
				return p.distance_to(c.place + Vector3(0.0, 0.8 * float(c.rec.height), 0.0)) < 0.01))
			and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
		await _snap("spells_ring_of_fire")
		await _until_quiet(FLIGHT)
	await _spares(7, near, near.place)
	kind.merge(keep, true)
	_ready_party()


## Fire Blast: 3, 5 or 7 missiles by mastery, evenly over 60 degrees about the way the party
## looks, whoever else is in view; each 4 and 1-3 for each point of skill.
func _fire_blast() -> void:
	_ready_party()
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.resist.fire = 0
	var was: Vector3 = gob.place
	var to: Vector3 = herd.middle(gob) - cb.party_shoots_from()
	var level_with := atan2(to.y, Vector2(to.x, to.z).length())       # the missiles fly at its middle
	var turn: float = g.player.rotation.y
	for mastery in 3:
		_learn(mastery)
		_sturdy()
		g.player.rotation.y = turn + deg_to_rad(4.0)        # the Goblin is in view, but not where the party looks
		g.player.camera.rotation.x = level_with
		_cast(8)
		var fan: Array = []
		var flew := true
		for mi in cb.missiles:
			fan.append(snappedf(rad_to_deg(angle_difference(g.player.rotation.y, atan2(-mi.velocity.x, -mi.velocity.z))), 0.1))
			flew = flew and int(mi.object) == 1070 and absf(mi.velocity.length() - 40.0) < 0.01 \
				and absf(asin(mi.velocity.normalized().y) - level_with) < 0.001
		fan.sort()
		var even: Array = [[-30.0, 0.0, 30.0], [-30.0, -15.0, 0.0, 15.0, 30.0], [-30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0]][mastery]
		_check("Fire Blast at %s sends %d missiles, object 1070 at 40 m/s, evenly over 60 degrees about where the party looks (%s)" % [
			MASTERIES[mastery], fan.size(), fan],
			flew and fan.size() == even.size() and range(fan.size()).all(func(k: int) -> bool: return absf(fan[k] - even[k]) < 1.0))
		await _frames(6)
		await _snap("spells_fire_blast")
		await _until_quiet(FLIGHT)
	g.player.rotation.y = turn
	var did: Array = []
	for i in 12:
		gob.place = was
		gob.hp = 5000
		_cast(8)
		await _until_quiet(FLIGHT)
		did.append(5000 - int(gob.hp))
	var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / 12.0
	_check("the middle one does the Goblin 14-34 at skill 10 (%s, %.1f on average)" % [did, mean],
		did.min() >= 14 and did.max() <= 34 and absf(mean - 24.0) < 3.0)
	# Cast at the ground, so that none of them flies its 50 m past everything and is gone.
	g.player.camera.rotation.x = deg_to_rad(-30.0)
	_cast(8)
	var booms := await _until_quiet(FLIGHT)
	g.player.camera.rotation.x = level_with
	_check("each turns into its explosion where it stops, with sound 10071 (%d)" % booms.size(), booms.size() == 7 and g.sounds.heard.has(10071))
	await _spares(8, gob, was)
	kind.merge(keep, true)
	_ready_party()


## How the missiles in the air fly: [degrees to the left of `ahead`, degrees up], from the
## right to the left.
func _fanned(ahead: Vector3) -> Array:
	var fan: Array = cb.missiles.map(func(mi) -> Array:
		var way: Vector3 = mi.velocity.normalized()
		return [snappedf(rad_to_deg(Vector3(ahead.x, 0.0, ahead.z).signed_angle_to(Vector3(way.x, 0.0, way.z), Vector3.UP)), 0.1),
			snappedf(rad_to_deg(asin(way.y)), 0.1)])
	fan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return fan


## Sparks (0x424467), Poison Spray (0x425063) and Shrapmetal (0x429445) spread their missiles
## as Fire Blast does, but about the way to the creature aimed at, up and down included; with
## nobody there about the way the party looks.  Poison Spray at Normal is one missile.
func _aimed_fans() -> void:
	_ready_party()
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	for r in kind.resist:
		kind.resist[r] = 0
	kind.ac = 200
	var was: Vector3 = gob.place
	var turn: float = g.player.rotation.y
	var spread := {1: [0.0], 3: [-30.0, 0.0, 30.0], 5: [-30.0, -15.0, 0.0, 15.0, 30.0], 7: [-30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0]}
	for row in [[15, 2030, 10.0], [26, 3030, 15.0], [92, 9030, 40.0]]:
		for mastery in 3:
			_learn(mastery)
			var even: Array = spread[MISSILES[row[0]][mastery]]
			var fans: Array = []
			var right := true
			for at_it in [true, false]:
				g.player.rotation.y = turn + deg_to_rad(6.0)       # it is in view, but not where the party looks
				g.player.camera.rotation.x = deg_to_rad(4.0 if at_it else 75.0)
				var there: RefCounted = cb.picked()     # it, or another of the camp
				right = right and (there != null) == at_it
				_cast(row[0])
				var look: Vector3 = -g.player.camera.global_transform.basis.z
				var ahead := look
				if there != null and not cb.missiles.is_empty():
					ahead = herd.middle(there) - cb.missiles[0].start
					right = right and look.angle_to(ahead) > deg_to_rad(2.0)
				var up := rad_to_deg(asin(ahead.normalized().y))
				var fan := _fanned(ahead)
				fans.append(fan)
				right = right and fan.size() == even.size() and range(fan.size()).all(func(k: int) -> bool:
					return absf(fan[k][0] - even[k]) < 1.0 and absf(fan[k][1] - up) < 0.2)
				right = right and cb.missiles.all(func(mi) -> bool:
					return int(mi.object) == row[1] and absf(mi.velocity.length() - row[2]) < 0.01)
				cb.clear()
			_check("%s at %s sends %d of object %d at %d m/s, evenly over 60 degrees about the way to the Goblin aimed at, and with nobody there about where the party looks (%s)" % [
				SPELLS[row[0]][0], MASTERIES[mastery], even.size(), row[1], row[2], fans], right)
	g.player.rotation.y = turn
	g.player.camera.rotation.x = 0.0
	kind.merge(keep, true)
	gob.place = was
	_ready_party()


## What one missile of each fan does at skill 10: Sparks 2 + the skill, Poison Spray 2 and 1-2
## for each point, Shrapmetal 6 and 1-6 (0x47f1c0, 0x47f23f, 0x47f4df).  At Normal the others
## pass the Goblin on either side; here they stop at what they meet, for a spark that a bank or
## a wall beside the Goblin throws back can hit it too.  Sparks fall on their way, so it stands
## nearer.
func _fan_hits() -> void:
	_ready_party()
	_learn(0)
	var gob = await _place_target(3.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	for r in kind.resist:
		kind.resist[r] = 0
	kind.ac = 200
	var was: Vector3 = gob.place
	_sturdy()
	for row in [[15, 12, 12, 12.0, "elec", true], [26, 12, 22, 17.0, "poison", true], [92, 16, 66, 41.0, "phys", false]]:
		var did: Array = []
		var shown := true
		for i in 12:
			gob.place = was
			gob.hp = 5000
			var seen: Array = []
			_cast(row[0])
			for k in cb.missiles.size():
				if k != cb.missiles.size() / 2:
					cb.missiles[k].roams = false
			seen = await _until_quiet(FLIGHT)
			shown = shown and seen.any(func(at: Vector3) -> bool: return at.distance_to(herd.middle(gob)) < 1.5) == row[5] and g.sounds.heard.has(_sound(row[0]) + 1)
			did.append(5000 - int(gob.hp))
		var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / 12.0
		_check("one missile of %s always hits, and does %d-%d at skill 10 (%s, %.1f on average)" % [SPELLS[row[0]][0], row[1], row[2], did, mean],
			did.min() >= row[1] and did.max() <= row[2] and absf(mean - row[3]) <= maxf(row[3] * 0.25, 0.1))
		_check("where it stops on the Goblin it %s, with sound %d, and the party is unhurt" % [
			"turns into its explosion" if row[5] else "is gone without an explosion", _sound(row[0]) + 1],
			shown and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
		await _spares(row[0], gob, was, row[4])
	kind.merge(keep, true)
	_ready_party()


## Turn the party to where it has 45 m of fairly level ground without a model before it, and
## nobody: everyone is put far under the ground.
func _clear_way() -> bool:
	for c in herd.all:
		c.place.y -= 500.0
	var from: Vector3 = cb.party_shoots_from()
	for turn in 64:
		var way := Vector3(sin(turn * TAU / 64.0), 0.0, cos(turn * TAU / 64.0))
		var side := way.cross(Vector3.UP)
		if [-20.0, 0.0, 20.0].all(func(aside: float) -> bool: return g.level.ray(from, from + way * 45.0 + side * aside, true).is_empty()) \
				and range(5, 45, 5).all(func(far: int) -> bool: return absf(_ground_under(from + way * far) - g.player.global_position.y) < 3.0):
			g.player.rotation = Vector3(0.0, atan2(-way.x, -way.z), 0.0)
			g.player.camera.rotation = Vector3.ZERO
			g.player.reset_physics_interpolation()
			await _frames(3)
			return _check("New Sorpigal has a way without a building, and nobody is there", cb.picked() == null)
	return _check("New Sorpigal has a way without a building", false)


func _ground_under(at: Vector3) -> float:
	var under: Dictionary = g.level.ray(at + Vector3(0.0, 60.0, 0.0), at - Vector3(0.0, 60.0, 0.0))
	return under.position.y if not under.is_empty() else INF


## How far `at` is above what is under it, or below it, by up to a metre.  (level.gd's on_ground() only moves
## a place from the game's ground to the one that is shown.)
func _over_ground(at: Vector3) -> float:
	var under: Dictionary = g.level.ray(at + Vector3(0.0, 1.0, 0.0), at - Vector3(0.0, 20.0, 0.0))
	return at.y - under.position.y if not under.is_empty() else INF


func _everyone_back() -> void:
	for c in herd.all:
		c.place.y += 500.0


## How high the missiles in the air are above the ground.
func _above_ground() -> Array:
	return cb.missiles.map(func(mi) -> float:
		var over: Dictionary = g.level.ray(mi.at + Vector3(0.0, 0.5, 0.0), mi.at - Vector3(0.0, 100.0, 0.0))
		return mi.at.y - over.position.y if not over.is_empty() else INF)


## Rock Blast (0x426405) leaves the way the party looks, whoever is in view, and falls.  Only
## a creature stops it (0x45cc3f): it rolls along the ground, slower and slower (0x4624d8),
## and bursts as a Fireball does on a creature or when its 2 seconds are over.
func _rock_blast() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var beside: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.ac = 200
	kind.resist.phys = 0
	var was: Vector3 = gob.place
	var there: Vector3 = beside.place
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var to: Vector3 = herd.middle(gob) - cb.party_shoots_from()
	var turn: float = g.player.rotation.y
	g.player.rotation.y = turn + deg_to_rad(8.0)
	g.player.camera.rotation.x = deg_to_rad(12.0)
	_cast(41)
	_check("Rock Blast is object 4070 at 40 m/s, and leaves the way the party looks, not at the Goblin in view", _one_flies(4070, 40.0)
		and cb.missiles[0].velocity.normalized().dot(-g.player.camera.global_transform.basis.z) > 0.99999)
	cb.clear()
	g.player.rotation.y = turn
	g.player.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length()) + 0.02     # it falls a little on its way
	var did: Array = []
	var shown := true
	_sturdy()
	for i in 12:
		gob.place = was
		gob.hp = 5000
		beside.place = _behind(was, ahead)
		beside.hp = 5000
		_cast(41)
		shown = (await _until_quiet(FLIGHT)).size() == 1 and shown and g.sounds.heard.has(_sound(41) + 1)
		did += [5000 - int(gob.hp), 5000 - int(beside.hp)]
	var mean: float = did.reduce(func(a: int, b: int) -> int: return a + b, 0) / 24.0
	_check("it bursts on the Goblin, with explosion and sound %d, and does 10-80 at skill 10 to it and to the one behind it (%s, %.1f on average)" % [_sound(41) + 1, did, mean],
		shown and did.min() >= 10 and did.max() <= 80 and absf(mean - 45.0) < 7.0)
	_check("the party, 8 m off, is unhurt", g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
	await _spares(41, gob, was, "phys")
	kind.merge(keep, true)
	beside.place = there
	if await _clear_way():
		_cast(41)
		await _frames(60)
		var high: Array = _above_ground()
		var speeds: Array = cb.missiles.map(func(mi) -> float: return mi.velocity.length())
		await _frames(50)
		high += _above_ground()
		speeds += cb.missiles.map(func(mi) -> float: return mi.velocity.length())
		_check("with nobody there it lands and rolls along the ground, %s m above it, slower and slower (%s m/s after 1 and 1.8 s)" % [high, speeds],
			high.size() == 2 and high.all(func(h: float) -> bool: return h > -0.05 and h < 0.15)
			and speeds[0] > 0.5 and speeds[0] < 30.0 and speeds[1] < speeds[0] * 0.5)     # down a slope it lands later
		var booms := await _until_quiet(FLIGHT)
		_check("after its 2 seconds it bursts where it is, with sound %d (%s)" % [_sound(41) + 1, booms],
			booms.size() == 1 and g.sounds.heard.has(_sound(41) + 1) and not g.sounds.heard.has(8))
	_everyone_back()
	_ready_party()


## The first leap of the missile in the middle of the fan from a floor: how it flew the frame
## before and the frame after, or [].
func _leap() -> Array:
	if cb.missiles.is_empty():
		return []
	var one: Dictionary = cb.missiles[cb.missiles.size() / 2]
	for i in FLIGHT:
		var before: Vector3 = one.velocity
		await process_frame
		if one.has("gone"):
			break
		if before.y < 0.0 and one.velocity.y >= 0.0:
			return [before, one.velocity]
	return []


## A Spark that falls on a level floor leaps up again at half the speed, and keeps 0.893 of
## all of it (0x46293d, 0x462fe7).
func _leaps(where: String) -> void:
	_cast(15)
	var leap := await _leap()
	_check("cast at %s Sparks leap up again at half the speed (%s)" % [where, leap], leap.size() == 2 and leap[0].y < -3.0
		and absf(leap[1].y + 0.4463 * leap[0].y) < 0.07 and absf(leap[1].x - 0.8926 * leap[0].x) < 0.02 and absf(leap[1].z - 0.8926 * leap[0].z) < 0.02)
	cb.clear()


## Sparks (0x45cffe): only creatures stop them.  They fall, roll on the ground until they lie
## still, and after 6 seconds each shows its explosion and hurts nobody.  From the level
## floor of a model they leap up again.
func _sparks() -> void:
	_ready_party()
	_learn(2)
	if await _clear_way():
		g.player.camera.rotation.x = deg_to_rad(-30.0)
		_cast(15)
		await _frames(150)
		var high: Array = _above_ground()
		_check("Sparks cast at the ground outdoors do not leap from it: 2.5 s later all seven lie still on it (%s m above it)" % [high],
			high.size() == 7 and high.all(func(h: float) -> bool: return h > -0.05 and h < 0.1)
			and cb.missiles.all(func(mi) -> bool: return mi.velocity == Vector3.ZERO))
		var booms := await _until_quiet(FLIGHT)
		_check("when their time is over they turn into their explosions there, with sound 8 (%d)" % booms.size(),
			booms.size() == 7 and g.sounds.heard.has(8) and not g.sounds.heard.has(_sound(15) + 1))
	if await _on_model_floor():
		await _leaps("a model's level floor outdoors")
	_everyone_back()
	g.player.camera.rotation.x = 0.0
	_ready_party()


## Starburst (0x424ab3) is cast as Meteor Shower is: 16 at Master, from 25 to 35 m above the
## target, that fall through creatures and burst on the ground, for 20 + the skill each.
func _starburst() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(12.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.resist.elec = 0
	_sturdy()
	_cast(22)
	var from: Array = cb.missiles.map(func(mi) -> Vector3: return mi.start - gob.place)
	_check("Starburst is sixteen of object 2100 at 40 m/s, from 25 to 35 m straight above the Goblin", from.size() == 16
		and from.all(func(p: Vector3) -> bool: return Vector2(p.x, p.z).length() < 0.01 and p.y >= 25.0 and p.y < 35.0)
		and cb.missiles.all(func(mi) -> bool: return int(mi.object) == 2100 and absf(mi.velocity.length() - 40.0) < 0.01))
	var at: Vector3 = gob.place
	var booms := await _until_quiet(FLIGHT)
	var lost: int = 5000 - int(gob.hp)
	_check("each bursts within 8 m of it, with sound %d (%d), and does 30 at skill 10, all of it or nothing (%d)" % [_sound(22) + 1, booms.size(), lost],
		booms.size() == 16 and booms.all(func(p: Vector3) -> bool: return Vector2(p.x - at.x, p.z - at.z).length() < 8.0)
		and g.sounds.heard.has(_sound(22) + 1) and lost >= 30 and lost % 30 == 0)
	await _spares(22, gob, at, "elec")
	kind.merge(keep, true)
	_ready_party()


## Death Blossom (0x426575) leaves 45 degrees up, straight before the party whoever is in view
## and however it looks, falls, and bursts on what it meets, for 20 + the skill.
func _death_blossom() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.resist.phys = 0
	var home: Vector3 = gob.place
	g.player.rotation.y += deg_to_rad(8.0)
	for look in [-40.0, 0.0, 30.0]:
		g.player.camera.rotation.x = deg_to_rad(look)
		_cast(43)
		var way := _fanned(-g.player.global_transform.basis.z)
		_check("Death Blossom is object 4090 at 15 m/s, straight ahead and 45 degrees up when the party looks %.0f degrees up (%s)" % [look, way],
			_one_flies(4090, 15.0) and absf(way[0][0]) < 0.2 and absf(way[0][1] - 45.0) < 0.2)
		cb.clear()
	g.player.camera.rotation.x = 0.0
	if await _clear_way():
		_sturdy()
		var party: Vector3 = g.player.global_position
		_cast(43)
		var booms := await _until_quiet(FLIGHT)
		_check("with nobody there it comes down on the ground some 35 m off and bursts, with sound %d (%s m)" % [_sound(43) + 1,
			booms.map(func(at: Vector3) -> float: return at.distance_to(party))],
			booms.size() == 1 and absf(booms[0].distance_to(party) - 35.0) < 7.0 and g.sounds.heard.has(_sound(43) + 1))
		if booms.size() == 1:
			var lost: Array = []
			var spot: Vector3 = g.level.on_ground(booms[0] + Vector3(2.0, 0.0, 0.0))
			for much in [0, 200]:
				kind.resist.phys = much
				gob.place = spot
				gob.hp = 5000
				_cast(43)
				await _until_quiet(FLIGHT)
				lost.append(5000 - int(gob.hp))
			_check("it does 30 at skill 10 to one 2 m from there, nothing if it is immune (%s), and nothing to the party" % [lost], lost == [30, 0]
				and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
	_everyone_back()
	gob.place = home
	kind.merge(keep, true)
	_ready_party()


## Sun Ray (0x423323): one missile at one creature, outdoors from 5:00 to 21:00.
func _sun_ray() -> void:
	var now: float = g.time
	await _hit_one([[87, 8090, 30, 30, 220, 125.0, true, "fire"]])
	_learn(2)
	for at in [[4, 59, false], [5, 0, true], [20, 59, true], [21, 0, false]]:
		_at_hour(at[0], at[1])
		if at[2]:
			_cast(87)
			_check("at %d:%02d Sun Ray can be cast (%s)" % [at[0], at[1], g.last_message], cb.missiles.size() == 1 and g.last_message == "")
			cb.clear()
		else:
			print("at %d:%02d:" % [at[0], at[1]])
			_refused(87, "Spell failed")
	g.set_clock(now)
	_ready_party()


## The clock is set to an hour of the day it shows.
func _at_hour(hour: int, minute := 0.0) -> void:
	g.set_clock(g.day() * 1440.0 + hour * 60.0 + minute)


## Moon Ray (0x4297a1): outdoors by night everyone in view loses the same 1-4 for each point
## of skill, whatever its resistance and Weak caster or not, and every member who is not Dead
## or Eradicated gets as much, up to its full hit points.  Its explosion shows at each it
## strikes; no line says what it did, and nobody gains experience for a kill.
func _moon_ray() -> void:
	_ready_party()
	var now: float = g.time
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var two: Array = [gob, herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]]
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.resist.magic = 200
	var party: Vector3 = g.player.global_position
	var ahead: Vector3 = -g.player.global_transform.basis.z
	_learn(2)
	_sturdy()
	for at in [[4, 59, true], [5, 0, false], [20, 59, false], [21, 0, true]]:
		_at_hour(at[0], at[1])
		if at[2]:
			_cast(96)
			_check("at %d:%02d Moon Ray can be cast (%s)" % [at[0], at[1], g.last_message], g.last_message == "" and g.sounds.heard.has(_sound(96)))
			cb.clear()
		else:
			print("at %d:%02d:" % [at[0], at[1]])
			_refused(96, "Spell failed")
	_at_hour(23)
	for mastery in 3:
		_cost(96, mastery)
		cb.clear()
	var team: RefCounted = g.team
	var took: Array = []
	var same := true
	for i in 12:
		_sturdy()
		_ready_party()
		if i % 2 == 1:
			team.begin(ZOLTAN, team.WEAK, g.time)
		two[1].place = g.level.on_ground(party - ahead * 4.0)
		for m in team.members:
			m.full_hp = 100
			m.hp = 10
		team.members[0].hp = 95                                 # nearly full
		team.begin(2, team.UNCONSCIOUS, g.time)
		team.members[1].hp = -5
		team.begin(3, team.DEAD, g.time)
		var exp := int(team.members[3].exp)
		_cast(96)
		var much: int = 5000 - int(gob.hp)
		took.append(much)
		var struck: Array = herd.all.filter(func(c) -> bool: return herd.alive(c) and c.hp < 5000)
		same = same and struck.all(func(c) -> bool: return 5000 - int(c.hp) == much) and int(two[1].hp) == 5000 \
			and cb.bursts.size() == struck.size() and g.last_message == "" and int(team.members[3].exp) == exp
		same = same and team.members.map(func(m: Dictionary) -> int: return int(m.hp)) == [mini(95 + much, 100), -5 + much, 10, 10 + much]
		same = same and not team.has(2, team.UNCONSCIOUS) and team.has(3, team.DEAD)
		await _until_quiet(FLIGHT)
	var mean: float = took.reduce(func(a: int, b: int) -> int: return a + b, 0) / 12.0
	_check("Moon Ray takes 10-40 at skill 10 from everyone in view, immune to Magic or not, Weak caster or not (%s, %.1f on average)" % [took, mean],
		took.min() >= 10 and took.max() <= 40 and absf(mean - 25.0) < 4.0)
	_check("as much from each and none from the one behind the party, with an explosion at each and no line; as much to every member but the Dead, up to the full hit points, and the Unconscious wakes", same)
	gob.hp = 5
	var before: Array = team.members.map(func(m: Dictionary) -> int: return int(m.exp))
	_cast(96)
	_check("one it kills brings no experience", not herd.alive(gob)
		and team.members.map(func(m: Dictionary) -> int: return int(m.exp)) == before)
	await _until_quiet(FLIGHT)
	kind.merge(keep, true)
	g.set_clock(now)
	for n in range(1, 5):
		team.refresh(n)
	_ready_party()


## Armageddon (0x4299e1, 0x4017d4): the ground shakes for two seconds, and then every creature
## on the map loses 50 + the skill, and so does every member who is not Dead, Stoned or
## Eradicated, less what the resistance to Magic takes away.  Meanwhile the world is red, the
## view jerks about, every creature is thrown about, and fifty rocks leap out of the ground
## round the party, whose bursts hurt nobody.  Once, twice or three times a day by mastery.
func _armageddon() -> void:
	_ready_party()
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var team: RefCounted = g.team
	var kinds: Array = []
	for c in herd.all:
		if not kinds.has(c.kind):
			kinds.append(c.kind)
	var keep: Array = kinds.map(func(k: Dictionary) -> int: return int(k.resist.magic))
	for k in kinds:
		k.resist.magic = 0
	var party: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var others: Array = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c))
	var slain: RefCounted = others[0]
	var just: RefCounted = others[1]
	var immune: RefCounted = others.filter(func(c) -> bool: return c.kind != gob.kind and c.kind != slain.kind and c.kind != just.kind)[0]
	immune.kind.resist.magic = 200
	var held: Array = others.filter(func(c) -> bool: return not c in [slain, just, immune]).slice(0, 2)
	for mastery in 2:       # (at Master below)
		_cost(98, mastery)
		cb.clear()
		_ready_party()
	_learn(2)
	_sturdy()
	slain.hp = 20
	just.hp = 60
	herd.put_into(held[0], OnCreature.STONED, g.time + 60.0, 0, 0)
	herd.put_into(held[1], OnCreature.PARALYSED, g.time + 60.0, 0, 0)
	var stood: Array = held.map(func(c) -> Vector3: return c.place)
	var began := {}
	for c in herd.all:
		began[c] = c.place
	team.begin(1, team.STONED, g.time)
	team.begin(ZOLTAN, team.WEAK, g.time)
	var exp: int = team.members[ZOLTAN - 1].exp
	_cost(98, 2)
	var leap := true
	for mi in cb.missiles:
		var v: Vector3 = mi.velocity
		leap = leap and int(mi.object) == 4070 and absf(mi.at.x - party.x) <= 20.49 and absf(mi.at.z - party.z) <= 20.49
		leap = leap and v.x == 0.0 and v.z == 0.0 and v.y >= 5.0 and v.y < 10.0
		var ground: Dictionary = g.level.ground_over(mi.at - Vector3(0.0, 1.0, 0.0))
		leap = leap and not ground.is_empty() and absf(mi.at.y - ground.position.y - 0.16) < 0.01
	var edges := [Vector3(-117.84, 0.0, -46.16), Vector3(-25.6, 0.0, 192.78)].filter(func(at: Vector3) -> bool:
		return g.level.ground_over(at - Vector3(0.0, 50.0, 0.0), 150.0).is_empty())
	_check("the ground is found on the edge of two of its triangles too (not at %s)" % [edges], edges.is_empty())
	_check("fifty rocks, object 4070, leap straight up at 5 to 10 m/s from the ground within 20.48 m of the party either way",
		leap and cb.missiles.size() == 50)
	await _frames(20)
	await _snap("spells_armageddon")
	var gone: Array = herd.all.filter(func(c) -> bool: return herd.alive(c) and c.hp < 5000 and c != slain and c != just)
	# (Its push alone does not say so: one back on the ground may lie still until the next shake.)
	var moved: int = herd.all.filter(func(c) -> bool: return herd.alive(c) and c.place != began.get(c) and c.state == herd.STUNNED).size()
	_check("while the ground shakes the world is red and every creature is thrown about (%d of %d, but for two that are held), but nobody is hurt yet" % [moved, others.size() + 1],
		g.is_red() and moved == others.size() - 1 and gone.is_empty())
	var rocks: int = cb.missiles.size()     # one that met somebody on its way up is gone
	_cast(98)
	_check("another one meanwhile is refused (%s) and costs nothing" % g.last_message, g.last_message == "Spell failed" and g.sounds.heard.has(209)
		and int(team.members[ZOLTAN - 1].sp) == int(team.members[ZOLTAN - 1].full_sp) and rocks > 0 and cb.missiles.size() == rocks)
	g.last_message = ""
	var most := 0.0
	var jerked := false
	var last: Vector3 = g.player.rotation
	for i in 85:
		await process_frame
		jerked = jerked or not g.player.rotation.is_equal_approx(last)
		last = g.player.rotation
		most = maxf(most, absf(g.player.camera.rotation.x))
	_check("the view jerks about, never more than 22.5 degrees up or down (%.1f)" % rad_to_deg(most), jerked and most > 0.0 and most <= deg_to_rad(22.6))
	_check("nobody is hurt after 1.75 seconds", gob.hp == 5000)
	await _frames(20)
	var lost := {60: 0, 0: 0}       # how many creatures lost how much
	var right := true
	for c in herd.all.filter(func(c) -> bool: return herd.alive(c) and not held.has(c)):
		var much := 5000 - int(c.hp)
		lost[much] = lost.get(much, 0) + 1
		right = right and much == (0 if c.kind == immune.kind else 60)
	_check("after two seconds every creature of the map has lost 60 at skill 10, from a Weak caster too, but not those immune to Magic (%s); no line says so" % [lost],
		right and lost[60] > 1 and lost[0] > 0)
	_check("one that is stone and one that is paralysed lose nothing and stand where they stood",
		held.all(func(c) -> bool: return c.hp == 5000 and c.push == Vector3.ZERO) and held.map(func(c) -> Vector3: return c.place) == stood)
	for c in held:
		c.states.end_all()
	_check("and the world is no longer red (%s)" % g.last_message, not g.is_red() and g.last_message == "")
	var hurt: Array = team.members.map(func(m: Dictionary) -> int: return 5000 - int(m.hp))
	_check("the members lose up to 60 (%s), but not the Stoned one" % [hurt], hurt[0] == 0 and hurt.slice(1).all(func(l: int) -> bool: return l > 0 and l <= 60))
	var one_share: int = int(slain.kind.get("exp", 0)) / team.members.size()
	_check("one that falls below 0 hit points dies and brings experience, one that has exactly 0 left dies without (%d)" % (int(team.members[ZOLTAN - 1].exp) - exp),
		not herd.alive(slain) and not herd.alive(just) and int(team.members[ZOLTAN - 1].exp) - exp == one_share)
	await _until_quiet(FLIGHT)
	for k in kinds.size():
		kinds[k].resist.magic = keep[k]
	await _a_day_of_armageddon()
	_everyone_home(party, turn)
	_learn(-1)
	_ready_party()


## How often one can cast Armageddon in a day: once at Normal, twice at Expert and three
## times at Master (0x429a00), until the day counts at 3:00 (0x4883d8) or after a trip (0x4962d6).
func _a_day_of_armageddon() -> void:
	var now: float = g.time
	for mastery in 3:
		_learn(mastery)
		for how in ["a new day", "a trip"]:
			if how == "a trip":
				g._trip(1)
			else:
				_at_hour(2, 59)
				await _frames(2)
				g.pass_time(2.0)
				await _frames(2)
				_at_hour(9)
			var cast := 0
			for i in 5:
				_sturdy()
				for m in g.team.members:
					m.hp = 5000
				_cast(98)
				if g.last_message == "":
					cast += 1
				cb.clear()      # as entering a map does: the shaking ends, and nobody is hurt (0x454abb)
			_check("at %s Armageddon can be cast %d times after %s, then it is refused (%s)" % [MASTERIES[mastery], cast, how, g.last_message],
				cast == mastery + 1 and g.last_message == "Spell failed" and not g.is_red())
	g.set_clock(now)


## A party that leaves the map while Armageddon has its creatures in the air finds them on the
## ground when it comes back, a body too.
func _left_in_armageddon() -> void:
	_ready_party()
	_learn(2)
	var party: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	_sturdy()
	_cast(98)
	await _frames(110)
	var up: Array = herd.all.filter(func(c) -> bool: return _over_floor(c) > 1.0)
	if not _check("Armageddon has %d creatures more than 1 m up in the air after 1.8 seconds" % up.size(), up.size() > 1):
		cb.clear()
		return
	herd.wound(up[0], 9999)
	var bodies: int = herd.all.filter(func(c) -> bool: return not herd.alive(c)).size()
	await _go_to("d01")
	_check("leaving the map ends it: the world has its colours", not g.is_red() and cb.missiles.is_empty())
	await _go_to("oute3")
	var highest := 0.0
	for c in herd.all:
		highest = maxf(highest, _over_floor(c))
	_check("who comes back finds every creature on the ground (%.2f m over it at most), the one that died up there too" % highest,
		highest < 0.1 and bodies > 0 and herd.all.filter(func(c) -> bool: return not herd.alive(c)).size() == bodies)
	_everyone_home(party, turn)
	_learn(-1)
	_ready_party()


## How far creature `c` is above what is under it, in metres; 0 for one that flies.
func _over_floor(c: RefCounted) -> float:
	var under: Dictionary = g.level.ray(c.place + Vector3(0.0, 0.3, 0.0), c.place - Vector3(0.0, 60.0, 0.0))
	return 0.0 if c.rec.fly or under.is_empty() else c.place.y - under.position.y


## The party enters `map`, and its creatures are there.
func _go_to(map: String) -> void:
	g.enter(map, {})
	var waited := 0
	while (g.level == null or g.level.map != map or not g.level.populated) and waited < 600:
		await physics_frame
		waited += 1
	herd = g.level.herd


func _everyone_home(party: Vector3, turn: Vector3) -> void:
	for c in herd.all:
		c.place = c.start
		c.push = Vector3.ZERO
	g.player.global_position = party
	g.player.rotation = turn
	g.player.camera.rotation = Vector3.ZERO


## Dark spells take no spell points in the minute after midnight, every day, and Light spells
## none in the minute after noon (0x422bfe); their recovery stays, and other schools' spells
## cost what they always do.  With too few points for the table's price the Spellbook and
## Ctrl+click cast them all the same in that minute, but F attacks (0x42b1cd).
func _free_spells() -> void:
	_ready_party()
	var now: float = g.time
	var gob = await _place_target(3.0)
	if gob == null:
		return
	_sturdy()
	_learn(0)
	var m: Dictionary = g.team.members[ZOLTAN - 1]
	for day in [336, 336 + 40]:     # the first day of a year, and one well into it
		var wrong: Array = []
		for row in [[92, 23, 59.9, 50], [92, 0, 0.0, 0], [92, 0, 0.9, 0], [92, 0, 1.0, 50], [92, 12, 0.0, 50], [92, 1, 0.0, 50],
				[82, 11, 59.9, 40], [82, 12, 0.0, 0], [82, 12, 0.9, 0], [82, 12, 1.0, 40], [82, 0, 0.0, 40],
				[15, 0, 0.0, 4], [15, 12, 0.0, 4]]:
			g.set_clock(day * 1440.0)
			_at_hour(row[1], row[2])
			_cast(row[0])
			if int(m.full_sp) - int(m.sp) != row[3] or not is_equal_approx(m.recovery / POINT, SPELLS[row[0]][2][0][1]) or cb.missiles.is_empty():
				wrong.append("%s at %d:%04.1f: %d points, recovery %.0f, %d missiles" % [SPELLS[row[0]][0], row[1], row[2],
					int(m.full_sp) - int(m.sp), m.recovery / POINT, cb.missiles.size()])
			cb.clear()
		_check("on day %d of the year Shrapmetal, of Dark, is free from 0:00 to 0:01, Destroy Undead, of Light, from 12:00 to 12:01, and Sparks never; the recovery stays (not: %s)" % [
			g.day_of_year(), wrong], wrong.is_empty())
	for row in [[92, 0], [82, 12]]:
		var spell: int = row[0]
		_at_hour(row[1])
		_cast(spell, 0)
		var sent: int = cb.missiles.size()
		cb.clear()
		_set_quick(ZOLTAN, SPELLS[spell][1], TAB + TAB_STEP * _school(spell))
		m.sp = 0
		g.set_mouse_look(false)
		_click_with_ctrl(_seen_at(gob))
		_check("with no points left %s is cast in its free minute from the Spellbook (%d missiles) and with Ctrl+click (%d)" % [
			SPELLS[spell][0], sent, cb.missiles.size()], sent > 0 and cb.missiles.size() == sent and int(m.sp) == 0 and g.last_message == "")
		cb.clear()
		g.set_mouse_look(true)
		var price: int = SPELLS[spell][2][0][0]
		var did: Array = []
		for key in [KEY_F, KEY_Q]:
			cb.rng.seed = 5         # both hit, or both miss
			_press_f(ZOLTAN, price - 1, key)
			did.append([cb.missiles.map(func(mi) -> int: return int(mi.object)), m.recovery / POINT, int(m.sp), g.sounds.heard[0]])
			await _until_quiet(FLIGHT)
		_check("F with %d points then is the attack, as Q (missiles, recovery, points, sound: %s and %s)" % [price - 1, did[0], did[1]],
			did[0] == did[1] and did[0][2] == price - 1 and not g.sounds.heard.has(_sound(spell)))
		_press_f(ZOLTAN, price)
		_check("and with %d it casts %s and leaves them (%d missiles, %d points)" % [price, SPELLS[spell][0], cb.missiles.size(), m.sp],
			cb.missiles.size() == sent and int(m.sp) == price and g.sounds.heard.has(_sound(spell)))
		cb.clear()
		_at_hour(row[1], 1.0)
		_cast(spell, price - 1)
		_check("a minute later too few points refuse it again (%s)" % g.last_message,
			g.last_message == "Not enough spell points" and int(m.sp) == price - 1 and m.recovery == 0.0 and cb.missiles.is_empty())
	g.set_clock(now)
	_learn(-1)
	_ready_party()


## Roderick, ready and with `points` spell points, chooses Spirit Arrow in the Spellbook.
func _cast_with(points: int) -> void:
	var m: Dictionary = g.team.members[RODERICK - 1]
	m.sp = points
	m.recovery = 0.0
	g.team.choose(RODERICK)
	g.sounds.heard.clear()
	g.last_message = ""
	g._unhandled_input(_key(KEY_C, false))
	_click_book(SPIRIT_ARROW_AT)
	_click_book(SPIRIT_ARROW_AT)


## Member `n`, ready and with `points` spell points, presses F, or `key`; what was heard and
## said before is forgotten.
func _press_f(n: int, points: int, key := KEY_F) -> void:
	var m: Dictionary = g.team.members[n - 1]
	m.sp = points
	m.recovery = 0.0
	g.team.choose(n)
	g.sounds.heard.clear()
	g.last_message = ""
	g._unhandled_input(_key(key, false))


## Member `n` opens the Spellbook, at the page of the school's `tab` if one is named, selects
## the spell at `at` on it and clicks the Set Quick Spell tab.
func _set_quick(n: int, at: Vector2, tab := Vector2.ZERO) -> void:
	g.team.members[n - 1].recovery = 0.0
	g.team.choose(n)
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_C, false))
	if tab != Vector2.ZERO:
		_click_book(tab)
	_click_book(at)
	_click_book(QUICK_TAB)


## The quick spell (0x42ca8d, 0x42b167): Roderick sets Spirit Arrow in the Spellbook, and F
## casts it until his points are gone; then F is his attack.
func _quick_spell() -> void:
	_ready_party()
	_learn(-1)
	var gob = await _place_target(3.0)
	if gob == null:
		return
	gob.hp = 5000
	var m: Dictionary = g.team.members[RODERICK - 1]
	m.sp = 7
	_check("nobody starts with a quick spell", g.team.members.all(func(each: Dictionary) -> bool: return int(each.get("quick", -1)) == 0))
	_set_quick(RODERICK, SPIRIT_ARROW_AT)
	_check("the Set Quick Spell tab makes the selected Spirit Arrow Roderick's quick spell and closes the book; nothing is cast",
		int(m.get("quick", -1)) == 45 and not g.spellbook.visible and g._world.process_mode == Node.PROCESS_MODE_INHERIT
		and int(m.sp) == 7 and m.recovery == 0.0 and cb.missiles.is_empty())
	_press_f(RODERICK, 7)
	_check("F casts it: 7 spell points to %d, recovery of %.0f, and object 5000 flies" % [m.sp, m.recovery / POINT],
		int(m.sp) == 6 and is_equal_approx(m.recovery / POINT, 90.0) and cb.missiles.size() == 1
		and int(cb.missiles[0].object) == 5000 and g.sounds.heard.has(14000))
	await _until_quiet(FLIGHT)
	var was: Vector3 = gob.place
	for i in 6:
		gob.place = was
		_press_f(RODERICK, int(m.sp))
		await _until_quiet(FLIGHT)
	_check("after seven casts his 7 points are gone (%d)" % m.sp, int(m.sp) == 0 and g.sounds.heard.has(14000))
	# With too few points, as with no quick spell, F is the member's attack: what Q does.
	for who in [[RODERICK, "too few points for his quick spell", 0, 120.0, 0], [ALEXIS, "no quick spell", 7, 100.0, 1]]:
		var each: Dictionary = g.team.members[who[0] - 1]
		var did: Array = []
		if who[0] == ALEXIS:        # from too far for a blow: a shot
			gob = await _place_target(8.0)
			if gob == null:
				return
			gob.hp = 5000
			was = gob.place
		for key in [KEY_F, KEY_Q]:
			gob.place = was
			_press_f(who[0], who[2], key)
			did.append([cb.missiles.map(func(mi) -> int: return int(mi.object)), each.recovery / POINT, int(each.sp), g.sounds.heard[0]])
			await _until_quiet(FLIGHT)
		_check("with %s F is %s's attack, as Q (missiles, recovery, points, sound: %s and %s)" % [who[1], each.name, did[0], did[1]],
			did[0] == did[1] and is_equal_approx(did[0][1], who[3]) and did[0][0] == ([500] if who[4] else []) and did[0][2] == who[2])
	# The school's emblem clears it (0x42ca93), and the tab with nothing selected sets none.
	m.recovery = 0.0
	g.team.choose(RODERICK)
	g._unhandled_input(_key(KEY_C, false))
	_click_book(SPIRIT_ARROW_AT)
	g.sounds.heard.clear()
	_click_book(EMBLEM)
	var cleared: bool = int(m.quick) == 0 and g.spellbook.visible and g.spellbook.selected == 0 and g.sounds.heard == [203]
	_click_book(QUICK_TAB)
	_check("the emblem clears Roderick's quick spell and the selection, with sound 203; the tab then sets nothing, with 203 too, and the book stays (%s)" % [g.sounds.heard],
		cleared and int(m.quick) == 0 and g.spellbook.visible and g.sounds.heard == [203, 203])
	g._unhandled_input(_key(KEY_ESCAPE, false))
	# Shift+K's fourth press brings back the quick spell each had, and takes one learnt from it.
	_set_quick(RODERICK, SPIRIT_ARROW_AT)
	g._unhandled_input(_key(KEY_K))
	_set_quick(RODERICK, BLESS_AT)
	_set_quick(ZOLTAN, SPELLS[6][1], TAB)
	var learnt: Array = g.team.members.map(func(each: Dictionary) -> int: return int(each.quick))
	for press in 3:
		g._unhandled_input(_key(KEY_K))
	var back: Array = g.team.members.map(func(each: Dictionary) -> int: return int(each.quick))
	_check("Bless and Fireball, learnt from Shift+K, can be quick spells (%s) until its fourth press brings back Spirit Arrow and none (%s)" % [learnt, back],
		learnt == [46, 0, 0, 6] and back == [45, 0, 0, 0])
	# While the member recovers F does nothing.
	m.sp = 7
	g.team.selected = RODERICK
	m.recovery = 1.0
	g.sounds.heard.clear()
	g._unhandled_input(_key(KEY_F, false))
	_check("while he recovers F does nothing", int(m.sp) == 7 and m.recovery == 1.0 and cb.missiles.is_empty() and g.sounds.heard.is_empty())
	# A spell the viewer does not have yet can be set all the same: Zoltan's Torch Light.
	_set_quick(ZOLTAN, TORCH_LIGHT_AT)
	_press_f(ZOLTAN, 22)
	var zoltan: Dictionary = g.team.members[ZOLTAN - 1]
	_check("F with a quick spell the viewer does not have yet says so and costs nothing (%s)" % g.last_message,
		int(zoltan.quick) == 1 and int(zoltan.sp) == 22 and zoltan.recovery == 0.0 and g.last_message.begins_with("Torch Light"))
	_ready_party()


## The attack spells of the other schools as quick spells, each set in the Spellbook: F and
## Ctrl+click on the Goblin cast it, for its points and recovery as a Master, and its missile
## flies at the Goblin.
func _quick_attack_spells() -> void:
	_ready_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var objects := {13: 2010, 18: 2060, 20: 2080, 24: 3010, 28: 3050, 30: 3070, 32: 3090, 35: 4010, 37: 4030, 39: 4050,
		44: 4100, 58: 6020, 65: 6090, 70: 7030, 76: 7090, 82: 8040, 87: 8090, 90: 9010, 97: 9080}
	var wrong: Array = []
	for spell in objects:
		var n := _caster(spell)
		var m: Dictionary = g.team.members[n - 1]
		_set_quick(n, SPELLS[spell][1], TAB + TAB_STEP * _school(spell))
		for way in ["F", "Ctrl+click"]:
			g.set_mouse_look(way == "F")
			if way == "F":
				_press_f(n, int(m.full_sp))
			else:
				m.sp = m.full_sp
				m.recovery = 0.0
				g.team.choose(n)
				_click_with_ctrl(_seen_at(gob))
			var takes: Array = SPELLS[spell][2][2]
			var flies: bool = cb.missiles.size() == 1 and int(cb.missiles[0].object) == objects[spell] \
				and cb.missiles[0].velocity.normalized().dot((herd.middle(gob) - cb.missiles[0].start).normalized()) > 0.9999
			if not flies or int(m.sp) != int(m.full_sp) - takes[0] or not is_equal_approx(m.recovery / POINT, takes[1]):
				wrong.append("%s with %s: %d missiles, %d points, recovery %.0f" % [SPELLS[spell][0], way, cb.missiles.size(),
					int(m.full_sp) - int(m.sp), m.recovery / POINT])
			cb.clear()
	_check("F and Ctrl+click cast each of the %d attack spells of the other schools as a quick spell at the Goblin (not: %s)" % [
		objects.size(), wrong], wrong.is_empty())
	# Those that send many, or none at the Goblin: how many fly.  Ctrl+click is for a spell
	# aimed at a creature (0x421f98), which Armageddon is not.
	var zoltan: Dictionary = g.team.members[ZOLTAN - 1]
	var sent: Array = []
	for row in [[15, 7, 7], [22, 16, 16], [26, 5, 5], [41, 1, 1], [43, 1, 1], [92, 7, 7], [98, 50, 0]]:
		_set_quick(ZOLTAN, SPELLS[row[0]][1], TAB + TAB_STEP * _school(row[0]))
		g.set_mouse_look(true)
		_press_f(ZOLTAN, int(zoltan.full_sp))
		var flying: int = cb.missiles.size()
		cb.clear()
		g.set_mouse_look(false)
		zoltan.sp = zoltan.full_sp
		zoltan.recovery = 0.0
		g.team.choose(ZOLTAN)
		_click_with_ctrl(_seen_at(gob))
		if [flying, cb.missiles.size()] != row.slice(1) or (int(zoltan.sp) == int(zoltan.full_sp)) != (row[2] == 0):
			sent.append([SPELLS[row[0]][0], flying, cb.missiles.size(), zoltan.sp])
		cb.clear()
	_check("so do they Sparks, Starburst, Poison Spray, Rock Blast, Death Blossom and Shrapmetal, and F alone Armageddon (not: %s)" % [sent], sent.is_empty())
	g.set_mouse_look(true)
	_learn(-1)
	_ready_party()


## Click the left button with Ctrl held at a window position, as the window hands it over.
func _click_with_ctrl(at: Vector2) -> void:
	g.sounds.heard.clear()
	g.last_message = ""
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.ctrl_pressed = true
	click.pressed = true
	click.position = at
	g._unhandled_input(click)


## Where in the window the middle of creature `c` is seen.
func _seen_at(c: RefCounted) -> Vector2:
	return g.view_rect().position + g.player.camera.unproject_position(herd.middle(c)) / Vector2(g._world.size) * g.view_rect().size


## Ctrl+click (0x420b2d) casts the quick spell at the creature clicked, and never attacks.
func _ctrl_click() -> void:
	_ready_party()
	_learn(-1)
	var near = await _place_target(8.0)
	if near == null:
		return
	_sturdy()
	var other: RefCounted = herd.all.filter(func(c) -> bool: return c != near and herd.alive(c) and herd.kind(c) == herd.kind(near))[0]
	var party: Vector3 = g.player.global_position
	var ahead: Vector3 = -g.player.global_transform.basis.z
	near.place = g.level.on_ground(party + ahead * 3.0)
	var m: Dictionary = g.team.members[RODERICK - 1]
	_set_quick(RODERICK, SPIRIT_ARROW_AT)
	m.sp = 7
	g.set_mouse_look(false)     # the free pointer: the click is on a creature the party does not look at
	# The other one beside it, where the missile and the mouse reach it: another Goblin of the
	# camp, a dead one, a tree or a bank may be in the way on one side.
	for side in [0.4, -0.4, 0.3, -0.3, 0.5, -0.5]:
		other.place = g.level.on_ground(party + ahead.rotated(Vector3.UP, side) * 5.0)
		if g.creature(_seen_at(other), cb.PICK) == other and _clears_ground(cb.party_shoots_from(), herd.middle(other)):
			break
	_click_with_ctrl(_seen_at(other))
	var to: Vector3 = (herd.middle(other) - cb.party_shoots_from()).normalized()
	_check("Ctrl+click casts Roderick's Spirit Arrow at the creature clicked, not at the nearest one (%d missiles, %d points, recovery %.0f)" % [
		cb.missiles.size(), m.sp, m.recovery / POINT],
		cb.missiles.size() == 1 and int(cb.missiles[0].object) == 5000 and cb.missiles[0].velocity.normalized().dot(to) > 0.9999
		and int(m.sp) == 6 and is_equal_approx(m.recovery / POINT, 90.0) and not g.mouse_look)
	await _until_quiet(FLIGHT)
	m.sp = 0
	m.recovery = 0.0
	g.team.choose(RODERICK)
	_click_with_ctrl(_seen_at(near))
	_check("with too few points it is refused (%s), and he does not attack" % g.last_message,
		g.last_message == "Not enough spell points" and m.recovery == 0.0 and cb.missiles.is_empty() and g.sounds.heard.is_empty())
	# Alexis's quick spell, Wizard Eye, is for no creature, and Serena has none.
	_set_quick(ALEXIS, WIZARD_EYE_AT)
	for who in [[ALEXIS, 12, "Wizard Eye"], [3, 0, "no quick spell"]]:
		var each: Dictionary = g.team.members[who[0] - 1]
		each.recovery = 0.0
		var had := int(each.sp)
		g.team.choose(who[0])
		_click_with_ctrl(_seen_at(near))
		_check("with %s set Ctrl+click on a creature does nothing" % who[2], int(each.quick) == who[1] and int(each.sp) == had
			and each.recovery == 0.0 and cb.missiles.is_empty() and g.last_message == "" and g.sounds.heard.is_empty() and near.hp == 5000)
	# On anything else it is an ordinary click: with the free pointer, one that turns mouse look on.
	g.player.camera.rotation.x = 1.4
	_click_with_ctrl(g.view_rect().get_center())
	_check("on the sky it is an ordinary click", g.mouse_look and cb.missiles.is_empty())
	g.set_mouse_look(true)
	_ready_party()


func _indoors() -> void:
	await _go_to("d01")
	_ready_party()
	_learn(2)
	_refused(9, "Can't cast Meteor Shower indoors!")
	_refused(22, "Can't cast Starburst indoors!")
	_refused(43, "Spell failed")
	_refused(87, "Spell failed")        # by day (it is 9:00)
	_refused(96, "Can't cast MoonRay indoors!")
	_refused(98, "Can't cast Armageddon indoors!")
	_sturdy()
	_cast(6)
	_check("indoors a Fireball still flies", cb.missiles.size() == 1)
	await _until_quiet(FLIGHT)
	await _strikes_in_view()
	await _toxic_cloud_indoors()
	g.player.camera.rotation.x = deg_to_rad(-40.0)
	await _frames(3)
	await _leaps("the floor indoors")
	g.player.camera.rotation = Vector3.ZERO


## Inferno and Prismatic Light, indoors only: everyone in view, for 12 or 25 + the skill, and
## not who is behind the party, nor the party.  Prismatic Light has no explosion: the object
## it looks for, 8061, is not in the game's list (0x428c23).
func _strikes_in_view() -> void:
	var there: RefCounted = null
	var ahead := Vector3.ZERO
	var high := Vector3(0.0, 1.0, 0.0)
	for c in herd.all.filter(func(c) -> bool: return herd.alive(c)):
		for turn in 16:
			var way := Vector3(sin(turn * TAU / 16.0), 0.0, cos(turn * TAU / 16.0))
			# Level floor from it to 5 m away, and nothing in between.
			if there == null and g.level.sees(c.place + high, c.place + high - way * 5.5) and range(1, 6).all(func(m: int) -> bool:
					var floor: Dictionary = g.level.ray(c.place + high - way * m, c.place - high - way * m)
					return not floor.is_empty() and absf(floor.position.y - c.place.y) < 0.05):
				there = c
				ahead = way
	if not _check("Goblinwatch has a creature with level floor for the party 3 m from it, and for another behind the party", there != null):
		return
	var party: Vector3 = there.place - ahead * 3.0
	g.player.global_position = party + Vector3(0.0, 0.05, 0.0)
	g.player.rotation = Vector3(0.0, atan2(-ahead.x, -ahead.z), 0.0)
	g.player.camera.rotation = Vector3.ZERO
	g.player.reset_physics_interpolation()
	await _frames(20)
	var two: Array = [there, herd.all.filter(func(c) -> bool: return herd.alive(c) and c != there)[0]]
	for row in [[10, 22, true, "fire"], [84, 35, false, "magic"]]:
		for c in two:
			herd.kind(c).resist[row[3]] = 0
		for mastery in 3:
			_sturdy()
			two[0].place = party + ahead * 3.0
			two[1].place = party - ahead * 2.0
			_cost(row[0], mastery)
			var lost := two.map(func(c) -> int: return 5000 - int(c.hp))
			_check("it does %d to the creature before the party, with%s an explosion, and nothing to the one behind it or to the party (%s)" % [
				row[1], "" if row[2] else "out", lost], lost == [row[1], 0] and cb.bursts.is_empty() != row[2]
				and g.team.members.all(func(m: Dictionary) -> bool: return int(m.hp) == 5000))
			await _snap("spells_inferno" if row[2] else "spells_prismatic_light")
			await _until_quiet(FLIGHT)
		await _spares(row[0], two[0], party + ahead * 3.0, row[3])
	_ready_party()


# ---- the spells that last ------------------------------------------------------------------------

## Nothing lasts on anyone, everyone is well, and it is 9:00 on the first day.
func _fresh_party() -> void:
	g.spells.stop_asking()
	g.team.end_spells()
	g.set_clock(540.0)
	g.team.days_without_rest = 0
	_ready_party()
	for n in range(1, 5):
		g.team.refresh(n)


## The numbers of member `n` that active spells change.
func _numbers(n: int) -> Dictionary:
	var m: Dictionary = g.team.members[n - 1]
	var out := {ac = int(m.ac), blow = int(m.melee.attack), damage = int(m.melee.dice[2]), blow_delay = int(m.melee.delay)}
	if m.ranged != null:
		out.shot = int(m.ranged.attack)
		out.shot_delay = int(m.ranged.delay)
	for k in STATISTICS.size():
		out[STATISTICS[k]] = Member.stat(m, g.team.rules, k)
	for name in RESISTANCES:
		out[name] = Member.resistance(m, g.team.rules, name.to_lower())
	return out


## What of `now` is not `was` and what `adds` says of `mastery` more.  A spell that raises a
## statistic changes other numbers through it: then only statistics and resistances count.
func _off(was: Dictionary, now: Dictionary, adds: Dictionary, mastery: int) -> Array:
	var raises: bool = adds.keys().any(func(k: String) -> bool: return STATISTICS.has(k))
	var out: Array = []
	for k in was:
		var more: int = adds[k][mastery] if adds.has(k) else 0
		if k == "ac" and more > 0 and was.Speed == 11:      # Serena's Speed takes 1 off an armour class that never shows below 0
			more -= 1
		if now[k] != was[k] + more and not (raises and not STATISTICS.has(k) and not RESISTANCES.has(k)):
			out.append("%s %d, not %d" % [k, now[k], was[k] + more])
	return out


## Cast `spell`, by its caster with all its points, from the Spellbook or as quick spell with F.
func _cast_by(way: String, spell: int) -> void:
	if way == "Spellbook":
		_cast(spell)
		return
	var n := _caster(spell)
	_set_quick(n, SPELLS[spell][1], TAB + TAB_STEP * _school(spell))
	_press_f(n, int(g.team.members[n - 1].full_sp))


## Each of `spells` at each mastery, from the Spellbook and with F: it asks for a member below
## the mastery from which it is for everyone; it costs what the table says; it changes the
## numbers of those it is for, and of nobody else, by what LASTING says; it lasts as long as
## LASTING says; and with it goes all it did.  Then the same at skill 4, by AT_FOUR.
func _lasts(spells: Array) -> void:
	for spell in spells:
		await _lasts_at(spell, 10, LASTING[spell], ["Spellbook", "F"])
		var says: Dictionary = LASTING[spell].duplicate(true)
		for k in says.adds:
			says.adds[k] = AT_FOUR[spell][0]
		says.minutes = AT_FOUR[spell][1]
		await _lasts_at(spell, 4, says, ["Spellbook"])
	_learn(-1)
	_fresh_party()


func _lasts_at(spell: int, skill: int, says: Dictionary, ways: Array) -> void:
	var wrong: Array = []
	for mastery in 3:
		for way in ways:
			_fresh_party()
			_learn(mastery)
			g.team.members[_caster(spell) - 1].skills[12 + _school(spell)] = [skill, mastery]
			var was: Array = range(1, 5).map(_numbers)
			var m: Dictionary = g.team.members[_caster(spell) - 1]
			var points := int(m.full_sp)
			var began: float = g.time
			_cast_by(way, spell)
			var found: Array = []
			var asks: bool = mastery < says.for_all
			var whom := [1, 2, 3, 4]
			if g.spells.is_asking() != asks:
				found.append("asks for a member: %s" % (not asks))
			if asks:
				whom = [spell % 4 + 1]
				g._unhandled_input(_key(KEY_1 + spell % 4, false))
			var takes: Array = SPELLS[spell][2][mastery]
			if points - int(m.sp) != takes[0] or not is_equal_approx(m.recovery / POINT, ASKED if asks else float(takes[1])):
				found.append("%d points, recovery %.1f" % [points - int(m.sp), m.recovery / POINT])
			if not g.sounds.heard.has(_sound(spell)) or not cb.missiles.is_empty():
				found.append("sounds %s, %d missiles" % [g.sounds.heard, cb.missiles.size()])
			for n in range(1, 5):
				for off in _off(was[n - 1], _numbers(n), says.adds if whom.has(n) else {}, mastery):
					found.append("member %d: %s" % [n, off])
			# A minute before its time is up it is all there, and a minute after nothing is.
			var ends: float = began + says.minutes[mastery]
			g.pass_time(ends - 1.0 - g.time)
			await process_frame
			await process_frame
			for n in range(1, 5):
				for off in _off(was[n - 1], _numbers(n), says.adds if whom.has(n) else {}, mastery):
					found.append("a minute before the end member %d: %s" % [n, off])
			if whom.any(func(n: int) -> bool: return not _anything_on(n)):
				found.append("ends too early")
			g.pass_time(ends + 1.0 - g.time)
			await process_frame
			await process_frame
			if range(1, 5).any(_anything_on):
				found.append("lasts longer than %d minutes" % says.minutes[mastery])
			var weak: Array = range(1, 5).filter(func(n: int) -> bool: return g.team.has(n, g.team.WEAK))
			if weak != (whom if spell in [5, 85] else []):
				found.append("Weak after it: %s" % [weak])
			for n in weak:
				g.team.end(n, g.team.WEAK)
			for n in range(1, 5):
				for off in _off(was[n - 1], _numbers(n), {}, mastery):
					found.append("after it member %d: %s" % [n, off])
			if not found.is_empty():
				wrong.append("%s, %s: %s" % [MASTERIES[mastery], way, ", ".join(found)])
	_check("%s at skill %d and each mastery, from the %s: its cost and sound, whom it is for, what it adds (%s) and the %s minutes it lasts (not: %s)" % [
		SPELLS[spell][0], skill, " and with ".join(ways), says.adds, says.minutes, wrong], wrong.is_empty())


## An active spell is on member `n` or on the whole party.
func _anything_on(n: int) -> bool:
	return not g.team.members[n - 1].active.places().is_empty() or not g.team.active.places().is_empty()


## The party's protections, and all five at once.
func _protections() -> void:
	await _lasts([3, 14, 25, 36, 69, 94])


## Haste, Shield, Stone Skin, Bless and Heroism: for one member, from Expert for all.
func _bracing() -> void:
	await _lasts([5, 17, 38, 46, 51])


## Lucky Day, Meditation, Precision, Speed and Power: for one member, at Master for all.  And
## what a raised statistic does to the rest: Speed 13 raised by 30 is 43.
func _raising() -> void:
	await _lasts([48, 56, 59, 73, 75])
	_learn(0)
	var m: Dictionary = g.team.members[RODERICK - 1]
	var ac := int(m.ac)
	var delay := int(m.melee.delay)
	_cast(73)
	g._unhandled_input(_key(KEY_1, false))
	# The game's bonuses (0x482dc0): 13 gives 0, 40 to 49 give 8.
	_check("Speed for Roderick, 13 to 43, brings his armour class from %d to %d and his recovery from %d to %d" % [ac, m.ac, delay, m.melee.delay],
		int(m.ac) == ac + 8 and int(m.melee.delay) == delay - 8)
	g.last_message = ""
	g._unhandled_input(_key(KEY_TAB))
	_check("and the party's list says so", g.last_message.contains("Speed 43"))
	# With the 50 of Shift+K, at its skill of 15: 13 + 50 + 2 x 15 + 10.
	_fresh_party()
	g.team.learn(0)
	_cast(73)
	g._unhandled_input(_key(KEY_1, false))
	_check("on top of Shift+K's 50 it makes 103 (%d)" % Member.stat(m, g.team.rules, Member.SPEED), Member.stat(m, g.team.rules, Member.SPEED) == 103)
	g.team.learn(0, 10, 0)
	_fresh_party()
	_learn(2)
	for spell in [38, 46, 51, 94, 5]:
		_cast(spell)
	g._unhandled_input(_key(KEY_TAB))
	# Roderick: a Longsword's 3d3 with armour class 14, attack 2, damage 2 and recovery 120 of his own.
	_check("it also gives the numbers he fights with (%s)" % g.team.describe(RODERICK)[3], g.last_message.contains(
		"Armour class 29, blow +17 for 3d3+17 every 95. Resists all kinds 40\n"))
	_fresh_party()
	_check("and without spells his own (%s)" % g.team.describe(RODERICK)[3], g.team.describe(RODERICK)[3] == "Armour class 14, blow +2 for 3d3+2 every 120")
	for spell in [3, 25, 36]:
		g.team.members[ZOLTAN - 1].skills[12 + _school(spell)] = [5 if spell == 36 else 10, 2]
		_cast(spell)
	_check("what he resists stands together where it is as much (%s)" % g.team.describe(RODERICK)[3], g.team.describe(RODERICK)[3].ends_with(". Resists Fire/Cold 30, Magic 15"))
	g.clear_message()
	_learn(-1)
	_fresh_party()


## Guardian Angel, Day of the Gods and Hour of Power are for everyone at every mastery.  Hour
## of Power's Haste ends before the rest of it.
func _whole_party() -> void:
	await _lasts([50, 83])
	for mastery in 3:
		_fresh_party()
		_learn(mastery)
		_cast_by("F", 85)
		var by_key: Array = range(1, 5).map(_numbers)
		_fresh_party()
		_cast(85)
		_check("Hour of Power at %s does the same with F and from the Spellbook" % MASTERIES[mastery],
			by_key == range(1, 5).map(_numbers) and int(by_key[0].blow) == 17)
		_fresh_party()
		g.team.begin(ALEXIS, g.team.WEAK, g.time)
		var was: Array = range(1, 5).map(_numbers)
		_cast(85)
		var m: Dictionary = g.team.members[ZOLTAN - 1]
		_check("Hour of Power at %s costs %d points and a recovery of %.0f" % [MASTERIES[mastery], int(m.full_sp) - int(m.sp), m.recovery / POINT],
			int(m.full_sp) - int(m.sp) == 55 and is_equal_approx(m.recovery / POINT, 250.0) and g.sounds.heard.has(17070))
		var hasteless: Dictionary = LASTING[85].adds.duplicate()
		hasteless.erase("blow_delay")
		hasteless.erase("shot_delay")
		var found: Array = []
		for n in range(1, 5):
			found += _off(was[n - 1], _numbers(n), hasteless if n == ALEXIS else LASTING[85].adds, mastery)
		_check("it adds 15 to armour class, both attacks and damage and takes 25 off the recovery, but for Weak Alexis (not: %s)" % [found], found.is_empty())
		g.pass_time([84.0, 94.0, 184.0][mastery] + 1.0)
		await process_frame
		await process_frame
		var weak: Array = range(1, 5).map(func(n: int) -> bool: return g.team.has(n, g.team.WEAK))
		found = []
		for n in range(1, 5):
			g.team.end(n, g.team.WEAK)
			if n != ALEXIS:
				found += _off(was[n - 1], _numbers(n), hasteless, mastery)
		_check("its Haste runs out after %d minutes and leaves everyone Weak; the rest stays (not: %s)" % [[84, 94, 184][mastery], found],
			found.is_empty() and not weak.has(false))
		g.pass_time([80.0, 120.0, 480.0][mastery] + 1.0)
		await process_frame
		await process_frame
		_check("and ends after %d minutes" % LASTING[85].minutes[mastery], not range(1, 5).any(_anything_on))
		# At skill 4: 5 + 4, and 64 minutes and 10, 15 or 60 for each point; its Haste 64 and 2, 3 or 12.
		_fresh_party()
		g.team.members[ZOLTAN - 1].skills[19] = [4, mastery]
		_cast(85)
		var on: RefCounted = g.team.members[RODERICK - 1].active
		var left: Array = [0, 1, 4, 3, 2].map(func(place: int) -> float: return on.left(place, g.time))
		var lasts: float = [104.0, 124.0, 304.0][mastery]
		_check("at skill 4 it adds %d and lasts %s minutes" % [on.power(0), left],
			on.power(0) == 9 and on.power(1) == 9 and on.power(4) == 9 and left == [lasts, lasts, lasts, lasts, [72.0, 76.0, 112.0][mastery]])
	_learn(-1)
	_fresh_party()


## Click face `n` of the frame, as the window hands the click over.
func _click_face(n: int) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = g.overlay.origin + (g.overlay.FACE_BUTTONS[n - 1] + Vector2(g.overlay.wide / 2.0, 0.0)) * g.overlay.unit
	g._unhandled_input(click)


## A spell for one member asks which (0x422000): the world stands still, only a face, its key
## and Esc do anything, and nothing is spent before the answer.
func _asking() -> void:
	_fresh_party()
	_learn(0)
	var m: Dictionary = g.team.members[ZOLTAN - 1]
	var points := int(m.full_sp)
	_cast(5)
	_check("Haste at Normal says \"%s\" and has cost nothing yet (%d points, recovery %.0f, sounds %s)" % [g.last_message, points - int(m.sp), m.recovery / POINT, g.sounds.heard],
		g.last_message == "Select Target" and int(m.sp) == points and m.recovery == 0.0 and not g.sounds.heard.has(10040) and not range(1, 5).any(_anything_on))
	var now: float = g.time
	for code in [KEY_Q, KEY_F, KEY_C, KEY_R, KEY_T, KEY_TAB]:
		g._unhandled_input(_key(code, false))
	await _frames(30)
	_check("the world and its clock stand still meanwhile, and no other key does anything",
		g.time == now and g._world.process_mode == Node.PROCESS_MODE_DISABLED and cb.missiles.is_empty() and not g.spellbook.visible
		and not g.rest.visible and not g.calendar.visible and g.team.selected == ZOLTAN and g.spells.is_asking())
	_click_face(ALEXIS)
	_check("a click on Alexis's face casts it on her alone: %d points, a recovery of %.1f, and the world goes on" % [points - int(m.sp), m.recovery / POINT],
		range(1, 5).filter(_anything_on) == [ALEXIS] and points - int(m.sp) == 5 and is_equal_approx(m.recovery / POINT, ASKED)
		and g.sounds.heard.has(10040) and not g.spells.is_asking() and g._world.process_mode == Node.PROCESS_MODE_INHERIT)
	_fresh_party()
	_cast(17)
	g._unhandled_input(_key(KEY_ESCAPE, false))
	_check("Esc takes a Shield back: nothing is spent, nobody has it, the menu stays shut and the world goes on",
		int(m.sp) == points and m.recovery == 0.0 and not range(1, 5).any(_anything_on) and not g.menu_open()
		and not g.spells.is_asking() and g._world.process_mode == Node.PROCESS_MODE_INHERIT)
	# The points are only looked at once the member is chosen (0x42c3a7).
	_cast(5, 4)
	var asked: bool = g.spells.is_asking() and g.last_message == "Select Target"
	g._unhandled_input(_key(KEY_2, false))
	_check("with too few points it asks all the same, and then says \"%s\": nothing is cast, but the recovery of %.1f stays" % [g.last_message, m.recovery / POINT],
		asked and g.last_message == "Not enough spell points" and int(m.sp) == 4 and is_equal_approx(m.recovery / POINT, ASKED)
		and not range(1, 5).any(_anything_on))
	# Whoever is chosen, also one who is Dead (0x42c3a7); a click beside the faces chooses nobody.
	_fresh_party()
	g.team.begin(ALEXIS, g.team.DEAD, g.time)
	_cast(17)
	var beside := InputEventMouseButton.new()
	beside.button_index = MOUSE_BUTTON_LEFT
	beside.pressed = true
	beside.position = g.view_rect().get_center()
	g._unhandled_input(beside)
	var still: bool = g.spells.is_asking() and int(m.sp) == points
	_click_face(ALEXIS)
	_check("a click into the world chooses nobody, and Dead Alexis can be chosen",
		still and range(1, 5).filter(_anything_on) == [ALEXIS] and points - int(m.sp) == 8)
	# The creature's box the right button holds open does not stay in front of the question.
	_fresh_party()
	if _check("the build has the creature's box", g.info != null):
		_set_quick(ZOLTAN, SPELLS[5][1], TAB)
		g.info.show_for(herd.all[0], Vector2(100.0, 100.0))
		_press_f(ZOLTAN, points)
		var open: bool = g.info.visible
		await process_frame
		await process_frame
		_check("a creature's box closes when a spell asks", open and g.spells.is_asking() and not g.info.visible)
		g._unhandled_input(_key(KEY_ESCAPE, false))
	# Another map takes the question back, as the party is elsewhere.
	_fresh_party()
	_cast(5)
	var map: String = g.level.map
	await _go_to(map)
	_check("on a new map nobody is asked any more, nothing is spent and the world goes on",
		not g.spells.is_asking() and int(m.sp) == points and m.recovery == 0.0 and g._world.process_mode == Node.PROCESS_MODE_INHERIT)
	# A Weak member gets no Haste (0x42379f), but it costs the same.
	_fresh_party()
	g.team.begin(SERENA, g.team.WEAK, g.time)
	_cast(5)
	g._unhandled_input(_key(KEY_3, false))
	_check("Haste does nothing for Weak Serena and costs the same (%d points, recovery %.1f)" % [points - int(m.sp), m.recovery / POINT],
		not range(1, 5).any(_anything_on) and points - int(m.sp) == 5 and is_equal_approx(m.recovery / POINT, ASKED) and g.sounds.heard.has(10040))
	_learn(-1)
	_fresh_party()


## Cast again, a spell takes the place of one that ends no later, whatever their strength
## (0x44a970).  A rest and a wait on the Rest screen, and a trip.
func _running_out() -> void:
	_fresh_party()
	_learn(2)
	var serena: Dictionary = g.team.members[SERENA - 1]
	var before := int(_numbers(RODERICK).blow)
	var adds := func() -> int: return int(_numbers(RODERICK).blow) - before
	_cast(46)
	var strong: int = adds.call()
	serena.skills[16] = [2, 2]
	_cast(46)
	var earlier: int = adds.call()      # 64 + 15 x 2 = 94 minutes end before the 214 of the first
	g.pass_time(150.0)
	await process_frame
	_cast(46)
	_check("Bless at skill 10 adds %d; at skill 2 it changes nothing while it would end sooner (%d), and takes the stronger one's place once it ends later (%d)" % [
		strong, earlier, adds.call()], strong == 15 and earlier == 15 and adds.call() == 7)
	# One that would end at the same time takes its place too, also a weaker one.
	_fresh_party()
	var zoltan: Dictionary = g.team.members[ZOLTAN - 1]
	var fire: Array = []
	for mastery in [2, 0]:
		zoltan.skills[12] = [10, mastery]
		_cast(3)
		fire.append(int(_numbers(RODERICK).Fire))
	_check("a Normal Protection from Fire takes the place of a Master's that ends with it (%s)" % [fire], fire == [30, 10])
	# At its last moment it is still there, and with the clock's next tick it is not (0x44ab00).
	var ends: float = g.time + 600.0
	g.team.run_out(ends)
	var last: bool = _anything_on(RODERICK)
	g.team.run_out(ends + 1.0 / 256.0)
	_check("it lasts until its last moment, and not longer", last and not _anything_on(RODERICK))
	# Haste that runs out makes one who is Weak already Weak anew (0x4889c4).
	_fresh_party()
	zoltan.skills[12] = [10, 2]
	_cast(5)
	g.team.begin(ALEXIS, g.team.WEAK, g.time)
	var at: float = g.time + 100.0
	g.team.run_out(at)
	_check("Haste that runs out begins Alexis's Weak anew", g.team.since(ALEXIS, g.team.WEAK) == at)
	# What a member has above its full points stays when the spell that raised them ends.
	_fresh_party()
	var full: Array = [int(serena.full_hp), int(serena.full_sp)]
	serena.skills[17] = [10, 2]
	serena.skills[18] = [10, 2]
	_cast(56)
	_cast(75)
	var raised: Array = [int(serena.full_hp), int(serena.full_sp)]
	serena.hp = raised[0]
	serena.sp = raised[1]
	g.team.run_out(g.time + 601.0)
	_check("Power and Meditation raise Serena's full points from %s to %s, and she keeps what she has above them when they end (%s)" % [
		full, raised, [serena.hp, serena.sp]], raised[0] > full[0] and raised[1] > full[1]
		and [int(serena.full_hp), int(serena.full_sp)] == full and [int(serena.hp), int(serena.sp)] == raised)
	# A rest ends them all as it begins, and nobody is Weak after its Haste.
	_fresh_party()
	_cast(94)
	_cast(5)
	_cast(38)
	var odds: Dictionary = g.level.info.get("rest_encounter", {})
	g.level.info.erase("rest_encounter")
	g.party.Food = 20
	var on: bool = range(1, 5).all(_anything_on)
	g.rest.open()
	g.rest.choose("rest")
	_check("a rest ends every active spell, and nobody is Weak for the Haste",
		on and not range(1, 5).any(_anything_on) and not range(1, 5).any(func(n: int) -> bool: return g.team.has(n, g.team.WEAK)))
	g.rest.close()
	g.level.info.rest_encounter = odds
	await process_frame
	# A wait only passes the time: 94 minutes of Haste, two hours of waiting.
	_fresh_party()
	_cast(5)
	_cast(38)
	g.rest.open()
	for hours in 2:
		g.rest.choose("hour")
		while g.rest.state != g.rest.NONE:
			await process_frame
	await process_frame
	var active: Array = range(1, 5).map(func(n: int) -> Array: return g.team.members[n - 1].active.places())
	var weak: bool = range(1, 5).all(func(n: int) -> bool: return g.team.has(n, g.team.WEAK))
	g.rest.close()
	_check("two hours of waiting run Haste out, everyone Weak, and leave Stone Skin (%s)" % [active],
		weak and active.all(func(places: Array) -> bool: return places == [4]))
	# The fourth day without a rest ends the bonuses, not the active spells (0x484520).
	_fresh_party()
	_cast(38)
	g.team.days_without_rest = 3
	g.team.day_passes(g.time, 5)
	_check("a fourth day without a rest leaves Stone Skin", range(1, 5).all(_anything_on))
	_fresh_party()
	_cast(50)
	_cast(83)
	_cast(5)
	g._trip(2)
	await process_frame
	_check("a trip ends them too, and nobody is Weak for the Haste", not range(1, 5).any(_anything_on)
		and not range(1, 5).any(func(n: int) -> bool: return g.team.has(n, g.team.WEAK)))
	_learn(-1)
	_fresh_party()


## Shield halves what a creature's arrow and laser bolt do (0x431f3e), and nothing else.
func _shield() -> void:
	_fresh_party()
	_learn(2)
	var c: RefCounted = herd.all[0]
	var kind: Dictionary = c.kind
	c.kind = kind.merged({"prefers": "0", "level": 100, "attacks": [{"type": "Phys", "dice": [1, 1, 159], "chance": 100}]}, true)
	var lost := {}
	for shielded in [false, true]:
		_fresh_party()
		if shielded:
			_cast(17)
		for object in [500, 590, 520, 0]:
			var losses: Array = []
			for k in 8:
				for m in g.team.members:
					m.hp = 1000
				if object == 0:
					cb._strike_party(c, 0)
				else:
					var to: Vector3 = g.player.global_position + Vector3(0.0, 1.0, 0.0)
					cb.launch(object, to + Vector3(0.0, 1.5, 2.0), to, {creature = c, index = 0})
					await _until_quiet(120)
				for m in g.team.members:
					if int(m.hp) != 1000 and not losses.has(1000 - int(m.hp)):
						losses.append(1000 - int(m.hp))
			lost[[object, shielded]] = losses
	c.kind = kind
	_check("an arrow and a laser bolt of 160 take %s and %s, with Shield %s and %s" % [lost[[500, false]], lost[[590, false]], lost[[500, true]], lost[[590, true]]],
		[lost[[500, false]], lost[[590, false]], lost[[500, true]], lost[[590, true]]] == [[160], [160], [80], [80]])
	_check("a fire bolt and a blow take 160 with it as without (%s, %s)" % [lost[[520, true]], lost[[0, true]]],
		[lost[[520, false]], lost[[0, false]], lost[[520, true]], lost[[0, true]]] == [[160], [160], [160], [160]])
	_learn(-1)
	_fresh_party()


## With a Guardian Angel the party that falls keeps half its gold and wakes with 1 hit point,
## half its hit points or all of them, by the caster's mastery (0x453d82).
func _guardian_angel() -> void:
	var gold: int = int(g.party.Gold)
	for mastery in [-1, 0, 1, 2]:
		_fresh_party()
		_learn(maxi(mastery, 0))
		if mastery >= 0:
			_cast(50)
		_cast(38)       # another one, which goes too
		if g.spells.is_asking():
			g._unhandled_input(_key(KEY_1, false))
		g.party.Gold = 1001
		for m in g.team.members:
			m.hp = 0
		for n in range(1, 5):
			g.team.begin(n, g.team.UNCONSCIOUS, g.time)
		cb.party_down()
		var full: Array = g.team.members.map(func(m: Dictionary) -> int: return int(m.full_hp))
		var hp: Array = g.team.members.map(func(m: Dictionary) -> int: return int(m.hp))
		var expect: Array = full.map(func(most: int) -> int: return [1, 1, most / 2, most][mastery + 1])
		_check("the party falls %s: %d of 1001 gold and hit points %s of %s are left, and no active spell" % [
			"without an angel" if mastery < 0 else "with one of %s" % MASTERIES[mastery], g.party.Gold, hp, full],
			int(g.party.Gold) == (0 if mastery < 0 else 500) and hp == expect and not range(1, 5).any(_anything_on))
		for i in 5:
			await process_frame
	herd = g.level.herd
	g.party.Gold = gold
	_learn(-1)
	_fresh_party()


## Which overlays lie over the frame, and where on the game's screen: the wide screen's middle
## and right-hand parts moved back.
func _icons() -> Dictionary:
	var out := {}
	for i in g.overlay.icons():
		var shift: float = 0.0 if i.overlay == 10007 else g.overlay.wide if i.overlay > 10007 else g.overlay.wide / 2.0
		out[int(i.overlay)] = out.get(int(i.overlay), []) + [i.at - Vector2(shift, 0.0)]
	return out


## The stars a cast shows on the faces, for the game's 96 ticks and in both looks, and the
## icons of what lasts, each where the game has it (docs/FORMATS.md, "Active spells").
func _active_look() -> void:
	_fresh_party()
	_learn(0)
	var shown: Array = []
	for row in [[3, 1020, [1, 2, 3, 4]], [46, 5010, [2]], [83, 8050, [1, 2, 3, 4]], [94, 1020, [1, 2, 3, 4]], [50, 0, []]]:
		g.overlay.stars.clear()
		_cast(row[0])
		if g.spells.is_asking():
			g._unhandled_input(_key(KEY_2, false))
		var stars: Array = g.overlay.stars.map(func(s: Dictionary) -> Array: return [s.overlay, s.member])
		if stars != row[2].map(func(n: int) -> Array: return [row[1], n]):
			shown.append([SPELLS[row[0]][0], stars])
	_check("Protection from Fire, Day of the Gods and Day of Protection show their stars on every face, Bless on the chosen one, Guardian Angel none (not: %s)" % [shown], shown.is_empty())
	g.overlay.stars.clear()
	_fresh_party()
	_cast(46)
	g._unhandled_input(_key(KEY_1, false))
	var waited := 0
	while not g.overlay.stars.is_empty() and waited < 120:
		await process_frame
		waited += 1
	_check("they last 0.75 s (%d frames of 60 a second)" % waited, absi(waited - 45) <= 1)
	var every: Array = [1020, 2020, 3020, 1040, 2050, 4020, 4040, 5010, 5030, 5060, 6000, 6030, 7020, 7060, 7080, 8050, 8070]
	_check("every such overlay has 6 pictures with their stars measured", every.all(func(id: int) -> bool:
		var pictures: Array = g.overlay._pictures(id)
		return pictures.size() == 6 and pictures.all(func(p: Dictionary) -> bool: return not p.glints.is_empty())))
	# The icons, by hand: the left upper corner of a picture of w x h around (x, y) is
	# (x - w / 2 + 1, y + h / 2 - h + 1), and of the party's, which stand on y, (x - w / 2 + 1, y - h + 1).
	_fresh_party()
	_learn(2)
	_cast(85)
	_cast(94)
	_cast(50)
	var icons := _icons()
	var where := {10000: Vector2(13.0, 449.0), 10001: Vector2(22.0, 461.0), 10002: Vector2(41.0, 469.0), 10003: Vector2(61.0, 460.0),
		10004: Vector2(77.0, 464.0), 10007: Vector2(0.0, -8.0), 10009: Vector2(514.0, 232.0), 10010: Vector2(531.0, 232.0),
		10011: Vector2(556.0, 232.0), 10012: Vector2(580.0, 232.0), 10013: Vector2(491.0, 232.0), 10014: Vector2(598.0, 232.0),
		10015: Vector2(548.0, 21.0)}
	var off := where.keys().filter(func(id: int) -> bool: return not icons.has(id) or icons[id][0] != where[id] or icons[id].size() != (4 if id < 10007 else 1))
	_check("Hour of Power, Day of Protection and a Guardian Angel have their 13 icons where the game has them (not: %s)" % [off.map(func(id: int) -> Array: return [id, icons.get(id)])],
		off.is_empty() and icons.size() == where.size())
	for name: String in ["spells_active_stars", "spells_active_stars_original"]:
		g.overlay.stars.clear()
		_cast(85)
		await _frames(20)
		await _snap(name)
		g._unhandled_input(_key(KEY_T))
	_learn(-1)
	_fresh_party()
	_check("and none once they have ended", _icons().is_empty())


# ---- the spells that change a creature -------------------------------------------------------------

## Creature `c` as it was before any spell: in no state, as hostile as its kind, whole and at
## `place`, where it stands.
func _as_new(c: RefCounted, place: Vector3) -> void:
	c.states.end_all()
	c.kept.erase("hst")
	c.place = place
	c.push = Vector3.ZERO
	c.hp = 5000
	c.recovery = 0.0
	c.state = herd.STAND
	c.left = 0.0


## Every creature of `gob`'s kind has resistance `much` to Magic, and no level that helps it: at 0
## then every spell takes hold of it (rand() % 30 < 30), and at 200 none does (0x421e90).
func _resists(gob: RefCounted, much: int) -> void:
	herd.kind(gob).resist.magic = much
	herd.kind(gob).level = 0


## Turn to Stone, Charm, Feeblemind, Slow, Paralyze and Shrinking Ray: one missile at one
## creature, from the Spellbook, with F and with Ctrl+click, at each mastery.  It puts the
## creature it stops on into its state, with its explosion and its sound, does no damage and
## makes nobody hostile.  A creature that resists it, a wall or the ground end it without a sign.
func _state_missiles() -> void:
	_fresh_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var kind: Dictionary = herd.kind(gob)
	var keep := kind.duplicate(true)
	kind.hostility = 0
	var was: Vector3 = gob.place
	for spell in STATES:
		var says: Array = STATES[spell]
		var caster: Dictionary = g.team.members[_caster(spell) - 1]
		var takes: Array = SPELLS[spell][2]
		var wrong: Array = []
		for mastery in 3:
			for way in ["Spellbook", "F", "Ctrl+click"]:
				for skill in [10, 4]:
					_ready_party()
					_learn(mastery)
					caster.skills[12 + _school(spell)] = [skill, mastery]
					_as_new(gob, was)
					_resists(gob, 0)
					if way == "Ctrl+click":
						_set_quick(_caster(spell), SPELLS[spell][1], TAB + TAB_STEP * _school(spell))
						caster.sp = caster.full_sp
						g.set_mouse_look(false)
						_click_with_ctrl(_seen_at(gob))
						g.set_mouse_look(true)
					else:
						_cast_by(way, spell)
					var found: Array = []
					if not _one_flies(says[1], says[2]) or not g.sounds.heard.has(_sound(spell)):
						found.append("%d missiles, sounds %s" % [cb.missiles.size(), g.sounds.heard])
					if int(caster.full_sp) - int(caster.sp) != takes[mastery][0] or not is_equal_approx(caster.recovery / POINT, takes[mastery][1]):
						found.append("%d points, recovery %.0f" % [int(caster.full_sp) - int(caster.sp), caster.recovery / POINT])
					var booms := await _until_quiet(FLIGHT)
					if booms.size() != 1 or booms[0].distance_to(herd.middle(gob)) > 1.5 or not g.sounds.heard.has(_sound(spell) + 1):
						found.append("explosions %s, sounds %s" % [booms, g.sounds.heard])
					var left: float = gob.states.left(says[0], g.time)
					if gob.states.places() != [says[0]] or left > says[3][mastery] * skill or left < says[3][mastery] * skill - 3.0:
						found.append("states %s, %.1f minutes" % [gob.states.places(), left])
					if gob.states.power(says[0]) != says[4][mastery]:
						found.append("strength %d" % gob.states.power(says[0]))
					if gob.hp != 5000 or herd.hostility(gob) != 0 or gob.push != Vector3.ZERO or gob.state != herd.STAND:
						found.append("%d hit points, hostility %d" % [gob.hp, herd.hostility(gob)])
					if not found.is_empty():
						wrong.append("%s %d, %s: %s" % [MASTERIES[mastery], skill, way, ", ".join(found)])
		_check("%s puts the creature it is cast at into its state for %s minutes for each point of skill, at each mastery, from the Spellbook, with F and with Ctrl+click; it hurts and angers nobody (not: %s)" % [
			SPELLS[spell][0], says[3], wrong], wrong.is_empty())
		_as_new(gob, was)
		_resists(gob, 200)
		_ready_party()
		_cast(spell)
		var signs := await _until_quiet(FLIGHT)
		_check("a creature that resists it ends the missile without a sign (%d explosions, sounds %s)" % [signs.size(), g.sounds.heard],
			signs.is_empty() and gob.states.places().is_empty() and not g.sounds.heard.has(_sound(spell) + 1))
	_resists(gob, 0)
	g.player.camera.rotation.x = -1.2
	await _frames(3)
	gob.place = was + Vector3(0.0, 60.0, 0.0)
	_ready_party()
	cb.launch(4080, cb.party_shoots_from(), g.player.global_position + Vector3(0.0, 0.0, -1.0), {member = ZOLTAN, spell = 42, skill = 10, mastery = 2})
	g.sounds.heard.clear()
	var none := await _until_quiet(FLIGHT)
	_check("and so does the ground (%d explosions, sounds %s)" % [none.size(), g.sounds.heard], none.is_empty() and g.sounds.heard.is_empty())
	_as_new(gob, was)
	kind.merge(keep, true)
	_learn(-1)
	_ready_party()


## A Goblin 8 m off that the party aims at, peaceful and with nothing that helps it against
## spells; what its kind was before goes into `keep`.  Null if there is none.
func _willing_target(keep: Dictionary) -> RefCounted:
	_fresh_party()
	_learn(2)
	var gob = await _place_target(8.0)
	if gob == null:
		return null
	keep.merge(herd.kind(gob).duplicate(true), true)
	herd.kind(gob).hostility = 0
	_resists(gob, 0)
	_as_new(gob, gob.place)
	return gob


## The creatures are as they were before the check, and the party too.
func _all_as_before(gob: RefCounted, keep: Dictionary, place: Vector3) -> void:
	for c in herd.all:
		if herd.alive(c):
			c.states.end_all()
			c.kept.erase("hst")
			c.recovery = 0.0
			c.push = Vector3.ZERO
	herd.kind(gob).merge(keep, true)
	gob.place = place
	_learn(-1)
	_fresh_party()


## The caster of `spell`, with skill `skill` at `mastery`, casts it by `way`; what of its cost is
## not as SPELLS says, or "".
func _cast_at_skill(spell: int, skill: int, mastery: int, way: String, less := 0.0) -> String:
	_ready_party()
	_learn(mastery)
	var m: Dictionary = g.team.members[_caster(spell) - 1]
	m.skills[12 + _school(spell)] = [skill, mastery]
	_cast_by(way, spell)
	var costs: Array = SPELLS[spell][2][mastery]
	if int(m.full_sp) - int(m.sp) == costs[0] and is_equal_approx(m.recovery / POINT, costs[1] - less) and g.sounds.heard.has(_sound(spell)):
		return ""
	return "%d points, recovery %.0f, sounds %s" % [int(m.full_sp) - int(m.sp), m.recovery / POINT, g.sounds.heard]


## Stun does no damage: its creature is pushed along the flight at 5 m/s and can act only 10
## and, for each point of skill, 2 more at Normal and 4 at Expert and Master, of the table's
## recovery later (2.1333 ticks each).  It shows its explosion wherever it stops.
func _stun() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var ahead: Vector3 = (herd.middle(gob) - cb.party_shoots_from()).normalized()
	var wrong: Array = []
	for row in [[0, 10, 30], [1, 10, 50], [2, 10, 50], [0, 4, 18], [2, 4, 26]]:
		for way in ["Spellbook", "F"]:
			_as_new(gob, was)
			gob.recovery = 2.0
			var cost := _cast_at_skill(34, row[1], row[0], way)
			var flies := _one_flies(4000, 30.0)
			var struck := {}
			var before := 2.0
			while not cb.missiles.is_empty():
				before = gob.recovery
				await physics_frame
			struck = {later = (gob.recovery - before) / POINT, push = gob.push}
			var booms := await _until_quiet(FLIGHT)
			if cost != "" or not flies or booms.size() != 1 or not g.sounds.heard.has(_sound(34) + 1) or gob.hp != 5000 or herd.hostility(gob) != 0 \
					or gob.state != herd.STAND or absf(struck.later - row[2]) > 2.5 or struck.push.distance_to(ahead * 5.0) > 0.8:
				wrong.append([row, way, cost, flies, booms.size(), struck, gob.hp, herd.hostility(gob), g.sounds.heard])
	_check("Stun is object 4000 at 30 m/s; its creature acts 10 + 2 or 4 for each point of skill later and is pushed at 5 m/s, unhurt and as peaceful as it was (not: %s)" % [wrong], wrong.is_empty())
	_resists(gob, 200)
	_as_new(gob, was)
	gob.recovery = 0.0
	_cast(34)
	var shown := (await _until_quiet(FLIGHT)).size()
	_check("one that resists it only sees the explosion (%d)" % shown, shown == 1 and gob.recovery == 0.0 and gob.push == Vector3.ZERO and g.sounds.heard.has(_sound(34) + 1))
	# In the middle of a blow, whose recovery has begun with it (0x404550).
	_resists(gob, 0)
	for m in g.team.members:
		m.hp = 5000
	var full: float = float(herd.kind(gob).recovery) * POINT
	var totals: Array = []
	for stunned in [false, true]:
		_as_new(gob, was)
		cb.clear()
		herd._begin(gob, herd.STRIKE, gob.heading)
		if stunned:
			cb.launch(4000, herd.middle(gob) - ahead, herd.middle(gob), {member = ZOLTAN, spell = 34, skill = 10, mastery = 0})
		var swings := 0
		while gob.state == herd.STRIKE and swings < 300:
			await physics_frame
			swings += 1
		totals.append(gob.recovery + swings / 60.0)
	_check("a creature's recovery runs from the start of its blow (%.2f s of %.2f), and Stun in the middle of one delays its next by 30 as well (%.2f)" % [totals[0], full, totals[1]],
		absf(totals[0] - full) < 0.1 and absf(totals[1] - full - 30.0 * POINT) < 0.1)
	_all_as_before(gob, keep, was)


## Finger of Death kills in 3, 4 or 5 of a hundred casts for each point of skill, for no
## experience and without a word; else it only shows its explosion.
func _finger_of_death() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var member: Dictionary = g.team.members[ZOLTAN - 1]
	var died: Array = []
	var wrong: Array = []
	for row in [[0, 10], [1, 10], [2, 10], [2, 20]]:
		var dead := 0
		for i in 60:
			_as_new(gob, was)
			gob.states.begin(OnCreature.STONED, g.time + 1000.0, 0, 0)      # stone does not save it
			var had: Array = g.team.members.map(func(m: Dictionary) -> int: return int(m.get("exp", 0)))
			_ready_party()
			_learn(row[0])
			member.skills[20] = [row[1], row[0]]
			cb.clear()      # the last one's explosion too
			cb.launch(9060, herd.middle(gob) - Vector3(0.0, 0.0, 1.0), herd.middle(gob), {member = ZOLTAN, spell = 95, skill = row[1], mastery = row[0]})
			g.sounds.heard.clear()
			g.last_message = ""
			while not cb.missiles.is_empty():
				await physics_frame
			var killed: bool = not herd.alive(gob)
			dead += int(killed)
			if cb.bursts.size() != 1 or g.sounds.heard.has(_sound(95) + 1) or g.last_message != "" or (not killed and gob.hp != 5000) \
					or g.team.members.map(func(m: Dictionary) -> int: return int(m.get("exp", 0))) != had:
				wrong.append([row, i, killed, cb.bursts.size(), g.sounds.heard.duplicate(), g.last_message])
			_raise_again(gob)
		died.append(dead)
	_check("Finger of Death kills %s of 60, for 18, 24, 30 and 60 by the game's chance" % [died],
		absi(died[0] - 18) <= 11 and absi(died[1] - 24) <= 12 and absi(died[2] - 30) <= 12 and died[3] == 60)
	_check("it shows its explosion, without a sound of its own, a word or experience (not: %s)" % [wrong.slice(0, 4)], wrong.is_empty())
	wrong.clear()
	for mastery in 3:
		for way in ["Spellbook", "F"]:
			_as_new(gob, was)
			cb.clear()
			var cost := _cast_at_skill(95, 34, mastery, way)
			var flies := _one_flies(9060, 40.0)
			var booms := (await _until_quiet(FLIGHT)).size()
			if cost != "" or not flies or booms != 1 or herd.alive(gob):
				wrong.append([mastery, way, cost, flies, booms, herd.alive(gob)])
			_raise_again(gob)
	_check("at skill 34 it always does, at each mastery, from the Spellbook and with F, as object 9060 at 40 m/s (not: %s)" % [wrong], wrong.is_empty())
	_resists(gob, 200)
	_as_new(gob, was)
	_cast_at_skill(95, 34, 2, "Spellbook")
	await _until_quiet(FLIGHT)
	_check("but not one that is immune to Magic", herd.alive(gob) and gob.hp == 5000)
	_all_as_before(gob, keep, was)


## The dead creature `c` stands again at once, without Reanimate: for checks that kill one again
## and again.
func _raise_again(c: RefCounted) -> void:
	if herd.alive(c):
		return
	if c.ragdoll != null:
		herd._drop_ragdoll(c)
	c.kept.erase("dead")
	c.kept.erase("lies")
	c.state = herd.STAND


## Dark Containment leaves its creature in any of the eight states, each for half a minute of the
## clock to 15 minutes, as strong as one of three masteries, and bursts as a Fireball, for 50
## and the skill.
func _dark_containment() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	herd.kind(gob).resist.magic = 30        # so that each state takes hold every other time
	var beside: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and herd.kind(c) == herd.kind(gob))[0]
	var beside_was: Vector3 = beside.place
	var ahead: Vector3 = -g.player.global_transform.basis.z
	var times := {}
	var powers: Array = []
	var spans: Array = []
	var wrong: Array = []
	for i in 40:
		_as_new(gob, was)
		_as_new(beside, was + ahead * 2.0)
		var way: String = ["Spellbook", "F"][i % 2]
		var cost := _cast_at_skill(99, 10, i % 3, way)
		var flies := _one_flies(9100, 10.0)
		while not cb.missiles.is_empty():
			await physics_frame
		for state in gob.states.places():
			times[state] = times.get(state, 0) + 1
			spans.append(gob.states.left(state, g.time))
			if state == OnCreature.SHRUNK and not powers.has(gob.states.power(state)):
				powers.append(gob.states.power(state))
		var held: bool = herd.is_held(gob)
		var lost := 5000 - int(gob.hp)
		var too := 5000 - int(beside.hp)
		if cost != "" or not flies or not g.sounds.heard.has(_sound(99) + 1) or (held and lost != 0) or (not held and not lost in [60, 30, 15, 7, 3]) \
				or not too in [60, 30, 15, 7, 3] or not beside.states.places().is_empty() or (lost > 0 and (gob.states.has(OnCreature.CHARMED) or gob.states.has(OnCreature.AFRAID))):
			wrong.append([i, cost, flies, held, lost, too, beside.states.places(), gob.states.places()])
		cb.clear()
	powers.sort()
	_check("Dark Containment is object 9100 at 10 m/s, and bursts for 60 at skill 10 on whom it does not hold and on the one behind (not: %s)" % [wrong.slice(0, 4)], wrong.is_empty())
	_check("in 40 casts it leaves every state, %s times, shrunk %s times as small, for %.1f to %.1f minutes" % [times, powers, spans.min(), spans.max()],
		times.size() == 8 and powers == [2, 3, 4] and spans.min() >= 0.0 and spans.min() < 3.0 and spans.max() > 12.0 and spans.max() <= 15.0)
	beside.place = beside_was
	_as_new(beside, beside_was)
	_all_as_before(gob, keep, was)


## Turn Undead, Mass Fear and Mass Curse reach everyone in view at once, without a missile.
func _strikes_that_change() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var living: Dictionary = gob.kind
	var dead: Dictionary = g.world.creatures.skeletona.duplicate(true)
	dead.hostility = 0
	dead.resist.magic = 200
	var immune := living.duplicate(true)
	immune.resist.magic = 200
	# Each: the spell, the state, its object, whom it is for, and the minutes for a point of skill.
	# Turn Undead's is three seconds, a twentieth of a minute, longer.
	for row in [[52, OnCreature.AFRAID, 5070, [dead], [3, 3, 3]], [62, OnCreature.AFRAID, 6060, [living], [3, 3, 3]], [91, OnCreature.CURSED, 9020, [living], [2, 3, 4]]]:
		var wrong: Array = []
		for mastery in 3:
			for way in ["Spellbook", "F"]:
				for skill in [10, 4]:
					for kind in [living, dead, immune]:
						_as_new(gob, was)
						gob.kind = kind
						var cost := _cast_at_skill(row[0], skill, mastery, way)
						var there: Array = cb.bursts.filter(func(b: Dictionary) -> bool: return b.node.global_position.distance_to(was + Vector3(0.0, gob.rec.height * 0.8, 0.0)) < 0.3)
						# Mass Fear's explosion shows on one that resists it too, Mass Curse's does not.
						var shows: bool = row[3].has(kind) or (row[0] == 62 and kind == immune)
						var lasts: float = row[4][mastery] * skill + (0.05 if row[0] == 52 else 0.0) if row[3].has(kind) else 0.0
						var left: float = gob.states.left(row[1], g.time)
						if cost != "" or not cb.missiles.is_empty() or there.size() != int(shows) or absf(left - lasts) > 0.005 \
								or gob.states.places() != ([row[1]] if lasts > 0.0 else []) or gob.hp != 5000 or herd.hostility(gob) != 0:
							wrong.append([MASTERIES[mastery], way, skill, kind.name, cost, there.size(), left, gob.states.places()])
						cb.clear()
		_check("%s reaches at once whom it is for, at each mastery, for %s minutes for each point of skill, and hurts nobody (not: %s)" % [
			SPELLS[row[0]][0], row[4], wrong.slice(0, 4)], wrong.is_empty())
	gob.kind = living
	_as_new(gob, was)
	var turn: float = g.player.rotation.y
	g.player.rotation.y += PI
	await _frames(3)
	_cast(62)
	_check("one behind the party is not afraid", gob.states.places().is_empty())
	g.player.rotation.y = turn
	# Up in the air, on a side where nothing stands between.
	g.player.camera.rotation.x = 0.5
	var eye := Vector3.ZERO
	var up := Vector3.ZERO
	for side in 16:
		g.player.rotation.y = turn + side * TAU / 16.0
		await _frames(3)
		eye = g.player.camera.global_position
		up = -g.player.camera.global_transform.basis.z
		if g.level.sees(eye, eye + up * 45.0):
			break
	var reached: Array = []
	for spell in [52, 62, 91, 80]:
		for far in [40.9, 41.0]:
			_as_new(gob, was)
			gob.kind = dead if spell == 52 else living
			gob.place = eye + up * far - (herd.middle(gob) - gob.place)
			if spell == 80:
				herd.put_into(gob, OnCreature.SLOWED, g.time + 100.0, 0, 0)
			_ready_party()
			_learn(2)
			_cast(spell)
			reached.append(gob.states.places().is_empty() == (spell == 80))
			cb.clear()
	gob.kind = living
	g.player.rotation.y = turn
	g.player.camera.rotation.x = 0.0
	_check("Turn Undead, Mass Fear, Mass Curse and Dispel Magic reach one 40.9 m away, and not one 41.0 m away (%s)" % [reached], reached == [true, false, true, false, true, false, true, false])
	await _frames(3)
	_all_as_before(gob, keep, was)
	await _takes_hold()


## How often a spell takes hold: 30 in resistance + level + 30, and never from a resistance of 200 up.
func _takes_hold() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var kind: Dictionary = herd.kind(gob)
	var took: Array = []
	var near := true
	for row in [[0, 0], [0, 30], [30, 30], [60, 0], [199, 0], [200, 0]]:
		kind.resist.magic = row[0]
		kind.level = row[1]
		var count := 0
		for i in 100:
			_as_new(gob, was)
			cb.clear()
			cb.launch(8030, herd.middle(gob) - Vector3(0.0, 0.0, 0.8), herd.middle(gob), {member = SERENA, spell = 81, skill = 10, mastery = 0})
			while not cb.missiles.is_empty():
				await physics_frame
			count += int(gob.states.has(OnCreature.SLOWED))
		took.append(count)
		var share: float = 0.0 if row[0] >= 200 else 30.0 / (row[0] + row[1] + 30)
		near = near and absf(count - 100.0 * share) <= 400.0 * sqrt(share * (1.0 - share) / 100.0)
	_check("of 100 it takes hold of %s, for 100, 50, 33, 33, 13 and none by resistance and level" % [took], near and took[4] > 0)
	_all_as_before(gob, keep, was)


## Dispel Magic takes every state from everyone in view that it takes hold of, and nothing from
## the party.  Its recovery is less by the skill.
func _dispel_magic() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	herd.kind(gob).hostility = 4
	var wrong: Array = []
	for mastery in 3:
		for way in ["Spellbook", "F"]:
			_as_new(gob, was)
			for state in range(1, 9):
				gob.states.begin(state, g.time + 100.0, 2, 2)
			gob.push = Vector3(0.0, 0.0, 0.1)
			var cost := _cast_at_skill(80, 10, mastery, way, 10.0)
			if cost != "" or not gob.states.places().is_empty() or gob.push != Vector3.ZERO or cb.bursts.is_empty() or herd.hostility(gob) != 0:
				wrong.append([MASTERIES[mastery], way, cost, gob.states.places(), gob.push, cb.bursts.size(), herd.hostility(gob)])
			cb.clear()
	_check("Dispel Magic ends all eight states and a push at each mastery, from the Spellbook and with F; one that was charmed stays peaceful (not: %s)" % [wrong], wrong.is_empty())
	_as_new(gob, was)
	_resists(gob, 200)
	gob.states.begin(OnCreature.CURSED, g.time + 100.0, 0, 0)
	_cast(3)
	g.team.members[0].active.begin(0, g.time + 100.0, 5, 2)
	_cast(80)
	_check("one that resists it keeps its state, and the party keeps its spells", gob.states.places() == [OnCreature.CURSED]
		and g.team.active.places() == [0] and g.team.members[0].active.places() == [0])
	cb.clear()
	_all_as_before(gob, keep, was)


## The world as it goes on for `count` frames, with `who` doing what it wants and nobody else there:
## others would come after the party, and stand in the way from then on.
func _live(who: RefCounted, count: int, each := Callable()) -> void:
	var homes := _only([who])
	Creatures.calm = false
	for i in count:
		await physics_frame
		if each.is_valid():
			each.call()
	Creatures.calm = true
	_put_back(homes)


## A creature that is stone or paralysed does nothing, its recovery stands still, and it cannot be
## attacked, blasted or thrown about; but missiles meet it, and it keeps the party from resting.
func _held_still() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var kind: Dictionary = herd.kind(gob)
	var party: Vector3 = g.player.global_position
	for m in g.team.members:
		m.hp = 5000
	for state in [OnCreature.STONED, OnCreature.PARALYSED]:
		var name: String = ["stone", "paralysed"][state - OnCreature.STONED]
		for c in herd.all:
			c.near = false
		_as_new(gob, was)
		kind.hostility = 4
		gob.place = party + (was - party).normalized() * 2.5       # near enough to strike
		gob.recovery = 0.0
		herd.put_into(gob, state, g.time + 100.0, 0, 0)
		var at: Vector3 = gob.place
		var heading: float = gob.heading
		gob.recovery = 0.5
		var acts := []
		await _live(gob, 90, func() -> void:
			if gob.state != herd.STAND or gob.place != at or gob.heading != heading:
				acts.append(gob.state))
		_check("a hostile one that is %s stands 2.5 m from the party for a second and a half, and its recovery with it (%s, %.2f)" % [name, acts.slice(0, 3), gob.recovery],
			acts.is_empty() and gob.recovery == 0.5)
		_check("it cannot be hit, but it is alive and in view, and the party may not rest beside it",
			not herd.hittable(gob) and herd.alive(gob) and cb.in_view(cb.PICK).has(gob) and g.team.enemy_near(herd, party, 512.0) != null)
		g.team.choose(1)
		g.use()
		_check("using it does nothing (%s)" % [g.sounds.heard], g.team.members[0].recovery == 0.0 and gob.state == herd.STAND)
		# A blow and an arrow, as when it is the nearest in view.
		gob.place = was
		var lost: Array = []
		kind.resist.phys = 0
		cb._wound(1, gob, 100, "Phys")
		lost.append(5000 - gob.hp)
		var peaceful: bool = not gob.kept.has("hst")
		_as_new(gob, was)
		herd.put_into(gob, state, g.time + 100.0, 0, 0)
		kind.resist.fire = 0
		cb.launch(int(g.spells.entry(4).object), cb.party_shoots_from(), herd.middle(gob), {member = ZOLTAN, spell = 4, skill = 10, mastery = 0})
		var met := await _until_quiet(FLIGHT)
		lost.append(5000 - gob.hp)
		_check("a Fire Bolt meets one that is %s" % name, met.size() == 1 and met[0].distance_to(herd.middle(gob)) < 1.2)
		_as_new(gob, was)
		herd.put_into(gob, state, g.time + 100.0, 0, 0)
		cb._burst({spell = 6, skill = 10, mastery = 0, member = ZOLTAN, object = int(g.spells.entry(6).object)}, herd.middle(gob))
		var burst: int = 5000 - gob.hp
		cb.clear()
		herd.throw_about(gob, Vector3.ZERO, 0.0)
		gob.state = herd.STAND
		if state == OnCreature.STONED:
			_check("stone takes no damage from a blow or a Fire Bolt (%s), and is not angered; nor does a Fireball hurt it (%d)" % [lost, burst], lost == [0, 0] and peaceful and burst == 0)
		else:
			_check("a paralysed one takes a blow's and a Fire Bolt's (%s), but a Fireball passes it over (%d)" % [lost, burst], lost[0] == 100 and lost[1] > 0 and burst == 0)
		_as_new(gob, was)
		herd.put_into(gob, state, g.time + 5.0, 0, 0)
		gob.place = party + (was - party).normalized() * 2.5
		g.pass_time(6.0)
		var strikes := []
		await _live(gob, 60, func() -> void:
			if gob.state == herd.STRIKE:
				strikes.append(true))
		_check("when its time is up it strikes at once", gob.states.places().is_empty() and not strikes.is_empty())
		_as_new(gob, was)
		herd.put_into(gob, state, g.time + 5.0, 0, 0)
		g.pass_time(4.9)
		await _frames(3)
		var until: bool = herd.is_held(gob)
		g.pass_time(0.2)
		await _frames(3)
		_check("it is held to the end of its 5 minutes and no longer", until and not herd.is_held(gob))
		_as_new(gob, was)
		herd._begin(gob, herd.STRIKE, gob.heading)
		herd.put_into(gob, state, g.time + 5.0, 0, 0)
		await _frames(60)
		_check("held in the middle of a blow it has the recovery of that before it when it is free (%.2f s)" % gob.recovery,
			gob.state == herd.STAND and gob.recovery > float(kind.recovery) * POINT - 0.1)
		var kin: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and c.kind == gob.kind)[0]
		var home: Vector3 = kin.place
		_as_new(gob, was)
		_as_new(kin, g.level.on_ground(was + Vector3(3.0, 0.0, 0.0)))
		kind.hostility = 0
		herd.put_into(gob, state, g.time + 5.0, 0, 0)
		herd.wound(kin, 1)
		var passed_over: int = herd.hostility(gob)
		gob.states.end_all()
		herd.wound(kin, 1)
		_check("when one of its kind is hit it does not turn hostile (%d), but once it is free it does (%d)" % [passed_over, herd.hostility(gob)],
			passed_over == 0 and herd.hostility(gob) == 4)
		_as_new(kin, home)
	for c in herd.all:
		if herd.alive(c):
			herd.put_into(c, OnCreature.PARALYSED, g.time + 5.0, 0, 0)
	var none_free: bool = not herd.any_foe()
	for c in herd.all:
		c.states.end_all()
	_check("a map where every creature is held has none that an encounter needs", none_free and herd.any_foe())
	# Coming back to the map: it stays where it is, and the others go home.
	_as_new(gob, was)
	herd.put_into(gob, OnCreature.STONED, g.time + 100.0, 0, 0)
	gob.place = was + Vector3(1.0, 0.0, 0.0)
	gob.hp = 7
	herd.send_back()
	_check("when the others go home it stays as it is", gob.place == was + Vector3(1.0, 0.0, 0.0) and gob.hp == 7)
	# A flyer falls to the ground.
	gob.rec = gob.rec.merged({fly = true}, true)
	_as_new(gob, was + Vector3(0.0, 4.0, 0.0))
	await _frames(30)
	var high: float = gob.place.y - was.y
	herd.put_into(gob, OnCreature.PARALYSED, g.time + 100.0, 0, 0)
	await _frames(150)
	_check("a flyer keeps its height (%.1f m), and falls to the ground when it is paralysed (%.2f m)" % [high, gob.place.y - was.y],
		is_equal_approx(high, 4.0) and absf(gob.place.y - was.y) < 0.3)
	gob.rec = gob.entry[0]
	_all_as_before(gob, keep, was)
	_everyone_home(party, g.player.rotation)


## Whom an attack and a spell at nobody choose while a hostile one of `gob`'s kind stands 2 m
## further off than `gob`, and nobody else is about.
func _nearest_of_two(gob: RefCounted) -> String:
	var other: RefCounted = herd.all.filter(func(c) -> bool: return c != gob and herd.alive(c) and c.kind == gob.kind)[0]
	var home: Vector3 = other.place
	var homes := _only([gob, other])
	var eye: Vector3 = g.player.camera.global_position
	var away: Vector3 = ((gob.place - g.player.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	var stands := false
	for turn in [0.0, 0.4, -0.4, 0.8, -0.8]:
		other.place = g.level.on_ground(gob.place + away.rotated(Vector3.UP, turn) * 2.0)
		stands = stands or g.level.sees(eye, herd.middle(other))
		if stands:
			break
	var who := {gob: "it", other: "the other"}
	var chosen := "attack: %s, spell: %s" % [who.get(cb.nearest_in_view(), "nobody"), who.get(cb.nearest_in_view(true), "nobody")]
	_put_back(homes)
	other.place = home
	return chosen if stands else "no room for the other"


## A charmed creature is peaceful until its time is up or it is hit.
func _charmed() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	herd.kind(gob).hostility = 4
	_as_new(gob, was)
	var before: int = herd.hostility(gob)
	_cast(61)
	await _until_quiet(FLIGHT)
	var charmed: int = herd.hostility(gob)
	var chosen := _nearest_of_two(gob)
	g.pass_time(119.0)
	await _frames(3)
	var late: int = herd.hostility(gob)
	g.pass_time(1.5)
	await _frames(3)
	_check("a hostile Goblin (%d) is peaceful while charmed (%d, and %d after 119 minutes) and hostile again after its 120 (%d)" % [before, charmed, late, herd.hostility(gob)],
		before == 4 and charmed == 0 and late == 0 and herd.hostility(gob) == 4)
	_check("a spell at nobody goes past it to the hostile one behind it, an attack does not (%s)" % chosen, chosen == "attack: it, spell: the other")
	herd.put_into(gob, OnCreature.CHARMED, g.time + 100.0, 0, 0)
	cb._wound(1, gob, 5, "Phys")
	_check("a hit ends it", gob.states.places().is_empty() and herd.hostility(gob) == 4)
	_all_as_before(gob, keep, was)


## Half the blows of a cursed creature fail, and a shrunk one's do a half, a third or a quarter; so
## do its missiles' for the shrunk, and Dragon Breath's never fail for the cursed.
func _cursed_and_shrunk() -> void:
	_fresh_party()
	var c: RefCounted = herd.all.filter(func(o) -> bool: return herd.alive(o) and o.sprite == null)[0]
	var kind: Dictionary = c.kind
	c.kind = kind.merged({"prefers": "0", "level": 1000, "attacks": [{"type": "Phys", "dice": [1, 1, 119], "chance": 100}]}, true)
	var lost := func(object: int) -> int:
		for m in g.team.members:
			m.hp = 1000
		cb._strike_party(c, 0, object)
		return g.team.members.reduce(func(sum: int, m: Dictionary) -> int: return sum + 1000 - int(m.hp), 0)
	var landed := {}
	for cursed in [false, true]:
		c.states.end_all()
		if cursed:
			c.states.begin(OnCreature.CURSED, g.time + 100.0, 0, 0)
		for object in [0, 500, 520]:
			landed[[object, cursed]] = range(200).filter(func(_i: int) -> bool: return lost.call(object) > 0).size()
	_check("of 200 blows, arrows and fire bolts of a cursed creature %d, %d and %d land, of another's %d, %d and %d" % [
		landed[[0, true]], landed[[500, true]], landed[[520, true]], landed[[0, false]], landed[[500, false]], landed[[520, false]]],
		landed[[0, true]] >= 75 and landed[[0, true]] <= 125 and landed[[500, true]] >= 75 and landed[[500, true]] <= 125 and landed[[520, true]] == 200
		and landed[[0, false]] >= 190 and landed[[500, false]] >= 190 and landed[[520, false]] == 200)
	var does := {}
	for strong in [0, 2, 3, 4]:
		c.states.end_all()
		if strong > 0:
			c.states.begin(OnCreature.SHRUNK, g.time + 100.0, strong, 0)
		does[strong] = [0, 520].map(func(object: int) -> int:
			return range(40).map(func(_i: int) -> int: return lost.call(object)).max())
	_check("a shrunk one's blow and its fire bolt of 120 do 60, 40 and 30 (%s)" % [does], does == {0: [120, 120], 2: [60, 60], 3: [40, 40], 4: [30, 30]})
	c.kind = kind
	c.states.end_all()
	_fresh_party()


## A slow creature walks at half its speed, and recovers in twice its time.
func _slow() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var party: Vector3 = g.player.global_position
	var went: Array = []
	var recovers: Array = []
	for m in g.team.members:
		m.hp = 5000
	for slow in [false, true]:
		_as_new(gob, was)
		if slow:
			herd.put_into(gob, OnCreature.SLOWED, g.time + 100.0, 0, 0)
		gob.near = true
		gob.state = herd.WALK
		gob.heading = atan2((party - was).x, (party - was).z)
		gob.facing = gob.heading
		gob.left = 10.0
		var moved := 0.0
		Creatures.truce = true
		await _live(gob, 45)
		Creatures.truce = false
		moved = Vector2(gob.place.x - was.x, gob.place.z - was.z).length()
		went.append(moved)
		herd._begin(gob, herd.STRIKE, gob.heading)
		recovers.append(gob.recovery)
	_check("a slow Goblin walks %.2f m where another walks %.2f, and recovers in %.2f s instead of %.2f" % [went[1], went[0], recovers[1], recovers[0]],
		went[0] > 0.5 and absf(went[1] / went[0] - 0.5) < 0.05 and is_equal_approx(recovers[1], recovers[0] * 2.0))
	_all_as_before(gob, keep, was)


## One that is afraid runs from the party, a peaceful one too, until its time is up or it is hit; with
## the party in reach it is at bay.
func _afraid() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var party: Vector3 = g.player.global_position
	# How far it gets, and where a wall leads it, hangs on the ground behind it; the way it sets out does not.
	var farthest := 0.0
	var aside := [0.0, 0.0]
	for i in 200:
		_as_new(gob, was)
		herd._run_away(gob, 0.0, party)
		var off := angle_difference(atan2((was - party).x, (was - party).z), gob.heading) if gob.state == herd.FLEE else PI
		aside = [minf(aside[0], off), maxf(aside[1], off)]
	_check("one that runs sets out up to 45 degrees to either side of straight away from the party (%.0f to %.0f)" % aside.map(rad_to_deg),
		aside[0] >= -PI / 4.0 - 0.001 and aside[1] <= PI / 4.0 and aside[0] < -PI / 5.0 and aside[1] > PI / 5.0)
	for how in ["peaceful Goblin that is afraid", "hostile Goblin that is afraid", "hostile Goblin with few hit points"]:
		herd.kind(gob).hostility = 0 if how.begins_with("peaceful") else 4
		_as_new(gob, was)
		if how.ends_with("afraid"):
			herd.put_into(gob, OnCreature.AFRAID, g.time + 100.0, 0, 0)
		else:
			gob.hp = 1
		var does := {}
		await _live(gob, 180, func() -> void: does[gob.state] = true)
		farthest = maxf(farthest, gob.place.distance_to(party) - was.distance_to(party))
		_check("a %s runs from the party for 3 s, from %.1f to %.1f m off, and does nothing else (%s)" % [how, was.distance_to(party), gob.place.distance_to(party), does.keys()],
			does.has(herd.FLEE) and does.keys().all(func(state: int) -> bool: return state in [herd.STAND, herd.FLEE]))
	_check("the one of them that got farthest is %.1f m further off" % farthest, farthest > 0.3)
	for how in ["few hit points", "fear"]:
		_as_new(gob, party + (was - party).normalized() * 2.0)
		if how == "fear":
			herd.put_into(gob, OnCreature.AFRAID, g.time + 100.0, 0, 0)
		else:
			gob.hp = 1
		var does := {}
		await _live(gob, 90, func() -> void: does[gob.state] = true)
		_check("with %s and the party in reach it stands or fidgets, and does not strike (%s)" % [how, does.keys()], does.keys().all(func(state: int) -> bool: return state in [herd.STAND, herd.FIDGET]))
	cb._wound(1, gob, 5, "Phys")
	_check("a hit ends its fear", gob.states.places().is_empty() and herd.hostility(gob) == 4)
	_all_as_before(gob, keep, was)
	_everyone_home(party, g.player.rotation)


## A creature keeps its states while the party is on another map, for as long as they last: one that
## is stone stands where it stood when the party comes back, and does not go home as the others do.
func _away() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var party: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var home: Vector3 = gob.home
	var stood: Vector3 = g.level.on_ground(was.lerp(party, 0.2))
	gob.place = stood
	herd.put_into(gob, OnCreature.STONED, g.time + 60.0, 0, 0)
	herd.put_into(gob, OnCreature.SLOWED, g.time + 2.0, 0, 0)
	await _frames(3)
	await _go_to("d01")
	g.pass_time(5.0)
	await _go_to("oute3")
	var back: Array = herd.all.filter(func(c) -> bool: return c.states.has(OnCreature.STONED))
	await _frames(3)
	_check("after five minutes on another map the one that is stone still is (%d), and no longer slow, and stands where it stood" % back.size(),
		back.size() == 1 and back[0].states.places() == [OnCreature.STONED] and absf(back[0].states.left(OnCreature.STONED, g.time) - 55.0) < 1.0
		and back[0].place.distance_to(stood) < 0.1 and stood.distance_to(home) > 1.0)
	if back.size() == 1:
		_all_as_before(back[0], keep, was)
	_everyone_home(party, turn)


## How the states look: one that is held stands still in the first picture of what it was doing, stone
## is grey, and a shrunk one is drawn at a half, a third or a quarter of its size, and its voice is high.
func _state_look() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var meshes := func() -> Array:
		return gob.bodies[gob.body].find_children("*", "MeshInstance3D", true, false).map(func(mi: MeshInstance3D) -> Material: return mi.get_active_material(0))
	var is_stone := func() -> bool:
		return meshes.call().all(func(m: Material) -> bool: return m is ShaderMaterial and m.shader.resource_path == "res://shaders/stone.gdshader" and m.get_shader_parameter("picture") != null)
	await _frames(3)
	var own: Array = meshes.call()
	herd.put_into(gob, OnCreature.STONED, g.time + 5.0, 0, 0)
	await _frames(3)
	var stone: bool = is_stone.call()
	await _snap("spells_stone")
	herd.wound(gob, 1)      # as Moon Ray does: it staggers in stone
	await _frames(10)
	var staggers: bool = gob.body == "flinch" and is_stone.call() and gob.players.flinch[0].current_animation_position == 0.0
	g.pass_time(6.0)
	await _frames(6)
	var on: bool = gob.body == "flinch" and gob.players.flinch[0].current_animation_position > 0.0
	gob.state = herd.STAND
	await _frames(3)
	_check("a model turned to stone is grey (%s), staggers without moving (%s), and moves (%s) and has its colours again (%s) when that is over" % [stone, staggers, on, meshes.call() == own],
		stone and staggers and on and meshes.call() == own)
	var heights: Array = []
	var pitches: Array = []
	g.sounds.silent = false
	for strong in [0, 2, 3, 4]:
		gob.states.end_all()
		if strong > 0:
			herd.put_into(gob, OnCreature.SHRUNK, g.time + 100.0, strong, 0)
		await _frames(3)
		heights.append(snappedf(_tall(gob) / gob.size, 0.001))
		var before: Array = g.level.find_children("*", "AudioStreamPlayer3D", false, false)
		herd._sound(gob, 2)
		pitches += g.level.find_children("*", "AudioStreamPlayer3D", false, false).filter(func(p: Node) -> bool: return not before.has(p)).map(func(p: AudioStreamPlayer3D) -> float: return p.pitch_scale)
		if strong == 3:
			await _snap("spells_shrunk")
	g.sounds.silent = true
	_check("shrunk to a half, a third and a quarter it is drawn so tall (%s), and its voice is higher (%s)" % [heights, pitches], heights == [1.0, 0.5, 0.333, 0.25] and pitches == [1.0, 1.5, 2.0, 2.5])
	# It dies small, lies small, and is its own size again where it lies.
	herd.wound(gob, 100000)
	var waited := 0
	while gob.ragdoll != null and waited < 900:
		await physics_frame
		waited += 1
	await _frames(3)
	var small := _tall(gob)
	var off: float = _middle_of(gob).distance_to(gob.place)
	gob.states.end_all()
	await _frames(3)
	_check("shrunk to a quarter it falls and lies small (%.2f m, its middle %.2f m from its place), and then in its own size (%.2f m, %.2f m)" % [small, off, _tall(gob), _middle_of(gob).distance_to(gob.place)],
		gob.ragdoll == null and off < 0.6 and absf(_middle_of(gob).distance_to(gob.place) / maxf(off, 0.001) - 4.0) < 0.2)
	_raise_again(gob)
	_as_new(gob, was)
	await _frames(3)
	herd.put_into(gob, OnCreature.SHRUNK, g.time + 100.0, 2, 0)
	herd.wound(gob, 100000)
	await _frames(3)
	_check("killed by the same burst that shrinks it, as Dark Containment can, it falls small (%.2f of its size)" % (_tall(gob) / gob.size),
		gob.ragdoll != null and is_equal_approx(_tall(gob) / gob.size, 0.5))
	_raise_again(gob)
	_all_as_before(gob, keep, was)


## The same for a creature that is a sprite: a Goblin put down as one of a kind without a model.
func _state_look_of_sprites() -> void:
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var models: Dictionary = g.models
	g.models = {}
	var c: RefCounted = herd.add([gob.rec, g.level.on_ground(gob.place.lerp(g.player.global_position, 0.4)), {}])
	g.models = models
	if not _check("a Goblin without a model is a sprite", c.sprite != null):
		return
	await _frames(3)
	var colour: Texture2D = c.sprite.texture
	var size: float = c.sprite.pixel_size
	herd.put_into(c, OnCreature.STONED, g.time + 100.0, 0, 0)
	herd.put_into(c, OnCreature.SHRUNK, g.time + 100.0, 2, 0)
	await _frames(3)
	var picture: Image = c.sprite.texture.get_image()
	var greys := true
	var light := 0.0
	var count := 0
	for x in range(0, picture.get_width(), 3):
		for y in range(0, picture.get_height(), 3):
			var pixel := picture.get_pixel(x, y)
			if pixel.a > 0.5:
				greys = greys and absf(pixel.r - pixel.g) < 0.01 and absf(pixel.g - pixel.b) < 0.01 and pixel.r >= 0.12
				light += pixel.r
				count += 1
	var still: int = c.frame
	await _frames(60)
	_check("a sprite turned to stone is grey (%d points, %.2f light on average), stands still, and shrunk to a half it is half as large (%.3f)" % [count, light / maxi(count, 1), c.sprite.pixel_size / size],
		greys and count > 100 and c.sprite.texture != colour and still == 0 and c.frame == 0 and is_equal_approx(c.sprite.pixel_size / size, 0.5))
	c.states.end_all()
	await _frames(3)
	_check("and has its colours and its size again", not herd._stones.values().has(c.sprite.texture) and is_equal_approx(c.sprite.pixel_size / size, 1.0))
	herd.remove(c)


# ---- Reanimate -------------------------------------------------------------------------------------

## Creature `c` lies dead at `place` at once, as its death clip ends, and was never raised.
func _lay_dead(c: RefCounted, place: Vector3) -> void:
	_raise_again(c)
	c.kept.erase("raised")
	_as_new(c, place)
	herd.kill(c)
	if c.ragdoll != null:
		herd._drop_ragdoll(c)
	c.state = herd.DEAD
	herd._lie_as_clip(c)


## Another of the kind of `c` that is alive.
func _another(c: RefCounted) -> RefCounted:
	return herd.all.filter(func(o) -> bool: return o != c and herd.alive(o) and o.kind == c.kind and o.sprite == null)[0]


## Reanimate raises the nearest dead creature in view if its full hit points are at most 10, 20 or
## 30 for each point of skill: with all of them, and as hostile as its kind.  One with more only
## shows the explosion.  With no body there the points are gone, for no recovery.
func _reanimate() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	var kind: Dictionary = herd.kind(gob)
	var homes := _only([gob])
	var member: Dictionary = g.team.members[ZOLTAN - 1]
	var dies: int = int(gob.rec.sounds[1])
	kind.hostility = 4
	var wrong: Array = []
	for row in [[0, 10, 100], [1, 10, 200], [2, 10, 300], [0, 4, 40], [2, 4, 120]]:
		for way in ["Spellbook", "F"]:
			for more in [0, 1]:
				kind.hp = row[2] + more
				_lay_dead(gob, was)
				gob.kept.hst = 0        # as one that died after a Charm was dispelled
				await _frames(2)
				cb.clear()
				var cost := _cast_at_skill(89, row[1], row[0], way)
				var heard: Array = [g.sounds.heard.has(_sound(89)), g.sounds.heard.has(dies)]
				var shows: bool = cb.missiles.is_empty() and cb.bursts.size() == 1 \
					and cb.bursts[0].node.global_position.distance_to(was + Vector3(0.0, gob.rec.height * 0.8, 0.0)) < 0.3
				var right: bool = (cost == "" and heard == [true, true] and gob.state == herd.RISING and herd.alive(gob) and gob.hp == kind.hp
					and herd.hostility(gob) == 4) if more == 0 else (cost.begins_with("20 points, recovery 100,") and heard == [false, false] and gob.state == herd.DEAD)
				if not right or not shows:
					wrong.append([row, way, more, cost, heard, shows, gob.state, gob.hp, herd.hostility(gob)])
	_check("Reanimate raises a dead Goblin of up to 10, 20 or 30 hit points for each point of skill, whole and as hostile as its kind, and only shows its explosion on one of one more, from the Spellbook and with F (not: %s)" % [wrong.slice(0, 4)], wrong.is_empty())
	kind.hp = int(keep.hp)
	_lay_dead(gob, was)
	await _frames(2)
	_cast(89)
	var rose := 0
	while gob.state == herd.RISING and rose < 1200:
		await physics_frame
		rose += 1
	var long: float = herd._length(gob, "death", "die")
	_check("it takes as long to get up as to die (%.2f s of %.2f), and then stands" % [rose / 60.0, long], absf(rose / 60.0 - long) < 0.1 and gob.state == herd.STAND)
	# Nobody dead: the living one it looks at, or one that is still dying, is none.
	var none: Array = []
	for dying in [false, true]:
		_as_new(gob, was)
		if dying:
			herd.kill(gob)
		await _frames(2)
		cb.clear()
		_ready_party()
		_cast(89)
		none.append(int(member.full_sp) - int(member.sp) == 20 and member.recovery == 0.0 and g.last_message == "No valid target exists!"
			and g.sounds.heard.has(209) and not g.sounds.heard.has(_sound(89)) and cb.bursts.is_empty() and herd.alive(gob) != dying)
	_check("with nobody dead in view, but one alive or still dying, the points are gone, there is no recovery, and the status bar says so (%s, %s)" % [none, g.last_message], none == [true, true])
	# Of two the nearer, though the crosshair is on the other.
	var other := _another(gob)
	var ahead: Vector3 = ((was - g.player.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	var chosen: Array = []
	_lay_dead(gob, was)
	_lay_dead(other, g.level.on_ground(was - ahead * 3.0))
	await _frames(2)
	for i in 2:
		_ready_party()
		_cast(89)
		chosen.append([herd.alive(other), herd.alive(gob)])
	_check("of two it raises the nearer, and the other with the next cast (%s)" % [chosen], chosen == [[true, false], [true, true]])
	other.place.y -= 500.0
	# How far, up in the air on a side where nothing stands between.
	var turn: float = g.player.rotation.y
	_lay_dead(gob, was)
	g.player.rotation.y = turn + PI
	await _frames(3)
	_ready_party()
	_cast(89)
	var reached: Array = [herd.alive(gob)]
	g.player.camera.rotation.x = 0.5
	var eye := Vector3.ZERO
	var up := Vector3.ZERO
	for side in 16:
		g.player.rotation.y = turn + side * TAU / 16.0
		await _frames(3)
		eye = g.player.camera.global_position
		up = -g.player.camera.global_transform.basis.z
		if g.level.sees(eye, eye + up * 45.0):
			break
	for far in [40.9, 41.0]:
		_lay_dead(gob, eye + up * far - Vector3(0.0, 0.3, 0.0))
		_ready_party()
		_cast(89)
		reached.append(herd.alive(gob))
	g.player.rotation.y = turn
	g.player.camera.rotation.x = 0.0
	_check("it raises one 40.9 m away, but not one 41.0 m away or behind the party (%s)" % [reached], reached == [false, true, false])
	cb.clear()
	for c in [gob, other]:
		_raise_again(c)
		c.kept.erase("raised")
	_put_back(homes)
	_as_new(other, other.start)
	_as_new(gob, was)
	_all_as_before(gob, keep, was)


## Whoever is raised is as its kind is, whatever it was when it died: a Peasant that the party had
## angered leaves it in peace, and a Goblin that a dispelled Charm had left peaceful attacks.
func _risen() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	herd.kind(gob).merge(keep, true)
	var was: Vector3 = gob.place
	var peasant: RefCounted = herd.all.filter(func(c) -> bool: return herd.alive(c) and c.kind.get("name", "") == "Peasant" and c.sprite == null)[0]
	var home: Vector3 = peasant.place
	# Half way to the party: from its camp a Goblin can walk straight into a crate, and stay there.
	var near: Vector3 = g.level.on_ground(was.lerp(g.player.global_position, 0.5))
	var did: Array = []
	for row in [[peasant, 4], [gob, 0]]:
		var c: RefCounted = row[0]
		_lay_dead(c, near)
		c.kept.hst = row[1]
		herd.raise(c)
		var hst: int = herd.hostility(c)
		await _while_in(c, herd.RISING)
		_ready_party()
		for m in g.team.members:
			m.hp = 5000
		var does := {}      # not whether a blow lands, which is luck
		await _live(c, 480, func() -> void:
			if c.fighting or c.state == herd.PURSUE:
				does.comes = true
			if c.state in [herd.STRIKE, herd.SHOOT]:
				does.strikes = true)
		did.append([c.kind.name, hst, does.has("comes"), does.has("strikes")])
		if c == peasant:
			_as_new(c, home)
			c.kept.erase("raised")
	_check("whoever is raised is as hostile as its kind again: an angered Peasant is not and leaves the party in peace, a Goblin that was peaceful is and strikes (%s)" % [did],
		did == [["Peasant", 0, false, false], ["Goblin", 4, true, true]])
	_lay_dead(gob, was)
	gob.states.begin(OnCreature.CHARMED, g.time + 5.0, 0, 0)
	herd.raise(gob)
	var charmed: int = herd.hostility(gob)
	g.pass_time(6.0)
	await _frames(3)
	_check("one that died charmed is peaceful until its Charm is over (%d, then %d)" % [charmed, herd.hostility(gob)], charmed == 0 and herd.hostility(gob) == 4)
	# Its body has no gold left for who searches it.
	var gold: Array = []
	for raised in [false, true]:
		var c: RefCounted = herd.add([gob.rec, was, {}])
		herd.kill(c)
		if raised:
			c.state = herd.DEAD
			herd.raise(c)
			herd.kill(c)
		var had := int(g.party.get("Gold", 0))
		cb.search(c)
		gold.append(int(g.party.get("Gold", 0)) - had)
	_check("the body of one that was raised holds no gold, another's does (%s)" % [gold], gold[0] >= 4 and gold[1] == 0)
	# But the item it carries is still there (0xA4 of its record, which Reanimate leaves).
	var bearer: Dictionary = gob.rec.duplicate()
	bearer.carries = {id = 498, name = "Snergle's Axe", unidentified = "Axe"}
	var c: RefCounted = herd.add([bearer, was, {}])
	herd.kill(c)
	c.state = herd.DEAD
	herd.raise(c)
	herd.kill(c)
	var had := int(g.party.get("Gold", 0))
	cb.search(c)
	_check("the body of one that was raised still gives the item it carried (%s)" % g._message.text,
		g._message.text == "You found an item (Axe)!" and g.items.get(498) == "Snergle's Axe" and int(g.party.get("Gold", 0)) == had)
	g.items.erase(498)
	gob.kept.erase("raised")
	_as_new(gob, was)
	_all_as_before(gob, keep, was)


## Wait for as long as creature `c` is in `state`, but not for ever.
func _while_in(c: RefCounted, state: int) -> void:
	var waited := 0
	while c.state == state and waited < 1200:
		await process_frame
		waited += 1


## The dead model creature `c` is raised: how far its hips, head, hand or foot, whichever moves most, are
## from where they lay in the first frame, the most they move in one, and how high above its place its
## head is in the end.  `each` is called with how far on it is, 0 to 1.
func _gets_up(c: RefCounted, each := Callable()) -> Dictionary:
	var parts_of := func() -> Array: return ["Hips", "Head", "LeftHand", "RightFoot"].map(func(bone: String) -> Vector3: return _bone_at(c, bone))
	var lay: Array = parts_of.call()
	herd.raise(c)
	var long: float = c.left
	var out := {first = -1.0, jump = 0.0, high = 0.0}
	var frames := 0
	while c.state == herd.RISING and frames < 1200:
		await process_frame
		if c.state != herd.RISING:
			break
		var now: Array = parts_of.call()
		var most: float = range(4).map(func(k: int) -> float: return now[k].distance_to(lay[k])).max()
		if out.first < 0.0:
			out.first = most
		out.jump = maxf(out.jump, most)
		lay = now
		frames += 1
		if each.is_valid():
			var drawn := Engine.get_process_frames()
			await each.call(1.0 - c.left / long)
			if Engine.get_process_frames() != drawn:        # a picture takes some frames of its own
				lay = parts_of.call()
	out.high = lay[1].y - c.place.y
	await _frames(5)
	return out


## Nobody saw a jump in what _gets_up() measured, and creature `c` stands.  (A Goblin gets up in 0.62
## seconds: one that lies on its other side than its death clip ends on turns that fast, 0.3 m in a frame.)
func _got_up(c: RefCounted, up: Dictionary) -> bool:
	return up.first >= 0.0 and up.first < 0.1 and up.jump < 0.4 and up.high > c.size * 0.6 and c.state != herd.RISING and c.body == "stand" and c.ragdoll == null and not c.kept.has("lies")


## A body gets up from where and as it lies, without a jump, by its death clip run backwards; a
## sprite by its dying pictures from the last to the first.
func _rising_look() -> void:
	var keep := {}
	var gob = await _willing_target(keep)
	if gob == null:
		return
	var was: Vector3 = gob.place
	herd.wound(gob, 100000)
	var rested: float = await _at_rest(gob)
	await _frames(3)
	await _snap_close("spells_reanimate_0", gob)
	# A bone that its death clip has no track for, since it never moves there, lies turned.
	herd._made(gob, "death")
	var sk: Skeleton3D = herd._skeleton(gob, "death")
	var clip: Animation = gob.players["death"][0].get_animation(gob.players["death"][1])
	var moved: Array = range(clip.get_track_count()).filter(func(t: int) -> bool: return clip.track_get_type(t) == Animation.TYPE_ROTATION_3D).map(func(t: int) -> String: return String(clip.track_get_path(t).get_concatenated_subnames()))
	var still: Array = range(sk.get_bone_count()).filter(func(b: int) -> bool: return not moved.has(sk.get_bone_name(b)))
	var fell_in: Skeleton3D = herd._skeleton(gob, gob.kept.lies.body)
	var bone: int = fell_in.find_bone(sk.get_bone_name(still[0])) if not still.is_empty() else -1
	if bone >= 0:
		gob.kept.lies.poses[bone] = gob.kept.lies.poses[bone] * Transform3D(Basis(Vector3.RIGHT, 1.0), Vector3.ZERO)
		herd._lie(gob)
	var seen := {pictures = 0, bent = -1.0}
	var homes := _only([gob])
	var up := await _gets_up(gob, func(on: float) -> void:
		Creatures.calm = on > 0.9       # a click greets nobody while they are calm
		herd.greet(gob)
		if on > herd.FROM_FALLEN and bone >= 0:
			seen.bent = maxf(seen.bent, sk.get_bone_pose_rotation(still[0]).angle_to(sk.get_bone_rest(still[0]).basis.get_rotation_quaternion()))
		if on * 5.0 > seen.pictures + 1:
			seen.pictures += 1
			await _snap_close("spells_reanimate_%d" % seen.pictures, gob))
	Creatures.calm = true
	_put_back(homes)
	await _snap_close("spells_reanimate_up", gob)
	_check("a Goblin that fell as a ragdoll gets up from as it lies (%.2f m off in the first frame) without a jump (at most %.2f m in a frame), also when it is clicked, until its head is %.2f m up, and then stands (%s)" % [up.first, up.jump, up.high, gob.body],
		rested > 0.0 and _got_up(gob, up))
	var left: float = fell_in.get_bone_pose_rotation(bone).angle_to(fell_in.get_bone_rest(bone).basis.get_rotation_quaternion()) if bone >= 0 else -1.0
	_check("a bone that its death clip never moves is straight again before the end (%.3f), and in the body it fell in (%.3f)" % [seen.bent, left],
		seen.bent >= 0.0 and seen.bent < 0.01 and left >= 0.0 and left < 0.01)
	_as_new(gob, was)
	await _frames(3)
	# Killed again while it gets up, and raised again.
	herd.wound(gob, 100000)
	await _at_rest(gob)
	await _frames(3)
	herd.raise(gob)
	await _frames(30)
	var rising: bool = gob.state == herd.RISING
	herd.wound(gob, 100000)
	var falls: bool = gob.state == herd.DYING and gob.ragdoll != null and gob.kept.has("dead")
	rested = await _at_rest(gob)
	await _frames(3)
	up = await _gets_up(gob)
	_check("one that is killed while it gets up falls again (%s, %s), and gets up again (%s)" % [rising, falls, up], rising and falls and rested > 0.0 and _got_up(gob, up))
	_as_new(gob, was)
	await _frames(3)
	# One whose ragdoll still moves is dead by then all the same.
	herd.wound(gob, 100000)
	await _frames(5)
	gob.state = herd.DEAD
	herd.raise(gob)
	await _frames(5)
	_check("one whose ragdoll has not come to rest gets up as well (%s)" % gob.body, gob.ragdoll == null and gob.state == herd.RISING and gob.body == "death")
	_raise_again(gob)
	gob.kept.erase("raised")
	_as_new(gob, was)
	var rec := _with_dying_pictures()
	if not _check("some creature of another map is a sprite with dying pictures (%s)" % rec.get("name", "none"), not rec.is_empty()):
		return
	var c: RefCounted = herd.add([rec, g.level.on_ground(was.lerp(g.player.global_position, 0.4)), {}])
	await _frames(3)
	herd.kill(c)
	await _while_in(c, herd.DYING)
	await _frames(3)
	herd.raise(c)
	var pictures: Array = []
	var waited := 0
	while c.state == herd.RISING and waited < 1200:
		await process_frame
		waited += 1
		if c.state == herd.RISING and (pictures.is_empty() or pictures[-1] != c.frame):
			pictures.append(c.frame)
	await _frames(3)
	var count: int = c.views["die"][0][0].size()
	_check("a sprite shows its %d dying pictures from the last to the first (%s), and then stands (%s)" % [count, pictures, c.shown],
		count > 1 and pictures == range(count - 1, -1, -1) and c.shown == "stand")
	herd.remove(c)
	_all_as_before(gob, keep, was)
	await _risen_and_away()


## The build's record of a creature without a model, with all its pictures, or {}: New Sorpigal has none.
func _with_dying_pictures() -> Dictionary:
	for map in ["outa2", "d13", "hive", "d20"]:
		var scene = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s/scene.json" % map))
		for slot in scene.encounters.values():
			for tier in slot.tiers:
				if tier.get("views", {}).has("die") and not g.models.has(String(tier.monster).to_lower()):
					return tier
	return {}


## The party leaves the map while one creature gets up and another lies dead, looking another way
## than it was going: when it comes back the one stands where it started, as all that live, and the
## other can be raised.
func _risen_and_away() -> void:
	var gob = await _place_target(8.0)
	if gob == null:
		return
	var party: Vector3 = g.player.global_position
	var turn: Vector3 = g.player.rotation
	var other := _another(gob)
	_as_new(other, g.level.on_ground(gob.place.lerp(party, 0.4)))
	await _frames(3)
	herd.wound(other, 100000)
	await _at_rest(other)
	other.heading += 2.0
	_lay_dead(gob, gob.place)
	await _frames(3)
	herd.raise(gob)
	await _frames(5)
	var kept: Array = [gob.kept, other.kept]
	var rising: bool = gob.state == herd.RISING
	await _go_to("d01")
	await _go_to("oute3")
	await _frames(3)
	var back: Array = kept.map(func(k: Dictionary): return herd.all.filter(func(c) -> bool: return is_same(c.kept, k))[0])
	_check("one that was getting up as the party left the map stands where it started when it comes back", rising and herd.alive(back[0]) and back[0].state != herd.RISING
		and back[0].place.distance_to(back[0].home) < 0.1 and back[0].body == "stand" and herd.hostility(back[0]) == 4)
	var lay: float = back[1].node.rotation.y
	var dead: bool = back[1].state == herd.DEAD
	var up := await _gets_up(back[1])
	_check("one that lay dead then gets up from as it lies (%s), and goes on the way it looks (%.2f, %.2f)" % [up, back[1].heading - lay, back[1].node.rotation.y - lay],
		dead and _got_up(back[1], up) and absf(back[1].heading - lay) < 0.01 and absf(back[1].node.rotation.y - lay) < 0.01)
	for c in back:
		c.kept.erase("raised")
		_as_new(c, c.home)
		c.hp = herd.full_hp(c)
	_everyone_home(party, turn)


## How tall model creature `c` is drawn, whatever it does.
func _tall(c: RefCounted) -> float:
	return c.size * c.node.global_transform.basis.get_scale().y


## The middle of what is drawn of model creature `c` that lies as its ragdoll fell: its first bone.
func _middle_of(c: RefCounted) -> Vector3:
	var sk: Skeleton3D = c.node.find_children("*", "Skeleton3D", true, false).filter(func(s: Node3D) -> bool: return s.is_visible_in_tree())[0]
	return sk.global_transform * sk.get_bone_global_pose(0).origin
