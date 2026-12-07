extends Node2D
## Match logic: rounds, bomb defusal, team deathmatch, economy, combat, input, camera,
## fog of war, spectating and LAN synchronisation. Offline and LAN matches run the same
## rules. On a LAN host the simulation runs here and snapshots/events go to clients; a
## LAN client never simulates combat, it only renders what the host reports.

const TILE := 48
const WeaponDB = preload("res://scripts/weapon_db.gd")
const MapData = preload("res://scripts/map_data.gd")
const GameMap = preload("res://scripts/game_map.gd")
const Actor = preload("res://scripts/actor.gd")
const BotBrain = preload("res://scripts/bot_brain.gd")
const Fx = preload("res://scripts/fx.gd")
const Hud = preload("res://scripts/hud.gd")
const TouchControls = preload("res://scripts/touch_controls.gd")
const KillNotice = preload("res://scripts/kill_notice.gd")
const Spectate = preload("res://scripts/spectate.gd")

const FREEZE_TIME := 10.0  # buy time at the start of each bomb round (the buy menu countdown)
const ROUND_TIME := 100.0
const ROUND_END_TIME := 4.5
const BOMB_TIME := 35.0
const PLANT_TIME := 3.2
const DEFUSE_TIME := 10.0
const DEFUSE_KIT_TIME := 5.0
const TDM_TIME := 300.0
const TDM_RESPAWN := 3.0
const FFA_COUNTDOWN := 3.0
const DROP_TIME := 60.0        # seconds a dropped gun stays on the map
const DROP_PICK_RANGE := 36.0  # how close a soldier must stand to take it with USE
const ARMS_LADDER := ["glock", "p250", "usp", "mp5", "mac10", "nova", "ak47", "m4a1", "awp", "knife"]
const START_MONEY := 3000
const MAX_MONEY := 16000
const KILL_CHAIN_TIME := 4.0
const HEADSHOT_MULT := 1.5
const SNAP_INTERVAL := 0.05
const SEND_INTERVAL := 1.0 / 30.0
const COIN_KILL := 25
const COIN_HEADSHOT := 15
const COIN_ROUND := 40
const COIN_WIN := 200
const View3D = preload("res://scripts/view3d.gd")
const NOTICE_SOUND := {"KILL": "kill", "HEADSHOT": "headshot", "DOUBLE KILL": "double", "TRIPLE KILL": "triple", "MULTI KILL": "multi", "ELIMINATION": "elim"}
const EMOTE_TEXT := ["GG", "NICE", "WAIT", "THANKS", "ENEMY"]
const NOTICE_VOICE := {"FIRST KILL": "First blood", "KILL": "Enemy down", "HEADSHOT": "Headshot", "DOUBLE KILL": "Double kill", "TRIPLE KILL": "Triple kill", "MULTI KILL": "Multi kill", "ELIMINATION": "Ace"}

var map
var decals
var world_layer
var ai_stride := 1          # low graphics: each bot thinks every Nth frame (movement still runs each frame)
var frame_n := 0
var map_sprite: Sprite2D
var actor_layer
var fx
var camera: Camera2D
var view3d                 # real 3D view (view3d.gd), only while Settings > 3D view is on
var hud
var kill_ui
var spec_ui
var touch = null
var cfg: Dictionary = {}
var actors: Array = []
var player = null
var mp := false
var is_host := false
var is_client := false
var nade_flights: Array = []  # grenades in the air (host / offline)
var nade_zones: Array = []    # smoke and molotov zones (host / offline)
var mode := "bomb"
var rounds_to_win := 8
var kill_limit := 30
var team_size := 5
var phase := "freeze"
var phase_t := 0.0
var round_no := 0
var score := {"CT": 0, "T": 0}
var round_time_left := ROUND_TIME
var match_time_left := TDM_TIME
var bomb_state := "carried"     # carried | dropped | planted | defused | exploded
var weapon_drops: Array = []   # guns on the floor after a kill: {id, p, mag, reserve, t, lock, lock_t}
var bomb_pos := Vector2.ZERO
var bomb_timer := 0.0
var bomb_site := ""
var bomb_beep := 0.0
var consec_loss := {"CT": 0, "T": 0}
var paused := false
var shake := 0.0
var time := 0.0
var killfeed: Array = []
var intel := {"CT": [], "T": []}
var t_plan := {"site": "A", "decoy": ""}
var ct_assign := {}
var orders := {"CT": "auto", "T": "auto"}
var winner := ""
var overlay3d = null
var _first_kill_done := false
var kill_fx_node = null
var target_moving := {}          # practice: target actor -> true when it patrols
var practice_shots := 0
var practice_hits := 0
var practice_kills := 0
var practice_label: Label = null
var last_reason := ""
var last_round_secs := 0.0
var spawn_center := {"CT": Vector2.ZERO, "T": Vector2.ZERO}
var tdm_primary := "ak47"
var ffa_time := 300.0
var ffa_winner := -1   # actor index of the match winner in Deathmatch / Arms Race, -1 = none yet
var vis_t := 0.0
var cam_pos := Vector2.ZERO
var test_mode := false
var snap_t := 0.0
var send_t := 0.0
var snap_seen := 0
var first_snap := true
var kill_hist: Dictionary = {}
var spec_idx := -1
var free_cam := false
var free_pos := Vector2.ZERO

# ------------------------------------------------------------------ set-up
func _ready() -> void:
	randomize()
	mp = Net.is_online()
	is_host = Net.is_host()
	is_client = Net.is_client()
	cfg = Net.session if (mp and not Net.session.is_empty()) else Net.offline_config()
	mode = str(cfg.mode)
	rounds_to_win = int(cfg.rounds)
	kill_limit = int(cfg.kill_limit)
	ffa_time = float(cfg.get("ffa_minutes", 5)) * 60.0
	team_size = int(cfg.team_size)
	Global.difficulty = int(cfg.difficulty)
	map = GameMap.new()
	add_child(map)
	map.build(MapData.get_map(int(cfg.map)))
	# Low graphics: bake the static map into one picture and let the bots think every other frame.
	ai_stride = 2 if Global.gfx() == 0 else 1
	if Global.gfx() == 0 and not Global.view_3d:
		_bake_map()
	for t in ["CT", "T"]:
		var r: Array = map.data.ct_spawn if t == "CT" else map.data.t_spawn
		spawn_center[t] = Vector2((float(r[0]) + float(r[2]) * 0.5) * TILE, (float(r[1]) + float(r[3]) * 0.5) * TILE)
	fx = _make_fx("fx", 10)
	decals = _make_fx("decals", 1)
	world_layer = _make_fx("world", 2)
	actor_layer = Node2D.new()
	add_child(actor_layer)
	move_child(fx, get_child_count() - 1)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(map.size_px.x)
	camera.limit_bottom = int(map.size_px.y)
	camera.zoom = Vector2.ONE * Global.zoom_level
	add_child(camera)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if Global.gfx() == 0 else Viewport.MSAA_2X
	get_viewport().scaling_3d_scale = 0.75 if Global.gfx() == 0 else 1.0
	if Global.view_3d:
		_ensure_view3d()
	_apply_view_mode()
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	if Global.is_touch():
		touch = TouchControls.new()
		touch.game = self
		layer.add_child(touch)
		touch.button_pressed.connect(_on_touch_button)
		touch.swiped.connect(_on_touch_swipe)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	kill_ui = KillNotice.new()
	layer.add_child(kill_ui)
	spec_ui = Spectate.new()
	spec_ui.game = self
	layer.add_child(spec_ui)
	_create_actors()
	cam_pos = player.position if player != null else map.size_px * 0.5
	camera.position = cam_pos
	Global.apply_mouse(false)
	if is_client:
		Net.event_received.connect(_on_net_event)
		Net.shot_received.connect(_on_net_shot)
		Net.peer_notice.connect(_on_notice)
		Net.connection_lost.connect(_on_connection_lost)
		Net.join_failed.connect(_on_connection_lost)
		snap_seen = Net.snap_serial
		if not Net.latest_snap.is_empty():
			_apply_snapshot(Net.latest_snap)
	else:
		if is_host:
			Net.cmd_received.connect(_on_remote_cmd)
			Net.seat_removed.connect(_on_seat_removed)
			Net.seat_resumed.connect(_on_seat_resumed)
			Net.peer_notice.connect(_on_notice)
		if mode == "bomb":
			start_round()
		elif is_ffa():
			start_ffa()
		else:
			start_tdm()

## The map is drawn once into a texture, so the GPU gets one picture instead of thousands of
## floor and wall draw calls every frame. Only used on low graphics and when it fits the limit.
func _bake_map() -> void:
	var w := int(map.size_px.x)
	var h := int(map.size_px.y)
	if w <= 0 or h <= 0 or w > 4096 or h > 4096:
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	remove_child(map)
	vp.add_child(map)
	map.queue_redraw()
	map_sprite = Sprite2D.new()
	map_sprite.texture = vp.get_texture()
	map_sprite.centered = false
	map_sprite.z_index = -1
	add_child(map_sprite)

## Creates the 3D view the first time it is needed. The 2D view is left as it is.
func _ensure_view3d() -> void:
	if view3d != null:
		return
	view3d = View3D.new()
	view3d.game = self
	add_child(view3d)
	view3d.build(map)

## Shows the 2D or the 3D picture for Global.view_3d, and rebuilds the touch layout for it.
func _apply_view_mode() -> void:
	var on3: bool = Global.view_3d
	if on3:
		_ensure_view3d()
	if view3d != null:
		view3d.activate(on3)
	var flat := not on3
	if map_sprite != null:
		map_sprite.visible = flat
	else:
		map.visible = flat
	fx.visible = flat
	decals.visible = flat
	world_layer.visible = flat
	actor_layer.visible = flat
	if touch != null:
		touch.reload_layout()

## First person in 3D: the left stick walks the way the soldier looks, the right stick turns it, and FIRE is a button.
func fps_controls() -> bool:
	return Global.view_3d and view3d != null and view3d.first_person()

