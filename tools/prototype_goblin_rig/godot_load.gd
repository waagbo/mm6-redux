# PROTOTYPE. godot --headless -s godot_load.gd -- <dir>: load each goblin_*.glb at run time and list its clips and bones
extends SceneTree
func _init():
	var dir: String = OS.get_cmdline_user_args()[0]
	for clip in ["rigged", "walking", "running", "attack", "flinch", "fidget", "death"]:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file("%s/goblin_%s.glb" % [dir, clip], state)
		if err != OK:
			print("GODOT %s: error %d" % [clip, err])
			continue
		var scene := doc.generate_scene(state)
		var skel := scene.find_children("*", "Skeleton3D", true, false)
		var players := scene.find_children("*", "AnimationPlayer", true, false)
		var anims := []
		for p in players:
			for a in (p as AnimationPlayer).get_animation_list():
				anims.append("%s %.3f s" % [a, (p as AnimationPlayer).get_animation(a).length])
		print("GODOT %s: %d bones, clips %s" % [clip, (skel[0] as Skeleton3D).get_bone_count() if skel else 0, anims])
		scene.free()
	quit()
