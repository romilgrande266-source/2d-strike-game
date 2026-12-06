extends Node2D
## Tile-grid map: collision, line-of-sight raycasts, A* navigation and rendering.
## Tile ids: 0 floor, 1 wall, 2 crate, 3 container, 4 water (blocks movement only).

const TILE := 48
const Sprites = preload("res://scripts/sprites.gd")
## Debris from the art sheet scattered on open floor beside walls and crates (drawn only).
const DECOR := ["misc/sandbags.png", "misc/tyres.png", "misc/cone.png", "misc/hazard_barrel.png", "misc/misc_03.png", "misc/misc_04.png", "misc/barrier.png"]

var W := 0
var H := 0
var tiles := PackedByteArray()
var data := {}
var pal := {}
var astar: AStarGrid2D
var walkable: Array = []
var sites := {}                 # "A" -> Rect2 (pixels)
var spawn_pts := {"CT": [], "T": []}
var size_px := Vector2.ZERO

# ------------------------------------------------------------------ building
func build(def: Dictionary) -> void:
	data = def
	W = int(def.w)
	H = int(def.h)
	pal = def.pal
	size_px = Vector2(W * TILE, H * TILE)
	tiles.resize(W * H)
	tiles.fill(0)
	for x in range(W):
		_put(x, 0, 1)
		_put(x, H - 1, 1)
	for y in range(H):
		_put(0, y, 1)
		_put(W - 1, y, 1)
	for r in def.walls:
		_apply(r, 1)
	for r in def.crates:
		_apply(r, 2)
	for r in def.containers:
		_apply(r, 3)
	for r in def.water:
		_apply(r, 4)
	for k in def.sites:
		var s: Array = def.sites[k]
		sites[k] = Rect2(s[0] * TILE, s[1] * TILE, s[2] * TILE, s[3] * TILE)
		# Keep bomb sites clear of walls so they are always usable.
	_collect_walkable()
	spawn_pts["T"] = _rect_points(def.t_spawn)
	spawn_pts["CT"] = _rect_points(def.ct_spawn)
	_build_astar()
	queue_redraw()

func _put(x: int, y: int, t: int) -> void:
	if x >= 0 and y >= 0 and x < W and y < H:
		tiles[y * W + x] = t

func _expand(r: Array) -> Array:
	var x: int = r[0]
	var y: int = r[1]
	var w: int = r[2]
	var h: int = r[3]
	var out: Array = [r]
	var mx := [W - x - w, y, w, h]
	var my := [x, H - y - h, w, h]
	var mr := [W - x - w, H - y - h, w, h]
	match str(data.sym):
		"x":
			out.append(mx)
		"y":
			out.append(my)
		"xy":
			out.append(mx)
			out.append(my)
			out.append(mr)
		"r":
			out.append(mr)
	return out

func _apply(r: Array, t: int) -> void:
	for rr in _expand(r):
		for yy in range(int(rr[1]), int(rr[1]) + int(rr[3])):
			for xx in range(int(rr[0]), int(rr[0]) + int(rr[2])):
				_put(xx, yy, t)

func _collect_walkable() -> void:
	walkable.clear()
	for y in range(H):
		for x in range(W):
			if not is_solid(x, y):
				walkable.append(tile_center(Vector2i(x, y)))

func _rect_points(r: Array) -> Array:
	var pts: Array = []
	for y in range(int(r[1]), int(r[1]) + int(r[3])):
		for x in range(int(r[0]), int(r[0]) + int(r[2])):
			if not is_solid(x, y):
				pts.append(tile_center(Vector2i(x, y)))
	return pts

func _build_astar() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, W, H)
	astar.cell_size = Vector2(TILE, TILE)
	astar.offset = Vector2(TILE * 0.5, TILE * 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in range(H):
		for x in range(W):
			if is_solid(x, y):
				astar.set_point_solid(Vector2i(x, y), true)
			elif _solid_neighbors(x, y) > 0:
				astar.set_point_weight_scale(Vector2i(x, y), 2.0)

func _solid_neighbors(x: int, y: int) -> int:
	var c := 0
	for yy in range(y - 1, y + 2):
		for xx in range(x - 1, x + 2):
			if (xx != x or yy != y) and is_solid(xx, yy):
				c += 1
	return c

# ------------------------------------------------------------------- queries
func tile_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= W or y >= H:
		return 1
	return tiles[y * W + x]

func is_solid(x: int, y: int) -> bool:
	return tile_at(x, y) != 0

func blocks_sight(x: int, y: int) -> bool:
	var t := tile_at(x, y)
	return t >= 1 and t <= 3

func world_to_tile(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))