## The VIEW button: switches between the 2D top-down view and the real 3D view during a match.
func toggle_view_3d() -> void:
	Global.view_3d = not Global.view_3d
	_apply_view_mode()

func _make_fx(k: String, z: int) -> Node2D:
	var f = Fx.new()
	f.kind = k
	f.game = self
	f.z_index = z
	add_child(f)
	return f

func _exit_tree() -> void:
	Profile.flush()
	if Global.practice and practice_shots > 0:
		Profile.commit_practice(practice_shots, practice_hits, practice_kills)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## One actor per roster entry, in roster order (the same order on every machine).
## Practice: drives the moving targets, keeps the match open and shows the accuracy line.
func _practice_tick(_delta: float) -> void:
	if not Global.practice:
		return
	match_time_left = maxf(match_time_left, 60.0)
	for a in actors:
		if not target_moving.has(a) or not a.alive:
			continue
		var ph: float = float(actor_index(a)) * 1.7
		a.move_dir = Vector2(sin(time * 0.9 + ph), 0.0)
	if practice_label == null:
		var cl := CanvasLayer.new()
		cl.layer = 12
		add_child(cl)
		practice_label = Label.new()
		practice_label.position = Vector2(14, 176)
		practice_label.add_theme_font_size_override("font_size", 18)
		practice_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		cl.add_child(practice_label)
	var acc: float = 0.0 if practice_shots == 0 else 100.0 * float(practice_hits) / float(practice_shots)
	practice_label.text = "PRACTICE   accuracy %.0f%%  (%d hits / %d shots)   kills %d" % [acc, practice_hits, practice_shots, practice_kills]

func _create_actors() -> void:
	for r in cfg.roster:
		var rd: Dictionary = r
		var pid := int(rd.peer)
		var is_local := pid != 0 and pid == Net.my_peer
		var kind := "remote"
		if pid == 0:
			kind = "bot"
		elif is_local:
			kind = "bot" if Global.autoplay else "local"
		var a = Actor.new()
		actor_layer.add_child(a)
		a.setup(self, str(rd.team), str(rd.name), kind, pid, str(rd.token), rd.look)
		# side = who is hostile to whom. Team modes: CT or T. Free-for-all: every soldier is its own side.
		a.side = ("P%d" % actors.size()) if is_ffa() else str(rd.team)
		a.money = START_MONEY
		if kind == "bot" and not is_client:
			a.brain = BotBrain.new()
			a.brain.setup(a, self)
		if bool(rd.get("target", false)):
			a.brain = null
			target_moving[a] = bool(rd.get("moving", false))
		if is_local:
			player = a
		actors.append(a)

# ------------------------------------------------------------------ queries
func is_frozen() -> bool:
	return phase == "freeze"

## Deathmatch (free-for-all) and Arms Race: every soldier fights for himself.
func is_ffa() -> bool:
	return mode == "ffa" or mode == "arms"

func is_arms() -> bool:
	return mode == "arms"

## Modes that respawn the dead: Team Deathmatch, Deathmatch and Arms Race.
func is_tdm_family() -> bool:
	return mode == "tdm" or is_ffa()

func team_actors(team: String) -> Array:
	var out: Array = []
	for a in actors:
		if a.team == team:
			out.append(a)
	return out

func alive_count(team: String) -> int:
	var n := 0
	for a in actors:
		if a.alive and a.team == team:
			n += 1
	return n

func enemies_of(team: String) -> Array:
	var out: Array = []
	for a in actors:
		if a.alive and a.team != team:
			out.append(a)
	return out

func price_of(id: String) -> int:
	if is_tdm_family():
		return 0
	return int(WeaponDB.get_def(id).price)

func enemy_spawn_center(team: String) -> Vector2:
	return spawn_center["CT" if team == "T" else "T"]

func count_primary(team: String, id: String) -> int:
	var n := 0
	for a in actors:
		if a.team == team and a.primary_id() == id:
			n += 1
	return n

func nearest_bot(team: String, pos: Vector2):
	var best = null
	var bd := INF
	for a in actors:
		if a.alive and a.team == team and a.brain != null:
			var dd: float = a.position.distance_squared_to(pos)
			if dd < bd:
				bd = dd
				best = a
	return best

func pick_defuser(team: String):
	return nearest_bot(team, bomb_pos)

func intel_recent(team: String, secs: float) -> bool:
	for it in intel[team]:
		if time - float(it.t) < secs and it.id.alive:
			return true
	return false

func recent_intel(team: String, secs: float):
	var best = null
	var bt := -1.0
	for it in intel[team]:
		if time - float(it.t) < secs and it.id.alive and float(it.t) > bt:
			bt = float(it.t)
			best = it.pos
	return best

func share_enemy(spotter, enemy) -> void:
	var lst: Array = intel[spotter.team]
	var found := false
	for it in lst:
		if it.id == enemy:
			it.pos = enemy.position
			it.t = time
			found = true
			break
	if not found:
		lst.append({"id": enemy, "pos": enemy.position, "t": time})
	for m in actors:
		if m != spotter and m.alive and m.side == spotter.side and m.brain != null:
			m.brain.on_callout(enemy.position, spotter)

func make_noise(pos: Vector2, radius: float, team: String) -> void:
	if radius <= 0.0:
		return
	for a in actors:
		if a.alive and a.side != team and a.brain != null:
			var r: float = radius * float(a.brain.d.hear)
			if a.position.distance_squared_to(pos) < r * r:
				a.brain.on_noise(pos)

func add_shake(amount: float) -> void:
	shake = minf(shake + amount, 22.0)

func _actor_for_peer(pid: int):
	for a in actors:
		if a.ctl == "remote" and a.peer == pid:
			return a
	return null

func _actor_by_token(tok: String):
	if tok == "":
		return null
	for a in actors:
		if a.token == tok:
			return a
	return null

func actor_index(a) -> int:
	return actors.find(a)

# --------------------------------------------------------- events / messages
## Runs an event locally and, on a LAN host, sends it to every client.
func _broadcast_ev(ev: Dictionary) -> void:
	_on_event(ev)
	if is_host:
		Net.send_event(ev)

func _msg(title: String, sub: String, col: Color, dur: float) -> void:
	_broadcast_ev({"t": "msg", "title": title, "sub": sub, "col": col, "dur": dur})

func _sfx(n: String, v := 1.0) -> void:
	_broadcast_ev({"t": "sfx", "n": n, "v": v})

func _sfx_at(n: String, p: Vector2, v := 1.0) -> void:
	_broadcast_ev({"t": "sfx", "n": n, "v": v, "p": p})

func _on_net_event(ev: Dictionary) -> void:
	_on_event(ev)

func _on_event(ev: Dictionary) -> void:
	match str(ev.get("t", "")):
		"emote":
			var ei := int(ev.v)
			if ei >= 0 and ei < actors.size():
				actors[ei].emote_text = EMOTE_TEXT[int(ev.i)]
				actors[ei].emote_idx = int(ev.i)
				actors[ei].emote_t = 2.2
				actors[ei].queue_redraw()
		"msg":
			hud.message(str(ev.title), str(ev.sub), ev.col, float(ev.dur))
		"sfx":
			if ev.has("p"):
				Sfx.play_at(str(ev.n), ev.p, float(ev.v))
			else:
				Sfx.play(str(ev.n), float(ev.v))
		"kill":
			_apply_kill(ev)
		"nade":
			fx.add_flyer(str(ev.k), ev.f, ev["to"], float(ev.ft))
			Sfx.play_at("knife", ev.f, 0.5)
		"nade_fx":
			fx.add_nade_effect(str(ev.k), ev.p, float(ev.r), float(ev.dur))
			if str(ev.k) == "flash" and player != null and player.alive:
				var fp: Vector2 = ev.p
				var fd: float = fp.distance_to(player.position)
				if fd < float(ev.r):
					hud.flash = maxf(hud.flash, 1.0 - fd / float(ev.r))
			Sfx.play_at("explosion" if str(ev.k) == "he" else "beep", ev.p, 0.6)
		"melee":
			_apply_melee(ev.d)
		"fx":
			if str(ev.k) == "boom":
				fx.explosion(ev.p)
				decals.queue_redraw()
		"rend":
			if player != null:
				var w := str(ev.w)
				Sfx.play("round_win" if w == player.team else "round_lose")
				if w == player.team:
					Profile.add_coins(COIN_ROUND)
		"over":
			winner = str(ev.w)
			score = {"CT": int(ev.tc), "T": int(ev.tt)}
			phase = "match_over"
			if not hud.result_root.visible:
				hud.show_result()
			if player != null:
				Sfx.play("round_win" if winner == player.team else "round_lose")
				if winner == player.team:
					Profile.add_coins(COIN_WIN)

func _on_notice(text: String) -> void:
	hud.message(text, "", Color(0.7, 0.9, 1.0), 2.5)

func _on_connection_lost(reason: String) -> void:
	hud.show_recon(reason)

# ------------------------------------------------------------- round flow
func start_round() -> void:
	round_no += 1
	weapon_drops.clear()
	phase = "freeze"
	_first_kill_done = false
	phase_t = FREEZE_TIME
	round_time_left = ROUND_TIME
	bomb_state = "carried"
	bomb_site = ""
	bomb_timer = 0.0
	intel = {"CT": [], "T": []}
	orders = {"CT": "auto", "T": "auto"}
	fx.clear_all()
	nade_flights.clear()
	nade_zones.clear()
	decals.queue_redraw()
	killfeed.clear()
	kill_hist.clear()
	for team in ["CT", "T"]:
		var pts: Array = map.spawn_pts[team].duplicate()
		pts.shuffle()
		var i := 0
		for a in team_actors(team):
			var fresh: bool = round_no == 1 or not a.survived
			var p: Vector2 = pts[i % pts.size()]
			a.respawn(p, fresh)
			a.aim = (map.size_px * 0.5 - p).angle()
			if a.brain != null:
				a.brain.reset_round()
			i += 1
	var ts := team_actors("T")
	if ts.size() > 0:
		var carrier = ts.pick_random()
		carrier.has_bomb = true
	_make_plans()
	for a in actors:
		if a.brain != null:
			a.brain.buy()
	cam_pos = player.position if player != null else cam_pos
	_sfx("round_start")
	_msg("ROUND %d" % round_no, "Buy time - get ready", Color(1, 0.9, 0.5), 3.0)
	if player != null and player.alive and not Global.autoplay:
		hud.open_buy()

