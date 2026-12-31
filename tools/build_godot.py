#!/usr/bin/env python3
"""Prepare the assets of the Godot viewer from the game files and the output of extract.py.

Nothing here is drawn or invented: map geometry, textures, sprites and scripts are
the ones decoded from the game's own archives.  Textures and sprites are enlarged
with a Lanczos filter, the terrain gets smooth vertex normals, the screen frame is put
together from its pieces, and everything the viewer has to change at run time (doors,
switches, faces that start an event) is written out face by face instead of being baked
into the static mesh.

    python tools/build_godot.py                   # every map of the game, the viewer starting in New Sorpigal
    python tools/build_godot.py --maps oute3 d01 d02    # only these, starting in the first
    python tools/build_godot.py --music-only      # add the music to a build that is already there
    python tools/build_godot.py --sounds-only     # the same for the sound effects
    python tools/build_godot.py --houses-only     # the same for the screen shown inside buildings
    python tools/build_godot.py --ui-only         # the same for the screen frame, the menus and the skies
"""
import argparse
import csv
import json
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mm6 import evt, gltf, maps  # noqa: E402
from mm6.lod import Lod, unpack_map  # noqa: E402

# face attribute bits (the same in indoor and outdoor faces)
F_PORTAL, F_ALIGN_DOWN, F_ALIGN_LEFT, F_INVISIBLE = 0x1, 0x8, 0x1000, 0x2000
F_ALIGN_RIGHT, F_ALIGN_BOTTOM, F_MOVE_WITH_DOOR = 0x8000, 0x20000, 0x40000
F_CLICK, F_TOUCH, F_UNTOUCHABLE = 0x02000000, 0x04000000, 0x20000000
D_HIDDEN = 0x20       # decoration flag: not shown until a script shows it (SetSprite)

SCALE = 0.01          # game units -> metres, same as the glTF export

# The party a new game starts with: (class, portrait) of each member, as MM6.exe sets them
# when it resets the party (0x485fd7).  Their names are lines 506-509 of global.txt.
# Portraits 0-7 are the male faces a-h, 8-11 the female faces a-d.
START_PARTY = ((9, 0), (12, 11), (3, 9), (6, 7))
START_NAMES = 506
# The expressions a face shows for a condition (the jump table at 0x484cf0) that the viewer
# draws: Weak 3, Asleep 4, Unconscious 11.  Expression 1 is the face at ease.
CONDITION_FACES = (1, 3, 4, 11)
# What they are like: the Quick Start party (0x485540), which is the party of a new game.
# Each member is first reset for its class (0x483d90): level 1, born in BORN less
# rand() % 6, its class's skills (CLASS_SKILLS) at level 1 and the first spell of each of
# their schools.  The Quick Start then sets the base Might, Intellect, Personality,
# Endurance, Accuracy, Speed and Luck, and gives the skills below, all at level 1, Normal.
# A skill that has an item puts it in the member's hands or on its back (jump table
# 0x485ec0), in the body slot its kind of item goes in (SLOTS); a magic skill teaches its
# school's first spell (0x485c09 and on).  Not here: the random ring each also gets
# (0x4857d3), and the Book of Learning of each school's second spell it packs (items 301,
# 312 and so on, 0x485c1a): the viewer has no packs.
QUICK_START = (((17, 5, 15, 15, 15, 13, 6), ("Sword", "Shield", "Chain", "Spirit")),
               ((14, 15, 5, 15, 17, 13, 6), ("Axe", "Bow", "Air", "Perception")),
               ((11, 7, 17, 15, 13, 11, 12), ("Mace", "Mind", "Body", "Meditation")),
               ((11, 17, 7, 15, 13, 13, 9), ("Dagger", "Fire", "Water", "Meditation")))
SKILL_ITEM = dict(Staff=61, Sword=1, Dagger=15, Axe=23, Spear=31, Bow=47, Mace=50, Shield=84, Leather=66, Chain=71, Plate=76)
BORN = 1144                            # a new member's birth year, less rand() % 6 (0x483e4d)
# 31 bytes by class / 3: 1 for a skill the class starts with (0x483ead), 2 for one it can choose when it is made
# (0x4841de), 3 for one it can only learn later; 0 for one no teacher offers it (0x49c86b, 0x49ca88)
CLASS_SKILLS = 0x4C2694
SCHOOL_SPELLS = 11                     # spells a school: the first of school k (skill 12 + k) is 11k + 1
MAGIC_SKILLS = range(12, 21)           # Fire, Air, Water, Earth, Spirit, Mind, Body, Light, Dark
# items.txt's Equip Stat, as the parser (0x449090) numbers it, and the body slot each kind
# of item is worn in (bytes by that number, 0x4bf8a0): 0 the off hand, 1 the hand, 2 the
# bow, 3 armour, 4 helm, 5 belt, 6 cloak, 7 gauntlets, 8 boots, 9 amulet, 10-15 rings.
EQUIP_TYPES = dict(weapon=0, weapon1or2=0, weapon2=1, missile=2, armor=3, shield=4, helm=5, belt=6, cloak=7,
                   gauntlets=8, boots=9, ring=10, amulet=11, weaponw=12)
SLOTS = 0x4BF8A0
STAT_STEPS, STAT_BONUS, STAT_COUNT = 0x4C2860, 0x4C289C, 29     # a stat's bonus: thresholds, bonuses (0x482dc0)
HP_PER_LEVEL, HP_BASE = 0x4C2640, 0x4C2630     # bytes by class; by class / 3 (GetFullHP 0x481ea0)
SP_PER_LEVEL, SP_BASE = 0x4C2654, 0x4C2638     # (GetFullSP 0x482090)
SP_CASES = 0x482560                    # bytes by class - 3: 0 Personality, 1 Intellect, 2 both (0x4820b4)
SP_STATS = ([2], [1], [1, 2])          # the stats of each case, by the numbers of STAT_NAMES
# A stat is worked out (0x47d960 and on) from its base times a share by age and by the
# worst condition: ages at 0x4c2834 (int32 x 4: below 50, 100, 150, else), the share by
# age at 0x4c2844 (4 bytes a stat, 0x482d80) and by condition at 0x4c27b4 (18 bytes a stat:
# conditions 0-16, then Good).  Stats are numbered as the game's bonus routines number them.
AGE_STEPS, AGE_SHARES, CONDITION_SHARES = 0x4C2834, 0x4C2844, 0x4C27B4
STAT_NAMES = ("Might", "Intellect", "Personality", "Endurance", "Accuracy", "Speed", "Luck")
# The resistances in the order of stats.txt's rows and the Stats screen, which the viewer
# keeps them in; the record holds them Fire, Cold, Electricity, Poison, Magic (+0x1254).
RESISTANCE_NAMES = ("Fire", "Electricity", "Cold", "Poison", "Magic")
KNIGHT_MAGIC = 10                      # a Knight's (class 0) base Magic resistance (Quick Start, 0x48578f)
MASTERY_WORDS = (431, 433, 432)        # Normal, Expert, Master (lines of global.txt)
DELAYS = 0x4C2750                      # int16 recovery by an item's skill group (GetAttackDelay 0x481a80)
GROUPS = ("Club", "Staff", "Sword", "Dagger", "Axe", "Spear", "Bow", "Mace", "Blaster", "Shield", "Leather", "Chain", "Plate")
SWING = dict(Club=83, Staff=81, Sword=84, Dagger=85, Axe=78, Spear=80, Mace=83)   # a blow's sound (0x42a353); bare hands 83
SHOOT_SOUND = 71                       # "shoot bow01"
STRUCK = ((105, 106, 107, 45), (108, 109, 110, 44))   # a member is hit, in chain or plate or not (0x431be0)
LEAST_BLOW = 30                        # a blow's recovery is never shorter (0x42a237)
STUN = 20                              # a blow stuns a member for 20 less its Endurance bonus (0x431be0)
COMBAT_TEXTS = dict(hit=164, kill=175, gold=467, get=470, item=471, gold_and_item=490, revived=524,     # lines of global.txt
                    spell_hit=134, spell_fails=428, no_meteors=491, no_inferno=492, no_starburst=495,
                    no_prismatic_light=497, no_moon_ray=498, no_armageddon=499, too_few=586, select_target=39,
                    no_target=496)
# A creature's Miss column -> the object it shoots (parsers 0x447af9 and 0x447e33, objects
# 0x404ed0).  The second attack spells two words differently, so "Pois" there is no missile.
MISSILES_1 = dict(arrow=500, arrowf=510, fire=520, elec=530, cold=540, pois=550, ener=560, magic=570, rock=580)
MISSILES_2 = dict(arrow=500, firear=510, fire=520, elec=530, cold=540, poison=550, ener=560, magic=570, rock=580)
LASER_KINDS, LASER = (148, 149, 150), 590      # whose energy shot is the laser bolt (0x404f84)
# The spells (docs/FORMATS.md, "Spells"), 1-99, eleven for each school of magic.  From
# MM6.exe: the object a spell's missile is (int32 by spell number, read at 0x43ec3d); its
# sound (int16; 0x43f99c plays it when the spell is cast, 0x45d99c the next one when its
# missile stops); and what it costs, seven int16 of which the first is not used: the spell
# points and then the recovery at Normal, Expert and Master (read at 0x422be5, 0x422bec).
SPELLS, SPELL_OBJECTS, SPELL_SOUNDS, SPELL_COSTS = range(1, 100), 0x4BDBD4, 0x4C28E0, 0x4BDD6E
# Ice Blast's missile (3090) breaks into shards of its number + 2 (0x45caa6), and a shard
# turns into the explosion before it, its number - 1 (0x45cb71).
SHARD = 3092
GLINTS = ("over01", "over02", "over03")        # the overlays that are nothing but stars (DSFT groups)
NO_GRAVITY = 0x20      # object list flag: it flies straight; without it, it falls (0x4625b2)
NO_ITEM = 0x10         # object list flag: a missile, an explosion or a splash; nobody picks it up (0x420792), and none stays on a map (0x409110)
BOUNCES = 0x80         # and it leaps up again from a level floor (0x46293d, 0x462fe7): Sparks' missile
FIGHT_SOUNDS = {27, SHOOT_SOUND, *SWING.values(), *STRUCK[0], *STRUCK[1]}
UI_FONTS = ("lucida", "smallnum")     # status bar text; food and gold
# The Escape menu and its Controls page: the two backgrounds, the pressed picture of each
# button of the menu, the lit picture of each choice, the tick, the pressed arrows and the
# ten slider knobs (MM6.exe loads these by name at 0x418516 and 0x42d583).
MENU_PICS = ("options", "controlbg", "resume1", "control1", "new1", "load1", "save1", "quit1",
             "con_low", "con_med", "con_high", "con_16x", "con_32x", "con_smoo", "con_x",
             "con_arrl", "con_arrr") + tuple(f"convol{k}0" for k in range(10))
# A screen wider than the game's 640: the plate with the status bar and the portraits stays
# in the middle under the view, and a blank plate fills the room on each side of it.
# Positions are on the 640x480 screen.
PLATE = (8, 352, 466, 480)             # x0, y0, x1, y1 of the plate between the two pillars
PLATE_RIM = (4, 5)                     # columns of its left and right rim
PLATE_TOP, PLATE_BOTTOM = 5, 4         # rows of the sill above it and of its lower edge
PLATE_CORNER = (16, 13, 20)            # the notched lower corners: width left, width right, height
PLATE_PILLAR = (466, 480)              # columns of the whole pillar right of the plate
PLATE_MAX = 560                        # widest blank plate (enough for a 32:9 window)
# The marble of the blank plates is the list of the Load Game screen: x0, y0, x1, y1 of
# the stone in icons.lod/loadsave, and the rows of the ruled lines drawn over it.
LIST_MARBLE = (16, 191, 192, 328)
LIST_LINES = range(208, 329, 20)       # first of the three rows of each line
MENU_TEXTS = dict(quit=82, new_game=201)      # lines of global.txt: "Are you sure?  Click again to ..."
# The book of the Town Portal spell (docs/FORMATS.md, "Town Portal").  Its six towns are
# buttons whose boxes MM6.exe keeps in four tables of int16, x, y, width and height, one
# entry per town (created at 0x40dd34).  A click on town n leads to row PORTAL_ROWS[n] of
# the table of places (the switch at 0x42e5e3); a row is x, y, z, yaw, pitch and the row
# of mapstats.txt of the map.  The names are lines of global.txt.
PORTAL_BOXES = (0x4BCAE4, 0x4BCAF0, 0x4BCAFC, 0x4BCB08)
PORTAL_PLACES = 0x4C1F98
PORTAL_ROWS = (3, 2, 4, 1, 0, 5)
PORTAL_NAMES = (546, 554, 552, 547, 549, 551)          # New Sorpigal, Mist, Silver Cove, Free Haven, Blackshire, White Cap
PORTAL_TEXTS = dict(title=10, to=35, exit=79)          # "Town Portal", "Town Portal to %s", "Exit"
# Coaches and ships (docs/FORMATS.md, "Travel by coach and ship"): 36 routes of 32 bytes,
# each the map (u8, its 1-based place in the directory of Games.lod), whether it runs on
# Monday ... Sunday (u8[7]), then as int32 the days on the way, the arrival x, y, z and
# facing, and a quest bit it needs (0: none).  Three route numbers per building from 48
# (a number repeated is one route).  The name of each route is a line of global.txt
# (set at 0x49cc60): "Mist", "White Cap", "Bootleg Bay East".
TRANSPORT = 0x4C3F20
TRANSPORT_ROUTES = 0x4C43A0
TRANSPORT_HOUSES = range(48, 68)
TRANSPORT_NAMES = (545, 546, 547, 548, 549, 550, 551, 552, 545, 553, 547, 547, 547, 547, 547, 554, 546, 554,
                   158, 556, 556, 557, 545, 552, 158, 554, 547, 559, 554, 552, 545, 560, 559, 552, 555, 545)
