extends RefCounted
## Bot AI for 2D Strike.
##
## Perception  : field-of-view + line-of-sight vision, hearing of gunshots/footsteps,
##               instant awareness of whoever shoots them.
## Combat      : reaction time, aim error, burst fire, strafing, counter-strafing,
##               distance keeping per weapon and weapon swapping.
## Survival    : retreat to cover (tiles hidden from the threat), reload, peek again.
## Objectives  : T carrier plants, escorts hold angles, post-plant guards;
##               CT guards sites, rotates on callouts and retakes with a designated
##               defuser covered by teammates; TDM roaming; follow-the-player buddies.
## Teamwork    : enemy callouts shared with teammates (difficulty dependent).

const WeaponDB = preload("res://scripts/weapon_db.gd")

var a                      # Actor
var g                      # Game
var d: Dictionary          # difficulty parameters

var state := "objective"   # objective | combat | cover | hunt
var target = null
var target_seen := 99.0
var last_known := Vector2.ZERO
var has_last := false
var hunt_wait := 0.0
var hunt_total := 0.0
var react_t := 0.0
var perceive_t := 0.0
var decide_t := 0.0
var aim_goal := 0.0
var aim_set := false
var aim_off := 0.0
var aim_off_t := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var strafing := false
var burst_on := false
var burst_t := 0.0
var path := PackedVector2Array()
var path_i := 0
var path_goal := Vector2(-9999.0, -9999.0)
var repath_t := 0.0
var cover_pos := Vector2.ZERO
var cover_t := 0.0
var hold_pos := Vector2.ZERO
var has_hold := false
var hold_t := 0.0
var spot := Vector2.ZERO
var has_spot := false
var spot_for := ""
var look_dir := 0.0
var look_t := 0.0
var stuck_t := 0.0
var last_pos := Vector2.ZERO
var stuck_check := 0.0
var side_t := 0.0
var side_dir := Vector2.ZERO
var pending_callout := false
var callout_pos := Vector2.ZERO
var callout_delay := 0.0
var callout_cool := 0.0
var goal := Vector2.ZERO
var has_goal := false
var wait_t := 0.0
var weapon_t := 0.0
var nade_cd := 0.0           # seconds until a bot may consider another grenade
var following := false

func setup(actor, game) -> void:
	a = actor
	g = game
	_load_difficulty()
	perceive_t = randf() * 0.1
	last_pos = a.position
	look_dir = a.aim
	aim_goal = a.aim

## Difficulty parameters. In bomb mode the attacking side gets a small handicap
## because it arrives as one pack against a split defence.
func _load_difficulty() -> void:
	d = Global.diff().duplicate()
	if g.mode == "bomb" and a.team == "T":
		d.reaction = float(d.reaction) * 1.2
		d.aim_err = float(d.aim_err) * 1.1
	_apply_personality()

## Personality multipliers on the difficulty table. Aggressive pushes and holds less cover;
## Defensive holds cover and keeps distance; Tactical and Support share more intel;
## Balanced changes nothing.
const PERSONALITY_MODS := {
	"aggressive": {"cover": 0.45, "strafe": 1.25, "reaction": 0.9, "aim_err": 1.05, "share": 0.9},
	"defensive": {"cover": 1.25, "strafe": 0.7, "reaction": 1.05, "aim_err": 0.95, "share": 1.0},
	"tactical": {"cover": 1.0, "strafe": 0.9, "reaction": 1.0, "aim_err": 0.9, "share": 1.35},
	"balanced": {},
	"support": {"cover": 1.1, "strafe": 0.8, "reaction": 1.0, "aim_err": 1.0, "share": 1.6},
}

func _apply_personality() -> void:
	var mods: Dictionary = PERSONALITY_MODS.get(Global.bot_personality, {})
	for k in mods:
		d[k] = float(d[k]) * float(mods[k])
	d.cover = clampf(float(d.cover), 0.0, 1.0)
	d.strafe = clampf(float(d.strafe), 0.0, 1.0)
	d.share = clampf(float(d.share), 0.0, 1.0)
	d.reaction = maxf(float(d.reaction), 0.05)
	d.aim_err = maxf(float(d.aim_err), 0.5)
	# Fixed spread per bot: the same bot always gets the same nudge, so the squad varies.
	var idx: int = g.actor_index(a)
	d.reaction = float(d.reaction) * (1.0 + 0.06 * sin(float(idx) * 2.3))
	d.aim_err = float(d.aim_err) * (1.0 + 0.05 * cos(float(idx) * 1.7))

