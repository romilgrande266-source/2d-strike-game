extends Control
## Main menu: offline match setup, LAN multiplayer entry, loadout (characters and shop),
## settings, the button layout editor and help. Built entirely in code.

const MapData = preload("res://scripts/map_data.gd")
const UiTheme = preload("res://scripts/ui_theme.gd")
const Loadout = preload("res://scripts/loadout.gd")
const MapDataScript = preload("res://scripts/map_data.gd")
const ControlsEditor = preload("res://scripts/controls_editor.gd")
const UiFx = preload("res://scripts/ui_fx.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const Sprites = preload("res://scripts/sprites.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SoldierPreview = preload("res://scripts/soldier_preview.gd")
## Leaves and snow drifting over the menu background, from the art sheet's environment set.
const FLAKE_ART := ["env/env_04.png", "env/env_05.png", "env/env_09.png", "env/env_10.png", "env/env_02.png", "env/env_08.png"]
## Rank mode art, shown dimmed behind the RANK panel.
const RANK_BG := "res://assets/rank/rank_mode_bg.png"

const MENU_CREAM := Color(0.91, 0.89, 0.82)
const MENU_GRAY := Color(0.62, 0.65, 0.6)
const MENU_BLUE := Color(0.36, 0.61, 0.84)
var _menu_items: Array = []
var _main: Control
var _play: Control
var _settings: Control
var _help: Control
var _loadout: Control
var _editor: Control
var _coin_l: Label
var _t := 0.0
var _streaks: Array = []
var _flakes: Array = []
var _font: Font

var _practice: Control
var _rank: Control
var _bots: Control
var _bot_count_label: Label
var _search: Control
var _search_status: Label
var _search_detail: Label
var _search_id := 0
var _rank_lobby: Control
var _lobby_ct: VBoxContainer
var _lobby_t: VBoxContainer
var _lobby_rows: Array = []
var _lobby_roster: Array = []
var _lobby_is_ready := false
var _lobby_ready_btn: Button
var _lobby_start_btn: Button
var _lobby_note: Label
var _practice_stats: Label
var _rank_info: Label
var _rank_bg: TextureRect

func _ready() -> void:
	theme = Global.ui_theme
	_font = ThemeDB.fallback_font
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in range(14):
		_streaks.append(_new_streak(true))
	_build_main()
	_build_play()
	_build_settings()
	_build_help()
	_build_practice()
	_build_rank()
	_build_bot_setup()
	_build_search()
	_build_rank_lobby()
	_loadout = Loadout.new()
	_loadout.closed.connect(func(): _show(_main))
	add_child(_loadout)
	_editor = ControlsEditor.new()
	_editor.closed.connect(func(): _show(_settings))
	add_child(_editor)
	for p in [_play, _settings, _help, _practice, _rank, _loadout, _editor]:
		if p != null:
			p.visible = false
	_show(_main)

func _new_streak(initial: bool) -> Dictionary:
	return {
		"x": randf() * 1280.0 if initial else -200.0,
		"y": randf() * 720.0,
		"v": randf_range(500.0, 1400.0),
		"l": randf_range(60.0, 220.0),
		"c": Color(1.0, randf_range(0.6, 0.9), 0.3, randf_range(0.15, 0.5)),
	}

## Android back button: leave the current sub-panel, do nothing on the main menu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _editor.visible:
			_editor.cancel()
		elif _loadout.visible or _play.visible or _settings.visible or _help.visible or _practice.visible or _rank.visible:
			Sfx.play("ui_click", 0.7)
			_show(_main)

func _process(delta: float) -> void:
	_t += delta
	_step_flakes(delta)
	for i in range(_streaks.size()):
		var s: Dictionary = _streaks[i]
		s["x"] = float(s["x"]) + float(s["v"]) * delta
		if float(s["x"]) - float(s["l"]) > size.x + 50.0:
			_streaks[i] = _new_streak(false)
	if _coin_l != null:
		_coin_l.text = "Coins: %d" % Profile.coins
	queue_redraw()

func _new_flake(initial: bool) -> Dictionary:
	var rel: String = FLAKE_ART[randi() % FLAKE_ART.size()]
	return {
		"x": randf() * 1280.0,
		"y": randf() * 720.0 if initial else -30.0,
		"vx": randf_range(-25.0, 25.0),
		"vy": randf_range(30.0, 80.0),
		"r": randf() * TAU,
		"spin": randf_range(-1.5, 1.5),
		"k": randf_range(1.4, 2.2),
		"tex": Sprites.tex(rel),
	}

func _step_flakes(delta: float) -> void:
	if _flakes.is_empty():
		for i in range(18):
			_flakes.append(_new_flake(true))
	for i in range(_flakes.size()):
		var f: Dictionary = _flakes[i]
		f["x"] = float(f["x"]) + float(f["vx"]) * delta + sin(_t + float(f["r"])) * 12.0 * delta
		f["y"] = float(f["y"]) + float(f["vy"]) * delta
		f["r"] = float(f["r"]) + float(f["spin"]) * delta
		if float(f["y"]) > size.y + 30.0:
			_flakes[i] = _new_flake(false)

func _draw_flakes() -> void:
	for f in _flakes:
		var t: Texture2D = f["tex"]
		if t == null:
			continue
		var k: float = float(f["k"])
		var w: float = float(t.get_width()) * k
		var h: float = float(t.get_height()) * k
		draw_set_transform(Vector2(float(f["x"]), float(f["y"])), float(f["r"]), Vector2.ONE)
		draw_texture_rect(t, Rect2(-w * 0.5, -h * 0.5, w, h), false, Color(1, 1, 1, 0.55))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## One of the art sheet's standing soldiers, idling beside the main menu. foot = where its feet stand.
func _draw_soldier(foot: Vector2, rel: String) -> void:
	var t: Texture2D = Sprites.tex(rel)
	if t == null:
		return
	var h := minf(size.y * 0.7, 380.0)
	var w := h * float(t.get_width()) / float(t.get_height())
	var bob := sin(_t * 2.0) * 3.0
	draw_texture_rect(t, Rect2(foot.x - w * 0.5, foot.y - h + bob, w, h), false, Color(1, 1, 1, 0.92))

func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.043, 0.055, 0.075))
	var step := 64.0
	var off := fmod(_t * 14.0, step)
	var gc := Color(0.12, 0.16, 0.22, 0.6)
	var x := -off
	while x < s.x:
		draw_line(Vector2(x, 0), Vector2(x, s.y), gc, 1.0)
		x += step
	var y := -off
	while y < s.y:
		draw_line(Vector2(0, y), Vector2(s.x, y), gc, 1.0)
		y += step
	for st in _streaks:
		draw_line(Vector2(float(st["x"]) - float(st["l"]), float(st["y"])), Vector2(float(st["x"]), float(st["y"])), st["c"], 2.0)
	_draw_flakes()
	if _main != null and _main.visible and s.x >= 900.0:
		_draw_map_diagram()
	var c := Vector2(s.x * 0.5, s.y * 0.5)
	var pulse := 1.0 + 0.04 * sin(_t * 2.0)
	var cc := Color(0.96, 0.63, 0.16, 0.06)
	draw_arc(c, 330.0 * pulse, 0.0, TAU, 64, cc, 6.0)
	draw_arc(c, 250.0 * pulse, 0.0, TAU, 64, cc, 3.0)
	draw_line(c + Vector2(-420, 0), c + Vector2(420, 0), cc, 3.0)
	draw_line(c + Vector2(0, -330), c + Vector2(0, 330), cc, 3.0)
	draw_colored_polygon(PackedVector2Array([Vector2(0, s.y), Vector2(220, s.y), Vector2(0, s.y - 220)]), Color(0.23, 0.51, 0.96, 0.18))
	draw_colored_polygon(PackedVector2Array([Vector2(s.x, 0), Vector2(s.x - 220, 0), Vector2(s.x, 220)]), Color(0.98, 0.45, 0.09, 0.18))
	draw_string(_font, Vector2(10, s.y - 10), "v1.1  |  offline and LAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.35))

# ---------------------------------------------------------------- helpers
func _show(panel: Control) -> void:
	# Leaving Settings saves the sensitivity sliders (the mode cards and reset save at once).
	if _settings != null and _settings.visible and panel != _settings:
		Global.save_settings()
	for p in [_main, _play, _settings, _help, _loadout, _editor, _practice, _rank, _bots, _search, _rank_lobby]:
		if p == null:
			continue
		var was_visible: bool = p.visible
		p.visible = (p == panel)
		if p == panel and not was_visible:
			UiFx.pop_in(p)
	if _rank_bg != null:
		_rank_bg.visible = (panel == _rank)

func _panel(title: String, width: float, close_cb := Callable()) -> Array:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(width, 0)
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	pc.add_child(vb)
	if title != "":
		var l := Label.new()
		l.text = title
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 36)
		l.add_theme_color_override("font_color", UiTheme.ACCENT)
		if close_cb.is_valid():
			var row := HBoxContainer.new()
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(l)
			var x := Button.new()
			x.text = "X"
			x.custom_minimum_size = Vector2(46, 46)
			x.tooltip_text = "Back to menu"
			x.pressed.connect(func(): Sfx.play("ui_click", 0.8))
			x.pressed.connect(close_cb)
			row.add_child(x)
			vb.add_child(row)
		else:
			vb.add_child(l)
	return [cc, vb]