# The calendar's words, lines of global.txt: Monday ... Sunday, January ... December, am, pm.
CALENDAR_DAYS = (145, 230, 243, 227, 91, 188, 222)
CALENDAR_MONTHS = tuple(range(415, 427))
CALENDAR_HALVES = (472, 473)
BOOK_PICS = ("book", "townport", "tabexit")            # the open book, the map on its pages, the Exit tab
# The Rest screen (docs/FORMATS.md, "Resting and waiting"; opened at 0x41d560, drawn at
# 0x41d920): its marble, the pressed pictures of its five buttons and of the frame's tent,
# the landscape of each six minutes of the day (TERRA000-239, the hour x 10 + the minutes / 6)
# and the turning hourglass (hglas000-119).  The landscapes are copied at their own size:
# 240 of them enlarged would take some 300 MB.  The words are lines of global.txt.
REST_PICS = ("restmain", "restb1", "restb2", "restb3", "restb4", "restexit", "buttcamp")
REST_LANDSCAPES = 240
REST_HOURGLASS = 120
REST_TEXTS = dict(rest=182, heal=183, without=236, dawn=237, five=238, hour=239, exit=81, day=56, month=146, year=245,
                  already=477, here=479, hostile=480, encounter=481, food=482)
# The food a rest takes outdoors, by the kind of ground under the party (DTILE "tileset"),
# the switch at 0x47c201: grass 1, snow 3, desert 5, cooled lava 4, badlands 4, swamp 3;
# every other kind, and a square without one, 2.
REST_FOOD = {0: 1, 1: 3, 2: 5, 3: 4, 6: 4, 7: 3}
REST_FOOD_OTHER = 2
# The Calendar (docs/FORMATS.md, "The Calendar"): a page of the book, opened by message 0xcb
# (0x42eacf), its pictures loaded at 0x40da9b, drawn at 0x40ed20 over the book's `book` and
# `tabexit` (BOOK_PICS).  Its page `time_bg`, the moon of each phase (New, Quarter, Half,
# Three Quarter, Full: 0x40da9b loads moon_2 for both the half and the three quarter moon),
# and the frame's Calendar spine as it shows pressed (buttbk4; 0x418a0d).  Its lines are in
# book.fnt, its title in BOOK_FONT.  Its words are lines of global.txt: the title, the
# names of its six lines and the Exit tab's; the phases' names (set at 0x40c540); and the
# word for each part of the day, by the case of the switch at 0x40ee39 (Night, Dawn, Dusk,
# Day).  Read from MM6.exe: which phase each day of the month has (28 bytes) and which
# case each hour of the day takes (24 bytes).
CALENDAR_PICS = ("time_bg", "moon_new", "moon_4", "moon_2", "moon_ful", "buttbk4")
CALENDAR_MOONS = ("moon_new", "moon_4", "moon_2", "moon_2", "moon_ful")
CALENDAR_FONT = "book"
CALENDAR_TEXTS = dict(title=525, time=526, day=56, month=146, year=245, moon=530, location=531, exit=79)
CALENDAR_PHASES = (150, 171, 102, 169, 92)
CALENDAR_PARTS = (567, 55, 566, 56)
CALENDAR_MOON_DAYS = 0x4BC1DC
CALENDAR_HOURS = 0x40F04C
# The arch of the small map (docs/FORMATS.md, "The screen frame"): its picture for each part
# of the day, night, dawn, day and dusk (0x417960), the frame being put together with the
# day's; and where it goes in the frame.
ARCHES = ("tap4", "tap3", "tap2", "tap1")
ARCH_DAY = "tap2"
ARCH_AT = (468, 0)
ARCH_ROUND = 4      # pixels of the frame kept round it, for the smoothing at its edge
# The sky over an outdoor map (docs/FORMATS.md, "The sky"): the first time a map is entered,
# and on another day of the month than it was left on, one of two lists of "sky%02d" (0x46df0d):
# int32 numbers and how many there are.  SKY_CHANCE is the byte the roll of 0-99 is compared
# with: below it the sky is one of the seldom ones.
SKY_FIRST = "sky01"
SKY_OFTEN = (0x4C1874, 0x4C18B4)
SKY_SELDOM = (0x4C1898, 0x4C18B8)
SKY_CHANCE = 0x46DF91
# The game's pictures of a sunset and of the stars, which it never shows over a map: the
# viewer's own switch does.
SKY_SUNSET, SKY_STARS = "sky_sns1", "sky_nit1"
# The Spellbook (docs/FORMATS.md, "The Spellbook"): opened by message 0x69 (0x42cd0c), its
# pictures loaded at 0x40cfe0, its buttons made at 0x40ce30, drawn at 0x40ddc0 over the
# book's `book` and `tabexit` (BOOK_PICS).  Its page (pagemask), the Set Quick Spell tab
# (tabspell), the frame's Cast Spell button as it shows pressed (buttcast; 0x418c78), a tab
# for each school, open (tab1b) and not (tab1a), and for each school its emblem and its
# eleven spells (fire000, fire001 ... fire011).  MM6.exe keeps the first part of those names
# in nine pointers, and where everything goes in four tables of int32 of twelve entries a
# school, the emblem's and then the eleven spells': the names' x and y, the pictures' x and
# y.  The words are lines of global.txt; the names on the page are in spell.fnt.  The box
# with a spell's description (0x40c580) says what spells.txt has of it: the description, what
# it is at Normal, Expert and Master, and its spell points at each.
SPELLBOOK_PICS = ("pagemask", "tabspell", "buttcast")
SPELLBOOK_SCHOOLS = 0x4BC3D8
SPELLBOOK_PLACES = (0x4BC3FC, 0x4BC5AC, 0x4BC75C, 0x4BC90C)
SPELLBOOK_FONT = "spell"
SPELLBOOK_TEXTS = dict(exit=79, select=486, cast=485, quick=483, quick_none=484, clear=584,
                       normal=431, expert=433, master=432, cost=522)
# The box a right click on a creature shows (docs/FORMATS.md, "the creature's box"): the
# parchment and the pieces of its frame (loaded at 0x418227), the health bar's pieces,
# the font of the name, a line of global.txt, and per kind of creature ((number - 1) / 3)
# how far down its picture stands in the box (int8, 0x4bd10c).
INFO_PICS = ("parchment", "cornr_ul", "cornr_ur", "cornr_ll", "cornr_lr", "edge_top", "edge_btm", "edge_lf", "edge_rt",
             "mhp_bg", "mhp_grn", "mhp_yel", "mhp_red", "mhp_capl", "mhp_capr", "ibground", "facemask")
INFO_FONT = "comic"
# Lines of global.txt: the creature's box says "Hit Points".  The boxes of a member and of the
# party's active spells (docs/FORMATS.md, "Active spells": 0x41a560, 0x41b4a0) say the rest: a
# member in short; how long a spell still lasts (0x41a2f0); the names of the members' active
# spells and of the party's; and the conditions 0-17, 17 being "Good" (named at 0x4458b7).  The
# creature's box also names the states a spell has left it in, 1-8 (0x41d1cf).
# "ibground" is what lies under the picture of one of the party's, "facemask" the frame round the
# face of the member (0x4864c2).
INFO_TEXTS = dict(hit_points=108, the=429, spell_points=212, condition=47, quick_spell=172, none=153,
                  active=450, active_party=451,
                  day=56, days=57, hour=109, hours=110, minute=437, minutes=436, second=439, seconds=438,
                  heroism=440, haste=441, stone_skin=442, bless=443, shield=279, luck=445, meditation=296,
                  precision=447, speed=211, power=449,
                  torch_light=452, wizard_eye=453, feather_fall=454, fly=455, water_walk=456, guardian_angel=457,
                  fire=458, electricity=459, cold=460, poison=461, magic=462)
INFO_STATES = (591, 52, 592, 4, 220, 162, 593, 594)
INFO_CONDITIONS = (52, 241, 14, 4, 69, 117, 166, 65, 166, 65, 166, 65, 162, 231, 58, 220, 76, 98)
INFO_OFFSETS = 0x4BD10C
BOOK_FONT = "book2"                                    # the book's title
GLYPH_GAP = 4         # empty source pixels around every letter while a font is enlarged
# The screen shown inside a building (docs/FORMATS.md, "Buildings").  MM6.exe has a record of
# 16 bytes for every room picture - the "Picture" column of 2DEvents: the name of the video,
# the number of the panel picture (evpanNNN), the keeper's portrait (npcNNN, 0 = nobody keeps
# the place), the kind of building and the number its voices are filed under.
ROOMS = 0x4BE888
ROOM_COUNT = 119
HOUSE_FONTS = ("arrus", "create")      # topics and speech; names and titles
HOUSE_PICS = ("buttesc1", "buttesc2", "buttyes1", "buttyes2", "leather", "endcap")
HOUSE_KEYED = ("border5", "border6")   # the two corner pieces: black is see-through (0x40a5a0)
# The picture in place of a portrait where a building or a door leads on: the names at 0x4beff8.
WAY_PICS = ("", "castle", "dungeon", "idoor", "isecdoor", "istairdn", "istairup", "itrap", "outside")
PANEL_PLAIN = 4                        # evpan004: the panel of a way that leads through no building
HOUSE_TEXTS = dict(exit=80, end=74, converse=435, enter=411, enter_plain=73, leave=410, leave_plain=79,
                   leave_ask=409, the=429, cancel=34, days=404, buy=33, sell=200, identify=113, repair=179,
                   special=210, another_day=561, travel=128, leave_map=126,
                   hours=414)        # lines of global.txt
# What a stable's keeper answers when asked to fix the prices (#116): the line of NPCtext.txt that
# MM6.exe takes at 0x49d594, for no script says it (docs/FORMATS.md, "Stable prices").
PRICE_FIXING_TEXT = 136
TICK = 1 / 16         # DSFT frame time unit in seconds (inferred)
SINGLE_VIEW = 0x10    # DSFT flag: one image for every viewing angle
MORE_FRAMES = 0x01    # DSFT flag: the next record continues the animation
MIRROR_VIEW = 0x100   # DSFT flag, shifted left by the view (0-7): that view is the mirror image of view 8 - n
# How far a creature strays from where it starts, by the "Move" column of the monster table
# (MM6.exe 0x402635 and 0x407677; see "Creatures that wander" in docs/FORMATS.md).
ROAM = {"short": 1024, "med": 2560, "long": 5120, "free": 10240}
PAD = 4               # source pixels of context around an image while it is enlarged


