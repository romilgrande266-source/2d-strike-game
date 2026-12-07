extends Node2D
## A soldier: local player, network player or bot. Movement, jumps, weapons, reloads,
## network packing and drawing. Drawing is static so previews can reuse it.

const WeaponDB = preload("res://scripts/weapon_db.gd")
const Sprites = preload("res://scripts/sprites.gd")

const BASE_SPEED := 215.0
const ACCEL := 1900.0
const MAX_HP := 100.0
const JUMP_TIME := 0.2
const JUMP_SPEED := 470.0
const JUMP_COOLDOWN := 1.1
const HEAD_OFFSET := 3.5
const HEAD_RADIUS := 6.5
const TEAM_BODY := {"CT": Color(0.22, 0.42, 0.86), "T": Color(0.86, 0.5, 0.17)}
const TEAM_DARK := {"CT": Color(0.1, 0.2, 0.46), "T": Color(0.46, 0.23, 0.07)}
const TEAM_HELM := {"CT": Color(0.14, 0.27, 0.58), "T": Color(0.22, 0.18, 0.14)}
const SKIN := Color(0.92, 0.74, 0.58)

var game
var brain = null
var team := "CT"
var side := "CT"   # hostility key: = team in team modes, unique per soldier in free-for-all
var actor_name := "Bot"
var ctl := "bot"          # bot | local (this machine) | remote (another machine)
var human := false        # true for local and remote players
var is_player := false    # true only for the player sitting at this machine
var peer := 0
var token := ""
var look: Dictionary = {}
var alive := true
var gone := false         # the player left the match: this seat stays empty until the match ends
var hp := MAX_HP
var armor := 0.0
var has_kit := false
var has_bomb := false
var money := 0
var kills := 0
var deaths := 0
var radius := 15.0
var vel := Vector2.ZERO
var aim := 0.0
var move_dir := Vector2.ZERO
var want_fire := false
var want_reload := false
var want_use := false
var walk := false
var ads := false
var crouch := false          # crouched: slower, tighter spread, lower body
var sprint := false         # sprinting: faster, no shooting, no aim
var emote_text := ""
var emote_t := 0.0
var emote_cd := 0.0
var emote_idx := -1
var slots := {}
var cur_slot := 2
var prev_slot := 1
var fire_cd := 0.0
var reload_t := 0.0
var reload_total := 1.0
var bloom := 0.0
var invuln := 0.0
var recoil := 0.0
var flash_t := 0.0
var hit_t := 0.0
var swing_t := 0.0
var phase_walk := 0.0
var use_kind := ""
var use_t := 0.0
var step_t := 0.0
var respawn_t := 0.0
var dead_t := 0.0
var fire_prev := false
var kvel := Vector2.ZERO    # knockback velocity from hits
var rag_vel := Vector2.ZERO  # corpse slide after death
var rag_spin := 0.0
var trail_t := 0.0
var nade_release := false     # a grenade was released and is waiting to be thrown
var jump_t := 0.0
var jump_cd := 0.0
var jump_dir := Vector2.ZERO
var net_target := Vector2.ZERO
var role := ""
var last_hit_by = null
var survived := false
var grenades: Array = []      # carried grenade ids; grenades[0] is the one in slot 4
var blind_t := 0.0            # seconds left blinded by a flashbang (host-side, stops firing)

func setup(g, t: String, n: String, kind: String, p: int, tok: String, lk: Dictionary) -> void:
	game = g
	team = t
	actor_name = n
	ctl = kind
	human = kind != "bot"
	is_player = kind == "local"
	peer = p
	token = tok
	look = lk
	default_loadout()
	net_target = position

# ------------------------------------------------------------------ loadout
func default_loadout() -> void:
	slots = {}
	armor = 0.0
	has_kit = false
	give_weapon("knife")
	give_weapon("glock")
	grenades = []
	cur_slot = 2

func give_weapon(id: String) -> int:
	var wd := WeaponDB.get_def(id)
	var s := int(wd.slot)
	slots[s] = {"id": id, "mag": int(wd.mag), "reserve": int(wd.reserve)}
	if s != 3:
		prev_slot = cur_slot
		cur_slot = s
	reload_t = 0.0
	return s

func refill_ammo() -> void:
	for s in slots:
		var st: Dictionary = slots[s]
		var wd := WeaponDB.get_def(str(st.id))
		st.mag = int(wd.mag)
		st.reserve = int(wd.reserve)