## Puts the sheet's 3D button art on a button whose label has art. The label stays on the
## button (menus and tests still read it) but its text is drawn invisible, so the art shows.
func _art_button(b: Button) -> void:
	var art: Texture2D = Sprites.button_art(b.text)
	if art == null:
		return
	b.icon = art
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for col_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(col_name, Color(0, 0, 0, 0))

func _button(text: String, cb: Callable, h: float = 58.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	_art_button(b)
	b.pressed.connect(func(): Sfx.play("ui_click", 0.8))
	b.pressed.connect(cb)
	return b

func _cycle(vb: Control, label: String, options: Array, current: int, on_change: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 52)
	var state := [clampi(current, 0, maxi(options.size() - 1, 0))]
	var refresh := func():
		b.text = "%s:   < %s >" % [label, str(options[state[0]])]
	refresh.call()
	b.pressed.connect(func():
		state[0] = (state[0] + 1) % options.size()
		refresh.call()
		Sfx.play("ui_click", 0.8)
		on_change.call(state[0]))
	vb.add_child(b)

func _toggle(vb: Control, label: String, value: bool, on_change: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 52)
	var state := [value]
	var refresh := func():
		b.text = "%s:   %s" % [label, "ON" if state[0] else "OFF"]
	refresh.call()
	b.pressed.connect(func():
		state[0] = not state[0]
		refresh.call()
		Sfx.play("ui_click", 0.8)
		on_change.call(state[0]))
	vb.add_child(b)

## Speaker or music-note picture in front of a volume label. Null when the art is missing.
func _sound_icon(label: String) -> TextureRect:
	var t: Texture2D = Sprites.tex("sound/music_note.png" if label.begins_with("Music") else "sound/speaker_waves.png")
	if t == null:
		return null
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = Vector2(26, 26)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _slider(vb: Control, label: String, value: float, lo: float, hi: float, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	var ic := _sound_icon(label)
	if ic != null:
		hb.add_child(ic)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(150, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(110, 40)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	hb.add_child(s)
	vb.add_child(hb)

# ---------------------------------------------------------------- panels
func _build_main() -> void:
	var cc := MarginContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_theme_constant_override("margin_left", 64)
	cc.add_theme_constant_override("margin_top", 56)
	add_child(cc)
	_main = cc
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vb.add_theme_constant_override("separation", 2)
	var main_scroll := TouchScroll.new()
	main_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cc.add_child(main_scroll)
	main_scroll.add_child(vb)
	var title := Label.new()
	title.text = "2D\nStrike"
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", MENU_CREAM)
	vb.add_child(title)
	var tagline := Label.new()
	tagline.text = "Top-down team rounds with bots, played over LAN or a phone hotspot."
	tagline.add_theme_font_size_override("font_size", 18)
	tagline.add_theme_color_override("font_color", MENU_GRAY)
	vb.add_child(tagline)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 22)
	vb.add_child(gap)
	_menu_items.clear()
	_add_menu_item(vb, "Play on LAN", "Host or join a match on the same hotspot.", func(): _open_lobby("wifi"))
	_add_menu_item(vb, "ONLINE (INTERNET)", "Friends, player search and 4-digit internet rooms.", func(): UiFx.change_scene(get_tree(), "res://scenes/online_hub.tscn"))
	_add_menu_item(vb, "Practice", "Train offline: targets, bots, unlimited ammo option.", func(): _refresh_practice(); _show(_practice))
	_add_menu_item(vb, "Rank", "Offline rank: ranked matches vs bots, saved on this device.", func(): _refresh_rank(); _show(_rank))
	_add_menu_item(vb, "Play vs bots", "", func(): _show(_play))
	_add_menu_item(vb, "Settings", "", func(): _show(_settings))
	if not OS.has_feature("android") and not OS.has_feature("web") and not OS.has_feature("ios"):
		_add_menu_item(vb, "Quit", "", func(): get_tree().quit())
	_select_menu_item(0)
	var links := Control.new()
	links.custom_minimum_size = Vector2(0, 26)
	vb.add_child(links)
	_add_menu_link(vb, "LOADOUT & SHOP", func(): _loadout.open(); _show(_loadout))
	_add_menu_link(vb, "HOW TO PLAY", func(): _show(_help))
	_coin_l = Label.new()
	_coin_l.add_theme_font_size_override("font_size", 16)
	_coin_l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vb.add_child(_coin_l)

func _add_menu_item(vb: VBoxContainer, text: String, sub: String, cb: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	vb.add_child(row)
	var idx := _menu_items.size()
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(6, 0)
	bar.size_flags_vertical = Control.SIZE_FILL
	bar.color = MENU_BLUE
	row.add_child(bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 40)
	b.pressed.connect(func(): Sfx.play("ui_click", 0.8))
	b.pressed.connect(cb)
	b.mouse_entered.connect(_select_menu_item.bind(idx))
	b.focus_entered.connect(_select_menu_item.bind(idx))
	col.add_child(b)
	if sub != "":
		var sl := Label.new()
		sl.text = sub
		sl.add_theme_font_size_override("font_size", 17)
		sl.add_theme_color_override("font_color", MENU_GRAY)
		col.add_child(sl)
	_menu_items.append({"bar": bar, "btn": b})

func _select_menu_item(idx: int) -> void:
	for i in range(_menu_items.size()):
		var e: Dictionary = _menu_items[i]
		var on: bool = i == idx
		e.bar.visible = on
		var c: Color = MENU_CREAM if on else MENU_GRAY
		for cn in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			e.btn.add_theme_color_override(cn, c)

func _add_menu_link(vb: VBoxContainer, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", MENU_GRAY)
	b.add_theme_color_override("font_hover_color", MENU_CREAM)
	b.pressed.connect(func(): Sfx.play("ui_click", 0.8))
	b.pressed.connect(cb)
	vb.add_child(b)

## Map sketch from the 2D Strike design sheet, drawn on the right of the main menu.
## Coordinates are the sheet's 1456 x 819 layout, scaled to fit the window.
func _draw_map_diagram() -> void:
	var s := size
	var k: float = minf(s.x / 1456.0, s.y / 819.0)
	var off := Vector2(s.x - 1456.0 * k, (s.y - 819.0 * k) * 0.5)
	var wall := Color(0.2, 0.23, 0.21)
	var blue := Color(0.36, 0.61, 0.84)
	var gold := Color(0.85, 0.6, 0.2)
	var crate := Color(0.29, 0.26, 0.2)
	var ring := Color(0.55, 0.6, 0.6, 0.75)
	var lw: float = maxf(15.0 * k, 2.0)
	draw_rect(Rect2(off + Vector2(690, 117) * k, Vector2(713, 585) * k), wall, false, lw)
	draw_line(off + Vector2(1009, 117) * k, off + Vector2(1009, 350) * k, wall, lw)
	draw_line(off + Vector2(690, 350) * k, off + Vector2(1009, 350) * k, wall, lw)
	_dashed_rect(off + Vector2(785, 182) * k, Vector2(125, 103) * k, Color(0.3, 0.5, 0.7, 0.85), maxf(2.0 * k, 1.5))
	_dashed_rect(off + Vector2(785, 408) * k, Vector2(125, 206) * k, Color(0.7, 0.5, 0.2, 0.85), maxf(2.0 * k, 1.5))
	for r in [Rect2(1137, 170, 46, 46), Rect2(728, 500, 46, 46), Rect2(864, 591, 34, 34)]:
		draw_rect(Rect2(off + r.position * k, r.size * k), crate)
	var cc := off + Vector2(1205, 410) * k
	var rad: float = 110.0 * k
	for i in range(20):
		var a0: float = TAU * float(i) / 20.0
		draw_arc(cc, rad, a0, a0 + TAU / 40.0, 6, ring, maxf(2.0 * k, 1.5))
	var pb := _perimeter_pt(Vector2(785, 182), Vector2(125, 103), _t / 10.0)
	draw_circle(off + pb * k, 8.0 * k, blue)
	var ang: float = TAU * fposmod(_t / 13.0, 1.0)
	draw_circle(off + (Vector2(1205, 410) + Vector2(cos(ang), sin(ang)) * 110.0) * k, 9.0 * k, blue)
	var po := _perimeter_pt(Vector2(785, 408), Vector2(125, 206), _t / 10.0 + 0.5)
	draw_circle(off + po * k, 8.0 * k, gold)

## Point on the rectangle's outline after fraction u (0..1) of one clockwise lap from its top-left corner.
func _perimeter_pt(pos: Vector2, sz: Vector2, u: float) -> Vector2:
	var d: float = fposmod(u, 1.0) * 2.0 * (sz.x + sz.y)
	if d < sz.x:
		return pos + Vector2(d, 0.0)
	d -= sz.x
	if d < sz.y:
		return pos + Vector2(sz.x, d)
	d -= sz.y
	if d < sz.x:
		return pos + Vector2(sz.x - d, sz.y)
	d -= sz.x
	return pos + Vector2(0.0, sz.y - d)

func _dashed_rect(pos: Vector2, sz: Vector2, col: Color, w: float) -> void:
	var a := pos
	var b := pos + Vector2(sz.x, 0.0)
	var c := pos + sz
	var d := pos + Vector2(0.0, sz.y)
	draw_dashed_line(a, b, col, w, 10.0)
	draw_dashed_line(b, c, col, w, 10.0)
	draw_dashed_line(c, d, col, w, 10.0)
	draw_dashed_line(d, a, col, w, 10.0)

func _build_play() -> void:
	var arr := _panel("MATCH SETUP", 560.0, func(): _show(_main))
	_play = arr[0]
	var vb: VBoxContainer = arr[1]
	var modes := ["Bomb Defusal", "Team Deathmatch", "Deathmatch (free for all)", "Arms Race"]
	var mode_ids := ["bomb", "tdm", "ffa", "arms"]
	_cycle(vb, "Mode", modes, maxi(0, mode_ids.find(Global.mode)), func(i): Global.mode = mode_ids[i])
	_cycle(vb, "Your team", ["Counter-Terrorists", "Terrorists"], 0 if Global.player_team == "CT" else 1, func(i): Global.player_team = "CT" if i == 0 else "T")
	var map_names: Array = []
	for i in range(MapData.count()):
		map_names.append(MapData.get_map(i).name)
	_cycle(vb, "Map", map_names, Global.map_index, func(i): Global.map_index = i)
	_cycle(vb, "Difficulty", Global.DIFFICULTY_NAMES, Global.difficulty, func(i): Global.difficulty = i)
	vb.add_child(_button("AI BOT SETUP   (bots, difficulty, personality, team balance)", func(): _refresh_bot_count(); _show(_bots), 52.0))
	var rounds := [5, 8, 12]
	_cycle(vb, "Rounds to win", rounds, maxi(0, rounds.find(Global.rounds_to_win)), func(i): Global.rounds_to_win = rounds[i])
	var kills := [20, 30, 50]
	_cycle(vb, "TDM kill limit", kills, maxi(0, kills.find(Global.kill_limit)), func(i): Global.kill_limit = kills[i])
	var mins := [3, 5, 10, 15]
	_cycle(vb, "Deathmatch minutes", mins, maxi(0, mins.find(Global.ffa_minutes)), func(i): Global.ffa_minutes = mins[i])
	var fkills := [15, 30, 50]
	_cycle(vb, "Deathmatch kills to win", fkills, maxi(0, fkills.find(Global.ffa_score_limit)), func(i): Global.ffa_score_limit = fkills[i])
	var hb := HBoxContainer.new()
	var back := _button("BACK", func(): Global.save_settings(); _show(_main))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(back)
	var start := _button("START MATCH", _start_match, 62.0)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(start)
	vb.add_child(hb)

## Opens the LAN lobby. `view` is wifi (create or join), find (rescan for local players)
## or list (the rooms on the network). The lobby reads it once when it opens.
func _open_lobby(view: String) -> void:
	Net.lobby_view = view
	UiFx.change_scene(get_tree(), "res://scenes/lobby.tscn")

func _start_match() -> void:
	Global.practice = false
	Global.rank_match = false
	Global.save_settings()
	Sfx.play("ui_confirm")
	Net.stop()
	UiFx.change_scene(get_tree(), "res://scenes/game.tscn")

func _build_practice() -> void:
	var arr := _panel("PRACTICE", 640.0, func(): _show(_main))
	_practice = arr[0]
	_practice.visible = false
	var vb: VBoxContainer = arr[1]
	var intro := Label.new()
	intro.text = "Train offline against AI bots. No rank points and no penalties. Your accuracy and kills are saved to your practice stats."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(intro)
	_cycle(vb, "Bot difficulty", Global.DIFFICULTY_NAMES, Global.difficulty, func(i): Global.difficulty = i)
	_cycle(vb, "Targets", ["Stationary", "Moving", "Both"], Global.practice_targets, func(i): Global.practice_targets = i)
	_toggle(vb, "Unlimited ammo", Global.practice_unlimited, func(v): Global.practice_unlimited = v)
	_practice_stats = Label.new()
	_practice_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_practice_stats)
	vb.add_child(_button("START PRACTICE", _start_practice, 62.0))
	vb.add_child(_button("BACK", func(): _show(_main)))

func _refresh_practice() -> void:
	var p: Dictionary = Profile.practice
	var acc := 0.0 if int(p.shots) == 0 else 100.0 * float(p.hits) / float(p.shots)
	_practice_stats.text = "Your practice so far: %d sessions, accuracy %.0f%% (%d hits / %d shots), %d kills." % [int(p.sessions), acc, int(p.hits), int(p.shots), int(p.kills)]

## Full-screen rank art behind the RANK panel. It is added before the panel so it draws underneath,
## and _show turns it on only while the RANK panel is open.
func _rank_backdrop() -> TextureRect:
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(1.0, 1.0, 1.0, 0.35)
	if ResourceLoader.exists(RANK_BG):
		bg.texture = load(RANK_BG) as Texture2D
	bg.visible = false
	add_child(bg)
	return bg

func _build_rank() -> void:
	_rank_bg = _rank_backdrop()
	var arr := _panel("RANK", 640.0, func(): _show(_main))
	_rank = arr[0]
	_rank.visible = false
	var vb: VBoxContainer = arr[1]
	var tag := Label.new()
	tag.text = "OFFLINE RANK"
	tag.add_theme_font_size_override("font_size", 22)
	tag.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vb.add_child(tag)
	_rank_info = Label.new()
	_rank_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_rank_info)
	_cycle(vb, "Bot difficulty", Global.DIFFICULTY_NAMES, Global.difficulty, func(i): Global.difficulty = i)
	_cycle(vb, "Your team", ["Counter-Terrorists", "Terrorists"], 0 if Global.player_team == "CT" else 1, func(i): Global.player_team = "CT" if i == 0 else "T")
	var online := _button("ONLINE RANK   (not available: no matchmaking server)", func(): pass, 52.0)
	online.disabled = true
	vb.add_child(online)
	vb.add_child(_button("FIND MATCH   (offline, vs AI)", _start_rank, 62.0))
	var note := Label.new()
	note.text = "Offline rank is saved on this device only. It is never shown on the online leaderboard."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(note)
	vb.add_child(_button("BACK", func(): _show(_main)))

func _refresh_rank() -> void:
	var r: Dictionary = Profile.rank_offline
	var lines: Array = []
	lines.append("Tier: %s    Points: %d" % [Profile.rank_tier_name(), int(r.points)])
	lines.append("Record: %d W / %d L    Kills / Deaths: %d / %d" % [int(r.wins), int(r.losses), int(r.kills), int(r.deaths)])
	lines.append("Recent matches:")
	var ms: Array = r.matches
	for i in range(mini(ms.size(), 6)):
		var m: Dictionary = ms[i]
		lines.append("  %s  %s  %+d RP  K%d D%d" % [str(m.date), str(m.result), int(m.gain), int(m.kills), int(m.deaths)])
	if ms.is_empty():
		lines.append("  No ranked matches yet.")
	_rank_info.text = "\n".join(lines)

func _start_practice() -> void:
	Global.save_settings()
	Sfx.play("ui_confirm")
	Global.mode = "tdm"
	Global.team_size = 3
	Global.practice = true
	Global.rank_match = false
	Net.stop()
	UiFx.change_scene(get_tree(), "res://scenes/game.tscn")

## Ranked: the search screen, then the 10-slot lobby. Offline only: no matchmaking server exists yet.
func _start_rank() -> void:
	Global.save_settings()
	Sfx.play("ui_confirm")
	Global.mode = "bomb"
	Global.rounds_to_win = 6
	Global.team_size = 5
	Global.map_index = clampi(Global.map_index, 0, MapDataScript.count() - 1)
	Global.practice = false
	Global.rank_match = true
	_begin_search()

func _build_bot_setup() -> void:
	var arr := _panel("AI BOT SETUP", 640.0, func(): _show(_play))
	_bots = arr[0]
	_bots.visible = false
	var vb: VBoxContainer = arr[1]
	var intro := Label.new()
	intro.text = "AI bots play alongside you. A match holds 10 soldiers at most, so you can add up to %d bots." % Global.MAX_BOTS
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(intro)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var minus := _button("-", func(): _set_bot_count(Global.bot_count - 1), 52.0)
	minus.custom_minimum_size = Vector2(72, 52)
	row.add_child(minus)
	_bot_count_label = Label.new()
	_bot_count_label.custom_minimum_size = Vector2(380, 52)
	_bot_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bot_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bot_count_label.add_theme_font_size_override("font_size", 22)
	row.add_child(_bot_count_label)
	var plus := _button("+", func(): _set_bot_count(Global.bot_count + 1), 52.0)
	plus.custom_minimum_size = Vector2(72, 52)
	row.add_child(plus)
	vb.add_child(row)
	_cycle(vb, "Difficulty", Global.DIFFICULTY_NAMES, Global.difficulty, func(i): Global.difficulty = i)
	_cycle(vb, "Personality", Global.PERSONALITY_NAMES, maxi(0, Global.PERSONALITY_IDS.find(Global.bot_personality)), func(i): Global.bot_personality = Global.PERSONALITY_IDS[i])
	_toggle(vb, "Automatic team balance", Global.auto_balance, func(v): Global.auto_balance = v)
	var note := Label.new()
	note.text = "Balance on: the two sides differ by at most one soldier. Balance off: every bot joins the enemy side. Applies to Bomb Defusal, Team Deathmatch and Deathmatch; Arms Race is always one free-for-all pool."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(note)
	vb.add_child(_button("SAVE", func(): Global.save_settings(); Sfx.play("ui_confirm"); _show(_play), 58.0))

func _set_bot_count(n: int) -> void:
	Global.bot_count = clampi(n, 1, Global.MAX_BOTS)
	_refresh_bot_count()
	Sfx.play("ui_click", 0.8)

func _refresh_bot_count() -> void:
	if _bot_count_label == null:
		return
	var n: int = Global.bot_count
	_bot_count_label.text = "%d bot%s  +  you  =  %d soldiers" % [n, "" if n == 1 else "s", n + 1]

func _build_search() -> void:
	var arr := _panel("SEARCHING FOR MATCH", 640.0, func(): _cancel_search())
	_search = arr[0]
	_search.visible = false
	var vb: VBoxContainer = arr[1]
	_search_status = Label.new()
	_search_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_search_status.add_theme_font_size_override("font_size", 30)
	vb.add_child(_search_status)
	_search_detail = Label.new()
	_search_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_search_detail)
	vb.add_child(_button("CANCEL SEARCH", func(): _cancel_search(), 56.0))

func _begin_search() -> void:
	_search_id += 1
	_search_status.text = "SEARCHING FOR MATCH"
	_search_detail.text = "Online players: none. This build has no matchmaking server, so AI bots fill every empty slot and are labelled AI."
	_show(_search)
	_search_later(1.6, _search_id, 1)

func _search_later(secs: float, id: int, stage: int) -> void:
	get_tree().create_timer(secs).timeout.connect(func(): _search_step(id, stage))

func _search_step(id: int, stage: int) -> void:
	if id != _search_id or _search == null or not _search.visible:
		return
	if stage == 1:
		_search_status.text = "MATCH FOUND"
		Sfx.play("ui_confirm")
		_search_later(1.0, id, 2)
	elif stage == 2:
		_search_status.text = "JOINING LOBBY"
		_search_later(0.8, id, 3)
	else:
		_open_rank_lobby()

func _cancel_search() -> void:
	_search_id += 1
	Global.rank_match = false
	Sfx.play("ui_click", 0.8)
	_show(_rank)

func _build_rank_lobby() -> void:
	var arr := _panel("RANKED LOBBY", 900.0, func(): _leave_rank_lobby())
	_rank_lobby = arr[0]
	_rank_lobby.visible = false
	var vb: VBoxContainer = arr[1]
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	vb.add_child(cols)
	var ctc := VBoxContainer.new()
	ctc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tc := VBoxContainer.new()
	tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctc.add_child(_lobby_header("COUNTER-TERRORIST TEAM"))
	tc.add_child(_lobby_header("TERRORIST TEAM"))
	_lobby_ct = VBoxContainer.new()
	_lobby_t = VBoxContainer.new()
	ctc.add_child(_lobby_ct)
	tc.add_child(_lobby_t)
	cols.add_child(ctc)
	cols.add_child(tc)
	_lobby_note = Label.new()
	_lobby_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lobby_note)
	var online_note := Label.new()
	online_note.text = "Online ranked is not available: this build has no matchmaking server. Offline matches are saved to your offline rank only."
	online_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(online_note)
	_lobby_ready_btn = _button("READY", func(): _toggle_ready(), 56.0)
	vb.add_child(_lobby_ready_btn)
	_lobby_start_btn = _button("START MATCH", func(): _launch_rank(), 62.0)
	vb.add_child(_lobby_start_btn)
	vb.add_child(_button("LEAVE LOBBY", func(): _leave_rank_lobby(), 52.0))

