# Might and Magic VI: Redux
#
#   make init    Python venv, the game unpacked into game/, decoded into extracted/
#   make build   the Godot project's assets from extracted/, then Godot's import
#   make hd      the high resolution terrain and the relief maps (shown from the start; keys G and B)
#   make run     start the viewer
#   make quests  play the first quests from New Game and check they can be solved (headless)
#   make faq     the interactive FAQ in docs/faq: every map, its people, secrets and traps
#   make all     init + build + hd
#   make worktree  in a git worktree: reuse the main checkout's game files
#   make queue   who runs and who waits in the queue (below)
#
# build, import, hd, selftest and quests wait in a queue shared by every session
# (tools/queue.py): for a free place, for memory, and for room on the disk. Several
# agents work here at once, and together their runs filled the machine.
#
# The game is not in the repository: bring your own copy. Either put the GOG
# offline installer in assets/ (setup_mm6_*.exe, unpacked with innoextract) or
# copy an installed game folder to game/ (or point GAME= at one).
#
# Every step is skipped when its output is already there; `make -B <target>`
# or deleting the output redoes it.

PYTHON    ?= python3
GODOT     ?= $(HOME)/Applications/Godot_4.7.2.app/Contents/MacOS/Godot
GAME      ?= game
INSTALLER ?= $(firstword $(wildcard assets/setup_mm6*.exe))
MAPS      ?= oute3 d01 d02 d18 oute2 d07 outd3 outd1 outc2 outb2 outc1 d03 d05 d06 d11 t1 outd2 d04 t2 t3 t4 outa1 outa2 outa3 outb1 outb3 outc3 oute1
HD_MAPS   ?= oute3 oute2 outd2 outd3

VENV    := .venv
PY      := $(VENV)/bin/python
PROJECT := godot/mm6_redux
QUEUE   := $(PYTHON) tools/queue.py
# the self-test's screenshots, one folder per checkout
SHOTS   ?= /tmp/mm6_selftest-$(notdir $(CURDIR))
# videos are also converted to MP4 when ffmpeg is there
MP4     := $(if $(shell command -v ffmpeg),--mp4)

.PHONY: all init venv game extracted build import hd run selftest quests faq check-lfs worktree queue

all: init build hd

init: venv game extracted check-lfs

# --- Python ----------------------------------------------------------------

venv: $(VENV)/.installed
$(VENV)/.installed: tools/requirements.txt
	test -x $(PY) || $(PYTHON) -m venv $(VENV)
	$(PY) -m pip install --quiet --upgrade pip
	$(PY) -m pip install --quiet -r tools/requirements.txt
	touch $@

# --- The game files --------------------------------------------------------

game: $(GAME)/data/BITMAPS.LOD
$(GAME)/data/BITMAPS.LOD:
ifeq ($(GAME),game)
	@if [ -z "$(INSTALLER)" ]; then \
	  echo "No game found. Put the GOG installer (setup_mm6_*.exe) in assets/,"; \
	  echo "copy an installed Might and Magic VI folder to game/, or run make GAME=<folder>."; \
	  exit 1; fi
	@command -v innoextract >/dev/null || { echo "innoextract is needed: brew install innoextract"; exit 1; }
	rm -rf game.tmp
	innoextract --silent --include app --output-dir game.tmp "$(INSTALLER)"
	rm -rf game && mv game.tmp/app game && rm -rf game.tmp
else
	@echo "$(GAME)/data/BITMAPS.LOD not found"; exit 1
endif

extracted: extracted/.complete
extracted/.complete: $(GAME)/data/BITMAPS.LOD | $(VENV)/.installed
	$(PY) tools/extract.py --game $(GAME) --out extracted $(MP4)
	touch $@

# Creature models and upscaled textures come from Git LFS; a clone without
# git-lfs gets small pointer files in their place.
check-lfs:
	@if [ -e .git ] && git lfs ls-files 2>/dev/null | grep -q ' - '; then \
	  echo "Git LFS files are not downloaded: run 'git lfs install && git lfs pull'"; exit 1; fi

# --- Godot -----------------------------------------------------------------

