extends Control
## Spectator overlay shown while you are eliminated. It sits at the top centre, under the score bar,
## and shows the player you watch, who is still alive for each team, and the buttons < PREV,
## FREE CAM and NEXT >. It is drawn with code only: a dark panel and the default Godot buttons.
## No artwork files are used.

const PANEL_W := 440.0
const PANEL_H := 160.0
const PANEL_TOP := 74.0  # the score bar at the top ends at y = 64

var game
var _info: Label
var _alive: RichTextLabel
var _free: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# The panel sits at the top centre, under the score bar.
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -PANEL_W * 0.5
	panel.offset_right = PANEL_W * 0.5
	panel.offset_top = PANEL_TOP
	panel.offset_bottom = PANEL_TOP + PANEL_H
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	# Everything inside the panel: the text lines on top, the three buttons below them.
	var box := VBoxContainer.new()
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 14.0
	box.offset_top = 10.0
	box.offset_right = -14.0
	box.offset_bottom = -10.0
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_info = Label.new()
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_theme_font_size_override("font_size", 20)
	_info.add_theme_color_override("font_color", Color(1.0, 0.9, 0.45))
	box.add_child(_info)
	_alive = RichTextLabel.new()
	_alive.bbcode_enabled = true
	_alive.fit_content = true
	_alive.scroll_active = false
	_alive.custom_minimum_size = Vector2(0, 44)
	_alive.add_theme_font_size_override("normal_font_size", 14)
	box.add_child(_alive)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(_button("< PREV", func(): game.cycle_spectate(-1)))
	_free = _button("FREE CAM", func(): game.toggle_free_cam())
	row.add_child(_free)
	row.add_child(_button("NEXT >", func(): game.cycle_spectate(1)))

## The dark panel behind the controls. Drawn by code, so it needs no image file.
func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.82)
	sb.border_color = Color(0.3, 0.36, 0.46, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	return sb

## A plain button with the default Godot style.
func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(118, 42)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.93, 0.97, 1.0))
	b.pressed.connect(cb)
	b.pressed.connect(func(): Sfx.play("ui_click", 0.8))
	return b

func _process(_delta: float) -> void:
	var show: bool = game != null and game.player != null and not game.player.alive and game.phase != "match_over"
	visible = show
	if not show:
		return
	var t = game.spectate_target()
	if game.free_cam:
		_info.text = "FREE CAMERA  -  move with WASD or the left stick"
	elif t == null:
		_info.text = "NO SOLDIERS LEFT ALIVE"
	else:
		var tn := "Counter-Terrorists" if t.team == "CT" else "Terrorists"
		_info.text = "SPECTATING  %s   (%s)" % [t.actor_name, tn]
	_free.text = "FOLLOW" if game.free_cam else "FREE CAM"
	var ct_names: Array = []
	var t_names: Array = []
	for a in game.actors:
		if a.alive:
			if a.team == "CT":
				ct_names.append(a.actor_name)
			else:
				t_names.append(a.actor_name)
	_alive.text = "[center][color=#7fb6ff]CT alive %d: %s[/color]\n[color=#ffa040]T alive %d: %s[/color][/center]" % [ct_names.size(), ", ".join(PackedStringArray(ct_names)), t_names.size(), ", ".join(PackedStringArray(t_names))]
