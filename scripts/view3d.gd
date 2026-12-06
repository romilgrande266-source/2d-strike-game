extends Node3D
## Real 3D view of the match (Settings > 3D view). The simulation stays on the 2D tile grid
## (48 px per tile, one tile = 2 m here). This node builds a 3D copy of the map and of the
## soldiers, follows the local player with a camera tilted down from above, and draws
## tracers, grenades and aim guides in 3D. Hits, fog, bots and networking still come from
## game.gd, so both views always show the same match.

const TILE_PX := 48.0
const M := 2.0 / 48.0               # metres per pixel
const WALL_H := 3.0
const CRATE_H := 1.2
const CONT_H := 2.2
const CAM_STEPS := [0.7, 1.0, 1.45]  # CAM button chase steps: close, normal, far
const FP_STEP := 3                   # CAM button step of the first-person camera (after the chase steps)
const FP_FOV := 70.0
const FP_ADS_FOV := 56.0
const CHASE_FOV := 58.0
const EYE_H := 1.7                   # eye height in metres, standing
const EYE_CROUCH_H := 1.1
const MAX_ITEMS := 320
const Sprites = preload("res://scripts/sprites.gd")

var game                            # the match (game.gd)
var cam: Camera3D
var geo: Node3D                     # static map geometry
var people: Node3D                  # soldier figures
var dyn: Node3D                     # tracers, grenades, bursts, guides
var figures := {}                   # actor -> figure dictionary
var fp_pitch := 0.0      # first person: look up (+) or down (-), in radians
var cam_step := FP_STEP
var _cam_ready := false
var _local = null                    # the local soldier, set by sync
var _items: Array = []              # short-lived meshes: {n, t, T, kind, ...}
var _bomb: MeshInstance3D
var _guide_im: ImmediateMesh
var _guide_mat: StandardMaterial3D
var _guide_mi: MeshInstance3D
var _guide := {}                    # {a, b, k}: aim line of fire (pixels)
var _nade := {}                     # {a, b, r, k}: grenade landing preview (pixels)

## Builds the static 3D map. Call once per match, after the 2D map is built.
func build(map) -> void:
	var q: int = Global.gfx()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.63, 0.7)
	env.ambient_light_energy = 0.75
	if q > 0:
		env.fog_enabled = true
		env.fog_light_color = Color(0.05, 0.06, 0.08)
		env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62.0, 35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = q >= 2
	add_child(sun)
	geo = Node3D.new()
	add_child(geo)
	people = Node3D.new()
	add_child(people)
	dyn = Node3D.new()
	add_child(dyn)
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.2
	cam.far = 500.0
	add_child(cam)
	_build_floor(map)
	_build_tiles(map)
	_build_sites(map)
	_bomb = _box(Vector3(0.5, 0.3, 0.5), Color(0.85, 0.12, 0.1), 1.0)
	_bomb.visible = false
	dyn.add_child(_bomb)
	_guide_im = ImmediateMesh.new()
	_guide_mat = StandardMaterial3D.new()
	_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guide_mat.vertex_color_use_as_albedo = true
	_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_guide_mi = MeshInstance3D.new()
	_guide_mi.mesh = _guide_im
	_guide_mi.visible = false
	dyn.add_child(_guide_mi)

func activate(on: bool) -> void:
	visible = on
	cam.current = on
	if on:
		_cam_ready = false           # snap to the view on the first frame after switching on

## CAM button: first person, then the close, normal and far chase camera, then first person again.
func cycle_cam() -> void:
	cam_step = (cam_step + 1) % (CAM_STEPS.size() + 1)

func first_person() -> bool:
	return cam_step == FP_STEP

## True while the camera sits in the local soldier's eyes. A dead soldier is followed from behind.
func _fp_active() -> bool:
	return first_person() and _local != null and is_instance_valid(_local) and _local.alive