func tile_center(t: Vector2i) -> Vector2:
	return Vector2(t.x * TILE + TILE * 0.5, t.y * TILE + TILE * 0.5)

func cover_score(p: Vector2) -> int:
	var t := world_to_tile(p)
	return _solid_neighbors(t.x, t.y)

func site_at(p: Vector2) -> String:
	for k in sites:
		if (sites[k] as Rect2).has_point(p):
			return k
	return ""

func site_center(site: String) -> Vector2:
	return (sites[site] as Rect2).get_center()

func random_point_in_rect(r: Rect2, margin: float = 24.0) -> Vector2:
	var best := r.get_center()
	for _i in range(12):
		var p := Vector2(
			randf_range(r.position.x + margin, r.end.x - margin),
			randf_range(r.position.y + margin, r.end.y - margin))
		var t := world_to_tile(p)
		if not is_solid(t.x, t.y) and _solid_neighbors(t.x, t.y) == 0:
			return p
		if not is_solid(t.x, t.y):
			best = p
	var bt := world_to_tile(best)
	if is_solid(bt.x, bt.y):
		var f := nearest_free(bt, 4)
		if f.x >= 0:
			return tile_center(f)
	return best

func nearest_free(t: Vector2i, max_r: int) -> Vector2i:
	if not is_solid(t.x, t.y):
		return t
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				if not is_solid(t.x + dx, t.y + dy):
					return Vector2i(t.x + dx, t.y + dy)
	return Vector2i(-1, -1)

func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := nearest_free(world_to_tile(from), 3)
	var b := nearest_free(world_to_tile(to), 4)
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	return astar.get_point_path(a, b)

## Circle vs. tile-grid collision resolution.
func resolve_circle(p: Vector2, r: float) -> Vector2:
	for _i in range(2):
		var tx := floori(p.x / TILE)
		var ty := floori(p.y / TILE)
		for yy in range(ty - 1, ty + 2):
			for xx in range(tx - 1, tx + 2):
				if not is_solid(xx, yy):
					continue
				var rx0 := float(xx * TILE)
				var ry0 := float(yy * TILE)
				var cx := clampf(p.x, rx0, rx0 + TILE)
				var cy := clampf(p.y, ry0, ry0 + TILE)
				var dx := p.x - cx
				var dy := p.y - cy
				var d2 := dx * dx + dy * dy
				if d2 >= r * r:
					continue
				if d2 > 0.0001:
					var d := sqrt(d2)
					p.x += dx / d * (r - d)
					p.y += dy / d * (r - d)
				else:
					var l := p.x - rx0
					var rr := rx0 + TILE - p.x
					var u := p.y - ry0
					var dn := ry0 + TILE - p.y
					var m := minf(minf(l, rr), minf(u, dn))
					if m == l:
						p.x = rx0 - r
					elif m == rr:
						p.x = rx0 + TILE + r
					elif m == u:
						p.y = ry0 - r
					else:
						p.y = ry0 + TILE + r
	return p

## Grid DDA ray cast. Returns the distance to the first blocking tile or max_dist.
func raycast(from: Vector2, dir: Vector2, max_dist: float, move_mode: bool = false) -> float:
	var cx := floori(from.x / TILE)
	var cy := floori(from.y / TILE)
	if _blocked(cx, cy, move_mode):
		return 0.0
	var step_x := 1 if dir.x > 0.0 else -1
	var step_y := 1 if dir.y > 0.0 else -1
	var t_max_x := INF
	var t_max_y := INF
	var t_dx := INF
	var t_dy := INF
	if absf(dir.x) > 0.000001:
		var nx := float((cx + (1 if dir.x > 0.0 else 0)) * TILE)
		t_max_x = (nx - from.x) / dir.x
		t_dx = TILE / absf(dir.x)
	if absf(dir.y) > 0.000001:
		var ny := float((cy + (1 if dir.y > 0.0 else 0)) * TILE)
		t_max_y = (ny - from.y) / dir.y
		t_dy = TILE / absf(dir.y)
	var t := 0.0
	while true:
		if t_max_x < t_max_y:
			t = t_max_x
			t_max_x += t_dx
			cx += step_x
		else:
			t = t_max_y
			t_max_y += t_dy
			cy += step_y
		if t > max_dist:
			return max_dist
		if _blocked(cx, cy, move_mode):
			return t
	return max_dist