func try_buy(id: String) -> bool:
	if str(WeaponDB.get_def(id).kind) == "grenade":
		return buy_nade(id)
	var price: int = game.price_of(id)
	if money < price:
		return false
	money -= price
	give_weapon(id)
	return true

## Grenades stack by type: one of each kind can be carried at a time.
func buy_nade(id: String) -> bool:
	if grenades.has(id):
		return false
	var price: int = game.price_of(id)
	if money < price:
		return false
	money -= price
	grenades.append(id)
	_sync_nade_slot()
	return true

func buy_armor() -> bool:
	if armor >= 100.0 or money < WeaponDB.ARMOR_PRICE:
		return false
	money -= WeaponDB.ARMOR_PRICE
	armor = 100.0
	return true

## Buys one magazine of reserve ammo for the gun in hand. Free in TDM, like the other items there.
func buy_ammo() -> bool:
	if not slots.has(cur_slot):
		return false
	var st: Dictionary = slots[cur_slot]
	var wd: Dictionary = cur_def()
	if str(wd.get("kind", "")) != "gun":
		return false
	if int(st.reserve) >= int(wd.reserve):
		return false
	var cost := 0 if game.is_tdm_family() else WeaponDB.ammo_price(str(wd.id))
	if money < cost:
		return false
	money -= cost
	st.reserve = mini(int(wd.reserve), int(st.reserve) + int(wd.mag))
	return true

func buy_kit() -> bool:
	if has_kit or team != "CT" or money < WeaponDB.KIT_PRICE:
		return false
	money -= WeaponDB.KIT_PRICE
	has_kit = true
	return true

func cur_state() -> Dictionary:
	return slots[cur_slot]

func cur_def() -> Dictionary:
	return WeaponDB.get_def(str(slots[cur_slot].id))

func primary_id() -> String:
	if slots.has(1):
		return str(slots[1].id)
	return ""

func switch_slot(s: int) -> void:
	if not slots.has(s) or s == cur_slot:
		return
	prev_slot = cur_slot
	cur_slot = s
	reload_t = 0.0
	fire_cd = maxf(fire_cd, 0.3)
	if is_player:
		Sfx.play("ui_click", 0.6)

func cycle_weapon(dir: int) -> void:
	var order := [1, 2, 3, 4]
	var n := order.size()
	var i := order.find(cur_slot)
	for _k in range(n):
		i = (i + dir + n) % n
		if slots.has(order[i]):
			switch_slot(order[i])
			return

## Key 4: select the grenade slot, or step to the next carried grenade if it is already selected.
func select_nade() -> void:
	if grenades.is_empty():
		return
	if cur_slot != 4:
		switch_slot(4)
		return
	grenades.append(grenades.pop_front())
	_sync_nade_slot()

## Keeps slot 4 pointing at the first carried grenade (or removes it when none are left).
func _sync_nade_slot() -> void:
	if grenades.is_empty():
		slots.erase(4)
		if cur_slot == 4:
			cur_slot = 1 if slots.has(1) else 2
	else:
		slots[4] = {"id": str(grenades[0]), "mag": 1, "reserve": 0}

## True when start_reload() would start a reload right now. Clients use it, since they do not run the weapon code.
func can_reload() -> bool:
	if reload_t > 0.0:
		return false
	var wd := cur_def()
	var st := cur_state()
	return not (int(wd.mag) == 0 or int(st.mag) >= int(wd.mag) or int(st.reserve) <= 0)

func start_reload() -> void:
	if reload_t > 0.0:
		return
	var wd := cur_def()
	var st := cur_state()
	if int(wd.mag) == 0 or int(st.mag) >= int(wd.mag) or int(st.reserve) <= 0:
		return
	reload_t = float(wd.reload)
	reload_total = reload_t
	Sfx.play_at("reload", position, 0.7)

func _finish_reload() -> void:
	var wd := cur_def()
	var st := cur_state()
	var take := mini(int(wd.mag) - int(st.mag), int(st.reserve))
	st.mag = int(st.mag) + take
	st.reserve = int(st.reserve) - take

# ------------------------------------------------------------------ state
## Max HP for this soldier.
func max_hp_now() -> float:
	return MAX_HP