def bleed(rgba, passes=8):
    """Spread colour into fully transparent pixels so filtering has no dark fringe."""
    a = rgba[..., 3] > 0
    rgb = rgba[..., :3].astype(np.float32)
    for _ in range(passes):
        if a.all():
            break
        acc, cnt = np.zeros_like(rgb), np.zeros(a.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sa = np.roll(a, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * sa[..., None]
            cnt += sa
        fill = ~a & (cnt > 0)
        rgb[fill] = acc[fill] / cnt[fill][:, None]
        a = a | fill
    if not a.all():
        rgb[~a] = rgb[a].mean(0) if a.any() else 0
    return rgb.astype(np.uint8)


def neighbour_pads(tiles):
    """Pad every terrain tile with the pixels its neighbours show along each edge.

    A tile is drawn once per map square, so what lies beyond an edge is another tile.
    For each edge pixel the best continuation is picked from the plain tiles, the
    straight road tiles and the tile itself, by colour along the edge.
    """
    def soft(line):
        k = np.ones(7) / 7
        return np.stack([np.convolve(np.pad(line[:, c].astype(float), 3, mode="edge"), k, "valid")
                         for c in range(4)], 1)

    plain = [n for n in tiles if n.endswith("tyl") or n in ("drsrew", "drsrns")]
    out = {}
    for name, t in tiles.items():
        p = np.pad(t, ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")
        cands = [tiles[n] for n in dict.fromkeys(plain + [name]) if tiles[n].shape == t.shape]
        for side in range(4):                      # rotate so the edge being padded is the top row
            r, pr = np.rot90(t, side), np.rot90(p, side)
            rot = [np.rot90(c, side) for c in cands]
            mine = soft(r[0])
            pick = np.stack([np.abs(soft(c[-1]) - mine).sum(1) for c in rot]).argmin(0)
            for i in range(r.shape[1]):
                if r[0, i, 3]:                     # see-through shore pixels keep their own edge
                    pr[:PAD, PAD + i] = rot[pick[i]][-PAD:, i]
        out[name] = p
    return out


def upscale(src, dst, factor, wrap, padded=None):
    """Lanczos enlargement of a picture file or an RGBA array.
    `wrap`: pad with the opposite edge (tiling texture) or the same edge."""
    im = src if isinstance(src, np.ndarray) else np.array(Image.open(src).convert("RGBA"))
    h, w = im.shape[:2]
    if padded is None:
        padded = np.pad(im, ((PAD, PAD), (PAD, PAD), (0, 0)), mode="wrap" if wrap else "edge")
    keyed = bool((im[..., 3] < 255).any())
    rgb = bleed(padded) if keyed else padded[..., :3]
    box = (PAD * factor, PAD * factor, (PAD + w) * factor, (PAD + h) * factor)
    size = ((w + 2 * PAD) * factor, (h + 2 * PAD) * factor)

    def big(arr, channels):
        return Image.fromarray(np.ascontiguousarray(arr), channels).resize(size, Image.LANCZOS).crop(box)

    out = big(rgb, "RGB").filter(ImageFilter.UnsharpMask(radius=1.5, percent=60, threshold=2))
    if keyed:
        out.putalpha(big(padded[..., 3], "L"))
    dst.parent.mkdir(parents=True, exist_ok=True)
    out.save(dst)
    return w, h, keyed


def glints(src):
    """The stars of a picture that has nothing else, for the viewer to draw anew: [x, y, reach,
    colour, colour of the tips] each, where its middle is, how many pixels its four points reach
    from there, and two colours as "rrggbb".  The largest come first, and a star has every pixel
    its points or the square round its middle cover."""
    im = np.array(Image.open(src).convert("RGBA"))
    left = im[..., 3] > 0
    h, w = left.shape

    def reach(x, y):
        n = 0
        while all(0 <= a < w and 0 <= b < h and left[b, a] for a, b in
                  ((x + n + 1, y), (x - n - 1, y), (x, y + n + 1), (x, y - n - 1))):
            n += 1
        return n
    word = lambda x, y: "%02x%02x%02x" % tuple(im[y, x, :3])
    out = []
    while left.any():
        n, y, x = max((reach(x, y), -int(y), -int(x)) for y, x in np.argwhere(left))
        y, x = -y, -x
        out.append([x, y, n, word(x, y), word(x, y - n)])
        left[max(y - n, 0):y + n + 1, x] = False
        left[y, max(x - n, 0):x + n + 1] = False
        near = min(n, 1)
        left[max(y - near, 0):y + near + 1, max(x - near, 0):x + near + 1] = False
    return out


def smooth_terrain(doc, blob):
    """Replace the per-tile normals of the terrain mesh with normals averaged per vertex."""
    def view(i, dtype, cols):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(blob, dtype, a["count"] * cols, v["byteOffset"]).reshape(-1, cols)

    mesh = next(m for m in doc["meshes"] if m["name"] == "terrain")
    acc = {}
    parts = []
    for prim in mesh["primitives"]:
        P = view(prim["attributes"]["POSITION"], np.float32, 3)
        I = view(prim["indices"], np.uint32, 1).reshape(-1, 3)
        N = view(prim["attributes"]["NORMAL"], np.float32, 3)
        fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])  # area weighted
        keys = [tuple(k) for k in np.round(P).astype(np.int64).tolist()]
        for tri, n in zip(I.tolist(), fn):
            for v in tri:
                acc[keys[v]] = acc.get(keys[v], 0) + n
        parts.append((keys, N))
    for keys, N in parts:
        n = np.array([acc[k] for k in keys], np.float64)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        N[:] = n.astype(np.float32)   # N is a writable view into the bytearray



def rows(path):
    with open(path, newline="", encoding="utf-8") as f:
        return [r for r in csv.reader(f) if r and r[0].strip().isdigit()]


# ---- sound effects ---------------------------------------------------------------------------
# What the viewer plays, by the numbers of the game's sound table (DSOUNDS).  Which sound
# belongs to which action was read from MM6.exe; docs/FORMATS.md has the addresses.
SOUND_IDS = [6, 7, 8, 27, 75, 200, 203, 204, 205, 208, 209, 217, 218, 227, 230, 231, 232, 5044, 20001]    # enter, door
#                   close, an explosion, error, click, gold, no quick spell, a page turns (two), chest, a spell fails, harp, church bell,
#                   an encounter breaks a rest, a book opens, it closes, teleport, a voice (the volume samples), quest
STEP_WALK = range(88, 105)             # WalkBadlands .. WalkWoodPlanking; the Run sounds are 39 lower
STEP_RUN_LESS = 39
STEP_DEFAULT = 92                      # WalkDirt: ground the routine at 0x46e380 has no kind for
# ground kind (DTILE "tileset") -> Walk sound, the switch at 0x46e422
STEP_OF_KIND = {0: 93, 1: 97, 2: 91, 3: 90, 5: 101, 6: 88, 7: 100, 8: 93,
                **{k: 96 for k in (*range(10, 18), *range(22, 28))}}
STEP_OTHER = 95                        # WalkMud: every other kind up to 27
# The sound of a moving door, by the map's number in MapStats (the table at 0x4c3b74);
# the sound one higher is played when the door arrives.
DOOR_SOUNDS = [300] * 16 + [404, 302, 306, 308, 304, 308, 302, 400, 302, 300, 308, 308, 306, 308, 308, 304,
                            300, 404, 406, 300, 400, 406, 404, 306, 302, 408, 304] + [300] * 20 + [404, 304, 400, 300, 300]

_IMA_STEP = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88,
             97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
             724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660,
             4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818,
             18500, 20350, 22385, 24623, 27086, 29794, 32767]
_IMA_INDEX = [-1, -1, -1, -1, 2, 4, 6, 8] * 2


def signed(cell):
    """The whole number in a cell of a table, also one below 0; 0 for anything else."""
    cell = cell.strip()
    return int(cell) if re.fullmatch(r"-?\d+", cell) else 0


def wav_to_pcm(src, dst):
    """Rewrite one of the game's sounds as 16-bit PCM, which Godot can read from a file.

    The game's sounds are Microsoft IMA ADPCM (format 17): blocks that each start with a
    sample and a step index per channel, then 4 bits a sample - in stereo, eight samples
    of the left channel, eight of the right, and so on.  Plain PCM is copied as it is.
    """
    b = Path(src).read_bytes()
    o, fmt, data, count = 12, None, b"", None
    while o + 8 <= len(b):
        cid, n = struct.unpack_from("<4sI", b, o)
        if cid == b"fmt ":
            fmt = struct.unpack_from("<HHIIHH", b, o + 8)
        elif cid == b"fact":
            count = struct.unpack_from("<I", b, o + 8)[0]
        elif cid == b"data":
            data = b[o + 8:o + 8 + n]
        o += 8 + n + (n & 1)
    tag, ch, rate, _bps, align, bits = fmt
    if tag == 1:
        shutil.copyfile(src, dst)
        return
    if tag != 17 or bits != 4:
        raise ValueError(f"{src}: wav format {tag} with {bits} bits is not handled")
    short = -len(data) % align                            # the last block may be cut off
    blocks = np.frombuffer(data + bytes(short), np.uint8).reshape(-1, align)
    per = (align - 4 * ch) * 2 // ch + 1                 # samples a block holds, per channel
    if count is None:
        count = len(blocks) * per - short * 2 // ch
    out = np.zeros((len(blocks), per, ch), np.int16)
    step_table, index_table = np.array(_IMA_STEP), np.array(_IMA_INDEX)
    for c in range(ch):
        head = blocks[:, 4 * c:4 * c + 4]
        pred = head[:, :2].copy().view("<i2")[:, 0].astype(np.int64)
        index = np.minimum(head[:, 2].astype(np.int64), 88)
        body = blocks[:, 4 * ch:].reshape(len(blocks), -1, ch, 4)[:, :, c, :].reshape(len(blocks), -1)
        nibbles = np.stack([body & 15, body >> 4], axis=2).reshape(len(blocks), -1).astype(np.int64)
        out[:, 0, c] = pred
        for k in range(per - 1):
            nib, step = nibbles[:, k], step_table[index]
            diff = (step >> 3) + np.where(nib & 1, step >> 2, 0) + np.where(nib & 2, step >> 1, 0) + np.where(nib & 4, step, 0)
            pred = np.clip(np.where(nib & 8, pred - diff, pred + diff), -32768, 32767)
            index = np.clip(index + index_table[nib], 0, 88)
            out[:, k + 1, c] = pred
    pcm = out.reshape(-1, ch)[:count].astype("<i2").tobytes()
    head = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(pcm), b"WAVE", b"fmt ", 16, 1, ch, rate, rate * ch * 2,
                       ch * 2, 16, b"data", len(pcm))
    Path(dst).write_bytes(head + pcm)


def step_sounds(m, dtile):
    """The Walk sound of each of an outdoor map's 128 x 128 squares, one letter a square
    ("A" = sound 88), row by row from the north-west - what the routine at 0x46e380 answers
    for a square.  Squares below 90 and from 234 up have no kind there and sound of dirt."""
    out = []
    for t in m.tiles:
        s = (t - 90) // 36
        first = m.tilesets[s][1] if t >= 90 and s < 4 else 0
        kind = dtile[first]["tileset"] if first else -1
        walk = STEP_DEFAULT if kind < 0 else STEP_OF_KIND.get(kind, STEP_OTHER if kind <= 27 else STEP_DEFAULT)
        out.append(chr(65 + walk - STEP_WALK[0]))
    return "".join(out)


def rest_food(m, dtile):
    """The food a rest takes on each of an outdoor map's 128 x 128 squares, one digit a
    square, row by row from the north-west (MM6.exe 0x47c160).  The kind of ground is the
    one the footsteps go by: 0x46e1a0 takes the first tile of the square's tileset, and
    for a square below 90 record 0 of DTILE, which has no kind."""
    out = []
    for t in m.tiles:
        s = (t - 90) // 36
        first = m.tilesets[s][1] if t >= 90 and s < 4 else 0
        out.append(str(REST_FOOD.get(dtile[first]["tileset"], REST_FOOD_OTHER)))
    return "".join(out)


def sounds(ex, out):
    """Write assets/sounds: the sounds the viewer plays, as <number>.wav, and names.json.

    Besides the fixed ones (interface, footsteps, doors) it takes what the built maps
    ask for: the sounds of their decorations and of their scripts.  Like the music, the
    folder is hidden from Godot's importer; the viewer reads the files as they are.
    """
    table = {x["id"]: x["name"] for x in json.loads((ex / "tables" / "dsounds.json").read_text()) if x["name"]}
    files = {f.name.lower(): f for f in (ex / "sounds").glob("*.wav")}
    want = set(SOUND_IDS) | set(STEP_WALK) | {i - STEP_RUN_LESS for i in STEP_WALK} | FIGHT_SOUNDS
    want |= {i + k for i in set(DOOR_SOUNDS) for k in (0, 1)}
    world = json.loads((out / "world.json").read_text()) if (out / "world.json").exists() else {}
    for h in world.get("houses", {}).values():         # what is said on entering and on leaving (0x496520, 0x496310)
        if h.get("shown") and h.get("voice"):
            want |= {30000 + 100 * int(h["voice"]) + k for k in range(1, 5)} & set(table)
    scripts = []
    for scene in sorted(out.glob("*/scene.json")):
        info = json.loads(scene.read_text())
        want |= {int(b["sound"]) for b in info["billboards"] if b.get("sound")}
        # what its creatures sound of when they attack, die, are hit and fidget
        kinds = info.get("actors", []) + [t for e in info.get("encounters", {}).values() for t in e["tiers"] if t]
        want |= {int(s) for c in kinds for s in c.get("sounds", []) if s}
        scripts.append(info["events"])
    scripts.append(world.get("dialogue", {}))
    want |= {int(sp["sound"]) + k for sp in world.get("spells", {}).values() for k in (0, 1)} & set(table)   # cast, burst
    for events in scripts:
        want |= {int(o["sound"]) for ev in events.values() for o in ev["ops"] if o["op"] == "PlaySound"}
    d = out / "sounds"
    if d.exists():
        shutil.rmtree(d)
    d.mkdir(parents=True)
    (d / ".gdignore").touch()
    names, missing = {}, []
    for i in sorted(want):
        src = files.get(table.get(i, "").lower() + ".wav")
        if src is None:
            missing.append(str(i))
            continue
        wav_to_pcm(src, d / f"{i}.wav")
        names[i] = table[i]
    (d / "names.json").write_text(json.dumps(names, separators=(",", ":")))
    print(f"sounds: {len(names)} sound effects")
    if missing:
        print("  not among the extracted sounds:", ", ".join(missing))


def exe_reader(path):
    """Read the bytes of a Windows program by the address they are loaded at."""
    b = Path(path).read_bytes()
    pe = struct.unpack_from("<I", b, 0x3C)[0]
    count, opt = struct.unpack_from("<H", b, pe + 6)[0], struct.unpack_from("<H", b, pe + 20)[0]
    base = struct.unpack_from("<I", b, pe + 24 + 28)[0]
    sections = [struct.unpack_from("<IIII", b, pe + 24 + opt + 40 * k + 8) for k in range(count)]

    def at(address, n):
        for vsize, start, rawsize, raw in sections:
            o = address - base - start
            if 0 <= o < max(vsize, rawsize):
                return (b[raw + o:raw + min(o + n, rawsize)] if o < rawsize else b"").ljust(n, b"\0")
        return bytes(n)
    return at


def room_table(game):
    """picture number -> video (lower case), panel, keeper's portrait, kind and voice number."""
    at = exe_reader(game / "MM6.exe")
    out = {}
    for n in range(ROOM_COUNT):
        name, panel, keeper, kind, voice = struct.unpack_from("<IIIBB", at(ROOMS + 16 * n, 16))
        video = at(name, 16).split(b"\0")[0].decode("latin-1").lower() if name else ""
        out[n] = dict(video=video, panel=panel, keeper=keeper, type=kind, voice=voice)
    return out


