extends Control
## 3D-mode HUD: a crosshair where the soldier is aiming, and floating damage numbers.
const M_PX := 2.0 / 48.0   # metres per pixel, the same scale as view3d.gd

var game
var _nums: Array = []      # {pos: Vector3, text: String, col: Color, t: float}

func add_number(world_px: Vector2, text: String, col: Color) -> void:
	_nums.append({"pos": Vector3(world_px.x * M_PX, 1.3, world_px.y * M_PX), "text": text, "col": col, "t": 0.0})
	if _nums.size() > 24:
		_nums.pop_front()

func _process(delta: float) -> void:
	for n in _nums:
		n["t"] = float(n["t"]) + delta
	_nums = _nums.filter(func(n): return float(n["t"]) < 0.9)
	queue_redraw()

func _draw() -> void:
	if game == null or game.view3d == null or not Global.view_3d or not game.view3d.visible:
		return
	var cam = game.view3d.cam
	var font := ThemeDB.fallback_font
	for n in _nums:
		var t: float = n["t"]
		var p: Vector3 = n["pos"] + Vector3(0, t * 1.2, 0)
		if cam.is_position_behind(p):
			continue
		var sp: Vector2 = cam.unproject_position(p)
		var col: Color = n["col"]
		col.a = 1.0 - t / 0.9
		draw_string(font, sp + Vector2(-30, 0), str(n["text"]), HORIZONTAL_ALIGNMENT_CENTER, 60, 24, col)
	var pl = game.player
	if pl == null or not pl.alive:
		return
	var c := size * 0.5
	if not game.view3d.first_person():
		var aim_px: Vector2 = pl.position + Vector2.from_angle(pl.aim) * 420.0
		var wp := Vector3(aim_px.x * M_PX, 0.4, aim_px.y * M_PX)
		if cam.is_position_behind(wp):
			return
		c = cam.unproject_position(wp)
	var gap := 4.0 + float(pl.bloom) * 0.6
	var col := Color(1, 1, 1, 0.9)
	draw_line(c + Vector2(-gap - 9, 0), c + Vector2(-gap, 0), col, 2.0)
	draw_line(c + Vector2(gap, 0), c + Vector2(gap + 9, 0), col, 2.0)
	draw_line(c + Vector2(0, -gap - 9), c + Vector2(0, -gap), col, 2.0)
	draw_line(c + Vector2(0, gap), c + Vector2(0, gap + 9), col, 2.0)
	draw_circle(c, 1.5, col)
