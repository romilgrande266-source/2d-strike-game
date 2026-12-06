extends SceneTree

var fails := 0

func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		fails += 1

func find_button(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text:
		return n as Button
	for c in n.get_children():
		var r := find_button(c, text)
		if r != null:
			return r
	return null

func boot_game() -> Node:
	var G = root.get_node("Global")
	G.mode = "tdm"
	G.map_index = 1
	G.difficulty = 0
	G.team_size = 2
	G.player_team = "CT"
	G.rounds_to_win = 99
	G.kill_limit = 30
	G.autoplay = false
	var packed: PackedScene = load("res://scenes/game.tscn")
	var game = packed.instantiate()
	game.test_mode = true
	root.add_child(game)
	game.set_process(false)
	for _i in range(5):
		await process_frame
	return game

func scene_is(path: String) -> bool:
	return current_scene != null and current_scene.scene_file_path == path

func _initialize() -> void:
	var mode: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "offline"
	var game = await boot_game()
	var hud = game.hud
	if mode == "offline":
		game.toggle_pause()
		await process_frame
		check("pause has RESUME", find_button(hud.pause_root, "RESUME") != null)
		check("pause has LEAVE MATCH", find_button(hud.pause_root, "LEAVE MATCH") != null)
		check("pause has RETURN TO MAIN MENU", find_button(hud.pause_root, "RETURN TO MAIN MENU") != null)
		check("pause has EXIT GAME", find_button(hud.pause_root, "EXIT GAME") != null)
		check("offline restart is visible", hud.restart_btn.visible)
		game.request_leave()
		for _i in range(5):
			await process_frame
		check("offline LEAVE goes straight to menu (no dialog)", not hud.confirm_root.visible and scene_is("res://scenes/menu.tscn"))
	elif mode == "mp_leave":
		game.mp = true
		game.toggle_pause()
		await process_frame
		check("LAN hides restart", not hud.restart_btn.visible)
		find_button(hud.pause_root, "LEAVE MATCH").pressed.emit()
		await process_frame
		check("LAN LEAVE opens confirm", hud.confirm_root.visible and hud.confirm_title.text == "LEAVE MATCH?")
		check("game still running behind confirm", is_instance_valid(game) and not game.is_queued_for_deletion())
		find_button(hud.confirm_root, "BACK").pressed.emit()
		check("BACK cancels confirm", not hud.confirm_root.visible)
		find_button(hud.pause_root, "LEAVE MATCH").pressed.emit()
		await process_frame
		hud.confirm_yes.pressed.emit()
		for _i in range(5):
			await process_frame
		check("YES sends LAN client to lobby", scene_is("res://scenes/lobby.tscn"))
	elif mode == "mp_menu":
		game.mp = true
		game.toggle_pause()
		await process_frame
		find_button(hud.pause_root, "RETURN TO MAIN MENU").pressed.emit()
		await process_frame
		check("RETURN opens confirm", hud.confirm_root.visible and hud.confirm_title.text == "RETURN TO MAIN MENU?")
		find_button(hud.confirm_root, "BACK").pressed.emit()
		find_button(hud.pause_root, "EXIT GAME").pressed.emit()
		await process_frame
		check("EXIT opens confirm", hud.confirm_root.visible and hud.confirm_title.text == "EXIT GAME?")
		find_button(hud.confirm_root, "BACK").pressed.emit()
		check("game still running after cancelled EXIT", is_instance_valid(game) and not game.is_queued_for_deletion())
		find_button(hud.pause_root, "RETURN TO MAIN MENU").pressed.emit()
		await process_frame
		hud.confirm_yes.pressed.emit()
		for _i in range(5):
			await process_frame
		check("YES sends LAN player to main menu", scene_is("res://scenes/menu.tscn"))
	elif mode == "mp_host":
		game.mp = true
		game.is_host = true
		game.request_leave()
		await process_frame
		check("host LEAVE warns the room stays open", hud.confirm_root.visible and hud.confirm_body.text.find("room stays open") >= 0)
		hud.close_confirm()
		game.request_menu()
		await process_frame
		check("host RETURN warns the room closes", hud.confirm_body.text.find("room closes") >= 0)
		hud.close_confirm()
	print("NAV_TEST_DONE mode=%s failures=%d" % [mode, fails])
	quit(1 if fails > 0 else 0)