# The assets are made again whenever the script that makes them has changed (a pull or
# a rebase that brings a new tools/build_godot.py or tools/mm6), not only when they are
# missing. A build cloned from another checkout keeps that checkout's file times: if it
# was built from the same script, `touch $(PROJECT)/assets/.complete` keeps it.
BUILD_TOOLS := tools/build_godot.py $(wildcard tools/mm6/*.py)

build: $(PROJECT)/assets/.complete import
$(PROJECT)/assets/.complete: extracted/.complete $(BUILD_TOOLS)
	$(QUEUE) --limit 90 --free-disk 6 -- $(PY) tools/build_godot.py --game $(GAME) --maps $(MAPS)
	touch $@

import:
	$(QUEUE) --limit 60 -- "$(GODOT)" --headless --path $(PROJECT) --import

hd: $(PROJECT)/assets/.complete
	$(QUEUE) --limit 120 -- sh -c 'for m in $(HD_MAPS); do $(PY) tools/hd_terrain.py --game $(GAME) --map $$m || exit 1; done; \
	  $(PY) tools/bump_maps.py && $(PY) tools/model_bump.py --all'
	$(MAKE) import

run:
	"$(GODOT)" --path $(PROJECT)

# In a git worktree: link the game, extracted/ and the venv from the main
# checkout instead of unpacking and decoding them again. Godot's assets and
# import cache stay per worktree. When the worktree has none yet and its build
# scripts (BUILD_TOOLS) are the ones the main checkout's build was made with,
# that build and its import cache are cloned (copy-on-write on macOS: seconds,
# and no disk until a file changes), so make build only imports; otherwise make
# build makes them (about half an hour and 11 GB).
MAIN := $(patsubst %/.git,%,$(abspath $(shell git rev-parse --git-common-dir 2>/dev/null)))
worktree:
	@test "$(MAIN)" != "$(CURDIR)" || { echo "this is the main checkout, not a worktree"; exit 1; }
	@for d in game extracted .venv; do \
	  test -e $(MAIN)/$$d || { echo "$(MAIN)/$$d is missing: run make init there"; exit 1; }; \
	  test -e $$d || ln -s $(MAIN)/$$d $$d; done
	@echo "linked game, extracted and .venv from $(MAIN)"
	@if [ -e $(PROJECT)/assets ]; then :; \
	elif [ "$$(uname)" = Darwin ] && [ -e $(MAIN)/$(PROJECT)/assets/.complete ] \
	  && ( for f in $(BUILD_TOOLS); do cmp -s $$f $(MAIN)/$$f \
	       && [ $(MAIN)/$(PROJECT)/assets/.complete -nt $(MAIN)/$$f ] || exit 1; done ); then \
	  if cp -c -R $(MAIN)/$(PROJECT)/assets $(PROJECT)/assets \
	    && { [ -e $(PROJECT)/.godot ] || [ ! -e $(MAIN)/$(PROJECT)/.godot ] \
	         || cp -c -R $(MAIN)/$(PROJECT)/.godot $(PROJECT)/.godot; } \
	    && touch $(PROJECT)/assets/.complete; then \
	    echo "cloned the main checkout's build and import cache: make build only imports"; \
	  else rm -rf $(PROJECT)/assets; echo "cloning the main checkout's build failed: make build makes it"; fi; \
	else echo "the main checkout has no build from these build scripts: make build makes it"; fi

# the window must stay visible: one windowed run at a time
selftest:
	$(QUEUE) --window --limit 30 -- "$(GODOT)" --path $(PROJECT) --resolution 1280x720 --always-on-top -- --shots $(SHOTS)

# The FAQ reads extracted/ and the game's maps; it is a page to open, docs/faq/index.html
faq: extracted/.complete
	$(PY) tools/build_faq.py --game $(GAME)
	@echo "open docs/faq/index.html"

# QUESTS="83 126 seed=<n>" plays only those; WHERE="d06 house:49" the quests that go
# through those maps or buildings; JOBS the Godot processes that share them out. The
# run takes one place in the queue, and waits for 40% of memory: each process holds
# about 1.6 GB.
JOBS ?= 4
quests:
	$(QUEUE) --limit 30 --free-mem 40 -- $(PY) tools/quests.py --godot "$(GODOT)" --jobs $(JOBS) --quests "$(QUESTS)" --where "$(WHERE)"

queue:
	@$(QUEUE) --status
