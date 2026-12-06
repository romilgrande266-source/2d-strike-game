extends Control
## Spectator overlay shown while you are eliminated. The panel is the bezel from the spectator artwork
## (assets/spectate/panel_frame.png) with the text drawn live on top: the player you watch, who is
## still alive for each team, and the buttons < PREV, FREE CAM and NEXT >. Without the artwork the
## same controls are drawn with the default Godot style.

const SPEC_DIR := "res://assets/spectate/"
const PANEL_W := 440.0
const PANEL_H := 214.0

var game
var _info: Label
var _alive: RichTextLabel
var _free: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# The panel sits at the bottom centre, above the bottom edge.
	var panel := NinePatchRect.new()
	if ResourceLoader.exists(SPEC_DIR + "panel_frame.png"):
		panel.texture = load(SPEC_DIR + "panel_frame.png")
		panel.patch_margin_left = 26
		panel.patch_margin_top = 26
		panel.patch_margin_right = 26
		panel.patch_margin_bottom = 26
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -PANEL_W * 0.5
	panel.offset_right = PANEL_W * 0.5
	panel.offset_top = -PANEL_H - 14.0
	panel.offset_bottom = -14.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	# Everything inside the bezel: text lines on top, the three buttons below them.
	var box := VBoxContainer.new()
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 34.0
	box.offset_top = 30.0
	box.offset_right = -34.0
	box.offset_bottom = -26.0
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

## A metal button: the blue button artwork when it exists, otherwise the default style.
func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(118, 42)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.93, 0.97, 1.0))
	if ResourceLoader.exists(SPEC_DIR + "button_bg.png"):
		var tex: Texture2D = load(SPEC_DIR + "button_bg.png")
		var sb := StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 9.0
		sb.texture_margin_top = 9.0
		sb.texture_margin_right = 9.0
		sb.texture_margin_bottom = 9.0
		b.add_theme_stylebox_override("normal", sb)
		var hov := sb.duplicate() as StyleBoxTexture
		hov.modulate_color = Color(1.12, 1.12, 1.18)
		b.add_theme_stylebox_override("hover", hov)
		var prs := sb.duplicate() as StyleBoxTexture
		prs.modulate_color = Color(0.78, 0.8, 0.86)
		b.add_theme_stylebox_override("pressed", prs)
		var dis := sb.duplicate() as StyleBoxTexture
		dis.modulate_color = Color(0.5, 0.52, 0.56)
		b.add_theme_stylebox_override("disabled", dis)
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