func _lobby_header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", UiTheme.ACCENT)
	return l

## Ten fixed slots, five per side. The player's own slot is marked YOU; every other slot is an AI bot.
func _open_rank_lobby() -> void:
	Global.rank_seed = randi()
	var look := {"CT": Profile.look_for("CT"), "T": Profile.look_for("T")}
	var seats := [{"peer": 1, "name": Global.player_name, "team": Global.player_team, "token": Profile.token, "look": look}]
	_lobby_roster = Catalog.make_roster_sized({"CT": 5, "T": 5}, seats, Global.rank_seed)
	_lobby_is_ready = false
	_lobby_rows.clear()
	for col in [_lobby_ct, _lobby_t]:
		for c in col.get_children():
			c.queue_free()
	for r in _lobby_roster:
		var rd: Dictionary = r
		var team := str(rd.team)
		var human := int(rd.peer) != 0
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0, 56)
		row.add_theme_constant_override("separation", 8)
		var pv := SoldierPreview.new()
		pv.look = rd.look
		pv.team = team
		pv.weapon = "ak47"
		pv.pscale = 1.3
		pv.custom_minimum_size = Vector2(48, 48)
		row.add_child(pv)
		var nm := Label.new()
		nm.text = str(rd.name)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var st := Label.new()
		st.add_theme_font_size_override("font_size", 15)
		row.add_child(st)
		(_lobby_ct if team == "CT" else _lobby_t).add_child(row)
		_lobby_rows.append({"label": st, "human": human, "difficulty": Global.DIFFICULTY_NAMES[Global.difficulty]})
	_refresh_lobby()
	_show(_rank_lobby)