func reset_round() -> void:
	_load_difficulty()
	state = "objective"
	target = null
	target_seen = 99.0
	has_last = false
	has_hold = false
	has_spot = false
	spot_for = ""
	has_goal = false
	pending_callout = false
	burst_on = false
	following = false
	path = PackedVector2Array()
	path_i = 0
	wait_t = randf() * 0.6
	look_dir = a.aim
	aim_goal = a.aim
	last_pos = a.position
	stuck_t = 0.0

# ------------------------------------------------------------------- buying
## Bots spend spare money on a grenade from the shop, the way a player would.
## How likely they are to buy one depends on the difficulty's tactics level.
func _buy_nades() -> void:
	if a.grenades.size() >= 2 or a.money < 200:
		return
	var chance: float = 0.3 + 0.2 * float(d.tactics)
	if randf() > chance:
		return
	var choices: Array = ["he", "smoke", "flash"]
	choices.shuffle()
	for id in choices:
		if a.buy_nade(str(id)):
			return

## Bots throw the grenades they carry at an enemy they can see, at a sensible range.
## How often they do depends on the difficulty's tactics level.
func _maybe_throw_nade(delta: float) -> void:
	nade_cd = maxf(0.0, nade_cd - delta)
	if nade_cd > 0.0 or a.grenades.is_empty() or a.blind_t > 0.0 or a.fire_cd > 0.0:
		return
	var e = target
	if e == null or not is_instance_valid(e) or not e.alive or target_seen > 0.4:
		return
	var to: Vector2 = e.position - a.position
	var dist := to.length()
	if dist < 170.0 or dist > 430.0:
		return
	nade_cd = 1.5 + randf() * 2.0
	var use: float = 0.2 + 0.2 * float(d.tactics)
	if randf() > use:
		return
	a.aim = to.angle()
	a._throw_nade(WeaponDB.get_def(str(a.grenades[0])))

func buy() -> void:
	if g.is_tdm_family():
		_tdm_loadout()
		_buy_nades()
		return
	var m: int = a.money
	var had_primary: bool = a.slots.has(1)
	if not had_primary:
		var choice := ""
		if m >= 5400 and int(d.tactics) >= 2 and g.count_primary(a.team, "awp") < 1 and randf() < 0.45:
			choice = "awp"
		elif m >= 3100:
			choice = "m4a1" if randf() < 0.5 else "ak47"
		elif m >= 2700:
			choice = "ak47"
		elif m >= 1500:
			choice = "mp5" if randf() < 0.6 else "shotgun"
		elif m >= 1200:
			choice = "shotgun"
		if choice != "":
			a.try_buy(choice)
		elif m >= 700 and randf() < 0.6:
			a.try_buy("deagle")
	if a.team == "CT":
		a.armor = maxf(a.armor, 60.0)   # defenders start with light kevlar
	elif a.money >= 650:
		a.buy_armor()
	if a.team == "CT" and g.mode == "bomb" and a.money >= 400:
		a.buy_kit()
	_buy_nades()
	if a.slots.has(1):
		a.cur_slot = 1
	else:
		a.cur_slot = 2

func _tdm_loadout() -> void:
	var pool: Array = ["mp5", "shotgun", "deagle", "ak47"]
	match int(d.tactics):
		1: pool = ["mp5", "shotgun", "ak47", "m4a1", "deagle", "ump45", "nova", "usp"]
		2: pool = ["ak47", "m4a1", "m4a1", "mp5", "awp", "famas", "galil", "p90"]
		3: pool = ["ak47", "m4a1", "m4a1", "awp", "ak47", "aug", "sg553", "scout", "g3sg1"]
	var w: String = pool.pick_random()
	if w == "awp" and g.count_primary(a.team, "awp") >= 1:
		w = "m4a1"
	a.give_weapon(w)
	a.armor = 100.0
	a.cur_slot = 1 if a.slots.has(1) else 2

