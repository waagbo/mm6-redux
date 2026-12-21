#!/bin/zsh
# metrics.sh <models dir> <tag>: collisions (the skill's clip_hits), ground (keep_ground --measure), tears and stretch
S=${S:?set S to a scratch folder}; P=tools/prototype_goblin_rig
d=$1; tag=$2
cd /Users/waagbo/code/mm6-redux
( for c in walking running attack flinch fidget death; do echo "== $c"; /Applications/Blender.app/Contents/MacOS/Blender -b -P $P/tear_check.py -- $d/goblin_$c.glb 40 $S/tear_${tag}_$c.json 2>&1 | grep -vE "^(Blender|Read|Import|Info|$)|glTF|Fra:" | tail -12; done ) > $S/tear_$tag.txt 2>&1 &
.venv/bin/python .claude/skills/sprite-to-3d/scripts/clip_hits.py goblin --models $d > $S/hits_$tag.txt 2>&1
wait
.venv/bin/python tools/keep_ground.py goblin --models $d --measure > $S/ground_$tag.txt 2>&1
echo "metrics $tag done"