func _blocked(x: int, y: int, move_mode: bool) -> bool:
	return is_solid(x, y) if move_mode else blocks_sight(x, y)

func has_los(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var l := d.length()
	if l < 1.0:
		return true
	return raycast(a, d / l, l) >= l

## Can a circle of radius r travel in a straight line from a to b?
func clear_move(a: Vector2, b: Vector2, r: float) -> bool:
	var d := b - a
	var l := d.length()
	if l < 1.0:
		return true
	var dir := d / l
	var perp := Vector2(-dir.y, dir.x) * (r * 0.9)
	if raycast(a, dir, l, true) < l:
		return false
	if raycast(a + perp, dir, l, true) < l:
		return false
	if raycast(a - perp, dir, l, true) < l:
		return false
	return true

func to_ascii() -> String:
	var s := ""
	for y in range(H):
		var line := ""
		for x in range(W):
			line += ".#XCw"[tile_at(x, y)]
		s += line + "\n"
	return s

# ----------------------------------------------------------------- rendering
func _draw() -> void:
	if W == 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 777 + W * 31 + H
	draw_rect(Rect2(Vector2.ZERO, size_px), pal.floor)
	# Floor variation
	for y in range(H):
		for x in range(W):
			if tile_at(x, y) == 4:
				continue
			var r := rng.randf()
			var o := Vector2(x * TILE, y * TILE)
			if r < 0.22:
				draw_rect(Rect2(o, Vector2(TILE, TILE)), pal.floor2)
			elif r < 0.30:
				draw_circle(o + Vector2(rng.randf_range(8, 40), rng.randf_range(8, 40)), rng.randf_range(2, 5), pal.detail)
			elif r < 0.34:
				var a := o + Vector2(rng.randf_range(4, 20), rng.randf_range(4, 44))
				draw_line(a, a + Vector2(rng.randf_range(8, 24), rng.randf_range(-6, 6)), pal.detail, 1.5)
	# Subtle grid
	var gc := Color(0, 0, 0, 0.05)
	for x in range(W + 1):
		draw_line(Vector2(x * TILE, 0), Vector2(x * TILE, H * TILE), gc, 1.0)
	for y in range(H + 1):
		draw_line(Vector2(0, y * TILE), Vector2(W * TILE, y * TILE), gc, 1.0)
	# Small debris on open floor beside walls and crates. Cosmetic only: it does not block movement.
	var drng := RandomNumberGenerator.new()
	drng.seed = 4242 + W * 17 + H * 3
	for y in range(H):
		for x in range(W):
			if tile_at(x, y) != 0 or drng.randf() > 0.07 or _solid_neighbors(x, y) == 0:
				continue
			var dt: Texture2D = Sprites.tex(DECOR[drng.randi() % DECOR.size()])
			if dt == null:
				continue
			var k := minf(TILE * 0.9 / float(dt.get_width()), TILE * 0.9 / float(dt.get_height()))
			var sz := Vector2(dt.get_width(), dt.get_height()) * k
			draw_texture_rect(dt, Rect2(Vector2(x * TILE, y * TILE) + (Vector2(TILE, TILE) - sz) * 0.5, sz), false)
	# Spawn zones
	_draw_zone(data.ct_spawn, Color(0.25, 0.5, 1.0, 0.12))
	_draw_zone(data.t_spawn, Color(1.0, 0.55, 0.15, 0.12))
	# Bomb sites
	for k in sites:
		var r: Rect2 = sites[k]
		draw_rect(r, Color(1.0, 0.85, 0.2, 0.10))
		var step := 24.0
		var x := r.position.x
		while x < r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + 8), Color(1, 0.85, 0.2, 0.5), 2.0)
			draw_line(Vector2(x, r.end.y), Vector2(x, r.end.y - 8), Color(1, 0.85, 0.2, 0.5), 2.0)
			x += step
		var yy := r.position.y
		while yy < r.end.y:
			draw_line(Vector2(r.position.x, yy), Vector2(r.position.x + 8, yy), Color(1, 0.85, 0.2, 0.5), 2.0)
			draw_line(Vector2(r.end.x, yy), Vector2(r.end.x - 8, yy), Color(1, 0.85, 0.2, 0.5), 2.0)
			yy += step
	# Water
	for y in range(H):
		for x in range(W):
			if tile_at(x, y) == 4:
				var o := Vector2(x * TILE, y * TILE)
				draw_rect(Rect2(o, Vector2(TILE, TILE)), pal.water)
				if (x + y) % 2 == 0:
					draw_line(o + Vector2(8, 16), o + Vector2(24, 12), Color(1, 1, 1, 0.18), 2.0)
					draw_line(o + Vector2(22, 34), o + Vector2(40, 30), Color(1, 1, 1, 0.18), 2.0)
	# Shadows for solids
	for y in range(H):
		for x in range(W):
			var t := tile_at(x, y)
			if t >= 1 and t <= 3:
				draw_rect(Rect2(x * TILE + 5, y * TILE + 7, TILE, TILE), Color(0, 0, 0, 0.28))
	# Walls (merged horizontal runs)
	for y in range(H):
		var x := 0
		while x < W:
			if tile_at(x, y) == 1:
				var x2 := x
				while x2 + 1 < W and tile_at(x2 + 1, y) == 1:
					x2 += 1
				var rect := Rect2(x * TILE, y * TILE, (x2 - x + 1) * TILE, TILE)
				draw_rect(rect, pal.wall)
				draw_rect(rect.grow(-4), pal.wall_top)
				draw_rect(Rect2(rect.position + Vector2(4, 4), Vector2(rect.size.x - 8, 5)), Color(1, 1, 1, 0.10))
				x = x2 + 1
			else:
				x += 1
	# Crates and containers
	for y in range(H):
		for x in range(W):
			var t := tile_at(x, y)
			var o := Vector2(x * TILE, y * TILE)
			var crate: Texture2D = null
			if t == 2:
				crate = Sprites.tex("misc/crate_01.png" if (x + y) % 2 == 0 else "misc/crate_02.png")
			if crate != null:
				draw_texture_rect(crate, Rect2(o, Vector2(TILE, TILE)), false)
			elif t == 2:
				draw_rect(Rect2(o, Vector2(TILE, TILE)), pal.crate_dark)
				draw_rect(Rect2(o + Vector2(3, 3), Vector2(TILE - 6, TILE - 6)), pal.crate)
				draw_rect(Rect2(o + Vector2(9, 9), Vector2(TILE - 18, TILE - 18)), pal.crate_dark, false, 2.0)
				draw_line(o + Vector2(9, 9), o + Vector2(TILE - 9, TILE - 9), pal.crate_dark, 2.0)
				draw_line(o + Vector2(TILE - 9, 9), o + Vector2(9, TILE - 9), pal.crate_dark, 2.0)
			elif t == 3:
				var cols := [Color(0.72, 0.22, 0.18), Color(0.2, 0.42, 0.7), Color(0.22, 0.55, 0.35), Color(0.82, 0.55, 0.15)]
				var c: Color = cols[(x / 3 + y / 7) % 4]
				draw_rect(Rect2(o, Vector2(TILE, TILE)), c.darkened(0.45))
				draw_rect(Rect2(o + Vector2(2, 2), Vector2(TILE - 4, TILE - 4)), c)
				for i in range(1, 4):
					draw_line(o + Vector2(i * 12, 3), o + Vector2(i * 12, TILE - 3), c.darkened(0.3), 2.0)
				draw_rect(Rect2(o + Vector2(2, 2), Vector2(TILE - 4, 4)), Color(1, 1, 1, 0.14))

func _draw_zone(r: Array, c: Color) -> void:
	draw_rect(Rect2(r[0] * TILE, r[1] * TILE, r[2] * TILE, r[3] * TILE), c)