# --------------------------------------------------------------- main update
func update(delta: float) -> void:
	a.move_dir = Vector2.ZERO
	a.want_fire = false
	a.want_reload = false
	a.want_use = false
	a.walk = false
	aim_set = false
	repath_t -= delta
	if g.phase != "live":
		_look_around(delta)
		_apply_aim(delta)
		return
	target_seen += delta
	react_t = maxf(0.0, react_t - delta)
	perceive_t -= delta
	if perceive_t <= 0.0:
		perceive_t = 0.09 + randf() * 0.03
		_perceive()
	_process_callout(delta)
	_manage_weapon()
	_maybe_throw_nade(delta)
	_choose_state(delta)
	match state:
		"combat":
			_state_combat(delta)
		"cover":
			_state_cover(delta)
		"hunt":
			_state_hunt(delta)
		_:
			_state_objective(delta)
	_separation()
	_unstick(delta)
	_apply_aim(delta)

# --------------------------------------------------------------- perception
func _perceive() -> void:
	var best = null
	var best_d := INF
	var fov := deg_to_rad(float(d.fov))
	var sight := float(d.sight)
	for e in g.actors:
		if not e.alive or e.side == a.side:
			continue
		var dist: float = a.position.distance_to(e.position)
		if dist > sight:
			continue
		var to: Vector2 = e.position - a.position
		if dist > 150.0 and absf(angle_difference(a.aim, to.angle())) > fov:
			continue
		if not g.map.has_los(a.position, e.position) or g.in_smoke(e.position):
			continue
		if dist < best_d:
			best = e
			best_d = dist
	if best != null:
		if target != best:
			if target == null or not target.alive or target_seen > 1.0:
				react_t = float(d.reaction) * randf_range(0.8, 1.2)
			target = best
		target_seen = 0.0
		last_known = best.position
		has_last = true
		g.share_enemy(a, best)

func on_noise(pos: Vector2) -> void:
	if not a.alive or g.phase != "live":
		return
	if state == "combat" or state == "cover" or a.use_kind != "":
		return
	if target != null and target_seen < 1.0:
		return
	var chance := 0.25 + 0.2 * float(d.tactics)
	if randf() > chance:
		look_dir = (pos - a.position).angle()
		look_t = 1.0
		return
	if g.mode == "bomb" and a.team == "CT" and has_hold and a.position.distance_to(pos) > 420.0:
		look_dir = (pos - a.position).angle()
		look_t = 1.0
		return
	last_known = pos + Vector2(randf_range(-50, 50), randf_range(-50, 50))
	has_last = true
	hunt_wait = 0.0
	hunt_total = 0.0
	state = "hunt"

func on_callout(pos: Vector2, _spotter) -> void:
	if not a.alive or g.phase != "live":
		return
	if pending_callout:
		callout_pos = pos
		return
	if callout_cool > 0.0:
		return
	if randf() > float(d.share):
		callout_cool = 1.5
		return
	callout_pos = pos
	callout_delay = (1.0 - float(d.share)) * 1.2 + 0.1
	pending_callout = true

func _process_callout(delta: float) -> void:
	callout_cool = maxf(0.0, callout_cool - delta)
	if not pending_callout:
		return
	callout_delay -= delta
	if callout_delay > 0.0:
		return
	pending_callout = false
	callout_cool = 2.0
	if state == "combat" or state == "cover" or a.use_kind != "":
		return
	if target != null and target_seen < 1.0:
		return
	if g.mode == "bomb" and a.team == "CT" and g.bomb_state != "planted":
		# Defenders rotate to the threatened site and hold angles as a group
		# instead of running into the attackers one by one.
		var best_site := ""
		var best_d := INF
		for k in g.map.sites:
			var dd: float = (g.map.sites[k] as Rect2).get_center().distance_to(callout_pos)
			if dd < best_d:
				best_d = dd
				best_site = str(k)
		if int(d.tactics) >= 1 and best_site != "" and best_d < 1000.0:
			if str(g.ct_assign.get(a, "")) != best_site:
				g.ct_assign[a] = best_site
				has_hold = false
		look_dir = (callout_pos - a.position).angle()
		look_t = 1.0
		return
	last_known = callout_pos
	has_last = true
	hunt_wait = 0.0
	hunt_total = 0.0
	state = "hunt"

