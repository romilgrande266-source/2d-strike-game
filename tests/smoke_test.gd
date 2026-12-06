extends SceneTree
## Headless smoke test / AI simulation.
##
## Runs complete bot-vs-bot matches (the player is driven by a bot too) on every map
## and in both game modes, stepping the game faster than real time. Any script error
## is printed by the engine as "SCRIPT ERROR" which makes CI fail (see build.yml).
##
##   godot --headless --path . -s res://tests/smoke_test.gd
##
## Optional: append `-- quick` to run a much shorter version.

const SCENARIOS := [
	{"mode": "bomb", "map": 0, "diff": 3, "size": 5, "team": "CT", "secs": 420.0, "rounds": 99},
	{"mode": "bomb", "map": 1, "diff": 2, "size": 4, "team": "T", "secs": 360.0, "rounds": 99},
	{"mode": "bomb", "map": 2, "diff": 1, "size": 5, "team": "CT", "secs": 360.0, "rounds": 99},
	{"mode": "bomb", "map": 0, "diff": 0, "size": 3, "team": "T", "secs": 900.0, "rounds": 2},
	{"mode": "tdm", "map": 1, "diff": 3, "size": 5, "team": "CT", "secs": 150.0, "rounds": 99},
	{"mode": "tdm", "map": 2, "diff": 0, "size": 3, "team": "T", "secs": 100.0, "rounds": 99},
	{"mode": "ffa", "map": 1, "diff": 2, "size": 5, "team": "CT", "secs": 330.0, "rounds": 99, "minutes": 5, "limit": 30},
	{"mode": "arms", "map": 0, "diff": 1, "size": 5, "team": "T", "secs": 360.0, "rounds": 99, "minutes": 5, "limit": 30},
	{"mode": "bomb", "map": 2, "diff": 1, "size": 5, "team": "CT", "secs": 200.0, "rounds": 99, "low": true},
]

var idx := -1
var game = null
var sim := 0.0
var secs := 0.0
var G
var plants := 0
var explosions := 0
var defuses := 0
var last_bomb := ""
var wall_us := 0
var quick := false
var interacted := false
var total_fail := 0
var reasons := {}
var fb := {"CT": 0, "T": 0}
var fb_dist := 0.0
var fb_time := 0.0
var fb_n := 0
var last_kf_t := -1.0
var round_first := true
var last_phase := ""
var round_secs_sum := 0.0
var round_count := 0

func _initialize() -> void:
	quick = OS.get_cmdline_user_args().has("quick")
	G = root.get_node("Global")
	print("Smoke test starting (quick=%s)" % str(quick))
	_next()

func _next() -> void:
	if game != null:
		_report()
		root.remove_child(game)
		game.free()
		game = null
	idx += 1
	if idx >= SCENARIOS.size():
		print("SMOKE_TEST_DONE failures=%d" % total_fail)
		quit(1 if total_fail > 0 else 0)
		return
	var sc: Dictionary = SCENARIOS[idx]
	G.mode = sc.mode
	G.map_index = sc.map
	G.difficulty = sc.diff
	G.team_size = sc.size
	# team modes: total soldiers = bots + you, so 2 * size - 1 bots makes size v size
	G.bot_count = int(sc.get("bots", 2 * int(sc.size) - 1))
	G.auto_balance = true
	G.ffa_minutes = int(sc.get("minutes", 5))
	G.ffa_score_limit = int(sc.get("limit", 30))
	G.player_team = sc.team
	G.rounds_to_win = sc.rounds
	G.kill_limit = 30
	G.autoplay = true
	# low graphics exercises the baked map and the every-other-frame bot thinking
	G.gfx_quality = 0 if sc.get("low", false) else -1
	secs = float(sc.secs) * (0.15 if quick else 1.0)
	sim = 0.0
	plants = 0
	explosions = 0
	defuses = 0
	last_bomb = ""
	wall_us = 0
	interacted = false
	reasons = {}
	fb = {"CT": 0, "T": 0}
	fb_dist = 0.0
	fb_time = 0.0
	fb_n = 0
	round_first = true
	last_phase = ""
	round_secs_sum = 0.0
	round_count = 0
	var packed: PackedScene = load("res://scenes/game.tscn")
	game = packed.instantiate()
	if not game.has_method("step"):
		print("FAIL: game.gd did not load (script error above)")
		quit(2)
		return
	game.test_mode = true
	root.add_child(game)
	game.set_process(false)
	print("--- scenario %d: %s map=%d diff=%d size=%d team=%s" % [idx, sc.mode, sc.map, sc.diff, sc.size, sc.team])

func _report() -> void:
	var kills := 0
	var deaths := 0
	for a in game.actors:
		kills += a.kills
		deaths += a.deaths
	var ms_per_sec := 0.0
	if sim > 0.0:
		ms_per_sec = float(wall_us) / 1000.0 / sim
	print("    result: phase=%s rounds=%d score=CT %d : %d T  kills=%d plants=%d explosions=%d defuses=%d  cost=%.2f ms/sim-sec" % [
		game.phase, game.round_no, game.score["CT"], game.score["T"], kills, plants, explosions, defuses, ms_per_sec])
	if fb_n > 0:
		print("    first blood: %s  avg dist %.0fpx at %.1fs into round" % [str(fb), fb_dist / fb_n, fb_time / fb_n])
	if round_count > 0:
		print("    round endings: %s  avg round length %.1fs" % [str(reasons), round_secs_sum / round_count])
	if kills == 0:
		print("    FAIL: nobody got a single kill")
		total_fail += 1
	if game.mode == "bomb" and game.round_no < 2 and secs > 100.0:
		print("    FAIL: rounds are not progressing")
		total_fail += 1
	if game.mode == "bomb" and plants == 0 and secs > 300.0:
		print("    WARN: no bomb was planted in the whole scenario")

func _process(_delta: float) -> bool:
	if game == null:
		return false
	var t0 := Time.get_ticks_usec()
	for i in range(120):
		game.step(1.0 / 60.0)
		sim += 1.0 / 60.0
		var b: String = game.bomb_state
		if b != last_bomb:
			if b == "planted":
				plants += 1
			elif b == "exploded":
				explosions += 1
			elif b == "defused":
				defuses += 1
			last_bomb = b
		if game.killfeed.size() > 0:
			var e0: Dictionary = game.killfeed[0]
			if float(e0.t) != last_kf_t:
				last_kf_t = float(e0.t)
				if round_first:
					round_first = false
					fb[e0.kt] += 1
					fb_dist += float(e0.dist)
					fb_time += float(e0.rt)
					fb_n += 1
		if game.phase == "freeze":
			round_first = true
		if game.phase != last_phase:
			if game.phase == "round_end":
				reasons[game.last_reason] = int(reasons.get(game.last_reason, 0)) + 1
				round_secs_sum += game.last_round_secs
				round_count += 1
			last_phase = game.phase
		if game.phase == "match_over":
			break
	wall_us += Time.get_ticks_usec() - t0
	if not interacted and sim > 6.0:
		interacted = true
		_poke_ui()
	if sim >= secs or game.phase == "match_over":
		if game.phase == "match_over":
			print("    match finished, winner=%s" % game.winner)
		_next()
	return false

## Exercise UI code paths that need no real input device.
func _poke_ui() -> void:
	var h = game.hud
	h.open_buy()
	h.toggle_radio()
	game.set_order("follow")
	game.set_order("auto")
	h.set_paused(true)
	h.set_paused(false)
	h._refresh_buy()
	h.show_score = true
	h.queue_redraw()
