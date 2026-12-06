extends Control
## Drag-and-drop editor for the touch buttons: position, size and opacity of each
## button, with separate layouts for offline and multiplayer play.

signal closed

const TouchControls = preload("res://scripts/touch_controls.gd")

var _key := "offline"
var _all: Dictionary = {}
var _sel := ""
var _drag := false
var _drag_off := Vector2.ZERO
var _key_btn: Button
var _sel_l: Label
var _size_s: HSlider
var _alpha_s: HSlider
var _syncing := false
var _font: Font
var _panel: Control
var _vb: VBoxContainer
var _head: HBoxContainer
var _save_row: HBoxContainer
var _min_btn: Button
var _minimized := false
var _panel_drag := false
var _placed := false

func _ready() -> void:
	theme = Global.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	visible = false
	_build_ui()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(380, 0)
	add_child(_panel)
	_vb = VBoxContainer.new()
	_panel.add_child(_vb)
	_head = HBoxContainer.new()
	_vb.add_child(_head)
	var title := Label.new()
	title.text = "CUSTOMIZE BUTTONS"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.mouse_default_cursor_shape = Control.CURSOR_MOVE
	title.gui_input.connect(_on_title_input)
	_head.add_child(title)
	_min_btn = Button.new()
	_min_btn.text = "_"
	_min_btn.custom_minimum_size = Vector2(46, 40)
	_min_btn.tooltip_text = "Minimize"
	_min_btn.pressed.connect(_toggle_min)
	_head.add_child(_min_btn)
	_key_btn = Button.new()
	_key_btn.pressed.connect(_switch_key)
	_vb.add_child(_key_btn)
	var hint := Label.new()
	hint.text = "Drag the title to move this panel. Drag a button or stick to move it. Tap one to select it, then change its size or opacity. Stick position applies when locked."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vb.add_child(hint)
	_sel_l = Label.new()
	_vb.add_child(_sel_l)
	_size_s = _slider_row(_vb, "Size", 0.6, 1.8)
	_alpha_s = _slider_row(_vb, "Opacity", 0.2, 1.0)
	var r1 := HBoxContainer.new()
	_vb.add_child(r1)
	r1.add_child(_btn("RESET SELECTED", func(): _reset_sel()))
	r1.add_child(_btn("RESET ALL", func(): _reset_all()))
	_save_row = HBoxContainer.new()
	_vb.add_child(_save_row)
	_save_row.add_child(_btn("SAVE", _save))
	_save_row.add_child(_btn("CANCEL", func(): cancel()))

## Dragging the title moves the panel, so it never has to cover the buttons.
func _on_title_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_panel_drag = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _panel_drag:
		_panel.position = _clamp_panel(_panel.position + event.relative)
		accept_event()

func _clamp_panel(p: Vector2) -> Vector2:
	var room := size - _panel.size
	return Vector2(clampf(p.x, 0.0, maxf(room.x, 0.0)), clampf(p.y, 0.0, maxf(room.y, 0.0)))

## Minimize hides everything except the title and SAVE / CANCEL, so the buttons under it are free to move.
func _toggle_min() -> void:
	_minimized = not _minimized
	for c in _vb.get_children():
		if c != _head and c != _save_row:
			c.visible = not _minimized
	_min_btn.text = "+" if _minimized else "_"

func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(170, 46)
	b.pressed.connect(cb)
	return b

func _slider_row(vb: VBoxContainer, label: String, lo: float, hi: float) -> HSlider:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(90, 0)
	hb.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.02
	s.custom_minimum_size = Vector2(240, 36)
	s.value_changed.connect(func(v): _on_slider(label, v))
	hb.add_child(s)
	vb.add_child(hb)
	return s

func _on_slider(label: String, v: float) -> void:
	if _syncing or _sel == "":
		return
	var L: Dictionary = _all[_key][_sel]
	if label == "Size":
		L["s"] = v
	else:
		L["a"] = v
	queue_redraw()

func open() -> void:
	_key = "offline"
	_sel = ""
	_load_all()
	visible = true
	if not _placed:
		_placed = true
		var ms: Vector2 = _panel.get_combined_minimum_size()
		_panel.position = _clamp_panel(Vector2((size.x - ms.x) * 0.5, (size.y - ms.y) * 0.5))
	_refresh_ui()
	queue_redraw()