func respawn(pos: Vector2, fresh: bool) -> void:
	if gone:
		return  # an empty seat never comes back into the round
	position = pos
	net_target = pos
	alive = true
	hp = max_hp_now()
	vel = Vector2.ZERO
	reload_t = 0.0
	fire_cd = 0.3
	bloom = 0.0
	kvel = Vector2.ZERO
	rag_vel = Vector2.ZERO
	use_kind = ""
	use_t = 0.0
	dead_t = 0.0
	respawn_t = 0.0
	z_index = 5
	visible = true
	has_bomb = false
	move_dir = Vector2.ZERO
	want_fire = false
	want_use = false
	want_reload = false
	ads = false
	jump_t = 0.0
	jump_cd = 0.0
	blind_t = 0.0
	if fresh:
		default_loadout()
	else:
		refill_ammo()
	if not slots.has(cur_slot):
		cur_slot = 2

func take_hit() -> void:
	hit_t = 0.14

func die(hit_dir := Vector2.ZERO, power := 0.0) -> void:
	alive = false
	dead_t = 0.0
	use_kind = ""
	use_t = 0.0
	vel = Vector2.ZERO
	want_fire = false
	want_use = false
	want_reload = false
	move_dir = Vector2.ZERO
	crouch = false
	sprint = false
	z_index = 3
	nade_release = false
	fire_prev = false  # so a fire button still held from before death can't count as a release
	kvel = Vector2.ZERO
	rag_vel = hit_dir.normalized() * power
	rag_spin = randf_range(-7.0, 7.0)
	trail_t = 0.0

## Starts a short hop in the given direction (or the facing direction if still).
func start_jump(dir: Vector2) -> bool:
	if not alive or jump_cd > 0.0 or use_kind != "" or game.is_frozen():
		return false
	jump_t = JUMP_TIME
	jump_cd = JUMP_COOLDOWN
	jump_dir = dir.normalized() if dir.length() > 0.2 else Vector2.from_angle(aim)
	return true

# ------------------------------------------------------------------ update
## Host / offline: full simulation of this soldier.
## Knocked back by a hit: the soldier is pushed away and stopped by walls in move_step().
func kick(dir: Vector2, power: float) -> void:
	if not alive or dir == Vector2.ZERO:
		return
	kvel = (kvel + dir.normalized() * power).limit_length(360.0)

## A killed soldier keeps its momentum and slides to a stop, leaving a blood trail.
## Slides a body by step, one axis at a time. An axis that runs into a wall bounces back
## a little and loses its speed, so the body slides along the wall instead of pinning to it.
## Returns the new velocity.
func _slide(step: Vector2, v: Vector2) -> Vector2:
	var out := v
	var want := Vector2(position.x + step.x, position.y)
	var got: Vector2 = game.map.resolve_circle(want, radius)
	if absf(got.x - want.x) > 0.25:
		out.x = -v.x * 0.1
	position = got
	want = Vector2(position.x, position.y + step.y)
	got = game.map.resolve_circle(want, radius)
	if absf(got.y - want.y) > 0.25:
		out.y = -v.y * 0.1
	position = got
	return out

## A killed soldier keeps its momentum and glides to a stop (ease-out, so it never halts
## abruptly), sliding along walls and leaving a blood trail.
func _tick_ragdoll(delta: float) -> void:
	if rag_vel.length_squared() < 1.0:
		rag_vel = Vector2.ZERO
		return
	rag_vel = _slide(rag_vel * delta, rag_vel)
	rag_vel *= exp(-3.2 * delta)
	rag_spin = move_toward(rag_spin, 0.0, 5.0 * delta)
	aim += rag_spin * delta
	trail_t -= delta
	if trail_t <= 0.0 and rag_vel.length() > 30.0 and game.fx != null:
		trail_t = 0.06
		game.fx.blood_trail(position)
	queue_redraw()

