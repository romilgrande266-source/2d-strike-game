extends Node2D
## Visual effects layer. One script, three layers selected by `kind`:
##   "decals" - persistent floor marks (blood, scorch, bullet holes)
##   "world"  - bomb, dropped bomb marker and bomb-site labels
##   "fx"     - tracers, particles and explosion rings

const GunIcon = preload("res://scripts/gun_icon.gd")
const WeaponDB = preload("res://scripts/weapon_db.gd")

var kind := "fx"
var game

var particles: Array = []
var tracers: Array = []
var rings: Array = []
var decal_list: Array = []
var flyers: Array = []   # grenades in the air: {k, a, b, t, T}
var nade_fx: Array = []  # landed grenade effects: {k, p, r, t, T}
var aim_guide: Dictionary = {}  # long-aim line of fire: {a, b, k}
var nade_aim: Dictionary = {}  # local preview while a grenade is held: {a, b, r, k}
var anim: Array = []     # sprite animations from the art sheet: {tex, p, h, t, T, fps, loop}

const Sprites = preload("res://scripts/sprites.gd")
const MAX_PARTICLES := 260
const MAX_DECALS := 140
const MAX_ANIM := 80
const NADE_COL := {"smoke": Color(0.72, 0.72, 0.75), "flash": Color(1.0, 1.0, 0.95), "he": Color(0.3, 0.6, 0.3), "molotov": Color(1.0, 0.5, 0.15)}

func clear_all() -> void:
	particles.clear()
	tracers.clear()
	rings.clear()
	decal_list.clear()
	flyers.clear()
	nade_fx.clear()
	anim.clear()
	queue_redraw()

# ------------------------------------------------------------------ spawners
func add_tracer(a: Vector2, b: Vector2, color: Color, width: float = 2.0) -> void:
	var v3 = _v3()
	if v3 != null:
		v3.add_tracer(a, b, color)
	if color.a <= 0.0:
		return
	if tracers.size() >= int(60.0 * _gfx_scale()):
		tracers.pop_front()
	var d := a.distance_to(b)
	tracers.append({"a": a, "b": b, "t": 0.0, "dur": clampf(d / 3200.0, 0.04, 0.5), "c": color, "w": width, "st": Sprites.streak_for_colour(color)})

## Share of the particle and decal budgets kept at the current graphics level.
## The 3D view when it is on, else null. Effects are mirrored there.
func _v3():
	if game != null and Global.view_3d and game.view3d != null:
		return game.view3d
	return null

func _gfx_scale() -> float:
	return [0.4, 0.7, 1.0][Global.gfx()]

## A particle is a dot of colour c and radius s, or a picture of height 2 * s when tex is set.
func _add_particle(p: Vector2, v: Vector2, life: float, c: Color, s: float, grow: float = 0.0, drag: float = 3.0, tex: Texture2D = null) -> void:
	if particles.size() >= int(MAX_PARTICLES * _gfx_scale()):
		particles.pop_front()
	particles.append({"p": p, "v": v, "life": life, "max": life, "c": c, "s": s, "grow": grow, "drag": drag, "tex": tex, "rot": randf() * TAU})

## Sprite animation at pos: frames play once over life, or loop at fps. h is its height in pixels.
func _add_anim(frames: Array, pos: Vector2, h: float, life: float, fps: float = 0.0, loop: bool = false) -> void:
	if frames.is_empty():
		return
	if anim.size() >= int(MAX_ANIM * _gfx_scale()):
		anim.pop_front()
	anim.append({"tex": frames, "p": pos, "h": h, "t": 0.0, "T": maxf(life, 0.05), "fps": fps, "loop": loop})

## A random hit spark from the art sheet, or nothing when the sheet is missing.
func _impact_frames() -> Array:
	var n: int = [1, 2, 4][randi() % 3]
	return Sprites.one("fx/impact_%02d.png" % n)

## Draws one sprite centred on c, h pixels tall.
func _draw_sprite(tex: Texture2D, c: Vector2, h: float, a: float) -> void:
	var w := h * float(tex.get_width()) / float(tex.get_height())
	draw_texture_rect(tex, Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h)), false, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))