## Keeps the camera above the local soldier. focus is the 2D camera position (pixels).
func update_view(focus: Vector2, ads: bool, zoom: float) -> void:
	if _fp_active():
		_update_first_person(ads)
		return
	if _vm != null:
		_vm.visible = false
	cam.fov = lerpf(cam.fov, CHASE_FOV, 0.3)
	var tgt := Vector3(focus.x * M, 0.6, focus.y * M)
	var step: float = CAM_STEPS[1] if first_person() else CAM_STEPS[cam_step]
	var mult: float = step / maxf(zoom, 0.2)
	if ads:
		mult *= 0.8
	var want := tgt + Vector3(0.0, 21.0 * mult, 13.0 * mult)
	if _cam_ready:
		cam.global_position = cam.global_position.lerp(want, 0.35)
	else:
		cam.global_position = want
		_cam_ready = true
	cam.look_at(tgt, Vector3.UP)

## First person: the eyes of the local soldier, looking along its aim.
func _update_first_person(ads: bool) -> void:
	var p: Vector2 = _local.position
	var at := Vector3(p.x * M, EYE_CROUCH_H if _local.crouch else EYE_H, p.y * M)
	var cp := cos(fp_pitch)
	var fwd := Vector3(cos(_local.aim) * cp, sin(fp_pitch), sin(_local.aim) * cp)
	cam.global_position = at
	cam.look_at(at + fwd * 30.0, Vector3.UP)
	cam.fov = lerpf(cam.fov, FP_ADS_FOV if ads else FP_FOV, 0.3)
	_cam_ready = false               # the chase camera snaps when it comes back
	_update_viewmodel()

var _vm: Node3D = null
var _vm_gun: MeshInstance3D = null
var _vm_gun_id := ""

## First-person hands and gun, held in front of the camera (black gloves, like the reference art).
func _ensure_viewmodel() -> void:
	if _vm != null:
		return
	_vm = Node3D.new()
	cam.add_child(_vm)
	_vm_gun = _box(Vector3(0.1, 0.1, 0.44), Color(0.2, 0.2, 0.22), 1.0)
	_vm_gun.position = Vector3(0.16, -0.2, -0.5)
	_vm.add_child(_vm_gun)
	var glove := Color(0.12, 0.12, 0.14)
	for hp in [Vector3(0.14, -0.2, -0.42), Vector3(0.05, -0.19, -0.62)]:
		var h := _sphere(0.065, glove)
		h.position = hp
		_vm.add_child(h)

## Keeps the viewmodel showing the gun the local soldier holds.
func _update_viewmodel() -> void:
	_ensure_viewmodel()
	_vm.visible = true
	var wd: Dictionary = _local.cur_def()
	var wid: String = str(wd.get("id", ""))
	_vm_gun.visible = wid != ""
	if wid == "" or wid == _vm_gun_id:
		return
	_vm_gun_id = wid
	var sk: Dictionary = _local.skin_def(wd, _local.look)
	var length: float = clampf(float(wd.get("len", 30)) * M * 1.2, 0.2, 0.5)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.1, 0.1, length)
	_vm_gun.mesh = bm
	_vm_gun.material_override = _mat(sk.get("color", Color(0.3, 0.3, 0.32)), 1.0)

## FPS movement: stick up walks the way the soldier looks, and stick right strafes to its right.
static func view_relative(v: Vector2, aim: float) -> Vector2:
	var f := Vector2.from_angle(aim)
	var r := Vector2(-f.y, f.x)
	return (f * -v.y + r * v.x).limit_length(1.0)

## The floor point (in pixels) under a screen position. Used for mouse aiming in 3D.
func screen_to_floor(p: Vector2) -> Vector2:
	var o := cam.project_ray_origin(p)
	var n := cam.project_ray_normal(p)
	if absf(n.y) < 0.0001:
		return Vector2(o.x / M, o.z / M)
	var hit := o + n * (-o.y / n.y)
	return Vector2(hit.x / M, hit.z / M)

## Mirrors the match: soldiers (position, facing, weapon, lying down when dead, fog) and the bomb.
func sync(actors: Array, local_player) -> void:
	_local = local_player
	for a in actors:
		if not figures.has(a):
			figures[a] = _make_figure(a)
	for a in figures.keys():
		if not is_instance_valid(a) or not actors.has(a):
			(figures[a].root as Node3D).queue_free()
			figures.erase(a)
	for a in actors:
		_sync_one(a)
	_bomb.visible = game.bomb_state == "planted"
	_bomb.position = Vector3(game.bomb_pos.x * M, 0.15, game.bomb_pos.y * M)