func _make_plans() -> void:
	var keys: Array = map.sites.keys()
	var site: String = keys.pick_random()
	var other := ""
	for k in keys:
		if k != site:
			other = str(k)
	t_plan = {"site": site, "decoy": ""}
	if team_size >= 4 and randf() < 0.5:
		t_plan.decoy = other
	var ts := team_actors("T")
	for a in ts:
		a.role = "carrier" if a.has_bomb else "attacker"
	if str(t_plan.decoy) != "":
		var c := 0
		for a in ts:
			if a.role == "attacker" and a != player and c < 2:
				a.role = "decoy"
				c += 1
	ct_assign.clear()
	var ci := 0
	for a in team_actors("CT"):
		a.role = "guard"
		if ci < keys.size():
			ct_assign[a] = keys[ci]
		else:
			ct_assign[a] = "R"
		ci += 1
	if player == null:
		return
	var mine: Array = []
	for a in team_actors(player.team):
		if a != player and a.role != "carrier":
			mine.append(a)
	mine.sort_custom(func(x, y): return x.position.distance_to(player.position) < y.position.distance_to(player.position))
	var nb := 0  # no bot follows the player on its own; only the Follow me order does that
	if Global.autoplay:
		nb = 0
	for i in range(nb):
		mine[i].role = "buddy"

func start_tdm() -> void:
	_first_kill_done = false
	weapon_drops.clear()
	phase = "live"
	match_time_left = TDM_TIME
	score = {"CT": 0, "T": 0}
	for a in actors:
		spawn_tdm(a)
	cam_pos = player.position if player != null else cam_pos
	_sfx("round_start")
	_msg("TEAM DEATHMATCH", "First team to %d kills wins" % kill_limit, Color(1, 0.9, 0.5), 3.0)
	if player != null and not Global.autoplay:
		hud.open_buy()

## Deathmatch / Arms Race: a short countdown, then everybody is live.
func start_ffa() -> void:
	weapon_drops.clear()
	phase = "freeze"
	_first_kill_done = false
	phase_t = FFA_COUNTDOWN
	match_time_left = ffa_time
	score = {"CT": 0, "T": 0}
	ffa_winner = -1
	for a in actors:
		spawn_tdm(a)
	cam_pos = player.position if player != null else cam_pos
	var title := "DEATHMATCH"
	var sub := "Free for all. Most kills when time runs out, or first to %d kills." % kill_limit
	if is_arms():
		title = "ARMS RACE"
		sub = "Every kill moves you up the weapon ladder. Get a knife kill on the last stage to win."
	_msg(title, sub, Color(1, 0.9, 0.5), FFA_COUNTDOWN)

## Arms Race rank of the weapon held: one stage per kill, the knife is the last stage.
func arms_weapon(a) -> String:
	return ARMS_LADDER[mini(int(a.kills), ARMS_LADDER.size() - 1)]

## Gives the soldier his current Arms Race stage: a knife and the stage weapon, nothing else.
func arms_loadout(a) -> void:
	a.slots = {}
	a.grenades = []
	a.armor = 0.0
	a.has_kit = false
	a.give_weapon("knife")
	var s: int = a.give_weapon(arms_weapon(a))
	a.cur_slot = s

## Team modes: the side's own spawn zone, six random points, the one farthest from enemies.
func _team_spawn(a) -> Vector2:
	var pts: Array = map.spawn_pts[a.team]
	var best: Vector2 = pts[0]
	var best_s := -1.0
	for i in range(6):
		var p: Vector2 = pts.pick_random()
		var s := _enemy_gap(a, p)
		if s > best_s:
			best_s = s
			best = p
	return best

## Deathmatch / Arms Race: a random walkable spot anywhere on the map, not only the two spawn zones.
## Sampled spots are kept when no living enemy can see them within FFA_SEEN_RANGE and the nearest enemy is at least FFA_SAFE_GAP
## away. One of those is picked at random, so every respawn lands somewhere new.
## If no sampled spot is hidden, a spot out of enemy sight is used; the last fallback is the spot farthest from enemies.
const FFA_SAFE_GAP := 220.0
const FFA_SAMPLES := 96
const FFA_SEEN_RANGE := 600.0

func _ffa_spawn(a) -> Vector2:
	var safe: Array = []
	var hidden: Array = []
	var best: Vector2 = map.walkable.pick_random()
	var best_s := -INF
	for i in range(FFA_SAMPLES):
		var p: Vector2 = map.walkable.pick_random()
		var gap := _enemy_gap(a, p)
		var seen := _enemy_sees(a, p, FFA_SEEN_RANGE)
		if not seen:
			hidden.append(p)
			if gap >= FFA_SAFE_GAP:
				safe.append(p)
		var s := gap - (600.0 if seen else 0.0)
		if s > best_s:
			best_s = s
			best = p
	if not safe.is_empty():
		return safe.pick_random()
	if not hidden.is_empty():
		return hidden.pick_random()
	return best

## True when a living enemy can see the point from within the given reach.
func _enemy_sees(a, p: Vector2, reach: float) -> bool:
	for e in actors:
		if e != a and e.alive and e.side != a.side and p.distance_to(e.position) < reach and map.has_los(p, e.position):
			return true
	return false

func _enemy_gap(a, p: Vector2) -> float:
	var s := 99999.0
	for e in actors:
		if e != a and e.alive and e.side != a.side:
			s = minf(s, p.distance_to(e.position))
	return s

func spawn_tdm(a) -> void:
	var best: Vector2 = _ffa_spawn(a) if is_ffa() else _team_spawn(a)
	a.respawn(best, true)
	a.invuln = 3.0 if is_ffa() else 2.0
	a.aim = (map.size_px * 0.5 - best).angle()
	if a.brain != null:
		a.brain.reset_round()
	if is_arms():
		arms_loadout(a)
	elif a.brain != null:
		a.brain.buy()
	else:
		a.give_weapon(tdm_primary)
		a.armor = 100.0

func end_round(win_team: String, reason: String) -> void:
	if phase != "live":
		return
	phase = "round_end"
	phase_t = ROUND_END_TIME
	last_reason = reason
	last_round_secs = ROUND_TIME - round_time_left
	score[win_team] += 1
	var lose_team := "T" if win_team == "CT" else "CT"
	consec_loss[win_team] = 0
	consec_loss[lose_team] = mini(int(consec_loss[lose_team]) + 1, 4)
	for a in actors:
		a.survived = a.alive
		if a.team == win_team:
			a.money = mini(MAX_MONEY, a.money + 3000)
		else:
			a.money = mini(MAX_MONEY, a.money + 1400 + 500 * (int(consec_loss[lose_team]) - 1))
	var title := "COUNTER-TERRORISTS WIN" if win_team == "CT" else "TERRORISTS WIN"
	var col := Color(0.5, 0.75, 1.0) if win_team == "CT" else Color(1.0, 0.7, 0.35)
	_msg(title, reason, col, ROUND_END_TIME)
	_broadcast_ev({"t": "rend", "w": win_team})

## Ranking inside a free-for-all match: kills first, fewer deaths second.
func _ffa_key(a) -> int:
	return int(a.kills) * 10000 - int(a.deaths)

func ffa_order() -> Array:
	var out: Array = actors.duplicate()
	out.sort_custom(func(x, y): return _ffa_key(x) > _ffa_key(y))
	return out

func _ffa_limit_hit() -> bool:
	if is_arms():
		return false
	for a in actors:
		if int(a.kills) >= kill_limit:
			return true
	return false

## True when the local player won the match (any mode).
func player_won() -> bool:
	if player == null:
		return false
	if is_ffa():
		return ffa_winner >= 0 and ffa_winner == actor_index(player)
	return winner == player.team

## OFFLINE RANK: records the finished ranked match and shows the rank change.
func _rank_result() -> void:
	if player == null:
		return
	var won: bool = player_won()
	var drew: bool = winner == "DRAW"
	var res: Dictionary = Profile.record_rank_match(won, drew, int(player.kills), int(player.deaths), mode, int(cfg.map), Global.difficulty)
	var up := "  RANK UP!" if bool(res.tier_up) else ""
	_msg("OFFLINE RANK  " + str(res.result), "%+d RP   %s%s   +%d coins" % [int(res.gain), str(res.tier), up, int(res.coins)], Color(1.0, 0.85, 0.3), 6.0)

func finish_match() -> void:
	if phase == "match_over":
		return
	if Global.practice:
		return  # practice never ends; the player leaves from the pause menu
	phase = "match_over"
	if Net.dedicated:
		Net.match_ended()  # the dedicated server shows the result, then reopens the lobby
	Profile.flush()
	if is_ffa():
		var order := ffa_order()
		if ffa_winner < 0 and not order.is_empty():
			ffa_winner = actor_index(order[0])
			if order.size() > 1 and _ffa_key(order[0]) == _ffa_key(order[1]):
				ffa_winner = -1  # tie for the top spot
		winner = "DRAW" if ffa_winner < 0 else "P%d" % ffa_winner
	elif score["CT"] > score["T"]:
		winner = "CT"
	elif score["T"] > score["CT"]:
		winner = "T"
	else:
		winner = "DRAW"
	if Global.rank_match and not mp:
		_rank_result()
	_broadcast_ev({"t": "over", "w": winner, "tc": score["CT"], "tt": score["T"]})

# -------------------------------------------------------------- frame update
var _last_phase := ""

## Plays the "go" call the moment the buy time ends and the round goes live.
func _check_go_sound() -> void:
	if phase == _last_phase:
		return
	if phase == "live" and _last_phase == "freeze":
		Sfx.play("go_go_go", 1.0)
	_last_phase = phase