func spark(pos: Vector2, normal: Vector2) -> void:
	var imp: Array = _impact_frames()
	_add_anim(imp, pos, 22.0, 0.14)
	var dust: Array = Sprites.one("env/env_03.png")
	_add_anim(dust, pos, 26.0, 0.35)
	var v3 = _v3()
	if v3 != null:
		v3.add_billboard(imp, pos, 22.0, 0.14, 0.0, false)
		v3.add_billboard(dust, pos, 26.0, 0.35, 0.0, false)
	for i in range(5):
		var a := normal.angle() + randf_range(-1.1, 1.1)
		_add_particle(pos, Vector2.from_angle(a) * randf_range(80.0, 260.0), randf_range(0.12, 0.28), Color(1.0, 0.85, 0.4), randf_range(1.5, 2.6), -2.0, 4.0)
	for i in range(2):
		var a := normal.angle() + randf_range(-1.4, 1.4)
		_add_particle(pos, Vector2.from_angle(a) * randf_range(20.0, 60.0), randf_range(0.3, 0.5), Color(0.75, 0.72, 0.65, 0.5), 3.0, 8.0, 2.0)
	_add_decal(pos, 2.0, Color(0.05, 0.05, 0.05, 0.7), "hole")

func blood(pos: Vector2, dir: Vector2, amount: int = 7) -> void:
	var splat: Array = Sprites.one("fx/impact_05.png")
	_add_anim(splat, pos, 24.0, 0.4)
	var v3 = _v3()
	if v3 != null:
		v3.burst(pos, Color(0.7, 0.03, 0.03), 5)
		v3.add_billboard(splat, pos, 24.0, 0.4, 0.0, false)
	for i in range(amount):
		var a := dir.angle() + randf_range(-0.9, 0.9)
		_add_particle(pos, Vector2.from_angle(a) * randf_range(60.0, 240.0), randf_range(0.25, 0.55), Color(0.78, 0.05, 0.05, 0.95), randf_range(2.0, 4.2), -2.0, 3.0)
	if randf() < 0.6:
		_add_decal(pos + dir * randf_range(6.0, 30.0), randf_range(3.0, 7.0), Color(0.45, 0.02, 0.02, 0.6), "blood")

func blood_pool(pos: Vector2) -> void:
	_add_decal(pos, 22.0, Color(0.4, 0.02, 0.02, 0.55), "blood")
	for i in range(5):
		_add_decal(pos + Vector2.from_angle(randf() * TAU) * randf_range(10.0, 34.0), randf_range(3.0, 8.0), Color(0.42, 0.02, 0.02, 0.5), "blood")

## A spent case kicked out to the side: a brass casing, or a red shotgun shell when shell is true.
func casing(pos: Vector2, aim: float, shell: bool = false) -> void:
	var side := Vector2.from_angle(aim + PI * 0.5)
	var v := side * randf_range(70.0, 130.0) + Vector2.from_angle(aim) * 10.0
	var tex := _casing_tex(shell)
	if tex != null:
		_add_particle(pos + side * 6.0, v, 0.5, Color.WHITE, 4.0, 0.0, 5.0, tex)
	else:
		_add_particle(pos + side * 6.0, v, 0.5, Color(0.95, 0.75, 0.25, 0.9), 1.8, -1.0, 5.0)

## A random brass case (ammo_13..18) or shotgun shell (ammo_19..21) from the art sheet, or null.
func _casing_tex(shell: bool) -> Texture2D:
	var n := randi_range(19, 21) if shell else randi_range(13, 18)
	return Sprites.tex("ammo/ammo_%02d.png" % n)

func slash(pos: Vector2, normal: Vector2) -> void:
	for i in range(4):
		var a := normal.angle() + randf_range(-0.7, 0.7)
		_add_particle(pos, Vector2.from_angle(a) * randf_range(60.0, 140.0), 0.2, Color(1, 1, 1, 0.8), 1.8, -1.0, 4.0)

