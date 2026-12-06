extends SceneTree
const MapData = preload("res://scripts/map_data.gd")
const GameMap = preload("res://scripts/game_map.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var G = root.get_node("Global")
	# 1) LOS symmetry
	var m = GameMap.new()
	m.build(MapData.get_map(0))
	var asym := 0
	for i in range(4000):
		var a: Vector2 = m.walkable.pick_random() + Vector2(randf_range(-20, 20), randf_range(-20, 20))
		var b: Vector2 = m.walkable.pick_random() + Vector2(randf_range(-20, 20), randf_range(-20, 20))
		if m.has_los(a, b) != m.has_los(b, a):
			asym += 1
	print("LOS asymmetric pairs: ", asym, " / 4000")
	# 2) Duels
	G.mode = "tdm"; G.map_index = 0; G.team_size = 1; G.autoplay = true; G.difficulty = 3
	var wins := {"CT": 0, "T": 0, "none": 0}
	var packed: PackedScene = load("res://scenes/game.tscn")
	for trial in range(40):
		G.player_team = "CT" if trial % 2 == 0 else "T"
		var game = packed.instantiate()
		game.test_mode = true
		root.add_child(game)
		game.set_process(false)
		await process_frame
		var ct = null
		var t = null
		for a in game.actors:
			if a.team == "CT": ct = a
			else: t = a
		# courtyard line: left spot / right spot, open ground (tile 11..19, y 17..20 region is open)
		var left := Vector2(13.5 * 48, 8.5 * 48)
		var right := Vector2(13.5 * 48 + 420.0, 8.5 * 48)
		var ct_left: bool = (trial / 2) % 2 == 0
		for k in range(2):
			var a = ct if k == 0 else t
			var p = left if ((k == 0) == ct_left) else right
			a.position = p
			a.invuln = 0.0
			a.aim = 0.0 if p == left else PI
			a.brain.reset_round()
			a.brain.look_dir = a.aim
		# fully overwrite game logic that would respawn: step 8s
		for i in range(8 * 60):
			game.step(1.0 / 60.0)
			if not ct.alive or not t.alive:
				break
		if ct.alive and not t.alive: wins["CT"] += 1
		elif t.alive and not ct.alive: wins["T"] += 1
		else: wins["none"] += 1
		root.remove_child(game)
		game.free()
	print("DUEL RESULTS (equal conditions): ", wins)
	quit()