func _process(delta: float) -> void:
	_check_go_sound()
	if is_client:
		client_step(minf(delta, 0.05))
		return
	if paused and not mp:
		return
	_practice_tick(delta)
	step(minf(delta, 0.05))

## Host / offline: the full simulation.
func step(delta: float) -> void:
	time += delta
	_update_player_input(delta)
	_apply_remote_inputs()
	frame_n += 1
	for i in range(actors.size()):
		var a = actors[i]
		if a.brain != null and a.alive and (ai_stride <= 1 or (frame_n + i) % ai_stride == 0):
			a.brain.update(delta * float(ai_stride))
	_update_use(delta)
	for a in actors:
		a.tick(delta)
	_separate_actors()
	_update_bomb(delta)
	_update_weapon_drops(delta)
	_update_nades(delta)
	_phase_logic(delta)
	fx.update_fx(delta)
	world_layer.queue_redraw()
	_update_free_cam(delta)
	_update_visibility(delta)
	_update_camera(delta)
	for a in actors:
		a.queue_redraw()
	if is_host:
		snap_t += delta
		if snap_t >= SNAP_INTERVAL:
			snap_t = 0.0
			Net.send_snapshot(_build_snapshot())

## LAN client: apply the host's latest state, predict our own movement, render.
func client_step(delta: float) -> void:
	time += delta
	_update_player_input(delta)
	if Net.snap_serial != snap_seen:
		snap_seen = Net.snap_serial
		_apply_snapshot(Net.latest_snap)
	for a in actors:
		if a == player:
			if a.alive:
				a.move_step(delta, true)  # our own footsteps are played here; the host's sim never reaches this device
			var d: float = a.position.distance_to(a.net_target)
			if d > 160.0:
				a.position = a.net_target
			else:
				a.position = a.position.lerp(a.net_target, 1.0 - exp(-delta * 5.0))
		else:
			var d2: float = a.position.distance_to(a.net_target)
			if d2 > 200.0:
				a.position = a.net_target
			else:
				a.position = a.position.lerp(a.net_target, 1.0 - exp(-delta * 16.0))
	send_t += delta
	if send_t >= SEND_INTERVAL:
		send_t = 0.0
		_send_input()
	fx.update_fx(delta)
	world_layer.queue_redraw()
	_update_free_cam(delta)
	_update_visibility(delta)
	_update_camera(delta)
	for a in actors:
		a.queue_redraw()

func _phase_logic(delta: float) -> void:
	match phase:
		"freeze":
			phase_t -= delta
			if phase_t <= 0.0:
				phase = "live"
				hud.close_buy()
				_msg("GO!", "", Color(0.6, 1.0, 0.6), 1.0)
		"live":
			if mode == "bomb":
				if bomb_state != "planted":
					round_time_left = maxf(0.0, round_time_left - delta)
				_check_round_end()
			else:
				match_time_left -= delta
				for a in actors:
					if not a.alive and not a.gone:
						a.respawn_t -= delta
						if a.respawn_t <= 0.0:
							spawn_tdm(a)
				if is_ffa():
					if match_time_left <= 0.0 or _ffa_limit_hit():
						finish_match()
				elif score["CT"] >= kill_limit or score["T"] >= kill_limit or match_time_left <= 0.0:
					finish_match()
		"round_end":
			phase_t -= delta
			if phase_t <= 0.0:
				if score["CT"] >= rounds_to_win or score["T"] >= rounds_to_win:
					finish_match()
				else:
					start_round()

func _check_round_end() -> void:
	if phase != "live":
		return
	var ct_alive := alive_count("CT")
	var t_alive := alive_count("T")
	if ct_alive == 0:
		end_round("T", "Counter-Terrorists eliminated")
	elif t_alive == 0 and bomb_state != "planted":
		end_round("CT", "Terrorists eliminated")
	elif round_time_left <= 0.0 and bomb_state != "planted":
		end_round("CT", "Time ran out")

func _separate_actors() -> void:
	var n := actors.size()
	for i in range(n):
		var a = actors[i]
		if not a.alive:
			continue
		for j in range(i + 1, n):
			var b = actors[j]
			if not b.alive:
				continue
			var off: Vector2 = b.position - a.position
			var dist := off.length()
			var min_d: float = a.radius + b.radius - 4.0
			if dist < min_d and dist > 0.001:
				var push := off / dist * (min_d - dist) * 0.5
				a.position = map.resolve_circle(a.position - push, a.radius)
				b.position = map.resolve_circle(b.position + push, b.radius)

# ------------------------------------------------------------------- bomb
func _update_use(delta: float) -> void:
	for a in actors:
		var kind := ""
		if a.alive and a.want_use and phase == "live" and mode == "bomb":
			if a.team == "T" and a.has_bomb and bomb_state == "carried" and map.site_at(a.position) != "":
				kind = "plant"
			elif a.team == "CT" and bomb_state == "planted" and a.position.distance_to(bomb_pos) < 56.0:
				kind = "defuse"
		if kind != a.use_kind:
			a.use_kind = kind
			a.use_t = 0.0
		if kind == "plant":
			a.use_t += delta
			if a.use_t >= PLANT_TIME:
				plant_bomb(a)
		elif kind == "defuse":
			a.use_t += delta
			var need: float = DEFUSE_KIT_TIME if a.has_kit else DEFUSE_TIME
			if a.use_t >= need:
				defuse_bomb(a)

func plant_bomb(a) -> void:
	bomb_state = "planted"
	bomb_pos = a.position
	bomb_site = map.site_at(a.position)
	bomb_timer = BOMB_TIME
	bomb_beep = 0.0
	a.has_bomb = false
	a.use_kind = ""
	a.use_t = 0.0
	for t in actors:
		if t.team == "T":
			t.money = mini(MAX_MONEY, t.money + 300)
	_sfx("plant")
	_msg("BOMB HAS BEEN PLANTED", "Site %s - %d seconds" % [bomb_site, int(BOMB_TIME)], Color(1, 0.4, 0.3), 3.0)

func defuse_bomb(a) -> void:
	bomb_state = "defused"
	a.use_kind = ""
	a.use_t = 0.0
	a.money = mini(MAX_MONEY, a.money + 300)
	_sfx("defuse")
	end_round("CT", "Bomb defused")

## A killed soldier leaves his gun behind: the primary, or the secondary when there is no primary.
func _drop_gun(victim) -> void:
	var s := 1 if victim.slots.has(1) else (2 if victim.slots.has(2) else 0)
	if s == 0:
		return
	var st: Dictionary = victim.slots[s]
	weapon_drops.append({"id": str(st.id), "p": victim.position, "mag": int(st.mag), "reserve": int(st.reserve), "t": DROP_TIME, "lock": null, "lock_t": 0.0})

## Host side: counts down the dropped guns and hands one to a soldier who presses USE next to it.
func _update_weapon_drops(delta: float) -> void:
	var i := weapon_drops.size() - 1
	while i >= 0:
		var d: Dictionary = weapon_drops[i]
		d.t = float(d.t) - delta
		d.lock_t = maxf(0.0, float(d.lock_t) - delta)
		if float(d.t) <= 0.0:
			weapon_drops.remove_at(i)
		else:
			for a in actors:
				if not a.alive or a.gone or not a.want_use:
					continue
				if a.position.distance_to(d.p) >= DROP_PICK_RANGE:
					continue
				if d.lock == a and float(d.lock_t) > 0.0:
					continue  # the soldier who just swapped a gun out cannot grab it straight back
				weapon_drops.remove_at(i)
				_take_drop(a, d)
				break
		i -= 1

## The soldier takes the gun. A gun already in that slot is left on the floor where he stands.
func _take_drop(a, d: Dictionary) -> void:
	var wd: Dictionary = WeaponDB.get_def(str(d.id))
	var s := int(wd.slot)
	if s < 1 or s > 2:
		return
	if a.slots.has(s):
		var old: Dictionary = a.slots[s]
		weapon_drops.append({"id": str(old.id), "p": a.position, "mag": int(old.mag), "reserve": int(old.reserve), "t": DROP_TIME, "lock": a, "lock_t": 1.5})
	a.slots[s] = {"id": str(d.id), "mag": int(d.mag), "reserve": int(d.reserve)}
	a.reload_t = 0.0
	a.switch_slot(s)
	if a == player:
		hud.message("Picked up %s" % str(wd.name), "", Color(1, 0.9, 0.5), 1.5)

func _update_bomb(delta: float) -> void:
	if mode != "bomb":
		return
	if bomb_state == "dropped":
		for a in actors:
			if a.alive and a.team == "T" and a.position.distance_to(bomb_pos) < 30.0:
				a.has_bomb = true
				bomb_state = "carried"
				if a == player:
					hud.message("You picked up the bomb", "", Color(1, 0.8, 0.4), 1.5)
				break
	elif bomb_state == "planted" and phase == "live":
		bomb_timer -= delta
		bomb_beep -= delta
		if bomb_beep <= 0.0:
			_sfx_at("beep", bomb_pos, 1.0)
			bomb_beep = clampf(bomb_timer / BOMB_TIME, 0.1, 1.0) * 0.9
		if bomb_timer <= 0.0:
			_explode()

func _explode() -> void:
	bomb_state = "exploded"
	_broadcast_ev({"t": "fx", "k": "boom", "p": bomb_pos})
	_sfx("explosion", 1.0)
	add_shake(20.0)
	hud.flash = 1.0
	for a in actors:
		if not a.alive:
			continue
		var dist: float = a.position.distance_to(bomb_pos)
		if dist < 460.0:
			var dmg := 300.0 * (1.0 - dist / 460.0) + 20.0
			apply_damage(a, dmg, null, "bomb", a.position, (a.position - bomb_pos).normalized())
	end_round("T", "Bomb detonated")

# ----------------------------------------------------------------- combat
func _ray_circle(o: Vector2, dir: Vector2, c: Vector2, r: float) -> float:
	var oc := c - o
	var tca := oc.dot(dir)
	if tca < 0.0:
		return -1.0
	var d2 := oc.length_squared() - tca * tca
	if d2 > r * r:
		return -1.0
	var thc := sqrt(r * r - d2)
	return maxf(tca - thc, 0.0)

