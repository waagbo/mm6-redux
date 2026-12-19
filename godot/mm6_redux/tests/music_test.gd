extends SceneTree
## Goes through the built maps and checks that each plays the track that
## assets/music/tracks.json gives it, that a track shared by two maps carries on
## between them, and that the music can be switched off and on.  Makes no sound
## when run with --headless.

var main: Node
var player: AudioStreamPlayer
var bad := 0


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()


func _check(what: String, ok: bool) -> void:
	print("ok    " if ok else "FAIL  ", what)
	bad += 0 if ok else 1


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run() -> void:
	await process_frame
	player = main.get_node("Music")
	var maps: Array = main.world.maps.keys()
	_check("tracks.json names a track for a built map (%d of %d)" % [main.music.size(), maps.size()], not main.music.is_empty())

	var sharing := {}       # track -> the maps that play it
	for map in maps:
		var want := int(main.music.get(map, 0))
		if main.level.map != map:
			main.enter(map, {})
		await _wait(0.3)
		_check("%s plays track %d" % [main.world.maps[map], want],
			main.music_track == want and player.playing == (want > 0)
			and (want == 0 or (player.stream as AudioStreamMP3).loop))
		if want > 0:
			sharing[want] = sharing.get(want, []) + [map]

	for track in sharing:
		var pair: Array = sharing[track]
		if pair.size() < 2:
			continue
		main.enter(pair[0], {})
		await _wait(0.6)
		var before := player.get_playback_position()
		main.enter(pair[1], {})
		await _wait(0.3)
		_check("track %d carries on from %s to %s (%.1f s, then %.1f s)" % [track, main.world.maps[pair[0]],
			main.world.maps[pair[1]], before, player.get_playback_position()],
			before > 0.0 and player.get_playback_position() > before)
		break

	main.set_music(false)
	await _wait(0.2)
	_check("switched off, nothing plays", not player.playing)
	var other := ""
	for map in maps:
		if int(main.music.get(map, 0)) not in [0, main.music_track]:
			other = map
	if other != "":
		main.enter(other, {})
		await _wait(0.2)
		_check("still nothing after entering %s" % main.world.maps[other],
			not player.playing and main.music_track == int(main.music[other]))
	main.set_music(true)
	await _wait(0.3)
	_check("switched on, track %d plays" % main.music_track, player.playing and player.get_playback_position() > 0.0)

	main.set_music(false)       # so the audio server has let go of the track before the engine stops
	await _wait(0.2)
	print("MUSIC %d wrong" % bad)
	quit(1 if bad > 0 else 0)