func on_damaged(attacker) -> void:
	if attacker == null or not attacker.alive:
		return
	if target == null or target_seen > 0.8:
		last_known = attacker.position
		has_last = true
		if g.map.has_los(a.position, attacker.position):
			target = attacker
			target_seen = 0.0
			react_t = float(d.reaction) * 0.5
		elif state != "combat" and state != "cover":
			hunt_wait = 0.0
			hunt_total = 0.0
			state = "hunt"
		a.aim = lerp_angle(a.aim, (attacker.position - a.position).angle(), 0.6)

# -------------------------------------------------------------- state logic
func _choose_state(delta: float) -> void:
	if target != null and not target.alive:
		target = null
	var seeing: bool = target != null and target_seen < 0.4
	# Keep defusing / planting when it is clearly the right call.
	if a.use_kind == "defuse":
		var need: float = g.DEFUSE_KIT_TIME if a.has_kit else g.DEFUSE_TIME
		if (need - a.use_t) < 2.5 or g.bomb_timer < (need - a.use_t) + 2.0:
			state = "objective"
			return
	if a.use_kind == "plant" and a.use_t > 1.5:
		if not (seeing and a.position.distance_to(target.position) < 300.0):
			state = "objective"
			return
	if seeing:
		if state != "combat" and state != "cover":
			state = "combat"
			strafe_t = 0.0
		if state == "combat":
			decide_t -= delta
			if decide_t <= 0.0:
				decide_t = 0.5
				var hurt: bool = a.hp < 40.0
				var reloading: bool = a.reload_t > 0.5
				if (hurt or reloading) and randf() < float(d.cover):
					if _find_cover(target.position):
						state = "cover"
						cover_t = randf_range(1.6, 3.4) if int(d.tactics) < 3 else randf_range(1.2, 2.2)
	else:
		if state == "combat":
			if has_last:
				state = "hunt"
				hunt_wait = 0.0
				hunt_total = 0.0
			else:
				state = "objective"

func _manage_weapon() -> void:
	weapon_t -= 0.016
	if weapon_t > 0.0:
		return
	weapon_t = 0.25
	var st: Dictionary = a.cur_state()
	var wd: Dictionary = a.cur_def()
	var seeing: bool = target != null and target_seen < 0.5
	if wd.kind == "melee":
		if a.slots.has(1) and int(a.slots[1].mag) + int(a.slots[1].reserve) > 0:
			a.switch_slot(1)
		elif a.slots.has(2) and int(a.slots[2].mag) + int(a.slots[2].reserve) > 0:
			a.switch_slot(2)
		return
	if int(st.mag) == 0:
		if int(st.reserve) > 0:
			if seeing and a.cur_slot == 1 and a.slots.has(2) and int(a.slots[2].mag) > 0:
				a.switch_slot(2)
			else:
				a.want_reload = true
		else:
			if a.cur_slot == 1 and a.slots.has(2) and int(a.slots[2].mag) + int(a.slots[2].reserve) > 0:
				a.switch_slot(2)
			else:
				a.switch_slot(3)
	elif not seeing and float(st.mag) < float(wd.mag) * 0.5:
		a.want_reload = true
	if not seeing and a.cur_slot == 2 and a.slots.has(1) and int(a.slots[1].mag) > 0:
		a.switch_slot(1)