func _is_headshot(victim, origin: Vector2, dir: Vector2) -> bool:
	var face := Vector2.from_angle(victim.aim)
	if dir.dot(face) > -0.3:
		return false
	var head: Vector2 = victim.position + face * Actor.HEAD_OFFSET
	return _ray_circle(origin, dir, head, Actor.HEAD_RADIUS) >= 0.0

func fire_shot(shooter, origin: Vector2, angle: float, wd: Dictionary) -> void:
	if Global.practice and Global.practice_unlimited and shooter == player:
		shooter.refill_ammo()  # unlimited ammo: the magazine is topped up before each bullet
	var dir := Vector2.from_angle(angle)
	var max_d := float(wd.range)
	var wall_d: float = map.raycast(shooter.position, dir, max_d)
	var best_t := wall_d
	var victim = null
	for e in actors:
		if not e.alive or e.side == shooter.side:
			continue
		var t := _ray_circle(shooter.position, dir, e.position, e.radius)
		if t >= 0.0 and t < best_t:
			best_t = t
			victim = e
	var end: Vector2 = shooter.position + dir * best_t
	if Global.practice and shooter == player:
		practice_shots += 1
		if victim != null:
			practice_hits += 1
	if victim != null:
		var hs := _is_headshot(victim, shooter.position, dir)
		var falloff := lerpf(1.0, 0.65, clampf(best_t / max_d, 0.0, 1.0))
		var dmg := float(wd.damage) * falloff * (HEADSHOT_MULT if hs else 1.0)
		_emit_shot([actor_index(shooter), origin.x, origin.y, end.x, end.y, str(wd.id), 2])
		apply_damage(victim, dmg, shooter, str(wd.id), end, dir, hs)
	else:
		_emit_shot([actor_index(shooter), origin.x, origin.y, end.x, end.y, str(wd.id), 1 if wall_d < max_d else 0])

func _emit_shot(d: Array) -> void:
	_apply_shot(d)
	if is_host:
		Net.send_shot(d)

func _on_net_shot(d: Array) -> void:
	_apply_shot(d)

## Tracer, sound and impact effects for one bullet (runs on every machine).
func _apply_shot(d: Array) -> void:
	var idx := int(d[0])
	if idx < 0 or idx >= actors.size():
		return
	var sh = actors[idx]
	var origin := Vector2(float(d[1]), float(d[2]))
	var end := Vector2(float(d[3]), float(d[4]))
	var wd: Dictionary = Actor.skin_def(WeaponDB.get_def(str(d[5])), sh.look)
	var kind := int(d[6])
	fx.add_tracer(origin, end, wd.tracer, 3.2 if str(wd.id) == "awp" else 2.0)
	Sfx.play_at(str(wd.sound), origin, 1.0)
	var dir := (end - origin).normalized()
	if kind == 1:
		fx.spark(end, -dir)
	elif kind == 2:
		fx.blood(end, dir)
		Sfx.play_at("hit", end, 0.8)
		if sh == player:
			hud.hit_marker = 0.18

func melee_attack(shooter, wd: Dictionary) -> void:
	var best = null
	var bd := INF
	for e in actors:
		if not e.alive or e.side == shooter.side:
			continue
		var to: Vector2 = e.position - shooter.position
		var dist := to.length()
		if dist > float(wd.range) + e.radius:
			continue
		if absf(angle_difference(shooter.aim, to.angle())) > 1.0:
			continue
		if not map.has_los(shooter.position, e.position):
			continue
		if dist < bd:
			bd = dist
			best = e
	var idx := actor_index(shooter)
	var dir := Vector2.from_angle(shooter.aim)
	if best != null:
		var dmg := float(wd.damage)
		if absf(angle_difference(shooter.aim, best.aim)) < 1.2:
			dmg = 200.0
		_broadcast_ev({"t": "melee", "d": [idx, best.position.x, best.position.y, dir.x, dir.y, 1]})
		apply_damage(best, dmg, shooter, "knife", best.position, dir)
	else:
		var p: Vector2 = shooter.position + dir * (shooter.radius + 10.0)
		_broadcast_ev({"t": "melee", "d": [idx, p.x, p.y, dir.x, dir.y, 0]})

func _apply_melee(d: Array) -> void:
	var idx := int(d[0])
	if idx < 0 or idx >= actors.size():
		return
	var pos := Vector2(float(d[1]), float(d[2]))
	var dir := Vector2(float(d[3]), float(d[4]))
	fx.slash(pos, dir)
	Sfx.play_at("knife", actors[idx].position, 0.8)
	if int(d[5]) == 1:
		fx.blood(pos, dir)
		Sfx.play_at("hit", pos, 0.8)
		if actors[idx] == player:
			hud.hit_marker = 0.18

## Host only: damage, armour, the local player's hurt feedback and death.
## ------------------------------------------------------------------ grenades
## Host / offline only: a grenade flies for its flight time, then its effect runs.
## Visuals and sounds reach every machine through the "nade" and "nade_fx" events.
func throw_grenade(thrower, id: String, from: Vector2, to: Vector2) -> void:
	var wd: Dictionary = WeaponDB.get_def(id)
	var fly: float = float(wd.fly)
	nade_flights.append({"id": id, "thrower": thrower, "team": str(thrower.side), "to": to, "t": fly})
	_broadcast_ev({"t": "nade", "k": id, "f": from, "to": to, "ft": fly})

## True when a point sits inside an active smoke cloud (blocks enemy bot sight).
func in_smoke(pos: Vector2) -> bool:
	for z in nade_zones:
		if str(z.k) != "smoke":
			continue
		var zp: Vector2 = z.p
		if pos.distance_to(zp) < float(z.r):
			return true
	return false

func _update_nades(delta: float) -> void:
	var i: int = nade_flights.size() - 1
	while i >= 0:
		var n: Dictionary = nade_flights[i]
		n.t = float(n.t) - delta
		if float(n.t) <= 0.0:
			nade_flights.remove_at(i)
			_nade_land(n)
		i -= 1
	i = nade_zones.size() - 1
	while i >= 0:
		var z: Dictionary = nade_zones[i]
		z.t = float(z.t) - delta
		if str(z.k) == "molotov":
			z.tick = float(z.tick) - delta
			if float(z.tick) <= 0.0:
				z.tick = 0.5
				_molotov_burn(z)
		if float(z.t) <= 0.0:
			nade_zones.remove_at(i)
		i -= 1

func _nade_land(n: Dictionary) -> void:
	var id: String = str(n.id)
	var pos: Vector2 = n["to"]
	var team: String = str(n.team)
	var thrower = n.thrower if is_instance_valid(n.thrower) else null
	var wd: Dictionary = WeaponDB.get_def(id)
	var r: float = float(wd.radius)
	var dur: float = float(wd.dur)
	_broadcast_ev({"t": "nade_fx", "k": id, "p": pos, "r": r, "dur": dur})
	match id:
		"smoke":
			nade_zones.append({"k": "smoke", "p": pos, "r": r, "t": dur, "team": team})
		"molotov":
			nade_zones.append({"k": "molotov", "p": pos, "r": r, "t": dur, "tick": 0.0, "team": team, "thrower": thrower})
		"flash":
			for e in actors:
				if not e.alive or e.side == team:
					continue
				var d: float = pos.distance_to(e.position)
				if d < r:
					e.blind_t = maxf(float(e.blind_t), 0.6 + dur * (1.0 - d / r))
		"he":
			make_noise(pos, 700.0, team)
			for e in actors:
				if not e.alive or e.side == team:
					continue
				var d2: float = pos.distance_to(e.position)
				if d2 < r:
					var dmg: float = float(wd.damage) * (1.0 - 0.5 * d2 / r)
					var dir: Vector2 = (e.position - pos).normalized()
					apply_damage(e, dmg, thrower, id, e.position, dir)

func _molotov_burn(z: Dictionary) -> void:
	var zp: Vector2 = z.p
	var r: float = float(z.r)
	var att = z.thrower if is_instance_valid(z.thrower) else null
	var dmg: float = float(WeaponDB.get_def("molotov").damage)
	for e in actors:
		if not e.alive or e.side == str(z.team):
			continue
		if zp.distance_to(e.position) < r:
			apply_damage(e, dmg, att, "molotov", e.position, Vector2.ZERO)

## 3D mode: the overlay (crosshair and damage numbers) lives on its own layer under the HUD.
func _ensure_overlay3d() -> void:
	if overlay3d != null:
		return
	var cl := CanvasLayer.new()
	cl.layer = 9
	add_child(cl)
	overlay3d = load("res://scripts/overlay3d.gd").new()
	overlay3d.game = self
	overlay3d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay3d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(overlay3d)

func _damage_number(pos: Vector2, text: String, col: Color) -> void:
	_ensure_overlay3d()
	overlay3d.add_number(pos, text, col)

func apply_damage(target, dmg: float, attacker, wid: String, _hit_pos: Vector2, dir: Vector2, hs := false) -> void:
	if not target.alive or target.invuln > 0.0 or phase != "live":
		return
	if attacker != null and attacker != target and attacker.side == target.side:
		return
	var hp_dmg := dmg
	if target.armor > 0.0:
		var absorbed := minf(target.armor, dmg * 0.5)
		target.armor -= absorbed
		hp_dmg = dmg - absorbed
	target.hp -= hp_dmg
	target.take_hit()
	target.last_hit_by = attacker
	if Global.view_3d and view3d != null and dmg > 0.0:
		if attacker == player and target != player:
			_damage_number(target.position, "%d" % int(round(dmg)), Color(1.0, 0.9, 0.4))
		elif target == player:
			_damage_number(target.position, "-%d" % int(round(dmg)), Color(1.0, 0.35, 0.3))
	target.kick(dir, clampf(hp_dmg * 2.0, 40.0, 200.0))
	if target == player:
		hud.flash_damage(0.6 + clampf(hp_dmg / 60.0, 0.0, 0.5))
		add_shake(clampf(hp_dmg * 0.12, 2.0, 9.0))
		Sfx.play("hurt", 0.8)
		Global.vibrate(35)
	if target.brain != null and attacker != null:
		target.brain.on_damaged(attacker)
	if target.hp <= 0.0:
		_kill(target, attacker, wid, hs, dir, clampf(hp_dmg * 2.2, 160.0, 320.0))