func tick(delta: float) -> void:
	if not alive:
		dead_t += delta
		_tick_ragdoll(delta)
		return
	invuln = maxf(0.0, invuln - delta)
	hit_t = maxf(0.0, hit_t - delta)
	flash_t = maxf(0.0, flash_t - delta)
	recoil = maxf(0.0, recoil - delta * 9.0)
	swing_t = maxf(0.0, swing_t - delta)
	fire_cd = maxf(0.0, fire_cd - delta)
	bloom = maxf(0.0, bloom - delta * 6.0)
	jump_cd = maxf(0.0, jump_cd - delta)
	blind_t = maxf(0.0, blind_t - delta)
	move_step(delta, true)
	var wd := cur_def()
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			reload_t = 0.0
			_finish_reload()
	elif want_reload:
		start_reload()
	var edge := want_fire and not fire_prev
	var released := fire_prev and not want_fire
	fire_prev = want_fire
	if wd.kind == "grenade":
		# Grenades: hold FIRE (or push the aim stick) to aim, release to throw.
		if released:
			nade_release = true
		if nade_release and not game.is_frozen():
			_try_throw_nade(wd)
		return
	nade_release = false
	if want_fire and not game.is_frozen():
		_try_fire(edge, wd)

## Movement shared by the host (footsteps on) and client prediction (footsteps off).
func move_step(delta: float, footsteps: bool) -> void:
	jump_t = maxf(0.0, jump_t - delta)
	var wd := cur_def()
	var speed_cap := BASE_SPEED * float(wd.speed)
	if walk:
		speed_cap *= 0.5
	if ads:
		speed_cap *= 0.8
	if sprint:
		speed_cap = BASE_SPEED * float(wd.speed) * 1.45
	elif crouch:
		speed_cap *= 0.5
	var want := Vector2.ZERO
	if jump_t > 0.0:
		want = jump_dir * JUMP_SPEED
	elif not game.is_frozen() and use_kind == "":
		want = move_dir.limit_length(1.0) * speed_cap
	vel = vel.move_toward(want, ACCEL * delta)
	if kvel.length_squared() > 1.0:
		kvel = _slide(kvel * delta, kvel)
		kvel = kvel.move_toward(Vector2.ZERO, 520.0 * delta)
	else:
		kvel = Vector2.ZERO
	if vel.length_squared() > 1.0:
		position += vel * delta
		position = game.map.resolve_circle(position, radius)
		phase_walk += vel.length() * delta * 0.05
		if footsteps and vel.length() > 110.0 and not walk and jump_t <= 0.0:
			step_t -= delta
			if step_t <= 0.0:
				step_t = 0.36
				Sfx.play_at("step", position, 0.35)
				game.make_noise(position, 300.0, side)

func _try_fire(edge: bool, wd: Dictionary) -> void:
	if reload_t > 0.0 or fire_cd > 0.0:
		return
	if blind_t > 0.0:
		return
	if wd.kind == "melee":
		fire_cd = float(wd.interval)
		swing_t = 0.22
		game.melee_attack(self, wd)
		return
	# Semi-auto guns need one press per shot; touch players keep hold-to-fire.
	var click_only := human and (not is_player or not Global.is_touch())
	if not bool(wd.auto) and click_only and not edge:
		return
	var st := cur_state()
	if int(st.mag) <= 0:
		if int(st.reserve) > 0:
			start_reload()
		else:
			fire_cd = 0.3
			if is_player:
				Sfx.play("empty", 0.7)
		return
	st.mag = int(st.mag) - 1
	fire_cd = float(wd.interval)
	var spread := float(wd.spread) + bloom + float(wd.move_pen) * clampf(vel.length() / BASE_SPEED, 0.0, 1.0)
	if ads:
		spread *= 0.5
	if crouch:
		spread *= 0.7
	bloom = minf(bloom + float(wd.bloom), float(wd.bloom_max))
	var dir := Vector2.from_angle(aim)
	var muzzle := position + dir * (radius + float(wd.len) * 0.85)
	for _i in range(int(wd.pellets)):
		var ang := aim + deg_to_rad(randf_range(-spread, spread))
		game.fire_shot(self, muzzle, ang, wd)
	recoil = 1.0
	flash_t = 0.06
	game.fx.casing(position + dir * radius, aim, int(wd.pellets) > 1)
	game.make_noise(position, float(wd.noise), side)
	if is_player:
		game.add_shake(float(wd.kick))
		Global.vibrate(15)
	if int(st.mag) == 0 and int(st.reserve) > 0:
		start_reload()

## Where a grenade thrown along the aim line now would land (short of walls).
func nade_target(wd: Dictionary) -> Vector2:
	var dir := Vector2.from_angle(aim)
	var wall_d: float = game.map.raycast(position, dir, float(wd.range))
	var land := maxf(wall_d - 6.0, radius + 4.0)
	return position + dir * land