func explosion(pos: Vector2, size: float = 150.0) -> void:
	var v3 = _v3()
	var frames: Array = Sprites.seq("fx/explode_frame_%02d.png", 3)
	if v3 != null:
		v3.burst(pos, Color(1.0, 0.6, 0.2), 8)
		v3.add_billboard(frames, pos, size, 0.55, 0.0, false)
	if frames.is_empty():
		rings.append({"p": pos, "r": 10.0, "max": 420.0, "t": 0.0, "dur": 0.55, "c": Color(1.0, 0.7, 0.25)})
		rings.append({"p": pos, "r": 10.0, "max": 260.0, "t": 0.0, "dur": 0.4, "c": Color(1.0, 0.95, 0.7)})
	else:
		_add_anim(frames, pos, size, 0.55)
	_add_anim(Sprites.one("env/env_12.png"), pos, size * 0.9, 0.4)
	for i in range(46):
		var a := randf() * TAU
		var sp := randf_range(60.0, 520.0)
		var c := Color(1.0, randf_range(0.35, 0.8), 0.1, 0.95)
		_add_particle(pos, Vector2.from_angle(a) * sp, randf_range(0.35, 0.9), c, randf_range(5.0, 14.0), -4.0, 2.5)
	for i in range(30):
		var a := randf() * TAU
		_add_particle(pos, Vector2.from_angle(a) * randf_range(30.0, 260.0), randf_range(1.0, 2.0), Color(0.18, 0.17, 0.16, 0.6), randf_range(10.0, 22.0), 14.0, 1.6)
	_add_decal(pos, 90.0, Color(0.05, 0.04, 0.03, 0.55), "blood")
	_add_decal(pos, 55.0, Color(0.02, 0.02, 0.02, 0.6), "blood")

func _add_decal(pos: Vector2, r: float, c: Color, k: String) -> void:
	if decal_list.size() >= int(MAX_DECALS * _gfx_scale()):
		decal_list.pop_front()
	decal_list.append({"p": pos, "r": r, "c": c, "k": k})
	if kind == "decals":
		queue_redraw()
	elif game != null and game.decals != null:
		game.decals.queue_redraw()

# ------------------------------------------------------------------- update
## A grenade in flight, drawn as a dot on an arc from `a` to `b` over `flight` seconds.
func add_flyer(k: String, a: Vector2, b: Vector2, flight: float) -> void:
	var v3 = _v3()
	if v3 != null:
		v3.add_flyer(k, a, b, flight)
	flyers.append({"k": k, "a": a, "b": b, "t": 0.0, "T": maxf(flight, 0.05)})

## A landed grenade. Smoke and molotov keep a zone for `dur`; flash and HE show a short burst.
func add_nade_effect(k: String, p: Vector2, r: float, dur: float) -> void:
	var v3 = _v3()
	if v3 != null:
		v3.add_nade_effect(k, p, r, dur)
	var life: float = dur if (k == "smoke" or k == "molotov") else 0.8
	var frames: Array = []
	match k:
		"smoke":
			frames = Sprites.seq("fx/smoke_%02d.png", 4)
		"molotov":
			frames = Sprites.seq("fx/fire_frame_%02d.png", 7)
		"flash":
			frames = Sprites.one("fx/grenade_flash_fx.png")
	nade_fx.append({"k": k, "p": p, "r": r, "t": 0.0, "T": maxf(life, 0.1), "frames": frames, "sd": randf()})
	if k == "he":
		explosion(p, clampf(r * 2.4, 110.0, 320.0))
	queue_redraw()

func _tick_nades(delta: float) -> void:
	var i := flyers.size() - 1
	while i >= 0:
		var f: Dictionary = flyers[i]
		f.t = float(f.t) + delta
		if float(f.t) >= float(f["T"]):
			flyers.remove_at(i)
		i -= 1
	i = nade_fx.size() - 1
	while i >= 0:
		var z: Dictionary = nade_fx[i]
		z.t = float(z.t) + delta
		if float(z.t) >= float(z["T"]):
			nade_fx.remove_at(i)
		i -= 1

## Local preview of where the held grenade would land (dotted arc plus blast circle).
func set_nade_aim(a: Vector2, b: Vector2, r: float, k: String) -> void:
	var v3 = _v3()
	if v3 != null:
		v3.set_nade_preview(a, b, r, k)
	nade_aim = {"a": a, "b": b, "r": r, "k": k}
	queue_redraw()

func clear_nade_aim() -> void:
	var v3 = _v3()
	if v3 != null:
		v3.clear_nade_preview()
	if not nade_aim.is_empty():
		nade_aim = {}
		queue_redraw()

## Long aim: dashed line of fire, brighter as the aim charges up.
func set_aim_guide(a: Vector2, b: Vector2, k: float, hot: bool = false) -> void:
	var v3 = _v3()
	if v3 != null:
		v3.set_guide(a, b, k)
	aim_guide = {"a": a, "b": b, "k": k, "hot": hot}
	queue_redraw()