func _kill(victim, killer, wid: String, hs: bool, hit_dir := Vector2.ZERO, power := 0.0) -> void:
	victim.die(hit_dir, power)
	_drop_gun(victim)
	if victim == player:
		# Dead: no aim line or grenade preview may stay on screen.
		fx.clear_aim_guide()
		fx.clear_nade_aim()
	if Global.practice and killer == player:
		practice_kills += 1
	victim.deaths += 1
	var ki := actor_index(killer) if killer != null else -1
	var chain := 0
	var arms_done := false
	if killer != null and killer != victim:
		killer.kills += 1
		if mode == "bomb" and wid != "bomb":
			killer.money = mini(MAX_MONEY, killer.money + int(WeaponDB.get_def(wid).reward))
		var fresh: Array = []
		for t in kill_hist.get(ki, []):
			if time - float(t) <= KILL_CHAIN_TIME:
				fresh.append(t)
		fresh.append(time)
		kill_hist[ki] = fresh
		chain = fresh.size()
		if mode == "tdm" and killer.team != victim.team:
			score[killer.team] += 1
		if is_arms():
			# the knife on the last stage (after nine kills) completes the ladder
			arms_done = wid == "knife" and killer.kills - 1 >= ARMS_LADDER.size() - 1
			if killer.alive:
				arms_loadout(killer)
	var elim: bool = killer != null and killer != victim and killer.side != victim.side and not is_ffa() and alive_count(victim.team) == 0
	var notice := "KILL"
	if elim:
		notice = "ELIMINATION"
	elif chain >= 4:
		notice = "MULTI KILL"
	elif chain == 3:
		notice = "TRIPLE KILL"
	elif chain == 2:
		notice = "DOUBLE KILL"
	elif hs:
		notice = "HEADSHOT"
	var wname := "Bomb"
	if wid != "bomb":
		wname = str(WeaponDB.get_def(wid).name)
	var dist: float = killer.position.distance_to(victim.position) if killer != null else 0.0
	if victim.has_bomb:
		victim.has_bomb = false
		bomb_state = "dropped"
		bomb_pos = victim.position
		_msg("The bomb has been dropped", "", Color(1, 0.7, 0.3), 1.5)
	if is_tdm_family():
		victim.respawn_t = TDM_RESPAWN
	_broadcast_ev({"t": "kill", "v": actor_index(victim), "k": ki, "w": wname, "wid": wid, "hs": hs, "n": notice,
		"chain": chain, "elim": elim, "dist": dist, "rt": ROUND_TIME - round_time_left})
	if arms_done and phase == "live":
		ffa_winner = ki
		finish_match()

func _apply_kill(ev: Dictionary) -> void:
	var vi := int(ev.v)
	var ki := int(ev.k)
	if vi < 0 or vi >= actors.size():
		return
	var victim = actors[vi]
	var killer = actors[ki] if (ki >= 0 and ki < actors.size()) else null
	var kname := str(killer.actor_name) if killer != null else "World"
	var kteam := str(killer.team) if killer != null else "T"
	var hs := bool(ev.hs)
	var notice := str(ev.n)
	var mine: bool = killer != null and killer == player and killer != victim
	var wid := str(ev.get("wid", ""))
	fx.blood(victim.position, Vector2.from_angle(randf() * TAU), 12)
	fx.blood_pool(victim.position)
	decals.queue_redraw()
	Sfx.play_at("death", victim.position, 0.9)
	killfeed.push_front({"k": kname, "kt": kteam, "v": victim.actor_name, "vt": victim.team, "w": str(ev.w),
		"t": time, "dist": float(ev.dist), "rt": float(ev.rt), "hs": hs, "wid": wid})
	if killfeed.size() > 6:
		killfeed.pop_back()
	if mine:
		Profile.add_coins(COIN_KILL + (COIN_HEADSHOT if hs else 0))
		fx.kill_burst(victim.position, KillNotice.COLORS.get(notice, Color.WHITE))
		Sfx.play(str(NOTICE_SOUND.get(notice, "kill")))
		Sfx.announce(str(NOTICE_VOICE.get(notice, "")))
		add_shake(4.0)
	if victim == player:
		hud.message("YOU DIED", "Killed by %s" % kname, Color(1, 0.4, 0.4), 2.0)
	if mine and not _first_kill_done:
		_first_kill_done = true
		notice = "FIRST KILL"
	if killer != null and victim != null and str(killer.look.get("killfx", "")) != "":
		if kill_fx_node == null:
			kill_fx_node = load("res://scripts/kill_fx_node.gd").new()
			add_child(kill_fx_node)
		kill_fx_node.add(str(killer.look.get("killfx", "")), victim.position)
	kill_ui.show_kill(kname, str(victim.actor_name), notice, hs, mine, wid)

# -------------------------------------------------------- network: host side
func _build_snapshot() -> Array:
	var m := [phase, phase_t, round_no, score["CT"], score["T"], round_time_left, match_time_left,
		bomb_state, bomb_pos.x, bomb_pos.y, bomb_timer, bomb_site, winner, orders["CT"], orders["T"]]
	var acts: Array = []
	for a in actors:
		acts.append(a.net_pack())
	var drops: Array = []
	for d in weapon_drops:
		drops.append([str(d.id), float(d.p.x), float(d.p.y), float(d.t)])
	return [m, acts, drops]

func _apply_remote_inputs() -> void:
	for a in actors:
		if a.ctl != "remote":
			continue
		var rec: Dictionary = Net.input_for(a.peer)
		if rec.is_empty():
			a.move_dir = Vector2.ZERO
			a.want_fire = false
			a.want_use = false
			a.walk = false
			a.ads = false
			a.crouch = false
			a.sprint = false
			continue
		var v: Array = rec.v
		a.move_dir = Vector2(float(v[0]), float(v[1])).limit_length(1.0)
		if a.alive:
			a.aim = float(v[2])
		var fl := int(v[3])
		a.want_fire = ((fl & 1) != 0) and a.alive
		a.want_use = (fl & 2) != 0
		a.walk = (fl & 4) != 0
		a.ads = (fl & 8) != 0
		a.crouch = (fl & 16) != 0
		a.sprint = (fl & 32) != 0

func _on_remote_cmd(pid: int, c: Dictionary) -> void:
	var a = _actor_for_peer(pid)
	if a != null:
		_apply_cmd(a, c)

## A player left the match. Their seat stays empty until the match ends: no bot takes it.
func _on_seat_removed(_pid: int, tok: String) -> void:
	var a = _actor_by_token(tok)
	if a == null:
		return
	if a.has_bomb:
		a.has_bomb = false
		bomb_state = "dropped"
		bomb_pos = a.position
		_msg("The bomb has been dropped", "", Color(1, 0.7, 0.3), 1.5)
	a.gone = true
	a.brain = null
	a.ctl = "gone"
	a.human = false
	a.is_player = false
	a.peer = 0
	if a.alive:
		a.die()
	if not _has_human_left():
		finish_match()  # nobody is left to play it, so the match ends now

## True while a human still sits in the match. Players who left do not count.
func _has_human_left() -> bool:
	for a in actors:
		if a.ctl == "remote" or a.ctl == "local":
			return true
	return false

func _on_seat_resumed(pid: int, tok: String) -> void:
	var a = _actor_by_token(tok)
	if a == null:
		return
	a.gone = false  # the seat was emptied when the player left; it is theirs again, so it can respawn
	a.brain = null
	a.ctl = "remote"
	a.human = true
	a.peer = pid

# -------------------------------------------------------- network: client side
func _apply_snapshot(s: Array) -> void:
	if s.size() < 2:
		return
	var m: Array = s[0]
	var acts: Array = s[1]
	if s.size() > 2:
		weapon_drops = []
		for e in s[2]:
			weapon_drops.append({"id": str(e[0]), "p": Vector2(float(e[1]), float(e[2])), "t": float(e[3])})
	var old_phase := phase
	phase = str(m[0])
	phase_t = float(m[1])
	round_no = int(m[2])
	score = {"CT": int(m[3]), "T": int(m[4])}
	round_time_left = float(m[5])
	match_time_left = float(m[6])
	bomb_state = str(m[7])
	bomb_pos = Vector2(float(m[8]), float(m[9]))
	bomb_timer = float(m[10])
	bomb_site = str(m[11])
	winner = str(m[12])
	orders = {"CT": str(m[13]), "T": str(m[14])}
	for i in range(mini(actors.size(), acts.size())):
		var a = actors[i]
		var was_hp: float = a.hp
		var is_loc: bool = a == player
		a.net_apply(acts[i], is_loc)
		if is_loc and a.hp < was_hp - 0.5:
			hud.flash_damage(0.6 + clampf((was_hp - a.hp) / 60.0, 0.0, 0.5))
			if Global.screen_shake:
				add_shake(clampf((was_hp - a.hp) * 0.12, 2.0, 9.0))
			Sfx.play("hurt", 0.8)
			Global.vibrate(35)
	if phase != old_phase:
		_on_client_phase(old_phase, phase)
	if first_snap:
		first_snap = false
		if mode == "tdm" and player != null and player.alive:
			hud.open_buy()

func _on_client_phase(old: String, now: String) -> void:
	if now == "freeze" and player != null and player.alive and not paused:
		hud.open_buy()
	elif now == "live" and old == "freeze":
		hud.close_buy()
	elif now == "match_over" and not hud.result_root.visible:
		hud.show_result()

func _send_input() -> void:
	var p = player
	if p == null:
		return
	var flags := 0
	if p.want_fire:
		flags |= 1
	if p.want_use:
		flags |= 2
	if p.walk:
		flags |= 4
	if p.ads:
		flags |= 8
	if p.crouch:
		flags |= 16
	if p.sprint:
		flags |= 32
	Net.send_input([p.move_dir.x, p.move_dir.y, p.aim, flags])