# ------------------------------------------------------------------- combat
func _shoot_at(e, delta: float) -> void:
	var to: Vector2 = e.position - a.position
	var dist := to.length()
	var ang := to.angle()
	aim_off_t -= delta
	if aim_off_t <= 0.0:
		aim_off_t = randf_range(0.18, 0.4)
		var err := deg_to_rad(float(d.aim_err)) * (1.0 + clampf(dist / 1000.0, 0.0, 1.0) * 0.6)
		if strafing:
			err *= 1.35
		aim_off = randfn(0.0, err * 0.6)
	_aim_at(ang + aim_off)
	var w: Dictionary = a.cur_def()
	var wid := str(w.id)
	if w.kind == "melee":
		a.want_fire = dist < 62.0 and absf(angle_difference(a.aim, ang)) < 0.6
		return
	var settled := absf(angle_difference(a.aim, aim_goal)) < 0.1
	if react_t > 0.0 or not settled or dist > float(w.range) * 0.98:
		return
	if wid == "awp" and a.vel.length() > 70.0 and int(d.tactics) >= 1:
		return
	if wid == "awp" or wid == "deagle" or wid == "shotgun":
		a.want_fire = true
		return
	burst_t -= delta
	if burst_t <= 0.0:
		burst_on = not burst_on
		var b: Array = d.burst
		if burst_on:
			burst_t = randf_range(float(b[0]), float(b[1]))
		else:
			burst_t = randf_range(float(b[2]), float(b[3]))
	a.want_fire = burst_on

func _state_combat(delta: float) -> void:
	var e = target
	var to: Vector2 = e.position - a.position
	var dist := to.length()
	_shoot_at(e, delta)
	var wid := str(a.cur_def().id)
	var pmin := 140.0
	var pmax := 520.0
	match wid:
		"awp", "scout", "g3sg1":
			pmin = 420.0
			pmax = 1100.0
		"shotgun", "nova", "xm1014", "mag7":
			pmin = 0.0
			pmax = 230.0
		"knife":
			pmin = 0.0
			pmax = 30.0
		"glock", "deagle", "usp", "p250", "fiveseven":
			pmin = 110.0
			pmax = 460.0
		"mp5", "ump45", "p90", "mac10":
			pmin = 100.0
			pmax = 400.0
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe_t = randf_range(0.35, 0.9)
		strafing = randf() < float(d.strafe)
		if randf() < 0.5:
			strafe_dir = -strafe_dir
	var perp := Vector2(-to.y, to.x).normalized() * strafe_dir
	var mv := Vector2.ZERO
	if dist > pmax:
		if int(d.tactics) >= 1 or dist > pmax * 1.4:
			_move_to(e.position, 10.0)
			return
	elif dist < pmin:
		mv = -to.normalized()
		if not g.map.clear_move(a.position, a.position + mv * 40.0, a.radius):
			mv = perp
	elif strafing:
		if int(d.tactics) >= 2 and burst_on and a.want_fire:
			mv = Vector2.ZERO
		else:
			mv = perp
	if mv != Vector2.ZERO:
		if not g.map.clear_move(a.position, a.position + mv * 40.0, a.radius):
			strafe_dir = -strafe_dir
			mv = Vector2.ZERO
	a.move_dir = mv * float(d.speed)

func _find_cover(threat: Vector2) -> bool:
	var t: Vector2i = g.map.world_to_tile(a.position)
	var best := Vector2.ZERO
	var best_score := INF
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var tx := t.x + dx
			var ty := t.y + dy
			if g.map.is_solid(tx, ty):
				continue
			var c: Vector2 = g.map.tile_center(Vector2i(tx, ty))
			var dist: float = a.position.distance_to(c)
			if dist > 340.0:
				continue
			if g.map.has_los(threat, c):
				continue
			var score = dist
			if threat.distance_to(c) < threat.distance_to(a.position) - 20.0:
				score += 200.0
			if score < best_score:
				best_score = score
				best = c
	if best_score < INF:
		cover_pos = best
		return true
	return false

func _state_cover(delta: float) -> void:
	cover_t -= delta
	var arrived: bool = a.position.distance_to(cover_pos) < 22.0
	var seeing: bool = target != null and target.alive and target_seen < 0.4
	if not arrived:
		_move_to(cover_pos, 20.0)
		if seeing:
			var keep = a.move_dir
			_shoot_at(target, delta)
			a.move_dir = keep
	else:
		a.want_reload = true
		if seeing:
			_shoot_at(target, delta)
		else:
			_aim_at((last_known - a.position).angle())
	if cover_t <= 0.0 and a.reload_t <= 0.0:
		state = "hunt" if has_last else "objective"
		hunt_wait = 0.0
		hunt_total = 0.0