func clear_aim_guide() -> void:
	var v3 = _v3()
	if v3 != null:
		v3.clear_guide()
	if not aim_guide.is_empty():
		aim_guide = {}
		queue_redraw()

## Dashed line whose dashes move by `offset` pixels, so the line appears to march toward the target.
func _draw_marching(a: Vector2, b: Vector2, col: Color, w: float, dash: float, offset: float) -> void:
	var total: float = a.distance_to(b)
	if total <= 0.0:
		return
	var dir: Vector2 = (b - a) / total
	var pos: float = -offset
	var on := true
	while pos < total:
		var s0: float = maxf(pos, 0.0)
		var s1: float = minf(pos + dash, total)
		if on and s1 > s0:
			draw_line(a + dir * s0, a + dir * s1, col, w)
		pos += dash
		on = not on

func _draw_aim_guide() -> void:
	if aim_guide.is_empty():
		return
	var a: Vector2 = aim_guide.a
	var b: Vector2 = aim_guide.b
	var k: float = aim_guide.k
	var gc: Color = Color(0.85, 0.6, 0.2) if bool(aim_guide.get("hot", false)) else Color(0.72, 0.74, 0.72)
	var march: float = fposmod(Time.get_ticks_msec() / 1000.0 * 40.0, 24.0)
	_draw_marching(a, b, Color(gc.r, gc.g, gc.b, 0.25 + 0.55 * k), 1.5 + k, 12.0, march)
	draw_circle(b, 3.0 + 2.0 * k, Color(gc.r, gc.g, gc.b, 0.35 + 0.55 * k))

## A smear of blood left behind by a corpse that is still sliding.
func blood_trail(pos: Vector2) -> void:
	_add_decal(pos + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)), randf_range(2.5, 4.5), Color(0.42, 0.02, 0.02, 0.5), "blood")

func _draw_nade_aim() -> void:
	if nade_aim.is_empty():
		return
	var a: Vector2 = nade_aim.a
	var b: Vector2 = nade_aim.b
	var col: Color = NADE_COL.get(str(nade_aim.k), Color.WHITE)
	for i in range(1, 14):
		var k := float(i) / 14.0
		var p := a.lerp(b, k) + Vector2(0.0, -18.0 * sin(PI * k))
		draw_circle(p, 2.2, Color(col.r, col.g, col.b, 0.85))
	var r: float = nade_aim.r
	draw_circle(b, r, Color(col.r, col.g, col.b, 0.12))
	draw_arc(b, r, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.7), 2.0)

func _draw_nades() -> void:
	_draw_nade_aim()
	_draw_aim_guide()
	for f in flyers:
		var k1: float = clampf(float(f.t) / float(f["T"]), 0.0, 1.0)
		var a: Vector2 = f.a
		var b: Vector2 = f.b
		var p: Vector2 = a.lerp(b, k1) + Vector2(0.0, -18.0 * sin(PI * k1))
		var col: Color = NADE_COL.get(str(f.k), Color.WHITE)
		draw_circle(p, 4.0, Color(0, 0, 0, 0.5))
		draw_circle(p, 3.0, col)
	for z in nade_fx:
		var zp: Vector2 = z.p
		var r: float = float(z.r)
		var t: float = float(z.t)
		var total: float = float(z["T"])
		var k2: float = clampf(t / total, 0.0, 1.0)
		var fade: float = minf(1.0, minf(t * 3.0, (total - t) * 1.0))
		var fr: Array = z.frames
		match str(z.k):
			"smoke":
				if fr.is_empty():
					draw_circle(zp, r, Color(NADE_COL.smoke, 0.6 * fade))
				else:
					_draw_smoke_cluster(zp, r, float(z.sd), 0.85 * fade, fr, t)
			"molotov":
				if fr.is_empty():
					draw_circle(zp, r, Color(NADE_COL.molotov, (0.32 + 0.12 * sin(t * 11.0)) * fade))
				else:
					_draw_fire_cluster(zp, r, t, fade, fr)
			"flash":
				if fr.is_empty():
					draw_circle(zp, r * k2, Color(NADE_COL.flash, 0.85 * (1.0 - k2)))
				else:
					_draw_sprite(fr[0], zp, r * 2.4, 0.95 * (1.0 - k2))
			"he":
				draw_circle(zp, r * (0.3 + 0.7 * k2), Color(1.0, 0.6, 0.2, 0.5 * (1.0 - k2)))