func _refresh_lobby() -> void:
	for i in range(_lobby_rows.size()):
		var e: Dictionary = _lobby_rows[i]
		var st: Label = e.label
		if bool(e.human):
			st.text = "PLAYER READY" if _lobby_is_ready else "PLAYER NOT READY"
		else:
			st.text = "AI BOT  |  %s  |  BOT STATUS: READY" % str(e.difficulty)
	_lobby_ready_btn.text = "CANCEL READY" if _lobby_is_ready else "READY"
	_lobby_start_btn.disabled = not _lobby_is_ready
	_lobby_note.text = "%d of 10 soldiers   |   5 Counter-Terrorists vs 5 Terrorists   |   %d AI bots" % [_lobby_rows.size(), _lobby_rows.size() - 1]

func _toggle_ready() -> void:
	_lobby_is_ready = not _lobby_is_ready
	Sfx.play("ui_click", 0.8)
	_refresh_lobby()

func _launch_rank() -> void:
	if not _lobby_is_ready:
		return
	Global.save_settings()
	Sfx.play("ui_confirm")
	Net.stop()
	UiFx.change_scene(get_tree(), "res://scenes/game.tscn")

func _leave_rank_lobby() -> void:
	Global.rank_match = false
	Sfx.play("ui_click", 0.8)
	_show(_rank)


