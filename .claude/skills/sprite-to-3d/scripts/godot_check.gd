## Loads every file of the named models the way the viewer will, and prints bones, clips and sizes.
##
##   Godot --headless --path godot/mm6_redux -s <this file> -- goblin druid
##
## Run it after `Godot --headless --path godot/mm6_redux --import`. A line starting ERROR, or a file
## reported as "does not load", means the viewer cannot use that file.
extends SceneTree

func _init() -> void:
	var listing: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://models/monsters.json"))
	for name in OS.get_cmdline_user_args():
		if not listing.has(name):
			print("GODOT ", name, ": not in monsters.json")
			continue
		var entry: Dictionary = listing[name]
		for key in ["model", "rigged", "walking", "running", "attack", "flinch", "fidget", "death"]:
			if not entry.has(key):
				continue
			var packed := load("res://models/" + String(entry[key])) as PackedScene
			if packed == null:
				print("GODOT ", entry[key], ": does not load")
				continue
			var scene := packed.instantiate()
			var line := "GODOT %s:" % entry[key]
			for m in scene.find_children("*", "MeshInstance3D", true, false):
				line += " size %s" % (m as MeshInstance3D).get_aabb().size
			for s in scene.find_children("*", "Skeleton3D", true, false):
				line += ", %d bones" % (s as Skeleton3D).get_bone_count()
			for p in scene.find_children("*", "AnimationPlayer", true, false):
				for clip in (p as AnimationPlayer).get_animation_list():
					line += ", %s %.3f s" % [clip, (p as AnimationPlayer).get_animation(clip).length]
			print(line)
			scene.free()
		for t in entry["tiers"]:
			for key in ["skin", "riggedSkin"]:
				if t.has(key) and not ResourceLoader.exists("res://models/" + String(t[key])):
					print("GODOT ", t[key], ": does not load")
	print("GODOT done")
	quit()