## Throws the selected grenade along the aim line.
func _throw_nade(wd: Dictionary) -> void:
	if grenades.is_empty() or str(grenades[0]) != str(wd.id):
		return
	grenades.pop_front()
	fire_cd = float(wd.interval)
	var dir := Vector2.from_angle(aim)
	game.throw_grenade(self, str(wd.id), position + dir * (radius + 4.0), nade_target(wd))
	_sync_nade_slot()

## Throws on release. If the grenade cannot go yet (cooldown or reload), the release waits.
func _try_throw_nade(wd: Dictionary) -> void:
	if blind_t > 0.0:
		nade_release = false
		return
	if reload_t > 0.0 or fire_cd > 0.0:
		return
	nade_release = false
	_throw_nade(wd)

# ----------------------------------------------------------------- network
## Compact state the host sends each snapshot. Indices are read by net_apply().
func net_pack() -> Array:
	var sl: Array = []
	for k in [1, 2, 3]:
		if slots.has(k):
			var st: Dictionary = slots[k]
			sl.append([str(st.id), int(st.mag), int(st.reserve)])
		else:
			sl.append(["", 0, 0])
	var use_code := 0
	if use_kind == "plant":
		use_code = 1
	elif use_kind == "defuse":
		use_code = 2
	return [position.x, position.y, aim, vel.x, vel.y, hp, armor, 1 if alive else 0,
		1 if has_bomb else 0, 1 if has_kit else 0, cur_slot, reload_t, reload_total,
		use_code, use_t, kills, deaths, money, flash_t, hit_t, swing_t, recoil,
		respawn_t, jump_t, bloom, 1 if ads else 0, invuln, sl, ",".join(PackedStringArray(grenades)), 1 if crouch else 0, 1 if sprint else 0]

## Client: apply one packed state. The local player keeps its own aim and predicted
## position; the host's position is only used as a correction target.
func net_apply(d: Array, is_local: bool) -> void:
	alive = int(d[7]) == 1
	z_index = 5 if alive else 3
	hp = float(d[5])
	armor = float(d[6])
	has_bomb = int(d[8]) == 1
	has_kit = int(d[9]) == 1
	cur_slot = int(d[10])
	reload_t = float(d[11])
	reload_total = maxf(float(d[12]), 0.01)
	var uc := int(d[13])
	use_kind = "" if uc == 0 else ("plant" if uc == 1 else "defuse")
	use_t = float(d[14])
	kills = int(d[15])
	deaths = int(d[16])
	money = int(d[17])
	flash_t = float(d[18])
	hit_t = float(d[19])
	swing_t = float(d[20])
	recoil = float(d[21])
	respawn_t = float(d[22])
	jump_t = float(d[23])
	bloom = float(d[24])
	ads = int(d[25]) == 1
	invuln = float(d[26])
	var sl: Array = d[27]
	slots = {}
	for i in range(3):
		var e: Array = sl[i]
		if str(e[0]) != "":
			slots[i + 1] = {"id": str(e[0]), "mag": int(e[1]), "reserve": int(e[2])}
	grenades = []
	if d.size() > 28:
		for g in str(d[28]).split(",", false):
			grenades.append(str(g))
	if d.size() > 30:
		crouch = int(d[29]) == 1
		sprint = int(d[30]) == 1
	_sync_nade_slot()
	net_target = Vector2(float(d[0]), float(d[1]))
	if not is_local:
		aim = float(d[2])
		vel = Vector2(float(d[3]), float(d[4]))