func _state_hunt(delta: float) -> void:
	if not has_last:
		state = "objective"
		return
	hunt_total += delta
	var arrived := _move_to(last_known, 40.0)
	if arrived:
		hunt_wait += delta
		_sweep(delta, (last_known - a.position).angle())
		if hunt_wait > 1.8:
			has_last = false
			target = null
			state = "objective"
	if hunt_total > 12.0:
		has_last = false
		state = "objective"

# --------------------------------------------------------------- objectives
func _state_objective(delta: float) -> void:
	if g.is_tdm_family():
		_obj_tdm(delta)
	elif a.team == "T":
		_obj_t(delta)
	else:
		_obj_ct(delta)

func _is_buddy() -> bool:
	var p = g.player
	if p == null or p == a or not p.alive or p.side != a.side:
		return false
	var order: String = g.orders[a.team]
	if order == "follow":
		return true
	# Only the explicit Follow me order makes a bot follow the player. Nothing else does.
	return false

func _site_target() -> String:
	var order: String = g.orders[a.team]
	if order == "A" or order == "B":
		if g.map.sites.has(order):
			return order
	if a.team == "T":
		if a.role == "decoy" and str(g.t_plan.decoy) != "":
			return str(g.t_plan.decoy)
		return str(g.t_plan.site)
	return str(g.ct_assign.get(a, "A"))

func _obj_t(delta: float) -> void:
	var order: String = g.orders[a.team]
	if g.bomb_state == "planted":
		_post_plant_t(delta)
		return
	if order == "hold" and not a.has_bomb:
		_hold_here(delta)
		return
	if _is_buddy() and not a.has_bomb:
		_follow_leader(delta)
		return
	if a.has_bomb:
		_carry_bomb(delta)
		return
	if g.bomb_state == "dropped" and g.nearest_bot(a.team, g.bomb_pos) == a:
		_move_to(g.bomb_pos, 12.0)
		return
	_guard_site(_site_target(), delta)

func _carry_bomb(delta: float) -> void:
	var site := _site_target()
	if not has_spot or spot_for != "plant_" + site:
		spot = g.map.random_point_in_rect(g.map.sites[site], 36.0)
		has_spot = true
		spot_for = "plant_" + site
	var in_site: String = g.map.site_at(a.position)
	var late: bool = g.round_time_left < 32.0
	if in_site != "" and ((in_site == site and a.position.distance_to(spot) < 90.0) or late):
		a.want_use = true
		_sweep(delta, _enemy_dir())
	else:
		_move_to(spot, 26.0)

func _post_plant_t(delta: float) -> void:
	hold_t -= delta
	if not has_spot or spot_for != "pp" or hold_t <= 0.0:
		spot = _pick_los_spot(g.bomb_pos, 140.0, 420.0)
		has_spot = true
		spot_for = "pp"
		hold_t = randf_range(6.0, 11.0)
	if _move_to(spot, 26.0):
		_sweep(delta, (g.bomb_pos - a.position).angle())

func _obj_ct(delta: float) -> void:
	var order: String = g.orders[a.team]
	if g.bomb_state == "planted":
		_retake(delta)
		return
	if order == "hold":
		_hold_here(delta)
		return
	if _is_buddy():
		_follow_leader(delta)
		return
	var site := _site_target()
	if site == "R":
		_rove(delta)
	else:
		_guard_site(site, delta)

func _retake(delta: float) -> void:
	var bp: Vector2 = g.bomb_pos
	var need: float = g.DEFUSE_KIT_TIME if a.has_kit else g.DEFUSE_TIME
	var defuser = g.pick_defuser(a.team)
	if defuser == a:
		var dist: float = a.position.distance_to(bp)
		var risky: bool = g.intel_recent(a.team, 4.0) and g.bomb_timer > need + 9.0 and int(d.tactics) >= 1
		if dist < 44.0:
			a.want_use = true
			_sweep(delta, _enemy_dir())
		elif risky and dist < 520.0:
			_hold_here(delta)
		else:
			_move_to(bp, 30.0)
	else:
		hold_t -= delta
		if not has_spot or spot_for != "retake" or hold_t <= 0.0:
			spot = _pick_los_spot(bp, 180.0, 460.0)
			has_spot = true
			spot_for = "retake"
			hold_t = randf_range(4.0, 8.0)
		if _move_to(spot, 26.0):
			_sweep(delta, (bp - a.position).angle())