# ------------------------------------------------------ commands and buying
## Every player action goes through here. A client sends it to the host; the host
## (and offline play) applies it to the local player directly.
func request(c: Dictionary) -> void:
	if is_client:
		_client_feedback(c)
		Net.send_cmd(c)
		if str(c.get("k", "")) == "jump" and player != null:
			player.start_jump(player.move_dir)
		return
	if player != null:
		_apply_cmd(player, c)

## A client does not run the weapon code (the host does), so its own reload and weapon switch would be silent.
## Play the local sound at once; the host still decides what really happens.
func _client_feedback(c: Dictionary) -> void:
	if player == null or not player.alive:
		return
	match str(c.get("k", "")):
		"reload":
			if player.can_reload():
				Sfx.play("reload", 0.7)
		"slot":
			if int(c.get("v", 0)) != player.cur_slot:
				Sfx.play("ui_click", 0.6)
		"swap", "last":
			Sfx.play("ui_click", 0.6)

func _apply_cmd(a, c: Dictionary) -> void:
	match str(c.get("k", "")):
		"reload":
			if a.alive:
				a.start_reload()
		"slot":
			if a.alive:
				a.switch_slot(int(c.v))
		"swap":
			if a.alive:
				a.cycle_weapon(int(c.get("v", 1)))
		"last":
			if a.alive:
				a.switch_slot(a.prev_slot)
		"nade":
			if a.alive:
				a.select_nade()
		"jump":
			a.start_jump(a.move_dir)
		"buy":
			buy_for(a, str(c.v))
		"radio":
			set_order_for(a.team, str(c.v))
		"emote":
			if a.alive and a.emote_cd <= 0.0:
				a.emote_idx = (a.emote_idx + 1) % EMOTE_TEXT.size()
				a.emote_cd = 1.5
				_broadcast_ev({"t": "emote", "v": actor_index(a), "i": a.emote_idx})

func buy_for(a, item: String) -> bool:
	if not a.alive:
		return false
	if mode == "bomb" and phase != "freeze":
		return false
	if is_tdm_family() and phase != "live":
		return false
	if is_arms():
		return false
	var ok := false
	if item == "armor":
		if is_tdm_family():
			ok = a.armor < 100.0
			a.armor = 100.0
		else:
			ok = a.buy_armor()
	elif item == "kit":
		ok = a.buy_kit()
	elif item == "ammo":
		ok = a.buy_ammo()
	else:
		ok = a.try_buy(item)
		if ok and is_tdm_family() and int(WeaponDB.get_def(item).slot) == 1:
			tdm_primary = item
	if ok and a == player:
		Sfx.play("buy")
	return ok

func can_buy() -> bool:
	if player == null or not player.alive:
		return false
	if mode == "bomb":
		return phase == "freeze"
	if is_arms():
		return false
	return phase == "live"

func player_buy(item: String) -> bool:
	if player == null:
		return false
	if is_client:
		if can_buy():
			Net.send_cmd({"k": "buy", "v": item})
		return true
	return buy_for(player, item)

func set_order_for(team: String, o: String) -> void:
	orders[team] = o

func set_order(o: String) -> void:
	if is_client:
		Net.send_cmd({"k": "radio", "v": o})
		return
	if player == null:
		return
	set_order_for(player.team, o)
	Sfx.play("radio")
	var txt := {"auto": "Team: use your own judgement", "follow": "Team: follow me!", "A": "Team: go to site A", "B": "Team: go to site B", "hold": "Team: hold position"}
	hud.message(str(txt.get(o, "")), "", Color(0.7, 0.9, 1.0), 1.6)

# ------------------------------------------------------------- local input
func _update_player_input(delta: float) -> void:
	var blocked: bool = hud.is_blocking()
	if touch != null:
		touch.enabled = not blocked
	var p = player
	if p == null or p.ctl == "bot":
		return
	if not p.alive:
		if touch != null:
			touch.take_look_turn()
			touch.take_look_pitch()
		p.move_dir = Vector2.ZERO
		p.want_fire = false
		p.want_use = false
		p.ads = false
		p.crouch = false
		p.sprint = false
		_update_aim_hints()
		return
	if touch != null and Global.last_input == "touch":
		var fps := fps_controls()
		touch.use_hint = _use_available(p)
		p.move_dir = View3D.view_relative(touch.move_vec, p.aim) if fps else touch.move_vec
		p.want_use = touch.use_held and not blocked
		p.want_fire = (touch.firing or touch.fire_held) and not blocked
		p.ads = touch.ads_held and not blocked
		p.walk = false
		p.crouch = touch.crouch_held and not blocked
		p.sprint = touch.sprint_held and not blocked
		if fps:
			# First person: a finger dragged across the right half of the screen turns the soldier.
			var look_turn: float = touch.take_look_turn()
			if view3d != null:
				view3d.fp_pitch = clampf(view3d.fp_pitch - touch.take_look_pitch(), -1.2, 1.2)
			if not blocked:
				p.aim = wrapf(p.aim + look_turn, -PI, PI)
		elif touch.aim_active and touch.aim_vec.length() > 0.2:
			# Aim sensitivity: how fast the soldier turns to follow the right stick.
			var turn := 1.0 - exp(-18.0 * Global.joy_aim_sens * delta)
			p.aim = lerp_angle(p.aim, _assist_angle(touch.aim_vec.angle()), turn)
		elif touch.move_vec.length() > 0.3:
			p.aim = lerp_angle(p.aim, touch.move_vec.angle(), 0.2)
	else:
		var mv: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var target: float = (_pointer_world() - p.position).angle()
		p.aim = lerp_angle(p.aim, target, clampf(delta * 40.0 * Global.mouse_sens, 0.0, 1.0))
		p.move_dir = View3D.view_relative(mv, p.aim) if fps_controls() else mv
		p.want_fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not blocked
		p.ads = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not blocked
		p.want_use = Input.is_action_pressed("use") and not blocked
		p.walk = Input.is_action_pressed("walk")
		p.crouch = Input.is_action_pressed("crouch") and not blocked
		p.sprint = Input.is_action_pressed("sprint") and not blocked
		hud.show_score = Input.is_action_pressed("scoreboard") or phase == "match_over"
		if not blocked:
			if Input.is_action_just_pressed("emote"):
				request({"k": "emote"})
			if Input.is_action_just_pressed("grenade"):
				request({"k": "nade"})
			if Input.is_action_just_pressed("reload"):
				request({"k": "reload"})
			if Input.is_action_just_pressed("slot1"):
				request({"k": "slot", "v": 1})
			if Input.is_action_just_pressed("slot2"):
				request({"k": "slot", "v": 2})
			if Input.is_action_just_pressed("slot3"):
				request({"k": "slot", "v": 3})
			if Input.is_action_just_pressed("last_weapon"):
				request({"k": "last"})
	if blocked:
		p.move_dir = Vector2.ZERO
		p.want_fire = false
		p.ads = false
		p.crouch = false
		p.sprint = false
	_update_aim_hints()

## World position under the mouse pointer (pixels). In 3D mode the pointer is cast onto the floor.
func _pointer_world() -> Vector2:
	if view3d != null and Global.view_3d:
		return view3d.screen_to_floor(get_viewport().get_mouse_position())
	return get_global_mouse_position()

## Called every frame for the local player: long-aim line of fire and grenade landing preview.
func _update_aim_hints() -> void:
	_update_aim_guide()
	_update_nade_aim()

## Aim guide: a dashed line of fire while the aim stick is pushed out (long aim) or while
## aim mode is on (the AIM button or right mouse). It brightens as the long aim charges.
func _update_aim_guide() -> void:
	var p = player
	if p == null or not p.alive:
		fx.clear_aim_guide()
		return
	var stick: bool = touch != null and touch.aim_active and touch.aim_vec.length() >= 0.12
	if not stick and not p.ads:
		fx.clear_aim_guide()
		return
	var wd: Dictionary = p.cur_def()
	if wd.kind == "grenade" or wd.kind == "melee":
		fx.clear_aim_guide()
		return
	var k: float = touch.aim_charge() if stick else 1.0
	var dir := Vector2.from_angle(p.aim)
	var reach: float = minf(map.raycast(p.position, dir, 900.0), 900.0)
	var muzzle: Vector2 = p.position + dir * (p.radius + float(wd.len) * 0.85)
	fx.set_aim_guide(muzzle, p.position + dir * reach, k, p.fire_cd > 0.0)

## While FIRE (or the aim stick) is held with a grenade selected, show where it would land.
func _update_nade_aim() -> void:
	var p = player
	if p == null or not p.alive or not p.want_fire or p.grenades.is_empty() or p.blind_t > 0.0 or is_frozen():
		fx.clear_nade_aim()
		return
	var wd: Dictionary = p.cur_def()
	if wd.kind != "grenade":
		fx.clear_nade_aim()
		return
	fx.set_nade_aim(p.position, p.nade_target(wd), float(wd.radius), str(wd.id))

func _use_available(p) -> bool:
	if mode != "bomb" or phase != "live":
		return false
	if p.team == "T" and p.has_bomb and bomb_state == "carried" and map.site_at(p.position) != "":
		return true
	if p.team == "CT" and bomb_state == "planted" and p.position.distance_to(bomb_pos) < 70.0:
		return true
	return false

func use_prompt() -> String:
	if player == null or not player.alive or not _use_available(player):
		return ""
	var key := "HOLD USE" if Global.is_touch() else "HOLD [E]"
	if player.team == "T":
		return key + " TO PLANT THE BOMB"
	return key + " TO DEFUSE"

func _assist_angle(ang: float) -> float:
	if not Global.aim_assist:
		return ang
	var best = null
	var best_diff := deg_to_rad(16.0)
	for e in actors:
		if not e.alive or e.side == player.side or not e.visible:
			continue
		var to: Vector2 = e.position - player.position
		if to.length() > 1000.0:
			continue
		var df := absf(angle_difference(ang, to.angle()))
		if df < best_diff and map.has_los(player.position, e.position):
			best = e
			best_diff = df
	if best != null:
		return lerp_angle(ang, (best.position - player.position).angle(), 0.65)
	return ang