# ----------------------------------------------------------------- drawing
func _draw() -> void:
	if not alive:
		_draw_dead()
		return
	var moving := clampf(vel.length() / BASE_SPEED, 0.0, 1.0)
	var lift := 0.0
	if jump_t > 0.0:
		lift = sin((1.0 - jump_t / JUMP_TIME) * PI) * 10.0
	var rl := -1.0
	if reload_t > 0.0:
		rl = 1.0 - reload_t / reload_total
	draw_soldier(self, look, team, radius, cur_def(), aim, {"moving": moving, "walk": phase_walk,
		"recoil": recoil, "flash": flash_t, "swing": swing_t, "reload": rl, "bomb": has_bomb,
		"hit": hit_t, "ring": is_player, "lift": lift, "scale": 0.8 if crouch else 1.0})
	var font := ThemeDB.fallback_font
	var plate_w: float = font.get_string_size(actor_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
	draw_rect(Rect2(-plate_w * 0.5, -radius - 33, plate_w, 16), Color(0, 0, 0, 0.55))
	draw_string(font, Vector2(-40, -radius - 21), actor_name, HORIZONTAL_ALIGNMENT_CENTER, 80, 13, Color(0.91, 0.89, 0.82))
	var bw := 34.0
	draw_rect(Rect2(-bw * 0.5, -radius - 14, bw, 4), Color(0, 0, 0, 0.6))
	var f := clampf(hp / MAX_HP, 0.0, 1.0)
	var hp_col := Color(0.91, 0.89, 0.82) if f > 0.3 else Color(0.78, 0.26, 0.18)
	draw_rect(Rect2(-bw * 0.5, -radius - 14, bw * f, 4), hp_col)
	if armor > 0.0:
		draw_rect(Rect2(-bw * 0.5, -radius - 10, bw * armor / 100.0, 2), Color(0.5, 0.7, 1.0))
	if emote_t > 0.0 and emote_text != "":
		var ef := ThemeDB.fallback_font
		var em_tex := _emote_tex()
		var icon_w := 20.0 if em_tex != null else 0.0
		var ew := ef.get_string_size(emote_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 14.0 + icon_w
		var ey := -radius - 40.0
		draw_rect(Rect2(-ew * 0.5, ey - 12.0, ew, 18.0), Color(0, 0, 0, 0.6))
		if em_tex != null:
			draw_texture_rect(em_tex, Rect2(-ew * 0.5 + 3.0, ey - 11.0, 18.0, 17.0), false)
		draw_string(ef, Vector2(-ew * 0.5 + 7.0 + icon_w, ey + 1.0), emote_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1))

## Silhouette from the art sheet for the emote in progress. The five emotes in game.gd
## (EMOTE_TEXT) have one each, in the same order; null when there is none.
func _emote_tex() -> Texture2D:
	if emote_idx < 0 or emote_idx > 4:
		return null
	return Sprites.tex("emotes/emote_%02d.png" % (emote_idx + 1))

func _draw_dead() -> void:
	var c_body: Color = look.get("body", TEAM_BODY[team])
	var flail := clampf(rag_vel.length() / 400.0, 0.0, 1.0) * sin(dead_t * 14.0) * 0.35
	draw_set_transform(Vector2.ZERO, aim, Vector2.ONE)
	draw_circle(Vector2.ZERO, radius * 1.3, Color(0.4, 0.02, 0.02, 0.5))
	# sprawled arms and legs, flailing while the body is still sliding
	for side in [-1.0, 1.0]:
		for reach in [1.9, 2.7]:
			var ang: float = side * (reach + flail)
			draw_line(Vector2.from_angle(ang) * radius * 0.3, Vector2.from_angle(ang) * radius * 1.7, c_body.darkened(0.6), 6.0)
	draw_circle(Vector2.ZERO, radius - 1.0, c_body.darkened(0.55))
	draw_circle(Vector2(2, 0), 7.0, SKIN.darkened(0.35))
	draw_line(Vector2(-6, -6), Vector2(6, 6), Color(0, 0, 0, 0.5), 2.0)
	draw_line(Vector2(-6, 6), Vector2(6, -6), Color(0, 0, 0, 0.5), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(ThemeDB.fallback_font, Vector2(-40, -radius - 6), actor_name, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 1, 1, 0.4))

## Weapon with the gun skin of this soldier's look applied (colours only).
static func skin_def(wd: Dictionary, lk: Dictionary) -> Dictionary:
	var g: Dictionary = lk.get("gun", {})
	if not g.has(str(wd.id)):
		return wd
	var sk: Dictionary = g[str(wd.id)]
	var out := wd.duplicate()
	out["color"] = sk.col
	out["furniture"] = sk.fur
	out["tracer"] = sk.tracer
	return out

## Draws a complete soldier. o keys (all optional): moving, walk, recoil, flash,
## swing, reload (0..1 or -1), bomb, hit, ring, lift, scale, pos.
static func draw_soldier(ci: CanvasItem, lk: Dictionary, team: String, radius: float, wd0: Dictionary, aim: float, o: Dictionary) -> void:
	var c_body: Color = lk.get("body", TEAM_BODY[team])
	var c_dark: Color = lk.get("dark", TEAM_DARK[team])
	var c_helm: Color = lk.get("helm", TEAM_HELM[team])
	var skin: Color = lk.get("skin", SKIN)
	var S := Vector2.ONE * float(o.get("scale", 1.0))
	var base: Vector2 = o.get("pos", Vector2.ZERO)
	var off := base + Vector2(0.0, -float(o.get("lift", 0.0))) * S.x
	var moving := float(o.get("moving", 0.0))
	var wd := skin_def(wd0, lk)
	ci.draw_set_transform(base, 0.0, S)
	ci.draw_circle(Vector2(3, 5), radius, Color(0, 0, 0, 0.25))
	if bool(o.get("ring", false)):
		ci.draw_arc(Vector2(0, -float(o.get("lift", 0.0))), radius + 4.0, 0.0, TAU, 28, Color(1, 0.95, 0.4, 0.8), 2.0)
	ci.draw_set_transform(off, aim, S)
	var sw := sin(float(o.get("walk", 0.0))) * 8.0 * moving
	ci.draw_circle(Vector2(sw, 9), 5.5, c_dark)
	ci.draw_circle(Vector2(-sw, -9), 5.5, c_dark)
	ci.draw_circle(Vector2.ZERO, radius, c_dark)
	ci.draw_circle(Vector2.ZERO, radius - 2.0, c_body)
	ci.draw_rect(Rect2(-radius + 1.0, -8.0, 7.0, 16.0), c_dark)
	if bool(o.get("bomb", false)):
		ci.draw_rect(Rect2(-radius + 2.0, -5.0, 5.0, 10.0), Color(0.85, 0.15, 0.12))
	var rl := float(o.get("reload", -1.0))
	var tilt := sin(rl * PI) * 0.8 if rl >= 0.0 else 0.0
	_draw_weapon(ci, wd, c_body, c_dark, radius, float(o.get("recoil", 0.0)), float(o.get("flash", 0.0)), float(o.get("swing", 0.0)), skin, off, aim + tilt, S)
	if rl >= 0.0:
		ci.draw_set_transform(off, aim, S)
		var mag_y: float = radius * 0.9 + sin(rl * PI) * 3.0
		ci.draw_rect(Rect2(-3.0, mag_y, 6.0, 9.0), Color(0.55, 0.6, 0.58))
	ci.draw_set_transform(off, aim, S)
	ci.draw_circle(Vector2.ZERO, 9.0, c_helm)
	ci.draw_circle(Vector2(3.5, 0), 5.2, skin)
	ci.draw_rect(Rect2(4.0, -4.5, 3.0, 9.0), Color(0.1, 0.1, 0.12, 0.7))
	_draw_accessory(ci, lk, team, radius, c_helm)
	var hit := float(o.get("hit", 0.0))
	if hit > 0.0:
		ci.draw_circle(Vector2.ZERO, radius, Color(1, 1, 1, 0.55 * hit / 0.14))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _draw_accessory(ci: CanvasItem, lk: Dictionary, team: String, radius: float, c_helm: Color) -> void:
	var acc := str(lk.get("acc", "visor"))
	var ac: Color = lk.get("acc_col", Color(0.4, 0.9, 1.0))
	match acc:
		"visor":
			ci.draw_rect(Rect2(4.0, -4.5, 3.0, 9.0), ac)
		"helmet":
			ci.draw_arc(Vector2.ZERO, 10.5, 0.0, TAU, 24, c_helm.darkened(0.25), 2.5)
			ci.draw_rect(Rect2(4.0, -4.5, 3.0, 9.0), Color(0.1, 0.1, 0.12, 0.85))
		"cap":
			ci.draw_rect(Rect2(3.0, -6.0, 8.0, 12.0), ac)
			ci.draw_rect(Rect2(-7.0, -5.0, 6.0, 10.0), c_helm.darkened(0.2))
		"mask":
			ci.draw_circle(Vector2(2.0, 0), 7.0, ac)
			ci.draw_rect(Rect2(5.5, -2.0, 4.0, 2.2), Color(0.9, 0.9, 0.95))
		"bandana":
			ci.draw_rect(Rect2(-9.0, -2.5, 8.0, 5.0), ac)
			ci.draw_rect(Rect2(4.0, -4.5, 3.0, 9.0), Color(0.1, 0.1, 0.12, 0.7))
		"beard":
			ci.draw_arc(Vector2(3.0, 0), 5.5, 0.4 * PI, 1.6 * PI, 12, ac, 4.0)

static func _draw_weapon(ci: CanvasItem, wd: Dictionary, c_body: Color, c_dark: Color, radius: float, recoil: float, flash_t: float, swing_t: float, skin: Color, off: Vector2, rot: float, S: Vector2) -> void:
	var kx := -recoil * (2.0 + float(wd.kick) * 1.8)
	var wlen := float(wd.len)
	var id := str(wd.id)
	var col: Color = wd.color
	var fur: Color = wd.furniture
	if id == "knife":
		if swing_t > 0.0:
			var p := 1.0 - swing_t / 0.22
			var ang := lerpf(-1.1, 1.1, p)
			ci.draw_set_transform(off, rot + ang, S)
			ci.draw_arc(Vector2.ZERO, radius + wlen + 6.0, -0.35, 0.35, 8, Color(1, 1, 1, 0.65 * (1.0 - p)), 4.0)
			ci.draw_line(Vector2(radius, 8), Vector2(radius + wlen + 12.0, 4), col, 3.5)
			ci.draw_circle(Vector2(radius + 2, 8), 4.4, skin)
			ci.draw_circle(Vector2(radius + 2, -8), 4.4, skin)
			return
		ci.draw_set_transform(off, rot, S)
		ci.draw_line(Vector2(radius - 2, -9), Vector2(radius + 2, -5), c_body, 6.0)
		ci.draw_line(Vector2(radius - 2, 9), Vector2(radius + 3, 7), c_body, 6.0)
		ci.draw_line(Vector2(radius + 2, 7), Vector2(radius + wlen, 7), col, 3.5)
		ci.draw_line(Vector2(radius + 1, 7), Vector2(radius + 6, 7), fur, 5.0)
		ci.draw_circle(Vector2(radius + 2, 7), 4.4, skin)
		ci.draw_circle(Vector2(radius + 2, -5), 4.4, skin)
		return
	ci.draw_set_transform(off, rot, S)
	var th := float(wd.thick)
	var x0 := radius - 4.0 + kx
	var x1 := radius + wlen + kx
	var is_pistol := id == "glock" or id == "deagle"
	var rear_hand := Vector2(radius + 3.0 + kx, 2.5 if is_pistol else 4.0)
	var fore_hand := Vector2(radius + 5.0 + kx, -2.5) if is_pistol else Vector2(radius + wlen * 0.62 + kx, -3.0)
	ci.draw_line(Vector2(2, 10), rear_hand, c_dark, 7.0)
	ci.draw_line(Vector2(2, 10), rear_hand, c_body, 5.0)
	ci.draw_line(Vector2(2, -10), fore_hand, c_dark, 7.0)
	ci.draw_line(Vector2(2, -10), fore_hand, c_body, 5.0)
	ci.draw_rect(Rect2(x0, -th * 0.5, x1 - x0, th), col)
	if not is_pistol:
		ci.draw_rect(Rect2(x0 - 4.0, -th * 0.5 - 1.0, (x1 - x0) * 0.32, th + 2.0), fur)
		ci.draw_rect(Rect2(x0 + (x1 - x0) * 0.55, -th * 0.5 - 1.0, (x1 - x0) * 0.3, th + 2.0), fur)
		if id != "shotgun" and id != "awp":
			ci.draw_rect(Rect2(x0 + (x1 - x0) * 0.42, th * 0.5, 4.5, 6.0), col.darkened(0.2))
	if id == "awp":
		ci.draw_rect(Rect2(x0 + (x1 - x0) * 0.35, -th * 0.5 - 3.5, (x1 - x0) * 0.3, 3.0), Color(0.05, 0.05, 0.06))
	ci.draw_circle(rear_hand, 4.2, skin)
	ci.draw_circle(fore_hand, 4.2, skin)
	if flash_t > 0.0:
		var fx_x := x1 + 3.0
		var s := 7.0 + float(wd.kick) * 3.0
		var pts := PackedVector2Array()
		for i in range(10):
			var a := TAU * float(i) / 10.0
			var rr := s if i % 2 == 0 else s * 0.4
			pts.append(Vector2(fx_x + cos(a) * rr * 1.4, sin(a) * rr))
		ci.draw_colored_polygon(pts, Color(1.0, 0.82, 0.3, 0.95))
		ci.draw_circle(Vector2(fx_x, 0), s * 0.35, Color(1, 1, 0.9))