## CONTROLS: the CONTROL MODE cards, a live preview of the chosen layout, the sensitivities and a reset.
func _control_mode_section(inner: Control) -> void:
	var head := Label.new()
	head.text = "CONTROLS"
	head.add_theme_font_size_override("font_size", 22)
	head.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	inner.add_child(head)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	inner.add_child(row)
	var preview := Control.new()
	preview.custom_minimum_size = Vector2(0, 170)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cards: Array = []
	var names := ["JOYSTICK FIRE", "JOYSTICK AIM"]
	for i in range(2):
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			Global.control_mode = i
			Global.save_settings()
			_refresh_cards(cards, names)
			preview.queue_redraw())
		row.add_child(b)
		cards.append(b)
	_refresh_cards(cards, names)
	inner.add_child(preview)
	preview.draw.connect(func(): _draw_layout_preview(preview))
	_slider(inner, "Joystick sensitivity", Global.joy_move_sens, 0.5, 1.5, func(v): Global.joy_move_sens = v)
	_slider(inner, "Aim sensitivity", Global.joy_aim_sens, 0.3, 2.5, func(v): Global.joy_aim_sens = v)
	_slider(inner, "Fire push sensitivity", Global.joy_fire_threshold, 0.3, 0.9, func(v): Global.joy_fire_threshold = v)
	inner.add_child(_button("RESET CONTROLS TO DEFAULT", func(): _reset_controls(), 52.0))