func cancel() -> void:
	visible = false
	closed.emit()

## Layout keys and button ids for the mode that is on: 2D (offline / mp) or 3D.
func _pre() -> String:
	return "3d_" if Global.view_3d else ""

func _ids() -> Array:
	var base: Array = TouchControls.IDS_3D if Global.view_3d else TouchControls.IDS
	if Global.control_mode == 0:
		return base.filter(func(id): return id != "fire")
	return base

func _load_all() -> void:
	_all = {
		"offline": TouchControls.merged(Profile.get_layout(_pre() + "offline"), Global.view_3d),
		"mp": TouchControls.merged(Profile.get_layout(_pre() + "mp"), Global.view_3d),
	}

func _switch_key() -> void:
	_key = "mp" if _key == "offline" else "offline"
	_sel = ""
	_refresh_ui()
	queue_redraw()

func _refresh_ui() -> void:
	_key_btn.text = "Layout: %s   (tap to switch)" % ("OFFLINE" if _key == "offline" else "MULTIPLAYER")
	if _sel == "":
		_sel_l.text = "Selected: none"
		return
	_sel_l.text = "Selected: %s" % TouchControls.LABELS[_sel]
	_syncing = true
	var L: Dictionary = _all[_key][_sel]
	_size_s.value = float(L.s)
	_alpha_s.value = float(L.a)
	_syncing = false

func _reset_sel() -> void:
	if _sel != "":
		_all[_key][_sel] = TouchControls.DEFAULTS[_sel].duplicate()
		_refresh_ui()
		queue_redraw()

func _reset_all() -> void:
	_all[_key] = TouchControls.merged({}, Global.view_3d)
	_sel = ""
	_refresh_ui()
	queue_redraw()

func _save() -> void:
	Profile.set_layout(_pre() + "offline", _all["offline"])
	Profile.set_layout(_pre() + "mp", _all["mp"])
	Sfx.play("ui_confirm")
	cancel()

func _center(id: String) -> Vector2:
	var L: Dictionary = _all[_key][id]
	return Vector2(float(L.x) * size.x, float(L.y) * size.y)

func _radius(id: String) -> float:
	var L: Dictionary = _all[_key][id]
	return float(TouchControls.RADIUS[id]) * float(L.s) * TouchControls.scale_for(size.y)

func _hit(p: Vector2) -> String:
	for id in _ids() + TouchControls.STICK_IDS:
		if p.distance_to(_center(id)) <= _radius(id) * 1.1:
			return id
	return ""

func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var id := _hit(event.position)
			_drag = id != ""
			if _drag:
				_sel = id
				_drag_off = _center(id) - event.position
				_refresh_ui()
		else:
			_drag = false
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and _drag and _sel != "":
		var p: Vector2 = event.position + _drag_off
		p.x = clampf(p.x, 0.0, size.x)
		p.y = clampf(p.y, 0.0, size.y)
		var L: Dictionary = _all[_key][_sel]
		L["x"] = p.x / size.x
		L["y"] = p.y / size.y
		queue_redraw()
		accept_event()

func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.05, 0.6))
	# Sticks first, so the buttons sit on top of them.
	for id in TouchControls.STICK_IDS:
		_draw_handle(id, Color(0.9, 0.95, 1.0) if id == "stick_move" else Color(1.0, 0.92, 0.85))
	for id in _ids():
		_draw_handle(id, Color.WHITE)

## One control in the editor: its circle, a ring and its name. Stick names are smaller.
func _draw_handle(id: String, text_col: Color) -> void:
	var L: Dictionary = _all[_key][id]
	var c := _center(id)
	var r := _radius(id)
	var fill := Color(0.1, 0.13, 0.18, clampf(float(L.a) + 0.15, 0.2, 1.0))
	if id == _sel:
		fill = Color(0.55, 0.36, 0.1, 0.9)
	draw_circle(c, r, fill)
	draw_arc(c, r, 0.0, TAU, 32, Color(0.9, 0.92, 1.0, 0.9), 2.5)
	var fs := 14 if id.begins_with("stick") else int(maxf(12.0, r * 0.5))
	draw_string(_font, c + Vector2(-r, fs * 0.35), TouchControls.LABELS[id], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, text_col)