func _sync_one(a) -> void:
	var fig: Dictionary = figures[a]
	var root: Node3D = fig.root
	var alive: bool = a.alive
	root.visible = a.visible and not (a == _local and _fp_active())
	root.position = Vector3(a.position.x * M, 0.0, a.position.y * M)
	root.rotation = Vector3(0.0, -a.aim, 0.0)
	var body: MeshInstance3D = fig.body
	var head: MeshInstance3D = fig.head
	if alive:
		body.rotation = Vector3.ZERO
		var squat: bool = a.crouch
		body.scale = Vector3(1.0, 0.72, 1.0) if squat else Vector3.ONE
		body.position = Vector3(0.0, 0.61 if squat else 0.85, 0.0)
		head.position = Vector3(0.0, 1.22 if squat else 1.85, 0.0)
	else:
		body.rotation = Vector3(0.0, 0.0, PI * 0.5)
		body.scale = Vector3.ONE
		body.position = Vector3(0.0, 0.36, 0.0)
		head.position = Vector3(0.9, 0.36, 0.0)
	_set_gun(fig, a, a.cur_def())
	if fig.gun != null:
		(fig.gun as Node3D).visible = alive
	var f: float = clampf(float(a.hp) / a.max_hp_now(), 0.0, 1.0)
	var hp: MeshInstance3D = fig.hp
	(hp.mesh as BoxMesh).size = Vector3(0.9 * maxf(f, 0.02), 0.07, 0.07)
	hp.position = Vector3(-0.45 * (1.0 - f), 2.45, 0.0)
	hp.visible = alive
	(fig.label as Label3D).visible = alive
	var em: Label3D = fig.emote
	em.visible = alive and a.emote_t > 0.0
	em.text = str(a.emote_text)

func _make_figure(a) -> Dictionary:
	var root := Node3D.new()
	people.add_child(root)
	var col: Color = _team_col(a)
	var body := _capsule(0.36, 1.7, col)
	root.add_child(body)
	var head := _sphere(0.19, Color(0.9, 0.76, 0.62))
	root.add_child(head)
	var hp := _box(Vector3(0.9, 0.07, 0.07), Color(0.3, 0.9, 0.35), 1.0)
	hp.position = Vector3(0.0, 2.45, 0.0)
	root.add_child(hp)
	var label := Label3D.new()
	label.text = str(a.actor_name)
	label.font_size = 36
	label.pixel_size = 0.008
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = col.lightened(0.4)
	label.position = Vector3(0.0, 2.75, 0.0)
	root.add_child(label)
	var em := Label3D.new()
	em.text = ""
	em.font_size = 36
	em.pixel_size = 0.008
	em.outline_size = 8
	em.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	em.no_depth_test = true
	em.position = Vector3(0.0, 3.1, 0.0)
	em.visible = false
	root.add_child(em)
	return {"root": root, "body": body, "head": head, "hp": hp, "label": label, "emote": em, "gun": null, "gun_id": ""}

## Shows the weapon the soldier holds, coloured with its gun skin. Rebuilt only on a weapon change.
func _set_gun(fig: Dictionary, a, wd: Dictionary) -> void:
	var wid: String = str(wd.id)
	if fig.gun_id == wid:
		return
	fig.gun_id = wid
	if fig.gun != null:
		(fig.gun as Node3D).queue_free()
	var sk: Dictionary = a.skin_def(wd, a.look)
	var length: float = float(wd.len) * M * 0.6
	var g := _box(Vector3(length, 0.12, 0.14), sk.color, 1.0)
	g.position = Vector3(0.3 + length * 0.5, 1.22, 0.0)
	(fig.root as Node3D).add_child(g)
	var hand_r := _sphere(0.07, Color(0.12, 0.12, 0.14))
	hand_r.position = Vector3(-0.26, -0.06, 0.0)
	g.add_child(hand_r)
	var hand_l := _sphere(0.07, Color(0.12, 0.12, 0.14))
	hand_l.position = Vector3(0.08, -0.02, 0.0)
	g.add_child(hand_l)
	fig.gun = g

