extends SceneTree

var fails := 0

func check(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		fails += 1

func cycle_to(game, player, id: String) -> bool:
	for _k in range(10):
		if player.slots.has(4) and str(player.slots[4].id) == id:
			return true
		game.request({"k": "nade"})
	return false

## Grenades throw on release of FIRE; input overwrites want_fire every frame, so the test
## releases the throw directly (same code path as a real release).
func _throw_now(player) -> void:
	player.fire_cd = 0.0
	player.reload_t = 0.0
	player.nade_release = true
	player._try_throw_nade(player.cur_def())

func _initialize() -> void:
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
	await process_frame
	await process_frame
	for _i in range(30):
		game.step(1.0 / 60.0)
	var guard := 0
	while game.phase != "live" and guard < 1200:
		game.step(1.0 / 60.0)
		guard += 1
	var player = game.player
	check("player exists", player != null)
	check("reached live phase", game.phase == "live")

	# Every gun can be bought and fired without a script error.
	var WeaponDB = load("res://scripts/weapon_db.gd")
	player.money = 999999
	var gun_ok := true
	for id in WeaponDB.all_ids():
		var wd: Dictionary = WeaponDB.get_def(id)
		if str(wd.kind) != "gun":
			continue
		player.refill_ammo()
		if not game.buy_for(player, id):
			gun_ok = false
			print("  could not buy " + id)
			continue
		var s := int(wd.slot)
		if str(player.slots[s].id) != id:
			gun_ok = false
		player.fire_cd = 0.0
		player.reload_t = 0.0
		player.slots[s].mag = 5
		player.money = 999999
		player._try_fire(true, wd)
		for _j in range(2):
			game.step(1.0 / 60.0)
	check("all guns buy and fire", gun_ok)

	# Grenade purchase, carry and cycling.
	player.money = 9000
	check("buy smoke", game.buy_for(player, "smoke"))
	check("buy flash", game.buy_for(player, "flash"))
	check("buy he", game.buy_for(player, "he"))
	check("buy molotov", game.buy_for(player, "molotov"))
	check("no duplicate smoke", not game.buy_for(player, "smoke"))
	check("four grenades carried", player.grenades.size() == 4)
	game.request({"k": "nade"})
	check("key 4 selects grenade slot", player.cur_slot == 4)
	game.request({"k": "nade"})
	check("second key 4 cycles grenade", str(player.slots[4].id) == "flash")

	var enemy = null
	for a in game.actors:
		if a != player and str(a.team) != str(player.team):
			enemy = a
			break
	check("enemy exists", enemy != null)
	enemy.brain = null
	enemy.invuln = 0.0
	enemy.armor = 0.0
	enemy.hp = 100.0
	enemy.alive = true
	player.aim = 0.0

	# Net round trip keeps the grenade list.
	var d: Array = player.net_pack()
	check("snapshot has grenade field", d.size() == 31)
	player.net_apply(d, true)
	check("grenade list survives net round trip", player.grenades.size() == 4 and str(player.slots[4].id) == "flash")

	# HE: cycle to it, throw at the enemy 170 px away.
	check("cycle to he", cycle_to(game, player, "he"))
	player.fire_cd = 0.0
	enemy.position = player.position + Vector2.from_angle(player.aim) * 170.0
	var hp0: float = enemy.hp
	_throw_now(player)
	check("throw removes one grenade", player.grenades.size() == 3)
	for _j in range(90):
		game.step(1.0 / 60.0)
	check("HE landed and cleared flight", game.nade_flights.size() == 0)
	check("HE damaged enemy", enemy.hp < hp0)

	# Flashbang blinds the enemy and stops it firing.
	check("cycle to flash", cycle_to(game, player, "flash"))
	player.fire_cd = 0.0
	enemy.hp = 100.0
	enemy.position = player.position + Vector2.from_angle(player.aim) * 170.0
	_throw_now(player)
	for _j in range(60):
		game.step(1.0 / 60.0)
	check("flash blinds enemy", enemy.blind_t > 0.0)

	# Molotov: zone appears, then burns an enemy standing inside it.
	check("cycle to molotov", cycle_to(game, player, "molotov"))
	player.fire_cd = 0.0
	_throw_now(player)
	for _j in range(40):
		game.step(1.0 / 60.0)
	check("molotov zone created", game.nade_zones.size() >= 1)
	if game.nade_zones.size() >= 1:
		var zone: Dictionary = game.nade_zones[0]
		enemy.hp = 100.0
		enemy.armor = 0.0
		enemy.position = zone["p"]
		for _j in range(120):
			game.step(1.0 / 60.0)
		check("molotov burns enemy inside zone", enemy.hp < 100.0)

	# Smoke: zone hides a point from enemy bots and expires after its duration.
	for _j in range(20 * 60):
		if game.nade_zones.size() == 0:
			break
		game.step(1.0 / 60.0)
	check("cycle to smoke", cycle_to(game, player, "smoke"))
	player.fire_cd = 0.0
	_throw_now(player)
	for _j in range(40):
		game.step(1.0 / 60.0)
	check("smoke zone created", game.nade_zones.size() >= 1)
	if game.nade_zones.size() >= 1:
		var sz: Dictionary = game.nade_zones[0]
		check("smoke hides point inside cloud", game.in_smoke(sz["p"]))
		check("smoke clear outside cloud", not game.in_smoke(sz["p"] + Vector2(900.0, 900.0)))
	for _j in range(14 * 60 + 60):
		game.step(1.0 / 60.0)
	check("smoke expires after its duration", game.nade_zones.size() == 0)

	# Using the last grenade drops slot 4 and returns to a gun.
	var guard2 := 0
	while player.grenades.size() > 0 and guard2 < 10:
		guard2 += 1
		player.fire_cd = 0.0
		player.reload_t = 0.0
		game.step(1.0 / 60.0)
		_throw_now(player)
		for _j in range(70):
			game.step(1.0 / 60.0)
	check("slot 4 cleared when no grenades left", not player.slots.has(4))
	check("weapon selected after last grenade", player.cur_slot != 4)

	print("GRENADE_TEST_DONE failures=%d" % fails)
	quit(1 if fails > 0 else 0)