func _unhandled_input(event: InputEvent) -> void:
	if test_mode:
		return
	if event.is_action_pressed("pause"):
		toggle_pause()
	elif event.is_action_pressed("buy"):
		hud.toggle_buy()
	elif event.is_action_pressed("radio"):
		hud.toggle_radio()
	elif event.is_action_pressed("jump"):
		request({"k": "jump"})
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_4 and player != null and player.alive:
		request({"k": "nade"})
	elif event is InputEventMouseButton and event.pressed and player != null and player.alive and Global.last_input == "mouse":
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			request({"k": "swap", "v": -1})
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			request({"k": "swap", "v": 1})

func _on_touch_button(id: String) -> void:
	if id == "view":
		call_deferred("toggle_view_3d")   # after the touch layer has finished this press
		return
	if player == null:
		return
	match id:
		"grenade":
			request({"k": "nade"})
		"emote":
			request({"k": "emote"})
		"cam":
			if view3d != null:
				view3d.cycle_cam()
		"reload":
			request({"k": "reload"})
		"swap":
			request({"k": "swap", "v": 1})
		"jump":
			request({"k": "jump"})
		"buy":
			hud.toggle_buy()
		"score":
			hud.show_score = not hud.show_score
		"pause":
			toggle_pause()
		"radio":
			hud.toggle_radio()
		"lock":
			Global.joy_lock_move = not Global.joy_lock_move
			Global.joy_lock_fire = Global.joy_lock_move
			Global.save_settings()
			var on := "JOYSTICK LOCK" if Global.joy_lock_move else "JOYSTICK LOCK OFF"
			hud.message(on, "Move and fire sticks fixed in place" if Global.joy_lock_move else "Sticks float to your thumb", Color(0.7, 0.9, 1.0), 1.6)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not mp and not paused and phase != "match_over" and not test_mode and hud != null:
			toggle_pause()

## Swipe up / down on touch: one weapon change per swipe, like the mouse wheel.
func _on_touch_swipe(swipe_dir: int) -> void:
	if player == null or not player.alive:
		return
	request({"k": "swap", "v": swipe_dir})

## Android back button: close the top-most panel, otherwise pause / resume.
func _handle_back() -> void:
	if test_mode or hud == null or hud.result_root.visible:
		return
	if hud.confirm_root.visible:
		hud.close_confirm()
	elif hud.buy_root.visible:
		hud.close_buy()
	elif hud.radio_root.visible:
		hud.toggle_radio()
	else:
		toggle_pause()

func toggle_pause() -> void:
	if phase == "match_over" or hud == null or hud.recon_root.visible:
		return
	paused = not paused
	hud.set_paused(paused)
	if paused and touch != null:
		touch.enabled = false
	Global.apply_mouse(paused or hud.is_blocking())

# ------------------------------------------------------- spectator / camera
func spectate_list() -> Array:
	var mine: Array = []
	var other: Array = []
	for a in actors:
		if not a.alive:
			continue
		if player != null and a.team == player.team:
			mine.append(a)
		else:
			other.append(a)
	return mine + other

func spectate_target():
	if player != null and player.alive:
		return player
	if free_cam:
		return null
	var list := spectate_list()
	if list.is_empty():
		return null
	if spec_idx >= 0 and spec_idx < actors.size() and actors[spec_idx].alive:
		return actors[spec_idx]
	spec_idx = actors.find(list[0])
	return list[0]

func cycle_spectate(dir: int) -> void:
	var list := spectate_list()
	if list.is_empty():
		return
	free_cam = false
	var cur := -1
	if spec_idx >= 0 and spec_idx < actors.size():
		cur = list.find(actors[spec_idx])
	var i := posmod(cur + dir, list.size())
	spec_idx = actors.find(list[i])

func toggle_free_cam() -> void:
	if player == null or player.alive:
		return
	free_cam = not free_cam
	if free_cam:
		free_pos = cam_pos

func _update_free_cam(delta: float) -> void:
	if not free_cam or player == null or player.alive:
		return
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch != null and touch.move_vec.length() > 0.1:
		v = touch.move_vec
	free_pos = (free_pos + v * 760.0 * delta).clamp(Vector2.ZERO, map.size_px)

func camera_focus():
	if player != null and player.alive:
		return player
	var t = spectate_target()
	if t != null:
		return t
	return player

func _update_camera(delta: float) -> void:
	var local_alive: bool = player != null and player.alive
	var target_pos: Vector2 = map.size_px * 0.5
	if not local_alive and free_cam:
		cam_pos = free_pos
		target_pos = free_pos
	else:
		var focus = camera_focus()
		if focus != null:
			target_pos = focus.position
			if focus == player and local_alive:
				var look := Vector2.ZERO
				if touch != null and Global.last_input == "touch":
					look = touch.aim_vec * 120.0
				else:
					var m := get_viewport().get_mouse_position() - get_viewport_rect().size * 0.5
					look = m * 0.28 / maxf(camera.zoom.x, 0.1)
				if str(player.cur_def().id) == "awp":
					look *= 2.2
				target_pos += look.limit_length(520.0)
		cam_pos = cam_pos.lerp(target_pos, clampf(delta * 8.0, 0.0, 1.0))
	shake = maxf(0.0, shake - delta * 28.0)
	var zt := Global.zoom_level * (1.22 if (local_alive and player.ads) else 1.0)
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zt, clampf(delta * 6.0, 0.0, 1.0))
	var off := Vector2.ZERO
	if shake > 0.0 and Global.screen_shake:
		off = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	camera.position = cam_pos + off
	Sfx.listener = cam_pos
	if view3d != null and Global.view_3d:
		view3d.sync(actors, player)   # first, so the view knows the local soldier this frame
		_ensure_overlay3d()
		view3d.update_view(cam_pos, local_alive and player.ads, Global.zoom_level)

func _update_visibility(_delta: float) -> void:
	vis_t -= _delta
	for e in actors:
		e.emote_cd = maxf(0.0, e.emote_cd - _delta)
		if e.emote_t > 0.0:
			e.emote_t = maxf(0.0, e.emote_t - _delta)
			e.queue_redraw()
	if vis_t > 0.0:
		return
	vis_t = 0.08
	if player == null:
		return
	if is_ffa():
		for e in actors:
			if e == player or not Global.fog_of_war:
				e.visible = true
			else:
				e.visible = player.position.distance_to(e.position) < 980.0 and map.has_los(player.position, e.position)
		return
	var myteam: String = player.team
	var friend_alive := alive_count(myteam) > 0
	for e in actors:
		if e.team == myteam or not Global.fog_of_war or not friend_alive:
			e.visible = true
			continue
		var seen := false
		for f in actors:
			if f.team != myteam or not f.alive:
				continue
			if f.position.distance_to(e.position) < 980.0 and map.has_los(f.position, e.position):
				seen = true
				break
		e.visible = seen

# ----------------------------------------------------------- menu actions
func restart_match() -> void:
	get_tree().reload_current_scene()

## Menu actions that end a LAN match ask first. Offline ones act at once.
func _confirm_if_mp(title: String, body: String, yes_text: String, action: Callable) -> void:
	if mp:
		hud.show_confirm(title, body, yes_text, action)
	else:
		action.call()

## LEAVE MATCH. A LAN host sends everyone back to the lobby and the room stays open.
## A LAN client goes to the lobby and their seat is removed. No bot takes it.
func request_leave() -> void:
	if not mp:
		quit_to_menu()
	elif is_host:
		_confirm_if_mp("LEAVE MATCH?", "Everyone goes back to the lobby and this match ends. The room stays open.", "LEAVE", func(): Net.return_to_lobby())
	elif Net.is_online_room():
		# Internet match: the game server keeps the seat, and the room stays in the Internet hub for JOIN MATCH.
		_confirm_if_mp("LEAVE MATCH?", "You leave the match. Your seat is kept, so you can JOIN MATCH again from the Internet hub while it runs.", "LEAVE", quit_to_lobby)
	else:
		_confirm_if_mp("LEAVE MATCH?", "You leave the match. Your seat is removed, and no bot takes it.", "LEAVE", quit_to_lobby)

## RETURN TO MAIN MENU. A LAN host closes the room for everyone.
func request_menu() -> void:
	var body := "You leave the match. Your seat is removed, and no bot takes it."
	if mp and is_host:
		body = "The room closes for everyone and the match ends."
	_confirm_if_mp("RETURN TO MAIN MENU?", body, "RETURN", quit_to_menu)

## EXIT GAME closes the whole application.
func request_exit() -> void:
	_confirm_if_mp("EXIT GAME?", "This closes the game. A LAN match ends for you.", "EXIT", _exit_app)

func _exit_app() -> void:
	Net.stop()
	get_tree().quit()

## Leaves a match for the lobby. An Internet match goes back to the Internet hub instead, where the room
## is still shown and JOIN MATCH brings the player back to their seat.
func quit_to_lobby() -> void:
	var online_room := Net.is_online_room()
	Net.stop()
	Global.apply_mouse(true)
	get_tree().change_scene_to_file("res://scenes/online_hub.tscn" if online_room else "res://scenes/lobby.tscn")

func quit_to_menu() -> void:
	Profile.flush()
	Net.stop()
	Global.apply_mouse(true)
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

## Result screen: offline replays the match, a LAN host returns everyone to the lobby.
func play_again() -> void:
	if not mp:
		restart_match()
	elif is_host:
		Net.return_to_lobby()

func reconnect() -> void:
	if Net.is_online_room():
		# Internet match: the seat is kept, so the Internet hub's JOIN MATCH brings the player back.
		quit_to_lobby()
		return
	var err := Net.retry_join()
	if err != "":
		hud.set_recon_status(err)
	else:
		hud.set_recon_status("Reconnecting to %s..." % Net.host_ip)