func _team_col(a) -> Color:
	var fb := Color(0.3, 0.5, 0.9) if str(a.team) == "CT" else Color(0.85, 0.5, 0.2)
	return a.look.get("body", fb)

# ---------------------------------------------------------------- static map
func _build_floor(map) -> void:
	var sz := Vector2(float(map.W) * TILE_PX * M, float(map.H) * TILE_PX * M)
	var pm := PlaneMesh.new()
	pm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _mat(map.pal.floor, 1.0)
	mi.position = Vector3(sz.x * 0.5, 0.0, sz.y * 0.5)
	geo.add_child(mi)

func _build_tiles(map) -> void:
	var walls: Array = []
	var crates: Array = []
	var conts: Array = []
	var water: Array = []
	for y in range(map.H):
		for x in range(map.W):
			var t: int = map.tiles[y * map.W + x]
			var c := Vector2((x + 0.5) * TILE_PX, (y + 0.5) * TILE_PX)
			if t == 1:
				walls.append(c)
			elif t == 2:
				crates.append(c)
			elif t == 3:
				conts.append(c)
			elif t == 4:
				water.append(c)
	var span := TILE_PX * M
	_multi(walls, Vector3(span, WALL_H, span), map.pal.wall, WALL_H * 0.5)
	_multi(crates, Vector3(span * 0.9, CRATE_H, span * 0.9), map.pal.crate, CRATE_H * 0.5)
	_multi(conts, Vector3(span, CONT_H, span), map.pal.get("container", map.pal.wall_top), CONT_H * 0.5)
	_multi(water, Vector3(span, 0.04, span), map.pal.water, 0.02)

## One MultiMesh draw call for every tile of a kind (keeps phones fast).
func _multi(centers: Array, size: Vector3, col: Color, y: float) -> void:
	if centers.is_empty():
		return
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(col, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = centers.size()
	mm.mesh = bm
	for i in range(centers.size()):
		var c: Vector2 = centers[i]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c.x * M, y, c.y * M)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	geo.add_child(mmi)

func _build_sites(map) -> void:
	for k in map.sites:
		var r: Rect2 = map.sites[k]
		var mi := _box(Vector3(r.size.x * M, 0.03, r.size.y * M), Color(1.0, 0.8, 0.25), 0.28)
		mi.position = Vector3((r.position.x + r.size.x * 0.5) * M, 0.03, (r.position.y + r.size.y * 0.5) * M)
		geo.add_child(mi)

