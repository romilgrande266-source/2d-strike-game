extends SceneTree
## Loads every script and drives the new menu screens (headless, no input):
##   godot --headless --path . -s res://tests/ui_test.gd
## Any parse error prints "SCRIPT ERROR" / "Parse Error"; this test also counts its own failures.

var fails := 0
var checks := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("    FAIL: " + what)

func _initialize() -> void:
	_main()

func _main() -> void:
	# 1) every script in the game must load (catches parse errors in code the smoke test never runs)
	var dir := DirAccess.open("res://scripts")
	var loaded := 0
	for f in dir.get_files():
		if f.ends_with(".gd"):
			var s = load("res://scripts/" + f)
			check(s != null, "script loads: " + f)
			loaded += 1
	print("--- %d scripts loaded" % loaded)

	# 2) the menu builds, and the bot setup and ranked lobby behave
	var G = root.get_node("Global")
	var menu_scene: PackedScene = load("res://scenes/menu.tscn")
	var m = menu_scene.instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	print("--- menu")
	G.bot_count = 4
	m._set_bot_count(12)
	check(G.bot_count == G.MAX_BOTS, "bot count clamps to the maximum")
	m._set_bot_count(0)
	check(G.bot_count == 1, "bot count clamps to one")
	m._set_bot_count(9)
	check(m._bot_count_label.text.begins_with("9 bots"), "bot setup label shows 9 bots")

	G.mode = "bomb"
	G.player_team = "CT"
	m._open_rank_lobby()
	check(m._lobby_rows.size() == 10, "ranked lobby has 10 slots")
	var humans := 0
	var ct := 0
	for r in m._lobby_roster:
		if int(r.peer) != 0:
			humans += 1
		if str(r.team) == "CT":
			ct += 1
	check(humans == 1, "ranked lobby has one human")
	check(ct == 5, "ranked lobby has exactly 5 Counter-Terrorists")
	check(m._lobby_start_btn.disabled, "START MATCH is locked until READY")
	m._toggle_ready()
	check(not m._lobby_start_btn.disabled, "START MATCH unlocks after READY")
	m._toggle_ready()
	check(m._lobby_start_btn.disabled, "START MATCH locks again when READY is cancelled")

	m._begin_search()
	check(m._search_status.text == "SEARCHING FOR MATCH", "search shows SEARCHING FOR MATCH")
	m._cancel_search()
	check(not G.rank_match, "cancelling the search clears the ranked flag")

	# 3) Deathmatch and Arms settings reach the offline config without touching LAN
	G.mode = "ffa"
	var net = root.get_node("Net")
	var cfg: Dictionary = net.offline_config()
	check(str(cfg.mode) == "ffa", "offline deathmatch config keeps the mode")
	check(cfg.roster.size() == G.bot_count + 1, "deathmatch roster size is bots + you")
	check(int(cfg.kill_limit) == G.ffa_score_limit, "deathmatch uses the score limit")
	G.mode = "arms"
	cfg = net.offline_config()
	check(str(cfg.mode) == "arms", "offline arms config keeps the mode")
	G.mode = "bomb"

	# 4) the LAN lobby offers only the two team modes
	var lobby_scene: PackedScene = load("res://scenes/lobby.tscn")
	var lb = lobby_scene.instantiate()
	root.add_child(lb)
	await process_frame
	check(lb._options("mode") == ["bomb", "tdm"], "LAN lobby offers only Bomb and TDM")
	lb.queue_free()

	m.queue_free()
	print("UI_TEST_DONE checks=%d failures=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)