## Smoke: one large puff in the middle and a ring of smaller ones that drift slowly.
func _draw_smoke_cluster(p: Vector2, r: float, sd: float, a: float, frames: Array, t: float) -> void:
	var n := frames.size()
	for i in range(6):
		var ang := sd * TAU + float(i) * TAU / 6.0
		var off := Vector2.from_angle(ang) * r * 0.5 if i > 0 else Vector2.ZERO
		var c := p + off + Vector2(sin(t * 0.7 + float(i)) * 4.0, 0.0)
		var h := r * (1.9 if i == 0 else 1.25)
		_draw_sprite(frames[(i + int(sd * 10.0)) % n], c, h, a * (1.0 if i == 0 else 0.75))

## Molotov fire: a centre flame and four around it, each cycling through the fire frames.
func _draw_fire_cluster(p: Vector2, r: float, t: float, a: float, frames: Array) -> void:
	var n := frames.size()
	var idx := int(t * 12.0)
	for i in range(5):
		var off := Vector2.from_angle(TAU * float(i) / 5.0) * r * 0.55 if i > 0 else Vector2.ZERO
		var h := maxf(r * (0.9 if i == 0 else 0.7), 22.0)
		var c := p + off - Vector2(0.0, h * 0.5)   # flames stand on the ground
		_draw_sprite(frames[(idx + i * 2) % n], c, h, a)

func update_fx(delta: float) -> void:
	_tick_nades(delta)
	var j := anim.size() - 1
	while j >= 0:
		var s: Dictionary = anim[j]
		s.t = float(s.t) + delta
		if float(s.t) >= float(s["T"]):
			anim.remove_at(j)
		j -= 1
	var i := particles.size() - 1
	while i >= 0:
		var p: Dictionary = particles[i]
		p.life -= delta
		if p.life <= 0.0:
			particles.remove_at(i)
		else:
			p.p += p.v * delta
			p.v = p.v.move_toward(Vector2.ZERO, p.drag * p.v.length() * delta)
			p.s = maxf(0.4, p.s + p.grow * delta)
		i -= 1
	i = tracers.size() - 1
	while i >= 0:
		var t: Dictionary = tracers[i]
		t.t += delta
		if t.t >= t.dur + 0.06:
			tracers.remove_at(i)
		i -= 1
	i = rings.size() - 1
	while i >= 0:
		var r: Dictionary = rings[i]
		r.t += delta
		if r.t >= r.dur:
			rings.remove_at(i)
		i -= 1
	queue_redraw()

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	match kind:
		"decals":
			_draw_decals()
		"world":
			_draw_world()
		_:
			_draw_fx()
			_draw_nades()

func _draw_decals() -> void:
	var src: Array = decal_list
	if game != null and game.fx != null:
		src = game.fx.decal_list
	for d in src:
		var p: Vector2 = d.p
		var c: Color = d.c
		if d.k == "hole":
			draw_circle(p, d.r, c)
		else:
			draw_circle(p, d.r, c)
			draw_circle(p + Vector2(d.r * 0.4, -d.r * 0.3), d.r * 0.55, c)

func _draw_fx() -> void:
	for s in anim:
		var f: float = clampf(float(s.t) / float(s["T"]), 0.0, 1.0)
		var fr: Array = s.tex
		var idx: int = 0
		if bool(s.loop):
			idx = int(float(s.t) * float(s.fps)) % fr.size()
		else:
			idx = mini(int(f * float(fr.size())), fr.size() - 1)
		_draw_sprite(fr[idx], s.p, float(s.h), 1.0 - f if not bool(s.loop) else 0.9)
	for t in tracers:
		var f: float = clampf(t.t / t.dur, 0.0, 1.0)
		var head: Vector2 = t.a.lerp(t.b, f)
		var tail: Vector2 = t.a.lerp(t.b, maxf(0.0, f - 0.25))
		var c: Color = t.c
		if t.t > t.dur:
			c.a *= clampf(1.0 - (t.t - t.dur) / 0.06, 0.0, 1.0)
		draw_line(tail, head, c, t.w)
		# A bright streak from the art sheet rides on the leading end while the round is in flight.
		var st := t.get("st") as Texture2D
		if st != null and t.t <= t.dur:
			var side: float = 12.0 + float(t.w) * 3.0
			draw_set_transform(head, (t.b - t.a).angle() + PI * 0.25, Vector2.ONE)
			draw_texture_rect(st, Rect2(-side * 0.5, -side * 0.5, side, side), false, c)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for r in rings:
		var f: float = r.t / r.dur
		var rad: float = lerpf(r.r, r.max, 1.0 - pow(1.0 - f, 2.0))
		var c: Color = r.c
		c.a = (1.0 - f) * 0.9
		draw_arc(r.p, rad, 0.0, TAU, 48, c, lerpf(14.0, 2.0, f))
		if f < 0.35:
			draw_circle(r.p, rad * 0.8, Color(1.0, 0.8, 0.4, (0.35 - f) * 1.4))
	for p in particles:
		var c: Color = p.c
		c.a *= clampf(p.life / p.max, 0.0, 1.0)
		var pt := p.tex as Texture2D
		if pt != null:
			var ph: float = float(p.s) * 2.0
			var pw: float = ph * float(pt.get_width()) / float(pt.get_height())
			draw_set_transform(p.p, float(p.rot), Vector2.ONE)
			draw_texture_rect(pt, Rect2(-pw * 0.5, -ph * 0.5, pw, ph), false, c)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_circle(p.p, p.s, c)