def room_video(src, dst):
    """One of the game's room videos as a sheet of its frames, row by row, and its sound
    as a wav beside it.  Returns {frames, cols, fps, sound}, or None without ffmpeg."""
    try:
        probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                                "stream=width,height,r_frame_rate", "-of", "json", str(src)], capture_output=True, text=True)
        raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(src), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                             capture_output=True).stdout
    except FileNotFoundError:
        return None
    info = json.loads(probe.stdout)["streams"][0]
    w, h = info["width"], info["height"]
    frames = np.frombuffer(raw, np.uint8).reshape(-1, h, w, 3)
    cols = int(np.ceil(np.sqrt(len(frames))))
    sheet = np.zeros((-(-len(frames) // cols) * h, cols * w, 3), np.uint8)
    for i, f in enumerate(frames):
        sheet[(i // cols) * h:(i // cols + 1) * h, (i % cols) * w:(i % cols + 1) * w] = f
    Image.fromarray(sheet).save(dst, lossless=True, method=1)
    wav = dst.with_suffix(".wav")
    sound = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(src), "-vn", "-c:a", "pcm_s16le", str(wav)],
                           capture_output=True).returncode == 0 and wav.exists()
    a, b = info["r_frame_rate"].split("/")
    return dict(frames=len(frames), cols=cols, fps=round(int(a) / int(b), 3), sound=sound)


def music(game, ex, out, stems):
    """Copy the CD track each map names in MapStats ("Redbook Track") and list which map plays which.

    The tracks are the game's own files, Sounds/<track>.mp3.  The folder is hidden from
    Godot's importer (.gdignore): the viewer reads the MP3 files as they are.
    """
    stats = {r[2].strip().lower().split(".")[0]: r for r in rows(ex / "tables" / "mapstats.csv")}
    d = out / "music"
    if d.exists():
        shutil.rmtree(d)
    d.mkdir(parents=True)
    (d / ".gdignore").touch()
    tracks, missing = {}, set()
    for stem in stems:
        cell = stats[stem][25].strip() if stem in stats and len(stats[stem]) > 25 else ""
        if not cell.isdigit() or int(cell) == 0:
            continue
        src = game / "Sounds" / f"{int(cell)}.mp3"
        if not src.exists():
            missing.add(src.name)
            continue
        tracks[stem] = int(cell)
        if not (d / src.name).exists():
            shutil.copyfile(src, d / src.name)
    (d / "tracks.json").write_text(json.dumps(tracks, separators=(",", ":")))
    print(f"music: {len(set(tracks.values()))} tracks for {len(tracks)} of {len(stems)} maps")
    if missing:
        print("  not in the game's Sounds folder:", ", ".join(sorted(missing)))


class Build:
    def __init__(self, game, ex, out, factor):
        self.ex, self.out, self.factor = ex, out, factor
        self.games_dir = game
        self.games = Lod(game / "data/Games.lod")
        self.tex = {}                                  # name -> (w, h, keyed)
        for p in (ex / "images" / "bitmaps").glob("*.png"):
            im = Image.open(p)
            self.tex[p.stem.lower()] = (*im.size, im.mode == "RGBA" and im.getextrema()[3][0] < 255)
        t = lambda n: json.loads((ex / "tables" / f"{n}.json").read_text())
        self.dtile, self.sft, self.mon, self.obj = t("dtile"), t("dsft"), t("dmonlist"), t("dobjlist")
        self.dec = {d["name"].lower(): d for d in t("ddeclist")}
        self.mon_by_name = {m["name"].lower(): m for m in self.mon}
        self.groups = {f["group"].lower(): f["index"] for f in reversed(self.sft) if f["group"]}
        col = lambda n, c: {int(r[0]): r[c].strip() for r in rows(ex / "tables" / f"{n}.csv") if len(r) > c}
        self.items, self.houses, self.npcs, self.spells = col("items", 2), col("2devents", 5), col("npcdata", 1), col("spells", 2)
        self.unidentified = col("items", 10)           # what an item is called until it is identified
        self.item_objects = col("items", 11)           # the object it is on the ground
        self.stats = {r[2].strip().lower().split(".")[0]: r for r in rows(ex / "tables" / "mapstats.csv")}
        self.flyers = {r[1].strip().lower() for r in rows(ex / "tables" / "monsters.csv")
                       if len(r) > 9 and r[9].strip().upper() == "Y"}
        # per creature: the name shown for it, how fast it walks and how far it strays
        self.habits = {r[1].strip().lower(): dict(title=r[2].strip(), speed=int(r[13] or 0) * SCALE,
                                                  roam=ROAM.get(r[10].strip().lower(), 0) * SCALE)
                       for r in rows(ex / "tables" / "monsters.csv") if len(r) > 13}
        # creatures the viewer shows as a 3D model need no pictures beyond the one they stand in
        listing = Path(__file__).resolve().parent.parent / "assets" / "models" / "monsters.json"
        models = json.loads(listing.read_text()) if listing.exists() else {}
        self.modelled = {t["monster"].lower() for e in models.values() if "model" in e for t in e.get("tiers", [])}
        self.quests, self.awards, self.topics = col("quests", 1), col("awards", 1), col("npctopic", 1)
        self.price_fixing = col("npctext", 1)[PRICE_FIXING_TEXT]
        self.sprites = {}
        self.wrap_tex, self.terrain_tex = set(), set()

    # ---- sprites ----------------------------------------------------------------
    def source(self, frame, view=0):
        """The game's picture for a DSFT frame seen from side `view`, in the palette the frame
        assigns, or None if the game's files have none."""
        name = frame["sprite"].lower() + ("" if frame["flags"] & SINGLE_VIEW else str(view))
        for src in (f"recolored/{name}.p{frame['palette']:03d}.png", f"{name}.png"):
            if (self.ex / "sprites" / src).exists():
                return self.ex / "sprites" / src
        return None

    def sprite(self, frame, view=0):
        """Enlarged PNG for a DSFT frame, using the palette the frame assigns.  `view` is the
        side it is seen from: 0 = from the front, 4 = from behind."""
        src = self.source(frame, view)
        if src is not None and src not in self.sprites:
            fn = f"{src.stem.replace('.', '_')}.png"
            w, h, _ = upscale(src, self.out / "sprites" / fn, self.factor, False)
            box = Image.open(src).convert("RGBA").getchannel("A").getbbox() or (0, 0, w, h)
            # body = the drawn part of the picture: [height, gap below it], in source pixels
            self.sprites[src] = dict(file=f"sprites/{fn}", w=w, h=h, body=[box[3] - box[1], h - box[3]])
        return self.sprites.get(src)

    def frames(self, index, view=0):
        res = []
        while True:
            f = self.sft[index]
            s = self.sprite(f, view)
            if s:
                res.append(dict(s, time=max(f["time"], 1) * TICK, scale=f["scale"], glow=f["light"] > 0))
            if not f["flags"] & MORE_FRAMES:
                return res
            index += 1

    def views(self, index):
        """An animation as seen from each of the game's eight sides, for a creature shown as a
        sprite: [frames, mirrored] per side.  Side 0 is the creature seen from the front, and
        the sides go on in steps of 45 degrees as it turns to its left (so side 2 shows its
        right flank and 4 its back).  The game draws five and mirrors three of them (MIRROR_VIEW)."""
        flags = self.sft[index]["flags"]
        if flags & SINGLE_VIEW:
            return [[self.frames(index), False]] * 8
        drawn = {}
        out = []
        for side in range(8):
            mirrored = bool(flags & (MIRROR_VIEW << side))
            image = 8 - side if mirrored else side
            if image not in drawn:
                drawn[image] = self.frames(index, image)
            if not drawn[image]:                    # no picture from this side: the front will do
                image, mirrored = 0, False
                drawn.setdefault(0, self.frames(index))
            out.append([drawn[image], mirrored])
        return out

    def monster(self, rec):
        g = self.groups.get(rec["actStand"].lower())
        fr = self.frames(g) if g is not None else []
        if not fr:
            return None
        key = rec["name"].lower()
        out = dict(kind="actor", name=rec["name"], monster=rec["name"], frames=fr, height=rec["height"] * SCALE,
                   radius=rec["radius"] * SCALE, solid=False, fly=key in self.flyers,
                   **self.habits.get(key, dict(title=rec["name"], speed=rec["velocity"] * SCALE, roam=0)))
        # its sounds when it attacks, dies, is hit and fidgets (the game's monster list)
        out["sounds"] = [rec["soundAttack"], rec["soundDie"], rec["soundGetHit"], rec["soundFidget"]]
        # as the box of a right click shows it: from the front, attacking and fidgeting (0x41cf21)
        out["front"] = {kind: self.frames(self.groups[rec[act].lower()]) if rec[act].lower() in self.groups else []
                        for kind, act in (("attack", "actAttack"), ("fidget", "actFidget"))}
        if key not in self.modelled:                # stays a sprite: every side of each thing it does
            out["views"] = {}
            for kind, act in (("stand", "actStand"), ("walk", "actWalk"), ("attack", "actAttack"), ("shoot", "actShoot"),
                              ("stun", "actStun"), ("die", "actDie"), ("dead", "actDead")):
                group = self.groups.get(rec[act].lower())
                if kind == "shoot" and rec[act].lower() == rec["actAttack"].lower():
                    continue                        # the same pictures as its attack
                if group is not None or kind in ("stand", "walk"):
                    out["views"][kind] = self.views(group if group is not None else g)
        return out

    def item(self, number, sft=None):
        """An item that the party can find: its number, its name, what it is called while it is not
        identified, as whoever finds it reads (0x4217e5, 0x4207fc), and its pictures as it lies on
        the ground: those of `sft`, or of the object that an item which falls becomes (0x44c30d)."""
        if sft is None:
            sft = next(o["sft"] for o in self.obj if o["id"] == int(self.item_objects[number]))
        return dict(id=number, name=self.items[number], unidentified=self.unidentified[number], frames=self.frames(sft))

    def carries(self, item):
        """What a creature stored with a map has with it."""
        return dict(carries=self.item(item)) if item else {}

    def bodiless(self, rec):
        """Whether the creatures of a row of the monster list leave no body: the game's files lack
        the picture of a dead one that the row names (0x44c1ec)."""
        index = self.groups.get(rec["actDead"].lower())
        return index is None or self.source(self.sft[index]) is None

    def encounters(self, stem):
        """The map's three encounter slots from MapStats: strength setting, group size, and
        the creature of each strength tier (A, B, C).  The viewer rolls with these on entry."""
        out, missing = {}, set()
        row = self.stats.get(stem)
        for slot in (1, 2, 3):
            pic = row[13 + 4 * (slot - 1)].strip() if row else "0"
            if pic in ("", "0"):
                continue
            low, _, high = row[16 + 4 * (slot - 1)].strip().partition("-")
            tiers = []
            for t in "ABC":
                rec = self.mon_by_name.get((pic + t).lower())
                tiers.append(self.monster(rec) if rec else None)
                if tiers[-1] is None:
                    missing.add(pic + t)
            out[str(slot)] = dict(difficulty=int(row[15 + 4 * (slot - 1)]), low=int(low), high=int(high or low),
                                  tiers=tiers)
        return out, missing

    def rest_encounter(self, stem):
        """What breaks a rest on the map, from MapStats: `chance` in 100 of an encounter ("Enc"),
        and of 100 encounters how many bring in slot 1 and slot 2 ("M1", "M2").  The others
        bring in slot 3: the game does not read "M3"."""
        row = self.stats.get(stem)
        enc, *slots = [int(c.strip() or 0) for c in row[9:12]] if row else (0, 0, 0)
        return dict(chance=enc, slots=slots)

    def refill_days(self, stem):
        """The days after which the map refills, counted from its last refill ("Refil Days" of
        MapStats, record + 0x1c: 0x48beb1 indoors, 0x46dac1 outdoors)."""
        return int(self.stats[stem][5]) if stem in self.stats else 0

    # ---- one face the viewer builds itself -----------------------------------------
    def face(self, fid, f, V, inside, doors=()):
        idx = list(f.verts)
        if len(idx) < 3:
            return None
        P = V[idx].astype(float)
        n = np.array(f.normal, float) / 65536
        tris = [t for t in gltf.triangulate(P, n) if np.abs(np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])).sum() > 0]
        if not tris:
            return None
        a, tex = f.attributes, f.texture.lower()
        shown = bool(tex in self.tex and not a & F_INVISIBLE and not (inside and a & F_PORTAL))
        us, vs = np.array(f.us, float) + f.du, np.array(f.vs, float) + f.dv
        rec = dict(id=fid, tex=tex, pos=P.tolist(), n=n.tolist(), tris=tris, uv=np.column_stack([us, vs]).tolist(), shown=shown)
        if f.event:
            rec.update(event=f.event, click=bool(a & F_CLICK), touch=bool(a & F_TOUCH))
        if inside and a & F_UNTOUCHABLE:      # indoors: passed through (the stair risers have it)
            rec["untouchable"] = True
        mine = [k for k, d in enumerate(doors) if fid in d["faces"]]
        if mine:
            owner = {v: k for k, d in enumerate(doors) for v in d["vertices"]}
            if abs(n[2]) > 0.99:
                ua, va = np.array([1.0, 0, 0]), np.array([0, -1.0, 0])
            else:
                h = np.hypot(n[0], n[1])
                ua, va = np.array([-n[1] / h, n[0] / h, 0]), np.array([0, 0, -1.0])
            du, dv = P @ ua, P @ va
            cu, cv = us - du, vs - dv
            align = "".join(c for c, b in (("L", F_ALIGN_LEFT), ("R", F_ALIGN_RIGHT), ("D", F_ALIGN_DOWN),
                                          ("B", F_ALIGN_BOTTOM), ("M", F_MOVE_WITH_DOOR)) if a & b)
            if "M" not in align:      # the engine re-anchors the texture to the moving edge
                cu += du.min() if "L" in align else du.max() if "R" in align else 0
                cv += dv.min() if "D" in align else dv.max() if "B" in align else 0
            rec.update(vdoor=[owner.get(v, -1) for v in idx], mdoor=mine[0], ua=ua.tolist(), va=va.tolist(),
                       cu=cu.tolist(), cv=cv.tolist(), align=align)
        if shown:
            self.wrap_tex.add(tex)
        return rec

    # ---- script -------------------------------------------------------------------
    def entrance(self, stem):
        """Where the game's events bring the party into `stem`: the first MoveToMap to it in
        the maps' scripts.  For the maps without a Party Start: Hermit's Isle (outa3), which
        the Supreme Temple of Baa (t6) lets out onto, and the Dragon's Lair (zddb01), which
        the Mire of the Damned (outc3) leads into."""
        for path in sorted((self.ex / "scripts").glob("*.json")):
            for r in sorted(json.loads(path.read_text())["records"], key=lambda r: (r["event"], r.get("step", 0))):
                if r["op"] == "MoveToMap" and str(r.get("map", "")).lower().split(".")[0] == stem:
                    return dict(pos=[r["x"], r["y"], r["z"]], yaw=r["yaw"])
        print(f"  {stem}: no Party Start and no event leads in; the viewer cannot start there")
        return None

    def events(self, stem):
        """Script of a map (or "global", the NPC dialogue script) with names and texts resolved.
        Returns (events, notes); notes lists what the script may swap in at run time."""
        notes = dict(textures=set(), facets=set(), out_facets=set(), sprites=set())
        path = self.ex / "scripts" / f"{stem}.json"
        if not path.exists():
            return {}, notes
        src = json.loads(path.read_text())
        strings = {int(k): v for k, v in src["strings"].items()}
        by = {}
        for r in src["records"]:
            by.setdefault(r["event"], []).append(r)
        out = {}
        for eid, recs in by.items():
            house = {r["house"] & 0xFF: r["house"] for r in recs if r.get("house")}
            hint, ops = None, []
            for r in recs:
                o = {k: v for k, v in r.items() if k != "event"}
                op = o["op"]
                if "str" in o:
                    o["text"] = strings.get(o["str"], "").strip()
                if "var" in o:
                    o["var"] = evt.VARS.get(o["var"], f"Var{o['var']}")
                    table = dict(Item=self.items, NpcHired=self.npcs, QBit=self.quests, Award=self.awards).get(o["var"])
                    if table is not None:
                        o["name"] = table.get(o.get("value"), "")
                if op == "Hint" and hint is None:
                    hint = self.houses.get(house[o["str"]], "") if o["str"] in house else o["text"]
                elif op in ("EnterHouse", "MoveToMap") and o.get("house"):
                    o["name"] = self.houses.get(o["house"], "")
                elif op == "SpeakNPC":
                    o["name"] = self.npcs.get(o["npc"], "")
                elif op == "CastSpell":
                    o["name"] = self.spells.get(o["spell"], "")
                elif op == "SetTexture":
                    o["texture"] = o["texture"].lower()
                    notes["textures"].add(o["texture"])
                    notes["facets"].add(o["facet"])
                elif op == "SetFacetBit":
                    notes["facets"].add(o["facet"])
                elif op == "SetTextureOutdoors":
                    o["texture"] = o["texture"].lower()
                    o["face"] = f"{o['model']}.{o['facet']}"
                    notes["textures"].add(o["texture"])
                    notes["out_facets"].add((o["model"], o["facet"]))
                elif op == "SetSprite":
                    o["sprite"] = o["sprite"].lower()
                    notes["sprites"].add(o["sprite"])
                if op == "MoveToMap":
                    o["map"] = str(o["map"]).lower().split(".")[0]
                ops.append(o)
            if hint is None:
                hint = next((o["name"] for o in ops if o["op"] in ("EnterHouse", "MoveToMap") and o.get("name")), "")
            out[str(eid)] = dict(hint=hint, ops=ops)
        return out, notes

    # ---- one map --------------------------------------------------------------------
    def map(self, stem):
        inside = any(e.name.lower() == stem + ".blv" for e in self.games.entries)
        m = (maps.parse_blv if inside else maps.parse_odm)(unpack_map(self.games.get(stem + (".blv" if inside else ".odm"))))
        delta = maps.parse_delta(unpack_map(self.games.get(stem + (".dlv" if inside else ".ddm"))), m)
        title = self.stats[stem][1].strip() if stem in self.stats else stem
        d = self.out / stem
        d.mkdir(parents=True)
        events, notes = self.events(stem)
        swaps, facets = notes["textures"], notes["facets"]
        self.wrap_tex |= swaps

        # faces built by the viewer
        faces, doors = [], []
        if inside:
            V = np.array(m.vertices, float)
            doors = delta.doors
            chosen = {i for dr in doors for i in dr["faces"]} | {i for i, f in enumerate(m.faces) if f.event} | facets
            dynamic = set()
            for i in sorted(chosen):
                rec = self.face(i, m.faces[i], V, True, doors)
                if rec:
                    faces.append(rec)
                    dynamic.add(i)
        else:
            dynamic = set()
            for mi, mod in enumerate(m.models):
                V = np.array(mod.vertices, float)
                for fi, f in enumerate(mod.faces):
                    if f.event or (mi, fi) in notes["out_facets"]:
                        rec = self.face(f"{mi}.{fi}", f, V, False)
                        if rec:
                            faces.append(rec)
                            dynamic.add((mi, fi))

        # everything else: one static mesh
        gltf.export(m, delta, self.dtile, self.tex, "../textures", d / "map.gltf", title, dynamic)
        doc = json.loads((d / "map.gltf").read_text())
        if not inside:
            blob = bytearray((d / "map.bin").read_bytes())
            smooth_terrain(doc, blob)
            (d / "map.bin").write_bytes(blob)
        name_of = lambda mat: Path(doc["images"][doc["textures"][mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]]["uri"]).stem
        for mesh in doc["meshes"]:
            for prim in mesh["primitives"]:
                mat = doc["materials"][prim["material"]]
                if "baseColorTexture" in mat["pbrMetallicRoughness"]:
                    (self.terrain_tex if mesh["name"] == "terrain" else self.wrap_tex).add(name_of(mat))

        # sprites
        to_godot = lambda p: [p[0] * SCALE, p[2] * SCALE, -p[1] * SCALE]
        boards, start, missing = [], None, set()
        for index, o in enumerate(m.decorations):
            if o.name == "Party Start":
                start = dict(pos=list(o.pos), yaw=o.yaw)
                continue
            rec = self.dec.get(o.name.lower())
            fr = self.frames(rec["sft"]) if rec else []
            if not fr:
                missing.add(o.name)
                continue
            boards.append(dict(kind="decoration", name=o.name, index=index, event=o.extra[1], pos=to_godot(o.pos),
                               yaw=o.yaw,    # 0-2047 for a full turn, 0 along game +x: for a 3D model of it
                               radius=rec["radius"] * SCALE, height=rec["height"] * SCALE,
                               solid=rec["radius"] > 0 and rec["height"] > 0, frames=fr,
                               **({"sound": rec["sound"]} if rec.get("sound") else {}),
                               **({"hidden": True} if o.flags & D_HIDDEN else {})))
        # creatures: the ones stored with the map, some with an item, and the spawn points the
        # viewer fills on entry
        actors = []
        for a in delta.actors:
            b = self.monster(self.mon[a["monster"] - 1])
            if b:
                actors.append(dict(b, name=a["name"], pos=to_godot(a["pos"]), **self.carries(a["item"])))
            else:
                missing.add(self.mon[a["monster"] - 1]["name"])
        encounters, no_picture = self.encounters(stem)
        missing |= no_picture
        spawns = [dict(pos=to_godot(s.pos), index=s.index) for s in m.spawns if s.type == 3 and 1 <= s.index <= 12]
        # the items on the ground; an object without a place in the object list is not there (0x463901)
        loose = [dict(self.item(o["item"]["id"], self.obj[o["desc"]]["sft"]), pos=to_godot(o["pos"]))
                 for o in delta.objects if o["desc"] and o["item"] and not self.obj[o["desc"]]["flags"] & NO_ITEM]

        chests = [[dict(id=i["id"], name=self.items.get(i["id"], f"item {i['id']}") if i["id"] > 0
                        else f"random item, treasure level {-i['id']}") for i in c["items"]] for c in delta.chests]
        swap_sprites = {}
        for name in notes["sprites"]:     # pictures a script may give a decoration
            index = self.dec[name]["sft"] if name in self.dec else self.groups.get(name)
            if index is not None and self.frames(index):
                swap_sprites[name] = self.frames(index)
        if start is None:
            start = self.entrance(stem)
        info = dict(title=title, kind=m.kind, factor=self.factor, pixel=SCALE, start=start, billboards=boards, loose=loose,
                    actors=actors, encounters=encounters, rest_encounter=self.rest_encounter(stem),
                    refill_days=self.refill_days(stem), spawns=spawns, faces=faces, events=events,
                    chests=chests, sprites=swap_sprites,
                    doors=[dict(id=x["id"], dir=x["direction"], length=x["length"], open_speed=x["openSpeed"],
                                close_speed=x["closeSpeed"],
                                # the delta file's state: 0 closed, 1 opening, 2 open, 3 closing
                                open=x.get("state", 0) in (1, 2),
                                silent=bool(x["attributes"] & 2) or not x["vertices"]) for x in doors],
                    textures={t: self.tex[t] for t in sorted({f["tex"] for f in faces} | swaps) if t in self.tex})
        if inside:
            number = int(self.stats[stem][0]) if stem in self.stats else 0
            info["door_sound"] = DOOR_SOUNDS[number] if number < len(DOOR_SOUNDS) else DOOR_SOUNDS[0]
        else:
            info["steps"] = step_sounds(m, self.dtile)
            info["rest_food"] = rest_food(m, self.dtile)
            info["model_circles"] = [mod.circle for mod in m.models]
        if inside:
            levels = [s.min_ambient for s in m.sectors[1:]] or [16]
            # wall lines of the small map: [x1, y1, x2, y2, height], once each
            lines = {}
            for v1, v2, _f1, _f2, z, _flags in m.outlines:
                a, b = m.vertices[v1][:2], m.vertices[v2][:2]
                if a != b:
                    lines.setdefault((min(a, b), max(a, b)), z)
            info.update(lights=[dict(pos=list(l[:3]), strength=l[5]) for l in m.lights],
                        ambient=1 - sum(levels) / len(levels) / 31,
                        outlines=[[*a, *b, z] for (a, b), z in lines.items()])
        else:
            chart = self.ex / "images" / "icons" / f"{stem}.png"     # the picture behind the small map
            if chart.exists():
                upscale(chart, d / "minimap.png", self.factor, False)
            info.update(minimap=chart.exists())
        (d / "scene.json").write_text(json.dumps(info, separators=(",", ":")))
        print(f"{stem} {title}: {len(faces)} built faces ({sum('vdoor' in f for f in faces)} in {len(doors)} doors), "
              f"{len(events)} events, {len(boards)} sprites, {len(actors)} placed creatures, "
              f"{len(spawns)} spawn points, start {start}")
        if missing:
            print("  no sprite for:", ", ".join(sorted(missing)))
        return title

    def world(self, stems):
        """What is shared by all maps: buildings, the people in them, and the dialogue script."""
        pad = lambda r, n: r + [""] * (n - len(r))
        num = lambda c: int(c) if c.strip().isdigit() else 0
        rooms = room_table(self.games_dir)
        trans = {int(r[0]): r[1].strip() for r in rows(self.ex / "tables" / "trans.csv") if len(r) > 1}
        by_number = {int(row[0]): stem for stem, row in self.stats.items()}
        shown = self.entered(stems)
        lines = {int(r[0]): r[1].strip() for r in rows(self.ex / "tables" / "global.csv") if len(r) > 1}
        transport = self.transport(lines)
        houses = {}
        for r in rows(self.ex / "tables" / "2devents.csv"):
            r = pad(r, 24)
            # A coach's or ship's routes are MM6.exe's (the text of 2DEvents.txt differs in places).
            routes = [dict(t, built=t["map"] in stems) for t in transport.get(num(r[0]), [])]
            # The room: its video, panel and keeper from the program's table, and where the
            # building leads on ("Other Exits": picture and map, read as numbers as the game does).
            # `way_bit`, from the column Questbit: the bit without which the board leaves the way out;
            # below 0 it is none, but the place the way leads to, 1 to 6 without the sign.
            room = rooms.get(num(r[4]), rooms[0])
            way = by_number.get(num(r[21]), "") if num(r[20]) else ""
            way_bit = signed(r[22])
            # `hours`: the columns Open and Closed, 0 and 0 for a building without hours.
            houses[int(r[0])] = dict(kind=r[2].strip(), name=r[5].strip(), owner=r[6].strip(), title=r[7].strip(), routes=routes,
                                     hours=[num(r[18]), num(r[19])],
                                     video=room["video"], panel=room["panel"], keeper=room["keeper"], type=room["type"],
                                     voice=room["voice"], way_pic=num(r[20]) if way else 0, way=way,
                                     way_bit=way_bit if way else 0,
                                     text=trans.get(int(r[0]), ""), shown=int(r[0]) in shown)
        jobs = {int(r[0]): r[1].strip() for r in rows(self.ex / "tables" / "npcprof.csv") if len(r) > 1}
        npcs = {}
        for r in rows(self.ex / "tables" / "npcdata.csv"):
            r = pad(r, 13)
            npcs[int(r[0])] = dict(name=r[1].strip(), pic=num(r[2]), house=num(r[6]), job=jobs.get(num(r[7]), ""),
                                   topics=[num(r[10]), num(r[11]), num(r[12])])
        dialogue, _ = self.events("global")
        start_items = [dict(id=i, name=self.items[i]) for i in (505,) if i in self.items]
        party = self.party()
        # The quest a new party has: the game's quest table notes it as "Set when the party starts".
        start_quests = [dict(bit=int(r[0]), text=r[1].strip()) for r in rows(self.ex / "tables" / "quests.csv")
                        if len(r) > 2 and "party starts" in r[2].lower()]
        calendar = dict(days=[lines.get(n, "") for n in CALENDAR_DAYS], months=[lines.get(n, "") for n in CALENDAR_MONTHS],
                        halves=[lines.get(n, "") for n in CALENDAR_HALVES])
        return dict(houses=houses, npcs=npcs, topics=self.topics, dialogue=dialogue, price_fixing=self.price_fixing, start_items=start_items,
                    start_quests=start_quests, party=party, party_rules=self.party_rules(party), calendar=calendar,
                    skies=self.sky_lists(),
                    creatures=self.creatures(), missiles=self.missiles(), spells=self.spell_table(), overlays=self.overlays(),
                    combat_texts={k: lines.get(n, "") for k, n in COMBAT_TEXTS.items()})

    def sky_lists(self):
        """Which skies an outdoor map can have, by the names of their pictures in assets/sky:
        the `first`, the ones it gets `often` and `seldom`, the `chance` in a hundred of a
        seldom one, as MM6.exe has them, and the `sunset` and the `stars` of the viewer's switch."""
        at = exe_reader(self.games_dir / "MM6.exe")

        def names(where):
            count = struct.unpack("<i", at(where[1], 4))[0]
            return [f"sky{n:02d}" for n in struct.unpack(f"<{count}i", at(where[0], 4 * count))]

        return dict(first=SKY_FIRST, often=names(SKY_OFTEN), seldom=names(SKY_SELDOM), chance=at(SKY_CHANCE, 1)[0],
                    sunset=SKY_SUNSET, stars=SKY_STARS)

    def skies(self):
        """The pictures of the skies, in assets/sky."""
        s = self.sky_lists()
        names = sorted({s["first"], *s["often"], *s["seldom"], s["sunset"], s["stars"]})
        for name in names:
            upscale(self.ex / "images" / "bitmaps" / f"{name}.png", self.out / "sky" / f"{name}.png", self.factor, True)
        return len(names)

    def transport(self, lines):
        """Building number -> its routes by coach or ship, as MM6.exe has them: the map
        (stem), the game's name for the place, whether it runs Monday ... Sunday (`week`,
        0 or 1 each), the days on the way, where the party arrives and which way it faces
        (game units), and the quest bit it needs (0: none)."""
        at = exe_reader(self.games_dir / "MM6.exe")
        lod = [e.name.lower().rsplit(".", 1)[0] for e in self.games.entries]
        out = {}
        for house in TRANSPORT_HOUSES:
            routes = []
            for n in dict.fromkeys(at(TRANSPORT_ROUTES + 3 * (house - TRANSPORT_HOUSES[0]), 3)):
                record = at(TRANSPORT + 32 * n, 32)
                days, x, y, z, yaw, qbit = struct.unpack_from("<6i", record, 8)
                stem = lod[record[0] - 1] if 0 < record[0] <= len(lod) else ""
                name = lines.get(TRANSPORT_NAMES[n], "") if n < len(TRANSPORT_NAMES) else ""
                routes.append(dict(map=stem, name=name or (self.stats[stem][1].strip() if stem in self.stats else stem),
                                   week=list(record[1:8]), days=days, x=x, y=y, z=z, yaw=yaw, qbit=qbit))
            out[house] = routes
        return out

    def creatures(self):
        """Every kind of creature in the game's table (monsters.csv), by its picture name in
        lower case, as the maps' creatures name their kind: its number, what it is called,
        how strong it is, how it fights, what it carries, and `bodiless` if it leaves no body.
        Each attack has its Type, its dice as written ("1D6+1") and as [count, sides, add], and
        the object it shoots (0 for a blow).  `lower`: how many pixels further down than others
        its picture stands in the box of a right click (negative: higher)."""
        num = signed

        def attack(r, at, second):
            text = r[at + 1].strip().lower().replace(" ", "")
            hit = re.match(r"(\d+)d(\d+)([+-]\d+)?$", text)     # a plain number N is N dice of 1 side (0x447a46)
            dice = [int(hit.group(1)), int(hit.group(2)), int(hit.group(3) or 0)] if hit else [num(text), 1, 0]
            obj = (MISSILES_2 if second else MISSILES_1).get(r[at + 2].strip().lower(), 0)
            if obj == MISSILES_1["ener"] and int(r[0]) in LASER_KINDS:
                obj = LASER
            return dict(type=r[at].strip(), damage=r[at + 1].strip(), dice=dice, missile=r[at + 2].strip(), object=obj)
        at = exe_reader(self.games_dir / "MM6.exe")
        out = {}
        for r in rows(self.ex / "tables" / "monsters.csv"):
            if len(r) < 33 or not r[0].strip().isdigit():
                continue
            attacks = [dict(attack(r, 17, False), chance=100)]
            if num(r[20]) > 0:      # Att%: how often the second attack is used instead
                attacks.append(dict(attack(r, 21, True), chance=num(r[20])))
            listed = self.mon_by_name.get(r[1].strip().lower())
            out[r[1].strip().lower()] = dict(
                id=int(r[0]), name=r[2].strip(), level=num(r[3]), hp=num(r[4]), ac=num(r[5]), exp=num(r[6]), treasure=r[7].strip(),
                quest=num(r[8]), fly=r[9].strip().upper() == "Y", move=r[10].strip(), ai=r[11].strip(),
                hostility=num(r[12]), speed=num(r[13]), recovery=num(r[14]), prefers=r[15].strip(), bonus=r[16].strip(),
                attacks=attacks, spell=r[25].strip(), spell_chance=num(r[24]),
                resist=dict(fire=num(r[26]), elec=num(r[27]), cold=num(r[28]), poison=num(r[29]), phys=num(r[30]),
                            magic=num(r[31])), special=r[32].strip(),
                lower=struct.unpack("<b", at(INFO_OFFSETS + (int(r[0]) - 1) // 3, 1))[0],
                **({"bodiless": True} if listed is not None and self.bodiless(listed) else {}))
        return out

    def missiles(self):
        """What creatures, bows and spells shoot (the game's object list): how
        fast it flies in units a second, how many ticks it lasts, whether it falls and bounces, the
        colour of its light, the object it bursts into, and its pictures from every side.
        Where a missile stops the game turns it into the next object, its number plus one
        (0x45c88a, 0x45c996), when that is an explosion; the explosions are listed too.  A
        SHARD's is the object before it."""
        at = exe_reader(self.games_dir / "MM6.exe")
        cast = {struct.unpack("<i", at(SPELL_OBJECTS + 4 * s, 4))[0] for s in SPELLS} | {SHARD}
        by_id = {o["id"]: o for o in self.obj}
        flying = {i for i in set(MISSILES_1.values()) | {LASER} | cast if i in by_id and by_id[i]["speed"] > 0}
        bursts = {i: i + 1 for i in flying if by_id.get(i + 1, {}).get("name", "").lower() == "explosion"}
        bursts[SHARD] = SHARD - 1
        out = {}
        for i in sorted(flying | set(bursts.values())):
            o = by_id[i]
            out[str(i)] = dict(name=o["name"], speed=o["speed"], lifetime=o["lifetime"],
                               gravity=not o["flags"] & NO_GRAVITY, views=self.views(o["sft"]),
                               **({"bounces": True} if o["flags"] & BOUNCES else {}),
                               **({"explosion": bursts[i]} if i in bursts else {}),
                               **({"light": [o["r"], o["g"], o["b"]]} if o["r"] or o["g"] or o["b"] else {}))
        return out

    def overlays(self):
        """What the game lays over its screen (DOVERLAY.BIN), by number: the frames of each, for a
        spell on a portrait, the icon of an active spell and more (docs/FORMATS.md, "Active
        spells").  Those of stars alone (GLINTS) have the stars of each frame too, glints()."""
        out = {}
        for o in json.loads((self.ex / "tables" / "doverlay.json").read_text()):
            frames, index = self.frames(o["sft"]), o["sft"]
            if frames and self.sft[index]["group"].lower() in GLINTS:
                for f in frames:
                    f["glints"] = glints(self.ex / "sprites" / f"{self.sft[index]['sprite'].lower()}.png")
                    index += 1
            if frames:
                out[str(o["id"])] = frames
        return out

    def spell_table(self):
        """The game's 99 spells by number: the name and the short name, the school (0 Fire ...
        8 Dark) and what resists it (spells.txt); the spell points it costs and the points of
        delay its caster recovers for, each at Normal, Expert and Master; the object its
        missile is, if one flies (missiles()); and its sound, the next number being the sound
        of the missile where it stops."""
        at = exe_reader(self.games_dir / "MM6.exe")
        listed = {int(r[0]): r for r in rows(self.ex / "tables" / "spells.csv") if len(r) > 4}
        out = {}
        for s in SPELLS:
            _, *costs = struct.unpack("<7h", at(SPELL_COSTS + 14 * s, 14))
            out[str(s)] = dict(name=listed[s][2].strip(), short=listed[s][4].strip(), school=(s - 1) // SCHOOL_SPELLS,
                               resistance=listed[s][3].strip(), points=costs[:3], recovery=costs[3:],
                               object=struct.unpack("<i", at(SPELL_OBJECTS + 4 * s, 4))[0],
                               sound=struct.unpack("<h", at(SPELL_SOUNDS + 2 * s, 2))[0])
        return out

    def entered(self, stems):
        """Numbers of the buildings the built maps let the party into: by walking in, or as
        the doorway of a way to another map."""
        out = set()
        for stem in stems:
            scene = self.out / stem / "scene.json"
            if scene.exists():
                for ev in json.loads(scene.read_text())["events"].values():
                    out |= {int(o["house"]) for o in ev["ops"] if o["op"] in ("EnterHouse", "MoveToMap") and o.get("house")}
        return out

    def buildings(self, world, previous=None):
        """What the screen inside a building is drawn from: its pictures and fonts in ui/,
        the portraits of whoever can be met in ui/faces, and in rooms/ the video of every
        room the built maps lead into (kept from `previous`, an earlier build's rooms)."""
        icons, d = self.ex / "images" / "icons", self.out / "ui"
        (d / "house").mkdir(parents=True, exist_ok=True)
        (d / "faces").mkdir(exist_ok=True)
        for name in HOUSE_FONTS:
            self.font(name, d)
        for name in HOUSE_PICS + WAY_PICS[1:]:
            upscale(icons / f"{name}.png", d / "house" / f"{name}.png", self.factor, False)
        for name in HOUSE_KEYED:
            a = np.array(Image.open(icons / f"{name}.png").convert("RGBA"))
            a[(a[..., :3] == 0).all(-1)] = 0
            upscale(a, d / "house" / f"{name}.png", self.factor, False)
        shown = [h for h in world["houses"].values() if h["shown"]]
        for panel in sorted({h["panel"] for h in shown} | {PANEL_PLAIN}):
            upscale(icons / f"evpan{panel:03d}.png", d / "house" / f"evpan{panel:03d}.png", self.factor, False)
        # Whoever can be met: the keepers, the people who live in these buildings, and
        # everyone a script moves from house to house.
        moved = {int(o["npc"]) for ev in world["dialogue"].values() for o in ev["ops"] if o["op"] == "MoveNPC"}
        for stem in world.get("maps", {}):
            scene = self.out / stem / "scene.json"
            if scene.exists():
                moved |= {int(o["npc"]) for ev in json.loads(scene.read_text())["events"].values() for o in ev["ops"]
                          if o["op"] == "MoveNPC"}
        ids = {int(i) for i, h in world["houses"].items() if h["shown"]}
        faces = {h["keeper"] for h in shown} | {n["pic"] for i, n in world["npcs"].items() if n["house"] in ids or int(i) in moved}
        for pic in sorted(faces - {0}):
            if (icons / f"npc{pic:03d}.png").exists():
                upscale(icons / f"npc{pic:03d}.png", d / "faces" / f"npc{pic:03d}.png", self.factor, False)
        lines = {int(r[0]): r[1].strip() for r in rows(self.ex / "tables" / "global.csv") if len(r) > 1}
        (d / "house" / "texts.json").write_text(json.dumps({k: lines.get(n, "") for k, n in HOUSE_TEXTS.items()}))
        rooms = self.out / "rooms"
        rooms.mkdir(exist_ok=True)
        (rooms / ".gdignore").touch()
        listing = {}
        kept = json.loads((previous / "rooms.json").read_text()) if previous and (previous / "rooms.json").exists() else {}
        for video in sorted({h["video"] for h in shown} - {""}):
            src = self.ex / "videos" / f"{video}.smk"
            if not src.exists():
                continue
            if video in kept and (previous / f"{video}.webp").exists():
                if previous != rooms:
                    for f in previous.glob(f"{video}.*"):
                        shutil.copyfile(f, rooms / f.name)
                listing[video] = kept[video]
                continue
            made = room_video(src, rooms / f"{video}.webp")
            if made is None:
                print("  ffmpeg is not installed: the rooms of buildings are left without their videos")
                break
            listing[video] = made
        (rooms / "rooms.json").write_text(json.dumps(listing, separators=(",", ":")))
        print(f"buildings: {len(shown)} to enter, {len(listing)} room videos, {len(faces - {0})} portraits")

    def party(self):
        """The four people of a new game: name, class, portrait picture (the face at ease),
        the pictures of the faces it shows for a condition (faces(), by expression), and its
        member record (record())."""
        with open(self.ex / "tables" / "class.csv", newline="", encoding="utf-8") as f:
            classes = [r[0].strip() for r in csv.reader(f) if r][1:]
        names = self.global_lines()
        at, items, skills = exe_reader(self.games_dir / "MM6.exe"), self.item_rows(), self.skill_names()
        pictures = self.faces()
        out = []
        for k, ((cls, face), (stats, given)) in enumerate(zip(START_PARTY, QUICK_START)):
            stem = "male" + "abcdefgh"[face] if face < 8 else "girl" + "abcd"[face - 8]
            faces = {str(e): f"ui/{stem}{n:02d}.png" for e, n in pictures.items()}
            out.append(dict(name=names.get(START_NAMES + k, ""), cls=classes[cls], portrait=faces["1"],
                            faces=faces, **self.record(cls, stats, given, at, items, skills)))
        return out

    def faces(self):
        """expression -> number of its picture, for CONDITION_FACES: the game finds an
        expression's frames in the portrait frame table, DPFT, as the first record whose first
        field is the expression (0x489060), and draws the picture its second field names
        (0x41a7a0).  Those used here have one frame each."""
        table = json.loads((self.ex / "tables" / "dpft.json").read_text())
        return {e: next(r["index"] for r in table if r["portrait"] == e) for e in CONDITION_FACES}

    def skill_names(self):
        """The game's 31 skills in their order (skilldes.txt), Staff ... Learning."""
        with open(self.ex / "tables" / "skilldes.csv", newline="", encoding="utf-8") as f:
            return [r[0].strip() for r in csv.reader(f) if r][1:32]

    def global_lines(self):
        """global.txt's lines by number."""
        return {int(r[0]): r[1].strip() for r in rows(self.ex / "tables" / "global.csv") if len(r) > 1}

    def item_rows(self):
        """items.txt's rows by item number."""
        return {int(r[0]): r for r in rows(self.ex / "tables" / "items.csv") if len(r) > 7 and r[0].strip().isdigit()}

    def record(self, cls, stats, given, at, items, skills):
        """A member of a new party as the game's member record (docs/FORMATS.md, "The
        member record"): class number, base stats (STAT_NAMES), the bonus fields that scripts
        and fountains change, level, birth year, each of the 31 skills as [level, mastery]
        (mastery 0 Normal, 1 Expert, 2 Master; level 0: not had), the spells it knows by
        number, base resistances (RESISTANCE_NAMES) and the items it wears by body slot.  The
        numbers that come from these are worked out in play (party.gd, member.gd).  `at` reads
        MM6.exe, `items` is item_rows() and `skills` skill_names()."""
        slots = at(SLOTS, 13)
        own = at(CLASS_SKILLS + 31 * (cls // 3), 31)
        has = {k for k in range(31) if own[k] == 1} | {skills.index(name) for name in given}
        worn = {}
        for name in given:
            if name in SKILL_ITEM:
                n = SKILL_ITEM[name]
                worn[str(slots[EQUIP_TYPES[items[n][4].strip().lower()]])] = n
        resistances = [0] * len(RESISTANCE_NAMES)
        if cls == 0:
            resistances[RESISTANCE_NAMES.index("Magic")] = KNIGHT_MAGIC
        return dict(cls_number=cls, stats=list(stats), level=1, born=BORN,
                    bonus=dict(stats=[0] * 7, level=0, age=0, ac=0, hp=0, sp=0, attack=0, damage=0, shoot=0,
                               resistances=[0] * len(RESISTANCE_NAMES)),
                    skills=[[1, 0] if k in has else [0, 0] for k in range(31)],
                    spells=[SCHOOL_SPELLS * (k - MAGIC_SKILLS[0]) + 1 for k in MAGIC_SKILLS if k in has],
                    resistances=resistances, worn=worn)

    def party_rules(self, members):
        """What MM6.exe works the members' numbers out from (docs/FORMATS.md, "The member
        record"), for party.gd and member.gd: the stats' bonuses; hit points and spell
        points by class; the skills each class can learn at all, by their place in the record, by
        class / 3 (CLASS_SKILLS); the shares of a stat by age and by condition; the recovery and
        the sound of each skill group; the items the members wear; and the names of the stats,
        resistances, skills, masteries and spells.  Items: their kind (EQUIP_TYPES), skill
        group (GROUPS), Mod1 as [count, sides] (the dice of a weapon, the armour of the rest)
        and Mod2."""
        at, items, lines = exe_reader(self.games_dir / "MM6.exe"), self.item_rows(), self.global_lines()
        spells = {int(r[0]): r[2].strip() for r in rows(self.ex / "tables" / "spells.csv") if len(r) > 2 and r[0].strip().isdigit()}

        def item(n):
            r = items[n]
            mod1 = r[6].strip().lower()
            count, sides = (int(x) for x in mod1.split("d")) if "d" in mod1 else (int(mod1 or 0), 0)
            return dict(type=EQUIP_TYPES[r[4].strip().lower()], group=GROUPS.index(r[5].strip()),
                        mod1=[count, sides], mod2=int(r[7] or 0))
        return dict(
            stats=list(STAT_NAMES), resistances=list(RESISTANCE_NAMES), skills=self.skill_names(),
            masteries=[lines.get(n, "") for n in MASTERY_WORDS], spells={str(k): v for k, v in sorted(spells.items())},
            stat_steps=list(struct.unpack(f"<{STAT_COUNT}h", at(STAT_STEPS, 2 * STAT_COUNT))),
            stat_bonuses=list(struct.unpack(f"<{STAT_COUNT}b", at(STAT_BONUS, STAT_COUNT))),
            hp_per_level=list(at(HP_PER_LEVEL, 18)), hp_base=list(at(HP_BASE, 6)),
            sp_per_level=list(at(SP_PER_LEVEL, 18)), sp_base=list(at(SP_BASE, 6)),
            sp_stats=[[], [], []] + [SP_STATS[c] for c in at(SP_CASES, 15)],
            can_learn=[[k for k in range(31) if at(CLASS_SKILLS + 31 * c, 31)[k]] for c in range(6)],
            age_steps=list(struct.unpack("<4i", at(AGE_STEPS, 16))),
            age_shares=[list(at(AGE_SHARES + 4 * k, 4)) for k in range(7)],
            condition_shares=[list(at(CONDITION_SHARES + 18 * k, 18)) for k in range(7)],
            delays=list(struct.unpack(f"<{len(GROUPS)}h", at(DELAYS, 2 * len(GROUPS)))),
            swing=[SWING.get(g, SWING["Club"]) for g in GROUPS], shoot_sound=SHOOT_SOUND, struck=[list(x) for x in STRUCK],
            least_blow=LEAST_BLOW, stun=STUN,
            items={str(n): item(n) for n in sorted({n for m in members for n in m["worn"].values()})})

    # ---- the game's screen frame -------------------------------------------------------
    def ui(self):
        """The 640x480 screen frame, put together from its pieces where the game draws them,
        and the pictures and fonts that are drawn onto it.  The opening for the world and
        the colour-keyed opening of the small map are left see-through.  The frame has the
        small map's arch under a daytime sky; ui/arch has the arch of every part of the day."""
        icons, screens, d = self.ex / "images" / "icons", self.ex / "images" / "screens", self.out / "ui"
        pic = lambda p: np.array(Image.open(p).convert("RGBA"))
        frame = np.zeros((480, 640, 4), np.uint8)
        # Where the game's own frame routine (0x417df0 in MM6.exe) puts them.  The arch
        # is laid over what is there, see-through where its own picture is (index 0).
        for a, x, y in ((pic(icons / "border3.png"), 0, 0), (pic(icons / "border4.png"), 0, 8),
                        (pic(screens / "border1.png"), 468, 141), (pic(screens / "border2.png"), 0, 371),
                        (pic(icons / "footer.png"), 0, 352)):
            frame[y:y + a.shape[0], x:x + a.shape[1]] = a
        for name in ARCHES:
            arch = pic(icons / f"{name}.png")
            r, g, b = (arch[..., c].astype(int) for c in range(3))
            arch[(abs(r - g) == 255) & (b == 0) & (r + g == 255)] = 0      # key colour: pure red or pure green
            under, (x, y), (h, w) = frame.copy(), ARCH_AT, arch.shape[:2]
            under[y:y + h, x:x + w] = arch
            upscale(under[:y + h + ARCH_ROUND, x - ARCH_ROUND:], d / "arch" / f"{name}.png", self.factor, False)
            if name == ARCH_DAY:
                day = under
        frame = day
        upscale(frame, d / "frame.png", self.factor, False)
        self.plates(frame, icons, d)
        # The ready gems: green, and yellow and red for creatures near and close (MM6.exe 0x486c06).
        # The health bar in its three colours, and the gravestone of a dead member (0x417c10, 0x486930).
        small = dict(hitsfull="hp", hitshalf="hp_half", hitsqtr="hp_quarter", manafull="sp", buttgem="gem",
                     buttyel="gem_yel", buttred="gem_red", dead="dead", compass="compass", mapback="mapback")
        small.update({f"mapdir{k}": f"mapdir{k}" for k in range(1, 9)})
        small.update({Path(f).stem: Path(f).stem for p in self.party() for f in p["faces"].values()})
        for src, dst in small.items():
            upscale(icons / f"{src}.png", d / f"{dst}.png", self.factor, False)
        # The gold frame round the selected member's face, six pictures in turn (0x4353f0).
        for k in range(1, 7):
            upscale(self.ex / "sprites" / f"aframe{k}.png", d / f"aframe{k}.png", self.factor, False)
        for name in UI_FONTS + (INFO_FONT,):
            self.font(name, d)
        for name in INFO_PICS:
            upscale(icons / f"{name}.png", d / "info" / f"{name}.png", self.factor, name == "parchment")
        for name in MENU_PICS:
            upscale(icons / f"{name}.png", d / "menu" / f"{name}.png", self.factor, False)
        lines = {int(r[0]): r[1].strip() for r in rows(self.ex / "tables" / "global.csv") if len(r) > 1}
        (d / "menu" / "texts.json").write_text(json.dumps({k: lines.get(n, "") for k, n in MENU_TEXTS.items()}))
        (d / "info" / "texts.json").write_text(json.dumps(
            dict({k: lines.get(n, "") for k, n in INFO_TEXTS.items()}, conditions=[lines.get(n, "") for n in INFO_CONDITIONS],
                 states=[lines.get(n, "") for n in INFO_STATES])))
        return len(small) + 7 + len(ARCHES) + len(MENU_PICS) + len(INFO_PICS) + self.book(d, lines) + self.rest(d, lines) \
            + self.calendar(d, lines) + self.spellbook(d, lines)

    def spellbook(self, d, lines):
        """The Spellbook in ui/spellbook: its pictures, the font of the names, and in
        spellbook.json its words; for each school the first part of its pictures' names,
        its own name and the places of its emblem and its eleven spells, each [name x, name y,
        picture x, picture y], as MM6.exe has them; and `about` each spell by number what
        spells.txt says of it, [description, Normal, Expert, Master], and the spell points it
        names at each.  The book is the Town Portal's (ui/book)."""
        icons = self.ex / "images" / "icons"
        at = exe_reader(self.games_dir / "MM6.exe")
        tables = [struct.unpack("<108i", at(a, 432)) for a in SPELLBOOK_PLACES]
        names = self.skill_names()
        schools, pics = [], list(SPELLBOOK_PICS)
        for k, skill in enumerate(MAGIC_SKILLS):
            pic = at(struct.unpack("<I", at(SPELLBOOK_SCHOOLS + 4 * k, 4))[0], 8).split(b"\0")[0].decode().lower()
            each = SCHOOL_SPELLS + 1
            schools.append(dict(name=names[skill], pic=pic, places=[[t[each * k + n] for t in tables] for n in range(each)]))
            pics += [f"{pic}{n:03d}" for n in range(each)] + [f"tab{k + 1}a", f"tab{k + 1}b"]
        for name in pics:
            upscale(icons / f"{name}.png", d / "spellbook" / f"{name}.png", self.factor, False)
        self.font(SPELLBOOK_FONT, d)
        listed = {int(r[0]): r for r in rows(self.ex / "tables" / "spells.csv") if len(r) > 11 and r[0].strip().isdigit()}
        about = {str(s): dict(texts=[t.strip() for t in listed[s][8:12]], points=[int(p) for p in listed[s][5:8]]) for s in SPELLS}
        (d / "spellbook" / "spellbook.json").write_text(json.dumps(
            dict(texts={k: lines.get(n, "") for k, n in SPELLBOOK_TEXTS.items()}, schools=schools, about=about), indent=1))
        return len(pics)

    def calendar(self, d, lines):
        """The Calendar in ui/calendar: its pictures, the font of its lines, and in
        calendar.json its words, the phase of the moon each day of the month has, the word
        each hour of the day has, and the picture of each phase, as MM6.exe has them.  The
        book it is a page of is the Town Portal's (ui/book)."""
        icons = self.ex / "images" / "icons"
        for name in CALENDAR_PICS:
            upscale(icons / f"{name}.png", d / "calendar" / f"{name}.png", self.factor, False)
        self.font(CALENDAR_FONT, d)
        at = exe_reader(self.games_dir / "MM6.exe")
        parts = [lines.get(n, "") for n in CALENDAR_PARTS]
        (d / "calendar" / "calendar.json").write_text(json.dumps(dict(
            texts={k: lines.get(n, "") for k, n in CALENDAR_TEXTS.items()},
            phases=[lines.get(n, "") for n in CALENDAR_PHASES], moons=list(CALENDAR_MOONS),
            moon_days=list(at(CALENDAR_MOON_DAYS, 28)), hours=[parts[k] for k in at(CALENDAR_HOURS, 24)]), indent=1))
        return len(CALENDAR_PICS)

    def rest(self, d, lines):
        """The Rest screen in ui/rest: its pictures, the landscapes of the times of day in
        rest/terra at their own size, the hourglass in rest/hglas, and in rest.json its words."""
        icons = self.ex / "images" / "icons"
        for name in REST_PICS:
            upscale(icons / f"{name}.png", d / "rest" / f"{name}.png", self.factor, False)
        (d / "rest" / "terra").mkdir(parents=True, exist_ok=True)
        for k in range(REST_LANDSCAPES):
            shutil.copyfile(icons / f"terra{k:03d}.png", d / "rest" / "terra" / f"terra{k:03d}.png")
        for k in range(REST_HOURGLASS):
            upscale(icons / f"hglas{k:03d}.png", d / "rest" / "hglas" / f"hglas{k:03d}.png", self.factor, False)
        (d / "rest" / "rest.json").write_text(json.dumps(
            dict(texts={k: lines.get(n, "") for k, n in REST_TEXTS.items()}), indent=1))
        return len(REST_PICS) + REST_LANDSCAPES + REST_HOURGLASS

    def book(self, d, lines):
        """The Town Portal book in ui/book: its pictures, the font of its title, and in
        portal.json its texts and its six towns, each with the box it is clicked in, its name
        and where it leads (map, place and facing), as MM6.exe has them."""
        icons = self.ex / "images" / "icons"
        for name in BOOK_PICS:
            upscale(icons / f"{name}.png", d / "book" / f"{name}.png", self.factor, False)
        self.font(BOOK_FONT, d)
        at = exe_reader(self.games_dir / "MM6.exe")
        boxes = [struct.unpack("<6h", at(a, 12)) for a in PORTAL_BOXES]
        by_number = {int(row[0]): stem for stem, row in self.stats.items() if row[0].strip().isdigit()}
        towns = []
        for n, (row, line) in enumerate(zip(PORTAL_ROWS, PORTAL_NAMES)):
            x, y, z, yaw, pitch, stats = struct.unpack("<iiihhi", at(PORTAL_PLACES + 20 * row, 20))
            towns.append(dict(name=lines.get(line, ""), box=[b[n] for b in boxes], map=by_number.get(stats & 0xFFFF, ""),
                              x=x, y=y, z=z, yaw=yaw, pitch=pitch))
        (d / "book" / "portal.json").write_text(json.dumps(
            dict(texts={k: lines.get(n, "") for k, n in PORTAL_TEXTS.items()}, towns=towns), indent=1))
        return len(BOOK_PICS)

    def plates(self, frame, icons, d):
        """The blank plates beside the portraits on a wide screen: `plate_l` and `plate_r`,
        each with its left rim and cut to the width needed from the left, `plate_end`, the
        right rim, laid over where the cut falls, and `pillar`, to stand between two plates.  The rims, the sill above and the
        notched lower corners are the portrait plate's own; the stone between them is the
        marble of the Load Game list with its ruled lines taken out, brought to the tone
        of the frame's marble and laid end to end, every other piece mirrored."""
        x0, y0, x1, y1 = PLATE
        h, rl, rr = y1 - y0, PLATE_RIM[0], PLATE_RIM[1]
        cl, cr, ch = PLATE_CORNER
        own = frame[y0:y1, x0:x1, :3].astype(float)        # the portrait plate
        src = np.array(Image.open(icons / "loadsave.png").convert("RGB")).astype(float)
        for r in LIST_LINES:                                # a line is three rows: blend across them
            for k in range(3):
                src[r + k] = src[r - 1] + (src[r + 3] - src[r - 1]) * (k + 1) / 4
        mx0, my0, mx1, my1 = LIST_MARBLE
        stone = src[my0:my1, mx0:mx1]
        # The frame's own plain marble, to match the tone: the strips between the portraits.
        plain = np.concatenate([own[30:108, x - x0:x - x0 + 8].reshape(-1, 3) for x in (114, 227, 340)])
        gain = np.clip(plain.std(0) / stone.reshape(-1, 3).std(0), 0.5, 1.2)
        stone = (stone - stone.reshape(-1, 3).mean(0)) * gain + plain.mean(0)
        # How much of a lower corner is the plate's own: all of it at the notch, none along
        # its top and its inner side, where the blank plate's stone takes over.
        fade_l = np.clip(np.minimum.outer(np.arange(ch), np.arange(cl)[::-1]) / 4.0, 0, 1)[..., None]
        fade_r = np.clip(np.minimum.outer(np.arange(ch), np.arange(cr)) / 4.0, 0, 1)[..., None]

        def along(rows, width):                             # rows of the portrait plate, as wide as asked
            piece = own[rows, 30:430]
            return np.concatenate([piece, piece[:, ::-1]] * (width // 800 + 1), axis=1)[:, :width]

        def rim(cols):                                      # a rim is the plate's own; beside the status bar,
            col = own[:, cols].copy()                       # where the plate differs, the rows below are mirrored up
            col[PLATE_TOP:24] = col[24:48 - PLATE_TOP][::-1]
            col[:PLATE_TOP] = own[:PLATE_TOP, cols]
            return col

        def plate(flip):
            piece = stone[::-1, ::-1] if flip else stone
            run = np.concatenate([piece, piece[:, ::-1]] * (PLATE_MAX // (2 * piece.shape[1]) + 1), axis=1)
            p = run[:h, :PLATE_MAX].copy()
            p[:PLATE_TOP] = along(slice(0, PLATE_TOP), PLATE_MAX)
            p[h - PLATE_BOTTOM:] = along(slice(h - PLATE_BOTTOM, h), PLATE_MAX)
            p[:, :rl] = rim(slice(0, rl))
            p[h - ch:, :cl] += (own[h - ch:, :cl] - p[h - ch:, :cl]) * fade_l
            return p

        for name, flip in (("plate_l", False), ("plate_r", True)):
            upscale(np.dstack([plate(flip), np.full((h, PLATE_MAX), 255.0)]).clip(0, 255).astype(np.uint8),
                    d / f"{name}.png", self.factor, False)
        w = x1 - x0
        end = np.zeros((h, cr, 4))                          # see-through but for the rim and the corner
        end[h - ch:, :, :3] = own[h - ch:, w - cr:]
        end[h - ch:, :, 3:] = 255 * fade_r
        end[:, cr - rr:, :3] = rim(slice(w - rr, w))
        end[:, cr - rr:, 3] = 255
        end[:, :, :3] = np.where(end[:, :, 3:] > 0, end[:, :, :3], own[:, w - cr:])       # colour under the soft edge
        upscale(end.clip(0, 255).astype(np.uint8), d / "plate_end.png", self.factor, False)
        # A pillar to stand between two plates: the one right of the portrait plate, under the sill.
        pillar = frame[y0:y1, PLATE_PILLAR[0]:PLATE_PILLAR[1]].copy()
        pillar[:PLATE_TOP, :, :3] = along(slice(0, PLATE_TOP), pillar.shape[1])
        pillar[..., 3] = 255
        upscale(pillar, d / "pillar.png", self.factor, False)

    def font(self, name, d):
        """A font as an enlarged sheet with room around every letter, plus where each letter is,
        by its number in Unicode: the game's are those of Windows' code page 1252, as its texts
        are, which has the curly quotes and the dashes from 128 to 159."""
        src = json.loads((self.ex / "fonts" / f"{name}.json").read_text())
        atlas = np.array(Image.open(self.ex / "fonts" / f"{name}.png").convert("RGBA"))
        h, glyphs = src["height"], src["glyphs"]
        cw, ch = max(g["width"] for g in glyphs) + 2 * GLYPH_GAP, h + 2 * GLYPH_GAP
        sheet = np.zeros((ch * ((len(glyphs) + 15) // 16), cw * 16, 4), np.uint8)
        where = {}
        for i, g in enumerate(glyphs):
            x, y = (i % 16) * cw + GLYPH_GAP, (i // 16) * ch + GLYPH_GAP
            sheet[y:y + h, x:x + g["width"]] = atlas[g["y"]:g["y"] + h, g["x"]:g["x"] + g["width"]]
            code = bytes([g["code"]]).decode("cp1252", "ignore")
            where[ord(code) if code else g["code"]] = [x, y, g["width"], g["left"], g["right"]]
        upscale(sheet, d / f"{name}.png", self.factor, False)
        (d / f"{name}.json").write_text(json.dumps(dict(height=h, glyphs=where), separators=(",", ":")))

    def textures(self):
        src = self.ex / "images" / "bitmaps"
        terrain = (self.terrain_tex - self.wrap_tex) - {"wtrtyl"}
        pads = neighbour_pads({n: np.array(Image.open(src / f"{n}.png").convert("RGBA")) for n in terrain})
        for n in sorted(self.terrain_tex | self.wrap_tex):
            if n in self.tex:
                upscale(src / f"{n}.png", self.out / "textures" / f"{n}.png", self.factor, True, pads.get(n))
        return len(self.terrain_tex | self.wrap_tex)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--game", type=Path, default=Path("game"))
    ap.add_argument("--extracted", type=Path, default=Path("extracted"))
    ap.add_argument("--project", type=Path, default=Path("godot/mm6_redux"))
    ap.add_argument("--maps", nargs="+", default=["all"],
                    help="the maps to build, the viewer starting in the first; all (the default): every map "
                         "of MapStats, in its order, starting in New Sorpigal")
    ap.add_argument("--factor", type=int, default=4, help="texture and sprite enlargement")
    ap.add_argument("--music-only", action="store_true",
                    help="only refresh assets/music, for the maps that are already built")
    ap.add_argument("--sounds-only", action="store_true",
                    help="only refresh assets/sounds, for the maps that are already built")
    ap.add_argument("--houses-only", action="store_true",
                    help="only refresh what the screen inside buildings is drawn from, in a build that is already there")
    ap.add_argument("--ui-only", action="store_true",
                    help="only refresh assets/ui and assets/sky (screen frame, menus, fonts, skies) of a build that is already there")
    ap.add_argument("--world-only", action="store_true",
                    help="only refresh world.json (buildings, people, dialogue, party, creature table) of a build that is already there")
    a = ap.parse_args()
    out = a.project / "assets"
    if a.ui_only:
        b = Build(a.game, a.extracted, out, a.factor)
        print(f"{b.ui()} interface pictures, {b.skies()} skies")
        return
    if a.world_only:
        b = Build(a.game, a.extracted, out, a.factor)
        world = json.loads((out / "world.json").read_text())
        world.update(b.world(list(world["maps"])))
        (out / "world.json").write_text(json.dumps(world, separators=(",", ":")))
        print(f"world.json: {len(world['creatures'])} kinds of creature")
        return
    if a.music_only:
        music(a.game, a.extracted, out, list(json.loads((out / "world.json").read_text())["maps"]))
        return
    if a.sounds_only:
        sounds(a.extracted, out)
        return
    if a.houses_only:
        b = Build(a.game, a.extracted, out, a.factor)
        world = json.loads((out / "world.json").read_text())
        world.update(b.world(list(world["maps"])))
        (out / "world.json").write_text(json.dumps(world, separators=(",", ":")))
        b.buildings(world, out / "rooms")
        sounds(a.extracted, out)
        return
    # Everything is built beside the assets that are there and swapped in at the end, so a
    # viewer or a test that is running never finds them half made.
    final, out, old = out, a.project / ".assets.building", a.project / ".assets.old"
    for leftover in (out, old):
        if leftover.exists():
            shutil.rmtree(leftover)
    (out / "textures").mkdir(parents=True)
    (out / "sprites").mkdir()
    b = Build(a.game, a.extracted, out, a.factor)
    stems = [s.lower() for s in a.maps]
    start = stems[0]
    if stems == ["all"]:
        stems, start = list(b.stats), "oute3"
    titles = {s: b.map(s) for s in stems}
    n = b.textures()
    b.ui()
    b.skies()
    world = dict(start=start, maps=titles, **b.world(stems))
    (out / "world.json").write_text(json.dumps(world, separators=(",", ":")))
    print(f"{n} textures, {sum(v is not None for v in b.sprites.values())} sprites")
    b.buildings(world, final / "rooms")
    music(a.game, a.extracted, out, stems)
    sounds(a.extracted, out)
    kept = keep_imports(final, out)
    if final.exists():
        final.rename(old)
    out.rename(final)
    shutil.rmtree(old, ignore_errors=True)
    print(f"assets swapped in; {kept} files keep their Godot import settings (only changed files are imported again)")


def keep_imports(old, new):
    """Carry Godot's .import files over to a fresh build.  They hold each file's id and
    import settings; with them Godot imports again only what has actually changed."""
    kept = 0
    if old.exists():
        for imp in old.rglob("*.import"):
            target = new / imp.relative_to(old)
            if target.with_suffix("").exists() and not target.exists():
                shutil.copyfile(imp, target)
                kept += 1
    return kept


if __name__ == "__main__":
    main()