func _guard_site(site: String, delta: float) -> void:
	if not g.map.sites.has(site):
		_rove(delta)
		return
	hold_t -= delta
	if not has_hold or hold_t <= 0.0:
		hold_pos = _pick_site_spot(site)
		has_hold = true
		hold_t = randf_range(6.0, 12.0)
	if _move_to(hold_pos, 26.0):
		_sweep(delta, _enemy_dir())

func _rove(delta: float) -> void:
	hold_t -= delta
	if not has_hold or hold_t <= 0.0:
		# Hold a spot with some cover, a medium distance in front of our own spawn.
		var home: Vector2 = g.spawn_center[a.team]
		var best: Vector2 = g.map.walkable.pick_random()
		var best_s := INF
		for i in range(16):
			var p: Vector2 = g.map.walkable.pick_random()
			var dist := p.distance_to(home)
			if dist < 300.0 or dist > 800.0:
				continue
			var sc := absf(dist - 560.0) + randf() * 120.0 - 25.0 * float(g.map.cover_score(p))
			if sc < best_s:
				best_s = sc
				best = p
		hold_pos = best
		has_hold = true
		hold_t = randf_range(6.0, 11.0)
	if _move_to(hold_pos, 26.0):
		_sweep(delta, _enemy_dir())

func _hold_here(delta: float) -> void:
	_sweep(delta, _enemy_dir())

func _follow_leader(delta: float) -> void:
	var p = g.player
	var dist: float = a.position.distance_to(p.position)
	if dist > 270.0:
		following = true
	elif dist < 150.0:
		following = false
	if following:
		_move_to(p.position, 100.0)
	elif dist < 80.0:
		a.move_dir = (a.position - p.position).normalized() * 0.6
	else:
		_sweep(delta, (a.position - p.position).angle())

func _obj_tdm(delta: float) -> void:
	if _is_buddy():
		_follow_leader(delta)
		return
	wait_t -= delta
	if has_goal:
		if _move_to(goal, 36.0):
			has_goal = false
			wait_t = randf_range(0.4, 1.8)
	elif wait_t > 0.0:
		_sweep(delta, a.aim)
	else:
		goal = _pick_roam_goal()
		has_goal = true

func _pick_roam_goal() -> Vector2:
	var intel = g.recent_intel(a.team, 8.0)
	if intel != null and randf() < 0.2 + 0.2 * float(d.tactics):
		return intel
	var ecenter: Vector2 = g.enemy_spawn_center(a.team)
	var best: Vector2 = g.map.walkable.pick_random()
	var best_s := INF
	for i in range(4):
		var p: Vector2 = g.map.walkable.pick_random()
		var s := p.distance_to(ecenter) * (0.3 + 0.3 * float(d.tactics)) + randf() * 700.0
		if s < best_s:
			best_s = s
			best = p
	return best

# ------------------------------------------------------------------ helpers
func _enemy_dir() -> float:
	var c: Vector2 = g.enemy_spawn_center(a.team)
	return (c - a.position).angle()

func _pick_site_spot(site: String) -> Vector2:
	var r: Rect2 = (g.map.sites[site] as Rect2).grow(48.0)
	var best: Vector2 = g.map.random_point_in_rect(g.map.sites[site], 30.0)
	var best_s := -INF
	for i in range(10):
		var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
		var t: Vector2i = g.map.world_to_tile(p)
		if g.map.is_solid(t.x, t.y):
			continue
		var s := float(g.map.cover_score(p)) + randf() * 1.5
		if s > best_s:
			best_s = s
			best = g.map.tile_center(t)
	return best