## Guns on the floor after a kill. Anyone can take one with USE while standing next to it.
func _draw_weapon_drops(font: Font) -> void:
	for d in game.weapon_drops:
		var p: Vector2 = d.p
		var pulse := 0.5 + 0.5 * sin(game.time * 4.0)
		draw_circle(p, 14.0 + pulse * 3.0, Color(1, 0.85, 0.3, 0.14))
		GunIcon.draw_gun(self, str(d.id), p + Vector2(-16.0, -6.0), 0.8)
		var nm: String = str(WeaponDB.get_def(str(d.id)).name)
		draw_string(font, p + Vector2(-40.0, 26.0), nm, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 0.9, 0.6, 0.9))

func _draw_world() -> void:
	if game == null:
		return
	var font := ThemeDB.fallback_font
	_draw_weapon_drops(font)
	# bomb site labels
	if game.mode == "bomb":
		for k in game.map.sites:
			var r: Rect2 = game.map.sites[k]
			var c := r.get_center()
			draw_string(font, c + Vector2(-60, 40), k, HORIZONTAL_ALIGNMENT_CENTER, 120, 120, Color(1, 0.85, 0.2, 0.16))
		var st: String = game.bomb_state
		if st == "dropped":
			var pulse := 0.5 + 0.5 * sin(game.time * 6.0)
			draw_circle(game.bomb_pos, 20.0 + pulse * 6.0, Color(1, 0.2, 0.1, 0.18))
			_draw_c4(game.bomb_pos, false)
		elif st == "planted":
			var t: float = game.time
			var pulse := fmod(t, 1.0)
			draw_arc(game.bomb_pos, 14.0 + pulse * 70.0, 0.0, TAU, 40, Color(1, 0.15, 0.1, (1.0 - pulse) * 0.7), 3.0)
			var led_period: float = lerpf(0.08, 0.6, clampf(game.bomb_timer / game.BOMB_TIME, 0.0, 1.0))
			_draw_c4(game.bomb_pos, fmod(t, led_period) < led_period * 0.3)
			var secs := ceili(maxf(game.bomb_timer, 0.0))
			draw_string(font, game.bomb_pos + Vector2(-40, 36), "0:%02d" % secs, HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(1, 0.4, 0.3))

func _draw_c4(p: Vector2, led_on: bool) -> void:
	draw_rect(Rect2(p + Vector2(-13, -9), Vector2(26, 18)), Color(0.1, 0.1, 0.1))
	draw_rect(Rect2(p + Vector2(-11, -7), Vector2(22, 14)), Color(0.22, 0.27, 0.2))
	draw_rect(Rect2(p + Vector2(-8, -4), Vector2(10, 8)), Color(0.05, 0.12, 0.05))
	draw_circle(p + Vector2(7, 0), 3.0, Color(1.0, 0.1, 0.05) if led_on else Color(0.3, 0.05, 0.03))

func kill_burst(pos: Vector2, col: Color) -> void:
	for i in range(14):
		var a := TAU * float(i) / 14.0
		_add_particle(pos, Vector2.from_angle(a) * randf_range(120.0, 220.0), randf_range(0.3, 0.55), col, randf_range(2.0, 3.5), -1.0, 4.0)