## Highlights the selected mode card.
func _refresh_cards(cards: Array, names: Array) -> void:
	for i in range(cards.size()):
		var b: Button = cards[i]
		var on: bool = Global.control_mode == i
		b.text = ("> " if on else "") + str(names[i]) + ("  (SELECTED)" if on else "")
		b.modulate = Color(1.0, 0.9, 0.5) if on else Color(0.7, 0.75, 0.85, 0.85)

## Draws where the sticks and the FIRE button sit in the selected mode.
func _draw_layout_preview(c: Control) -> void:
	var w := c.size.x
	var h := c.size.y
	c.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.05, 0.07, 0.1, 0.9))
	c.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.85, 0.7, 0.3, 0.6), false, 2.0)
	var r := h * 0.2
	var mv := Vector2(w * 0.14, h * 0.5)
	var av := Vector2(w * 0.8, h * 0.5)
	c.draw_arc(mv, r, 0.0, TAU, 32, Color(0.7, 0.85, 1.0, 0.8), 2.0)
	c.draw_circle(mv, r * 0.35, Color(0.7, 0.85, 1.0, 0.8))
	c.draw_arc(av, r, 0.0, TAU, 32, Color(1.0, 0.8, 0.6, 0.9), 2.0)
	c.draw_circle(av + Vector2(r * 0.4, -r * 0.2), r * 0.35, Color(1.0, 0.5, 0.4, 0.9))
	c.draw_string(ThemeDB.fallback_font, mv + Vector2(-r, r + 16), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 14, Color.WHITE)
	c.draw_string(ThemeDB.fallback_font, av + Vector2(-r, r + 16), "AIM / FIRE" if Global.control_mode == 0 else "AIM", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 14, Color.WHITE)
	if Global.control_mode == 1:
		var fc := Vector2(w * 0.6, h * 0.5)
		c.draw_circle(fc, h * 0.14, Color(0.2, 0.25, 0.32, 0.9))
		c.draw_arc(fc, h * 0.14, 0.0, TAU, 24, Color(0.8, 0.85, 0.95), 2.0)
		c.draw_string(ThemeDB.fallback_font, fc + Vector2(-h * 0.14, 5), "FIRE", HORIZONTAL_ALIGNMENT_CENTER, h * 0.28, 14, Color.WHITE)
	var note := "Push the right stick toward a target to fire." if Global.control_mode == 0 else "Right stick aims. Tap or hold FIRE to shoot."
	c.draw_string(ThemeDB.fallback_font, Vector2(10, h - 8), note, HORIZONTAL_ALIGNMENT_LEFT, w - 20, 13, Color(0.9, 0.92, 0.96))