# ---------------------------------------------------------------- effects
## A tracer: a thin glowing bar from a to b.
func add_tracer(a: Vector2, b: Vector2, col: Color) -> void:
	if _items.size() >= MAX_ITEMS:
		return
	var pa := _at(a, 1.3)
	var pb := _at(b, 1.3)
	var d := pb - pa
	var len_m := d.length()
	if len_m < 0.05:
		return
	var mi := _box(Vector3(len_m, 0.06, 0.06), col, 0.95)
	(mi.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.position = (pa + pb) * 0.5
	mi.rotation = Vector3(0.0, -atan2(d.z, d.x), 0.0)
	dyn.add_child(mi)
	_items.append({"n": mi, "t": 0.0, "T": 0.07, "kind": "static"})

## A grenade in the air: a ball that arcs from a to b over flight seconds.
func add_flyer(k: String, a: Vector2, b: Vector2, flight: float) -> void:
	if _items.size() >= MAX_ITEMS:
		return
	var s := _sphere(0.2, _nade_col(k))
	dyn.add_child(s)
	_items.append({"n": s, "t": 0.0, "T": maxf(flight, 0.05), "kind": "flyer", "a": _at(a, 0.0), "b": _at(b, 0.0)})

## A landed grenade: smoke and fire stay as zones for dur seconds, flash and HE pop briefly.
func add_nade_effect(k: String, p: Vector2, r: float, dur: float) -> void:
	if _items.size() >= MAX_ITEMS:
		return
	var rad := r * M
	match k:
		"smoke":
			var sm: Array = Sprites.seq("fx/smoke_%02d.png", 4)
			if sm.is_empty():
				var z := _cyl(rad, 3.0, _nade_col("smoke"), 0.35)
				z.position = _at(p, 1.5)
				dyn.add_child(z)
				_items.append({"n": z, "t": 0.0, "T": maxf(dur, 0.1), "kind": "static"})
			else:
				for i in range(3):
					var ang := float(i) * TAU / 3.0 + 0.5
					add_billboard(sm, p + Vector2.from_angle(ang) * r * 0.35, r * 1.6, dur, 6.0, true)
		"molotov":
			var fire: Array = Sprites.seq("fx/fire_frame_%02d.png", 7)
			if fire.is_empty():
				var f := _cyl(rad, 0.5, _nade_col("molotov"), 0.45)
				f.position = _at(p, 0.25)
				dyn.add_child(f)
				_items.append({"n": f, "t": 0.0, "T": maxf(dur, 0.1), "kind": "static"})
			else:
				add_billboard(fire, p, r * 0.9, dur, 12.0, true)
				for i in range(4):
					var ang2 := float(i) * TAU / 4.0
					add_billboard(fire, p + Vector2.from_angle(ang2) * r * 0.45, r * 0.7, dur, 12.0, true)
		_:
			if k == "flash":
				add_billboard(Sprites.one("fx/grenade_flash_fx.png"), p, r * 2.4, 0.8, 0.0, false)
			var b := _sphere(maxf(rad * 0.5, 0.5), _nade_col(k))
			b.position = _at(p, 0.8)
			dyn.add_child(b)
			_items.append({"n": b, "t": 0.0, "T": 0.8, "kind": "grow"})

## A sprite from the art sheet standing on the floor at p (explosion, fire, smoke, flash, blood).
## frames play once over life, or loop at fps. h_px is its height in map pixels.
func add_billboard(frames: Array, p: Vector2, h_px: float, life: float, fps: float, loop: bool) -> void:
	if frames.is_empty() or _items.size() >= MAX_ITEMS:
		return
	var s := Sprite3D.new()
	s.texture = frames[0]
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.shaded = false
	var h_m := h_px * M
	s.pixel_size = h_m / float(frames[0].get_height())
	s.position = _at(p, h_m * 0.5)
	dyn.add_child(s)
	_items.append({"n": s, "t": 0.0, "T": maxf(life, 0.05), "kind": "anim", "frames": frames, "fps": fps, "loop": loop, "h": h_m})

## A small spray of particles (blood, sparks, debris) in 3D.
func burst(p: Vector2, col: Color, n: int) -> void:
	var base := _at(p, 0.8)
	for i in range(mini(n, 10)):
		if _items.size() >= MAX_ITEMS:
			return
		var s := _sphere(randf_range(0.04, 0.09), col)
		s.position = base
		dyn.add_child(s)
		var v := Vector3(randf_range(-3.0, 3.0), randf_range(1.0, 4.0), randf_range(-3.0, 3.0))
		_items.append({"n": s, "t": 0.0, "T": randf_range(0.35, 0.6), "kind": "burst", "v": v})

## Aim guide: a dashed line of fire on the floor, brighter as the long aim charges.
func set_guide(a: Vector2, b: Vector2, k: float) -> void:
	_guide = {"a": a, "b": b, "k": k}
	_rebuild_guide()

func clear_guide() -> void:
	if _guide.is_empty():
		return
	_guide = {}
	_rebuild_guide()

## Grenade landing preview: a dotted arc and the blast circle.
func set_nade_preview(a: Vector2, b: Vector2, r: float, k: String) -> void:
	_nade = {"a": a, "b": b, "r": r, "k": k}
	_rebuild_guide()

func clear_nade_preview() -> void:
	if _nade.is_empty():
		return
	_nade = {}
	_rebuild_guide()

func _rebuild_guide() -> void:
	_guide_im.clear_surfaces()
	var segs: Array = []
	var cols: Array = []
	if not _guide.is_empty():
		var kk: float = _guide.k
		_dashes(_at(_guide.a, 0.06), _at(_guide.b, 0.06), Color(1.0, 0.9, 0.6, 0.3 + 0.6 * kk), segs, cols)
	if not _nade.is_empty():
		var pa := _at(_nade.a, 0.0)
		var pb := _at(_nade.b, 0.0)
		var nc := Color(1.0, 0.95, 0.8, 0.9)
		var prev := pa + Vector3(0.0, 0.3, 0.0)
		for i in range(1, 17):
			var t := float(i) / 16.0
			var cur := pa.lerp(pb, t) + Vector3(0.0, 0.3 + 2.4 * sin(PI * t), 0.0)
			segs.append(prev)
			segs.append(cur)
			cols.append(nc)
			prev = cur
		var center := _at(_nade.b, 0.08)
		var rad: float = float(_nade.r) * M
		var pt := center + Vector3(rad, 0.0, 0.0)
		for j in range(1, 37):
			var ang := TAU * float(j) / 36.0
			var nxt := center + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
			segs.append(pt)
			segs.append(nxt)
			cols.append(nc)
			pt = nxt
	if cols.is_empty():
		_guide_mi.visible = false
		return
	_guide_mi.visible = true
	_guide_im.surface_begin(Mesh.PRIMITIVE_LINES, _guide_mat)
	for i in range(cols.size()):
		_guide_im.surface_set_color(cols[i])
		_guide_im.surface_add_vertex(segs[2 * i])
		_guide_im.surface_set_color(cols[i])
		_guide_im.surface_add_vertex(segs[2 * i + 1])
	_guide_im.surface_end()

func _dashes(a: Vector3, b: Vector3, col: Color, segs: Array, cols: Array) -> void:
	var d := b - a
	var total := d.length()
	if total < 0.1:
		return
	var dir := d / total
	var t := 0.0
	while t < total:
		var t2 := minf(t + 0.5, total)
		segs.append(a + dir * t)
		segs.append(a + dir * t2)
		cols.append(col)
		t += 0.85

func _process(delta: float) -> void:
	var i := _items.size() - 1
	while i >= 0:
		var it: Dictionary = _items[i]
		it.t = float(it.t) + delta
		var n: Node3D = it.n
		if not is_instance_valid(n) or float(it.t) >= float(it.T):
			if is_instance_valid(n):
				n.queue_free()
			_items.remove_at(i)
		else:
			_step_item(it, n, delta)
		i -= 1

func _step_item(it: Dictionary, n: Node3D, delta: float) -> void:
	var k: float = clampf(float(it.t) / float(it.T), 0.0, 1.0)
	match str(it.kind):
		"flyer":
			var pa: Vector3 = it.a
			var pb: Vector3 = it.b
			n.position = pa.lerp(pb, k) + Vector3(0.0, 0.25 + 2.4 * sin(PI * k), 0.0)
		"grow":
			n.scale = Vector3.ONE * lerpf(0.3, 1.0, minf(k * 3.0, 1.0))
		"burst":
			n.position += it.v * delta
			it.v = it.v + Vector3(0.0, -14.0 * delta, 0.0)
			n.scale = Vector3.ONE * (1.0 - k)
		"anim":
			var fr: Array = it.frames
			var idx: int = 0
			var alpha: float = 1.0 - k
			if bool(it.loop):
				idx = int(float(it.t) * float(it.fps)) % fr.size()
				alpha = 0.9
			else:
				idx = mini(int(k * float(fr.size())), fr.size() - 1)
			var sp := n as Sprite3D
			if sp != null:
				sp.texture = fr[idx]
				sp.pixel_size = float(it.h) / float(fr[idx].get_height())   # keep the height steady across frames
				sp.modulate = Color(1.0, 1.0, 1.0, alpha)

# ---------------------------------------------------------------- helpers
func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x * M, y, p.y * M)

func _nade_col(k: String) -> Color:
	match k:
		"smoke":
			return Color(0.72, 0.72, 0.75)
		"flash":
			return Color(1.0, 1.0, 0.95)
		"he":
			return Color(0.3, 0.6, 0.3)
		"molotov":
			return Color(1.0, 0.5, 0.15)
	return Color.WHITE

func _mat(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _box(size: Vector3, col: Color, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, alpha)
	return mi

func _sphere(r: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	mi.mesh = sm
	mi.material_override = _mat(col, 1.0)
	return mi

func _capsule(r: float, h: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = _mat(col, 1.0)
	return mi

func _cyl(r: float, h: float, col: Color, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = r
	cy.bottom_radius = r
	cy.height = h
	mi.mesh = cy
	mi.material_override = _mat(col, alpha)
	return mi
