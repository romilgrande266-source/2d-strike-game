extends Control
## Boot screen: waits for the procedural audio to finish generating, then opens the menu.

var _t := 0.0

func _ready() -> void:
	theme = Global.ui_theme

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if Sfx.is_ready and _t > 0.6:
		set_process(false)
		get_tree().change_scene_to_file("res://scenes/menu.tscn")

func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.043, 0.055, 0.075))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, s.y * 0.42), "2D STRIKE", HORIZONTAL_ALIGNMENT_CENTER, s.x, 72, Color(0.96, 0.63, 0.16))
	draw_string(font, Vector2(0, s.y * 0.42 + 44), "Generating sounds and music...", HORIZONTAL_ALIGNMENT_CENTER, s.x, 24, Color(0.7, 0.75, 0.82))
	var bw := minf(s.x * 0.5, 520.0)
	var bx := (s.x - bw) * 0.5
	var by := s.y * 0.42 + 80.0
	draw_rect(Rect2(bx, by, bw, 14), Color(0.15, 0.18, 0.23))
	draw_rect(Rect2(bx, by, bw * Sfx.progress, 14), Color(0.96, 0.63, 0.16))