## RESET CONTROLS TO DEFAULT: mode, sensitivities, sizes, opacity and the saved HUD layout.
func _reset_controls() -> void:
	Global.control_mode = 0
	Global.joy_move_sens = 1.0
	Global.joy_aim_sens = 1.0
	Global.joy_fire_threshold = 0.5
	Global.control_scale = 1.0
	Global.control_opacity = 0.6
	Global.joy_lock_move = false
	Global.joy_lock_fire = false
	Profile.reset_layouts()
	Global.save_settings()
	Sfx.play("ui_click", 0.8)
	_settings.queue_free()
	_build_settings()
	_show(_settings)

func _build_settings() -> void:
	var arr := _panel("SETTINGS", 640.0, func(): _show(_main))
	_settings = arr[0]
	var vb: VBoxContainer = arr[1]
	var sc := TouchScroll.new()
	sc.custom_minimum_size = Vector2(0, 430)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	var name_row := HBoxContainer.new()
	var name_l := Label.new()
	name_l.text = "Player name"
	name_l.custom_minimum_size = Vector2(190, 0)
	name_row.add_child(name_l)
	var name_e := LineEdit.new()
	name_e.text = Global.player_name
	name_e.max_length = 14
	name_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_e.text_changed.connect(func(t): Global.player_name = t if t.strip_edges() != "" else "Player")
	name_row.add_child(name_e)
	inner.add_child(name_row)
	_slider(inner, "Master volume", Global.master_volume, 0.0, 1.0, func(v): Global.master_volume = v; Global.apply_audio())
	_slider(inner, "Effects volume", Global.sfx_volume, 0.0, 1.0, func(v): Global.sfx_volume = v)
	_slider(inner, "Music volume", Global.music_volume, 0.0, 1.0, func(v): Global.music_volume = v)
	_slider(inner, "Camera zoom", Global.zoom_level, 0.7, 1.4, func(v): Global.zoom_level = v)
	_slider(inner, "Mouse sensitivity", Global.mouse_sens, 0.3, 3.0, func(v): Global.mouse_sens = v)
	_toggle(inner, "Show mouse cursor (PC)", Global.show_cursor, func(v): Global.show_cursor = v)
	_cycle(inner, "Touch controls", ["Auto", "Always on", "Off"], Global.touch_mode, func(i): Global.touch_mode = i)
	_slider(inner, "Touch size", Global.control_scale, 0.7, 1.4, func(v): Global.control_scale = v)
	_slider(inner, "Touch opacity", Global.control_opacity, 0.2, 1.0, func(v): Global.control_opacity = v)
	_slider(inner, "Kill size (yours)", Global.kill_size_mine, 0.5, 1.6, func(v): Global.kill_size_mine = v)
	_slider(inner, "Kill size (others, bots)", Global.kill_size_other, 0.5, 1.6, func(v): Global.kill_size_other = v)
	_slider(inner, "Kill notice height", Global.kill_pos, 0.05, 0.6, func(v): Global.kill_pos = v)
	_toggle(inner, "Lock move stick", Global.joy_lock_move, func(v): Global.joy_lock_move = v)
	_toggle(inner, "Lock fire stick", Global.joy_lock_fire, func(v): Global.joy_lock_fire = v)
	_cycle(inner, "Graphics", ["Auto", "Low", "Medium", "High"], Global.gfx_quality + 1, func(i): Global.gfx_quality = i - 1; Global.apply_graphics())
	_toggle(inner, "3D view (real 3D)", Global.view_3d, func(v): Global.view_3d = v)
	_control_mode_section(inner)
	inner.add_child(_button("CUSTOMIZE BUTTONS", func(): _editor.open(); _show(_editor), 52.0))
	var g := GridContainer.new()
	g.columns = 2
	inner.add_child(g)
	_toggle(g, "Aim assist", Global.aim_assist, func(v): Global.aim_assist = v)
	_toggle(g, "Fog of war", Global.fog_of_war, func(v): Global.fog_of_war = v)
	_toggle(g, "Screen shake", Global.screen_shake, func(v): Global.screen_shake = v)
	_toggle(g, "Vibration", Global.vibration, func(v): Global.vibration = v)
	_toggle(g, "Show FPS", Global.show_fps, func(v): Global.show_fps = v)
	_toggle(g, "Kill notifications", Global.kill_notices, func(v): Global.kill_notices = v)
	_toggle(g, "Voice callouts", Global.kill_voice, func(v): Global.kill_voice = v)
	_toggle(g, "Long aim (aim stick)", Global.long_aim, func(v): Global.long_aim = v)
	_cycle(g, "Crosshair", ["Line", "Circle"], 0 if Global.crosshair_style == "line" else 1, func(i): Global.crosshair_style = "line" if i == 0 else "circle")
	for c in g.get_children():
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(_button("BACK", func(): Global.save_settings(); _show(_main)))