func _pick_los_spot(center: Vector2, rmin: float, rmax: float) -> Vector2:
	var best: Vector2 = g.map.random_point_in_rect(Rect2(center - Vector2(60, 60), Vector2(120, 120)), 10.0)
	var best_s := -INF
	for i in range(24):
		var p: Vector2 = g.map.walkable.pick_random()
		var dist := p.distance_to(center)
		if dist < rmin or dist > rmax:
			continue
		if not g.map.has_los(p, center):
			continue
		var s := float(g.map.cover_score(p)) + randf() * 2.0
		if s > best_s:
			best_s = s
			best = p
	return best

func _aim_at(angle: float) -> void:
	aim_goal = angle
	aim_set = true

func _sweep(delta: float, base: float) -> void:
	look_t -= delta
	if look_t <= 0.0:
		look_t = randf_range(0.8, 1.9)
		look_dir = base + randf_range(-1.0, 1.0)
	_aim_at(look_dir)

func _look_around(delta: float) -> void:
	look_t -= delta
	if look_t <= 0.0:
		look_t = randf_range(1.0, 2.2)
		look_dir = _enemy_dir() + randf_range(-0.9, 0.9)
	_aim_at(look_dir)

func _apply_aim(delta: float) -> void:
	if not aim_set and a.move_dir.length() > 0.1:
		aim_goal = a.move_dir.angle()
	var spd := 6.5
	if state == "combat" or state == "cover":
		spd = float(d.turn)
	var step := spd * delta
	var diff := angle_difference(a.aim, aim_goal)
	a.aim = wrapf(a.aim + clampf(diff, -step, step), -PI, PI)

func _separation() -> void:
	for o in g.actors:
		if o == a or not o.alive or o.side != a.side:
			continue
		var off: Vector2 = a.position - o.position
		var dist := off.length()
		if dist < 34.0 and dist > 0.01:
			a.move_dir += off / dist * 0.5
	var p = g.player
	if p != null and p != a and p.alive and p.side == a.side:
		var offp: Vector2 = a.position - p.position
		var distp := offp.length()
		if distp < 60.0 and distp > 0.01:
			a.move_dir += offp / distp * 0.8

func _unstick(delta: float) -> void:
	if side_t > 0.0:
		side_t -= delta
		a.move_dir = (a.move_dir + side_dir * 1.2).limit_length(1.0)
	stuck_check -= delta
	if stuck_check > 0.0:
		return
	stuck_check = 0.5
	var moved: float = a.position.distance_to(last_pos)
	last_pos = a.position
	if a.move_dir.length() > 0.3 and moved < 8.0 and a.use_kind == "":
		stuck_t += 0.5
		if stuck_t >= 1.0:
			stuck_t = 0.0
			repath_t = 0.0
			path = PackedVector2Array()
			side_dir = Vector2.from_angle(randf() * TAU)
			side_t = 0.5
	else:
		stuck_t = 0.0

## Moves along an A* path. Returns true once within `arrive` pixels of dest.
func _move_to(dest: Vector2, arrive: float = 28.0) -> bool:
	var dist: float = a.position.distance_to(dest)
	if dist < arrive:
		return true
	if path.is_empty() or dest.distance_to(path_goal) > 40.0 or repath_t <= 0.0:
		path = g.map.find_path(a.position, dest)
		path_i = 0
		path_goal = dest
		repath_t = 0.8 + randf() * 0.4
	if path.is_empty():
		a.move_dir = (dest - a.position).normalized() * float(d.speed)
		return false
	_follow_path(dest)
	return false

func _follow_path(dest: Vector2) -> void:
	var n := path.size()
	while path_i < n - 1 and a.position.distance_to(path[path_i]) < 22.0:
		path_i += 1
	var look := mini(n - 1, path_i + 5)
	while look > path_i:
		if g.map.clear_move(a.position, path[look], a.radius):
			path_i = look
			break
		look -= 1
	var wp: Vector2 = path[path_i]
	if path_i >= n - 1 and a.position.distance_to(wp) < 30.0:
		wp = dest
	a.move_dir = (wp - a.position).normalized() * float(d.speed)
