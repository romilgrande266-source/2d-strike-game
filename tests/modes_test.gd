extends SceneTree
## Rule checks for the offline modes (headless, no rendering):
##   godot --headless --path . -s res://tests/modes_test.gd
##
## Covers the AI bot setup (1-9 bots, 10 soldiers at most), team balance, unique bot names,
## the Deathmatch countdown / kills / respawn / kill limit, and the Arms Race ladder with
## its knife win, plus the personality modifiers. Prints MODES_TEST_DONE and sets the exit code.

const Catalog = preload("res://scripts/catalog.gd")
const WeaponDB = preload("res://scripts/weapon_db.gd")
const MapDataScript = preload("res://scripts/map_data.gd")

var G
var P
var game = null
var fails := 0
var checks := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("    FAIL: " + what)

func _initialize() -> void:
	_main()

## Runs the checks. Boots need a frame, so this is a coroutine that _initialize starts.
func _main() -> void:
	G = root.get_node("Global")
	P = root.get_node("Profile")
	_test_sizes()
	_test_rosters()
	await _test_deathmatch()
	await _test_ffa_spawns()
	await _test_arms()
	await _test_personalities()
	if game != null:
		root.remove_child(game)
		game.free()
	print("MODES_TEST_DONE checks=%d failures=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)

## Builds a fresh offline match in the given mode, not autoplayed, with the player on `team`.
func _boot(mode: String, bots: int, team: String, map_i := 1) -> Node:
	if game != null:
		root.remove_child(game)
		game.free()
		game = null
	G.mode = mode
	G.map_index = map_i
	G.difficulty = 2
	G.player_team = team
	G.bot_count = bots
	G.auto_balance = true
	G.autoplay = false
	G.ffa_minutes = 5
	G.ffa_score_limit = 30
	G.rank_match = false
	G.practice = false
	var packed: PackedScene = load("res://scenes/game.tscn")
	game = packed.instantiate()
	game.test_mode = true
	root.add_child(game)
	game.set_process(false)
	# _ready runs on the next frame, so wait for the match to be built
	await process_frame
	await process_frame
	return game

func _run_to_live(g) -> void:
	for i in range(900):
		if g.phase == "live":
			return
		g.step(1.0 / 60.0)

func _test_sizes() -> void:
	print("--- side sizes from the bot setup")
	check(Catalog.MAX_PLAYERS == 10, "a match holds 10 soldiers at most")
	check(G.MAX_BOTS == Catalog.MAX_PLAYERS - 1, "bots max leaves one seat for the player")
	for n in range(1, G.MAX_BOTS + 1):
		for mode in ["bomb", "tdm", "ffa", "arms"]:
			for auto in [true, false]:
				var s: Dictionary = Catalog.offline_sizes(mode, n, "CT", auto)
				var total := int(s.CT) + int(s.T)
				check(total == n + 1, "%s bots=%d auto=%s gives %d soldiers" % [mode, n, str(auto), total])
				if (mode == "bomb" or mode == "tdm") and auto:
					check(absi(int(s.CT) - int(s.T)) <= 1, "balanced sides for %d bots" % n)
				if (mode == "bomb" or mode == "tdm") and not auto:
					check(int(s.CT) == 1 and int(s.T) == n, "unbalanced: you alone against %d bots" % n)
	var zero: Dictionary = Catalog.offline_sizes("bomb", 0, "CT", true)
	check(int(zero.CT) + int(zero.T) >= 2, "zero bots is clamped to one bot")
	var over: Dictionary = Catalog.offline_sizes("bomb", 40, "CT", true)
	check(int(over.CT) + int(over.T) == Catalog.MAX_PLAYERS, "forty bots is clamped to a full 10 soldiers")

func _names_unique(r: Array) -> bool:
	var seen := {}
	for e in r:
		var nm := str(e.name)
		if seen.has(nm):
			return false
		seen[nm] = true
	return true

func _test_rosters() -> void:
	print("--- rosters")
	var seats := [{"peer": 1, "name": "Tester", "team": "CT", "token": "t",
		"look": {"CT": P.look_for("CT"), "T": P.look_for("T")}}]
	for n in range(1, G.MAX_BOTS + 1):
		var r: Array = Catalog.make_roster_sized(Catalog.offline_sizes("bomb", n, "CT", false), seats, 1000 + n)
		check(r.size() == n + 1, "unbalanced roster has %d soldiers for %d bots" % [r.size(), n])
		check(_names_unique(r), "unbalanced roster names are unique for %d bots" % n)
		var humans := 0
		for e in r:
			if int(e.peer) != 0:
				humans += 1
		check(humans == 1, "exactly one human in the roster")
	var ranked: Array = Catalog.make_roster_sized({"CT": 5, "T": 5}, seats, 4242)
	var ct := 0
	var t := 0
	for e in ranked:
		if str(e.team) == "CT":
			ct += 1
		else:
			t += 1
	check(ranked.size() == 10 and ct == 5 and t == 5, "ranked lobby is exactly 5 CT and 5 T")
	check(_names_unique(ranked), "ranked lobby names are unique")
	var ffa: Array = Catalog.make_roster_sized(Catalog.offline_sizes("ffa", 9, "CT", true), seats, 77)
	check(ffa.size() == 10 and _names_unique(ffa), "deathmatch roster is 10 unique soldiers")

func _test_deathmatch() -> void:
	print("--- deathmatch")
	var g = await _boot("ffa", 9, "CT")
	check(g.actors.size() == 10, "deathmatch has 10 soldiers with 9 bots")
	var sides := {}
	for a in g.actors:
		sides[a.side] = true
	check(sides.size() == 10, "every soldier is its own side")
	check(g.phase == "freeze", "deathmatch opens with a countdown")
	_run_to_live(g)
	check(g.phase == "live", "countdown ends in live")
	var killer = g.actors[0]
	var victim = g.actors[1]
	var k0: int = killer.kills
	var d0: int = victim.deaths
	g._kill(victim, killer, "ak47", false)
	check(killer.kills == k0 + 1, "a kill adds one to the killer")
	check(victim.deaths == d0 + 1 and not victim.alive, "the victim dies and gets a death")
	check(victim.respawn_t > 0.0, "the victim is set to respawn")
	for i in range(60 * 6):
		g.step(1.0 / 60.0)
		if victim.alive:
			break
	check(victim.alive, "the victim respawns")
	check(g.phase == "live", "the match stays live through a respawn")
	killer.kills = int(g.kill_limit) - 1
	g._kill(g.actors[2], killer, "ak47", false)
	g.step(1.0 / 60.0)
	check(g.phase == "match_over", "the match ends at the kill limit")
	check(g.ffa_winner == g.actor_index(killer), "the kill-limit leader wins")
	check(g.player_won() == (g.ffa_winner == g.actor_index(g.player)), "player_won agrees with the winner")
	# the result panel and the free-for-all scoreboard both draw and show the MVP
	var ctl := Control.new()
	ctl.size = Vector2(900, 420)
	g.hud.add_child(ctl)
	ctl.draw.connect(func(): g.hud._draw_scoreboard(ctl, Rect2(Vector2.ZERO, ctl.size), false))
	ctl.queue_redraw()
	await process_frame
	g.hud.show_result()
	check(str(g.hud.result_sub.text).contains("MVP"), "result panel names the MVP")
	check(str(g.hud.result_title.text) in ["VICTORY", "DEFEAT", "DRAW"], "result panel has a verdict")
	g.hud.result_root.visible = false
	ctl.queue_free()

## Deathmatch / Arms Race respawns: on every map they land all over the map, not only in the two
## spawn zones, nearly every spawn is a different spot, and almost none is in sight of a living enemy.
func _test_ffa_spawns() -> void:
	print("--- deathmatch spawns on every map")
	for mi in range(MapDataScript.count()):
		var g = await _boot("ffa", 9, "CT", mi)
		_run_to_live(g)
		var soldier = g.actors[1]
		var spots := {}
		var in_zone := 0
		var seen := 0
		for i in range(40):
			var p: Vector2 = g._ffa_spawn(soldier)
			spots[p] = true
			if g.map.spawn_pts["CT"].has(p) or g.map.spawn_pts["T"].has(p):
				in_zone += 1
			if g._enemy_sees(soldier, p, 600.0):
				seen += 1
		check(spots.size() >= 30, "map %d: respawns differ (%d unique of 40)" % [mi, spots.size()])
		check(in_zone <= 20, "map %d: at least half the respawns are outside the spawn zones (%d of 40 inside)" % [mi, in_zone])
		check(seen <= 2, "map %d: respawns are out of sight of living enemies within 600 px (%d of 40 seen)" % [mi, seen])

func _test_arms() -> void:
	print("--- arms race")
	var g = await _boot("arms", 9, "T")
	_run_to_live(g)
	var p = g.player
	var ladder: Array = g.ARMS_LADDER
	check(ladder.size() == 10 and str(ladder[9]) == "knife", "the ladder ends with the knife")
	for k in range(ladder.size()):
		p.kills = k
		g.arms_loadout(p)
		var want := str(ladder[k])
		check(g.arms_weapon(p) == want, "stage %d is %s" % [k, want])
		check(p.grenades.is_empty(), "no grenades in arms race (stage %d)" % k)
		check(p.slots.has(3), "the knife is always carried (stage %d)" % k)
		check(str(p.slots[p.cur_slot].id) == want, "the stage weapon is in hand (stage %d)" % k)
	check(g.ARMS_LADDER.size() == 10, "ladder length")
	p.kills = 3
	g.arms_loadout(p)
	g._kill(g.actors[1], p, "knife", false)
	g.step(1.0 / 60.0)
	check(g.phase == "live", "a knife kill before the last stage does not win")
	p.kills = 9
	g._kill(g.actors[2], p, "ak47", false)
	g.step(1.0 / 60.0)
	check(g.phase == "live", "a gun kill on the last stage does not win")
	g._kill(g.actors[3], p, "knife", false)
	g.step(1.0 / 60.0)
	check(g.phase == "match_over", "a knife kill on the last stage wins the match")
	check(g.ffa_winner == g.actor_index(p), "the knife killer is the winner")
	check(WeaponDB.get_def("knife") != null, "knife definition exists")

func _test_personalities() -> void:
	print("--- personalities")
	var g = await _boot("bomb", 9, "CT")
	var cover := {}
	for id in G.PERSONALITY_IDS:
		G.bot_personality = id
		g.actors[2].brain.reset_round()
		var d: Dictionary = g.actors[2].brain.d
		cover[id] = float(d.cover)
		check(float(d.cover) >= 0.0 and float(d.cover) <= 1.0, "%s cover in range" % id)
		check(float(d.reaction) > 0.0 and float(d.aim_err) >= 0.5, "%s reaction and aim are sane" % id)
	check(cover["aggressive"] < cover["balanced"], "aggressive holds less cover than balanced")
	check(cover["defensive"] >= cover["balanced"], "defensive holds at least as much cover as balanced")
	G.bot_personality = "balanced"