func _build_help() -> void:
	var arr := _panel("HOW TO PLAY", 860.0, func(): _show(_main))
	_help = arr[0]
	var vb: VBoxContainer = arr[1]
	var sc := TouchScroll.new()
	sc.custom_minimum_size = Vector2(0, 430)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(800, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 19)
	l.text = "BOMB DEFUSAL\nTerrorists plant the bomb on site A or B (stand in the zone, hold USE). Counter-Terrorists stop them or defuse it. Buy weapons in the 10 second freeze time. First to win the set number of rounds wins.\n\n" \
		+ "TEAM DEATHMATCH\nGet kills for your team. You respawn after 3 seconds.\n\n" \
		+ "PLAY ON LAN\nThe host taps PLAY ON LAN, then CREATE ROOM. The room shows a 4-digit Room ID and the host's IP address. Other players type the Room ID and tap JOIN, or pick the room from the list (same Wi-Fi or hotspot, no internet needed). If that fails, type the host's IP and tap JOIN. Tap Set ready to tell the others you are set. Up to 10 players. Empty seats are filled by bots unless the host turns Bots off. A disconnected player's seat stays with a bot until they reconnect.\n\n" \
		+ "KEYBOARD + MOUSE\nWASD move | Mouse aim | Left click fire | Right click aim (tighter spread, zoom) | Space jump | R reload | E hold to plant/defuse | 1-3 or wheel weapons | B buy | Z radio | Tab scoreboard | Shift walk | C crouch | Ctrl sprint | G grenade | V emote | Esc pause\n\n" \
		+ "TOUCH\nLeft thumb: move. Right thumb: aim and fire. Push the aim stick to show a dashed aim line, and hold it a moment to fire. Swipe up / down near the top centre to change weapon. Buttons: FIRE, AIM, JUMP, CROUCH, SPRINT, NADE, EMOTE, USE, R, SWAP, BUY, TAB, RAD, LOCK. Move any button or stick in Settings > Customize buttons.\n\n" \
		+ "KILLS\nKILL, HEADSHOT (shots into the head), DOUBLE / TRIPLE / MULTI KILL (chained within 4 seconds) and ELIMINATION (last enemy alive).\n\n" \
		+ "SPECTATING\nAfter you are eliminated, cycle through living players with PREV / NEXT or switch to FREE CAM."
	sc.add_child(l)
	vb.add_child(_button("BACK", func(): _show(_main)))

