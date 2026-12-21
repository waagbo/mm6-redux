#!/bin/zsh
# sheets.sh <tag> <models dir or "installed"> clips...   clip sheets for each clip, two at a time
S=${S:?set S to a scratch folder}; mkdir -p $S/sheets
tag=$1; dir=$2; shift 2
cd /Users/waagbo/code/mm6-redux
run() { local c=$1
  if [[ $dir == installed ]]; then .venv/bin/python .claude/skills/sprite-to-3d/scripts/clip_sheet.py goblin $c --out $S/sheets/${tag}_$c.png
  else .venv/bin/python .claude/skills/sprite-to-3d/scripts/clip_sheet.py goblin $c --glb $dir/goblin_$c.glb --out $S/sheets/${tag}_$c.png; fi
  echo "sheet $tag $c done"; }
i=0
for c in "$@"; do run $c & i=$((i+1)); if (( i % 2 == 0 )); then wait; fi; done; wait
