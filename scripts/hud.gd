extends Control
## Heads-up display: score bar, radar, kill feed, ammo/health, prompts, scoreboard and
## the panels (buy menu, pause, radio, match result, connection lost).

const GunIcon = preload("res://scripts/gun_icon.gd")
const WeaponDB = preload("res://scripts/weapon_db.gd")
const UiTheme = preload("res://scripts/ui_theme.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const Sprites = preload("res://scripts/sprites.gd")
const TILE := 48.0

const CT_COL := Color(0.45, 0.7, 1.0)
const T_COL := Color(1.0, 0.68, 0.32)
const CROSS_COL := Color(0.91, 0.89, 0.82, 0.95)

var game
var show_score := false
var flash := 0.0
var dmg_flash := 0.0
var hit_marker := 0.0
var msg := ""
var msg_sub := ""
var msg_col := Color.WHITE
var msg_t := 0.0
var msg_total := 1.0

var buy_root: Control
var buy_money_label: Label
var buy_buttons := {}
var pause_root: Control
var radio_root: Control
var result_root: Control
var result_title: Label
var result_sub: Label
var result_coins: Label
var result_icon: TextureRect
var result_table: Control
var result_btns: HBoxContainer
var recon_root: Control
var recon_msg: Label
var recon_status: Label
var restart_btn: Button
var confirm_root: Control
var confirm_title: Label
var confirm_body: Label
var confirm_yes: Button
var confirm_cb := Callable()
var radar_tex: ImageTexture
var _font: Font
var _refresh_t := 0.0

func _ready() -> void:
	theme = Global.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font = ThemeDB.fallback_font
	_build_radar()
	_build_buy()
	_build_pause()
	_build_radio()
	_build_result()
	_build_recon()
	_build_confirm()

# ----------------------------------------------------------------- messages
func message(t: String, sub: String = "", col: Color = Color.WHITE, dur: float = 2.0) -> void:
	msg = t
	msg_sub = sub
	msg_col = col
	msg_t = dur
	msg_total = maxf(dur, 0.1)

func flash_damage(amount: float) -> void:
	dmg_flash = maxf(dmg_flash, amount)

func is_blocking() -> bool:
	return pause_root.visible or radio_root.visible or result_root.visible or buy_root.visible or recon_root.visible or confirm_root.visible

func _process(delta: float) -> void:
	dmg_flash = maxf(0.0, dmg_flash - delta * 1.8)
	flash = maxf(0.0, flash - delta * 1.2)
	hit_marker = maxf(0.0, hit_marker - delta)
	msg_t = maxf(0.0, msg_t - delta)
	_refresh_t -= delta
	if buy_root.visible and _refresh_t <= 0.0:
		_refresh_t = 0.2
		_refresh_buy()
		if not game.can_buy() and game.phase != "freeze":
			close_buy()
	if not Global.is_touch():
		Global.apply_mouse(is_blocking())
	queue_redraw()

# ----------------------------------------------------------------- UI build
func _make_panel(title: String, close_cb := Callable()) -> Array:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.visible = false
	add_child(cc)
	var pc := PanelContainer.new()
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	pc.add_child(vb)
	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 34)
	t.add_theme_color_override("font_color", UiTheme.ACCENT)
	if close_cb.is_valid():
		var row := HBoxContainer.new()
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(t)
		var x := Button.new()
		x.text = "X"
		x.custom_minimum_size = Vector2(46, 46)
		x.tooltip_text = "Close"
		x.pressed.connect(close_cb)
		row.add_child(x)
		vb.add_child(row)
	else:
		vb.add_child(t)
	return [cc, vb]

func _btn(text: String, min_size: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.pressed.connect(cb)
	b.pressed.connect(func(): Sfx.play("ui_click", 0.8))
	return b

func _slider_row(vb: VBoxContainer, label: String, value: float, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(170, 0)
	hb.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(320, 40)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	hb.add_child(s)
	vb.add_child(hb)

func _build_radar() -> void:
	var m = game.map
	var img := Image.create(m.W, m.H, false, Image.FORMAT_RGBA8)
	for y in range(m.H):
		for x in range(m.W):
			var t: int = m.tile_at(x, y)
			var c := Color(0.08, 0.1, 0.13, 0.7)
			if t == 1:
				c = Color(0.55, 0.58, 0.63, 0.95)
			elif t == 2 or t == 3:
				c = Color(0.45, 0.38, 0.28, 0.95)
			elif t == 4:
				c = Color(0.15, 0.32, 0.55, 0.9)
			img.set_pixel(x, y, c)
	radar_tex = ImageTexture.create_from_image(img)

func _build_buy() -> void:
	var arr := _make_panel("BUY MENU", close_buy)
	buy_root = arr[0]
	var vb: VBoxContainer = arr[1]
	buy_money_label = Label.new()
	buy_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(buy_money_label)
	# The full catalogue is taller than a phone screen, so the columns scroll.
	var scroll := TouchScroll.new()
	# A ScrollContainer reports almost no minimum size, so without these the panel
	# shrinks to the title and the weapon buttons end up hidden.
	scroll.custom_minimum_size = Vector2(900, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	var cols := HBoxContainer.new()
	scroll.add_child(cols)
	var groups := [
		["PISTOLS", ["glock", "usp", "p250", "fiveseven", "deagle"]],
		["SMG / SHOTGUN", ["mac10", "ump45", "mp5", "p90", "shotgun", "nova", "xm1014", "mag7"]],
		["RIFLES / SNIPERS", ["ak47", "m4a1", "famas", "galil", "aug", "sg553", "scout", "g3sg1", "awp"]],
		["EQUIPMENT", ["armor", "kit", "ammo", "smoke", "flash", "he", "molotov"]],
	]
	for grp in groups:
		var col := VBoxContainer.new()
		cols.add_child(col)
		var l := Label.new()
		l.text = grp[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", Color(0.6, 0.68, 0.8))
		col.add_child(l)
		for id in grp[1]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(212, 64)
			b.icon = Sprites.buy_icon(str(id))
			b.add_theme_constant_override("icon_max_width", 48)
			b.add_theme_font_size_override("font_size", 13)
			b.pressed.connect(_on_buy.bind(str(id)))
			buy_buttons[str(id)] = b
			col.add_child(b)
	vb.add_child(_btn("CLOSE", Vector2(0, 52), close_buy))

func _build_pause() -> void:
	var arr := _make_panel("PAUSED", func(): game.toggle_pause())
	pause_root = arr[0]
	var vb: VBoxContainer = arr[1]
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_child(_btn("RESUME", Vector2(0, 58), func(): game.toggle_pause()))
	_slider_row(vb, "Master", Global.master_volume, func(v): Global.master_volume = v; Global.apply_audio(); Global.save_settings())
	_slider_row(vb, "Effects", Global.sfx_volume, func(v): Global.sfx_volume = v; Global.save_settings())
	_slider_row(vb, "Music", Global.music_volume, func(v): Global.music_volume = v; Global.save_settings())
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	note.name = "MpNote"
	vb.add_child(note)
	restart_btn = _btn("RESTART MATCH", Vector2(0, 52), func(): game.restart_match())
	vb.add_child(restart_btn)
	vb.add_child(_btn("LEAVE MATCH", Vector2(0, 52), func(): game.request_leave()))
	vb.add_child(_btn("RETURN TO MAIN MENU", Vector2(0, 52), func(): game.request_menu()))
	vb.add_child(_btn("EXIT GAME", Vector2(0, 52), func(): game.request_exit()))

## Yes / BACK dialog used before anything that ends a LAN match.
func _build_confirm() -> void:
	var arr := _make_panel("CONFIRM")
	confirm_root = arr[0]
	var vb: VBoxContainer = arr[1]
	vb.custom_minimum_size = Vector2(520, 0)
	confirm_title = vb.get_child(0) as Label
	confirm_body = Label.new()
	confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm_body.add_theme_font_size_override("font_size", 16)
	vb.add_child(confirm_body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	confirm_yes = _btn("YES", Vector2(240, 56), func(): _confirm_yes())
	row.add_child(confirm_yes)
	row.add_child(_btn("BACK", Vector2(240, 56), func(): close_confirm()))

## Shows the dialog. `on_yes` runs only if the player presses YES.
func show_confirm(title: String, body: String, yes_text: String, on_yes: Callable) -> void:
	confirm_title.text = title
	confirm_body.text = body
	confirm_yes.text = yes_text
	confirm_cb = on_yes
	confirm_root.visible = true

func close_confirm() -> void:
	confirm_root.visible = false
	confirm_cb = Callable()

func _confirm_yes() -> void:
	var cb := confirm_cb
	close_confirm()
	if cb.is_valid():
		cb.call()

func _build_radio() -> void:
	var arr := _make_panel("RADIO", func(): radio_root.visible = false)
	radio_root = arr[0]
	var vb: VBoxContainer = arr[1]
	vb.custom_minimum_size = Vector2(420, 0)
	var items := [["Follow me", "follow"], ["Go to site A", "A"], ["Go to site B", "B"], ["Hold position", "hold"], ["Do your own thing", "auto"]]
	for it in items:
		var o: String = it[1]
		if (game.is_tdm_family() and (o == "A" or o == "B")) or (game.is_ffa() and o != "auto"):
			continue
		vb.add_child(_btn(it[0], Vector2(0, 54), func(): game.set_order(o); radio_root.visible = false))
	vb.add_child(_btn("CANCEL", Vector2(0, 46), func(): radio_root.visible = false))

func _build_result() -> void:
	var arr := _make_panel("MATCH OVER")
	result_root = arr[0]
	var vb: VBoxContainer = arr[1]
	result_title = vb.get_child(0)
	result_title.add_theme_font_size_override("font_size", 52)
	result_icon = TextureRect.new()
	result_icon.custom_minimum_size = Vector2(0, 64)
	result_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(result_icon)
	result_sub = Label.new()
	result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_sub.add_theme_font_size_override("font_size", 28)
	vb.add_child(result_sub)
	result_coins = Label.new()
	result_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_coins.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vb.add_child(result_coins)
	result_table = Control.new()
	result_table.custom_minimum_size = Vector2(820, 300)
	result_table.draw.connect(func(): _draw_scoreboard(result_table, Rect2(Vector2.ZERO, result_table.size), false))
	vb.add_child(result_table)
	result_btns = HBoxContainer.new()
	result_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(result_btns)

func _build_recon() -> void:
	var arr := _make_panel("CONNECTION LOST")
	recon_root = arr[0]
	var vb: VBoxContainer = arr[1]
	vb.custom_minimum_size = Vector2(560, 0)
	recon_msg = Label.new()
	recon_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recon_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(recon_msg)
	recon_status = Label.new()
	recon_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	recon_status.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	vb.add_child(recon_status)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(_btn("RECONNECT", Vector2(240, 58), func(): game.reconnect()))
	hb.add_child(_btn("LEAVE", Vector2(240, 58), func(): game.quit_to_menu()))
	vb.add_child(hb)

# ----------------------------------------------------------- panel control
func open_buy() -> void:
	if not game.can_buy():
		return
	_refresh_buy()
	buy_root.visible = true
	radio_root.visible = false

func close_buy() -> void:
	buy_root.visible = false

func toggle_buy() -> void:
	if buy_root.visible:
		close_buy()
	else:
		open_buy()

func toggle_radio() -> void:
	if game.player == null or not game.player.alive:
		return
	radio_root.visible = not radio_root.visible
	if radio_root.visible:
		buy_root.visible = false

func set_paused(p: bool) -> void:
	pause_root.visible = p
	if p:
		buy_root.visible = false
		radio_root.visible = false
	restart_btn.visible = not game.mp
	var note: Label = pause_root.find_child("MpNote", true, false)
	if note != null:
		note.text = "Online match: the game keeps running while the menu is open." if game.mp else ""

func show_recon(reason: String) -> void:
	buy_root.visible = false
	radio_root.visible = false
	pause_root.visible = false
	result_root.visible = false
	recon_msg.text = reason
	recon_status.text = ""
	recon_root.visible = true

func set_recon_status(t: String) -> void:
	recon_status.text = t

func show_result() -> void:
	buy_root.visible = false
	radio_root.visible = false
	pause_root.visible = false
	if game.player_won():
		result_title.text = "VICTORY"
		result_title.add_theme_color_override("font_color", Color(0.5, 1.0, 0.55))
	elif game.winner == "DRAW":
		result_title.text = "DRAW"
	else:
		result_title.text = "DEFEAT"
		result_title.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	result_icon.texture = Sprites.tex("icons/trophy.png" if result_title.text == "VICTORY" else ("icons/star.png" if result_title.text == "DRAW" else "icons/skull.png"))
	result_sub.text = _result_line()
	result_coins.text = "Coins are added to your profile for kills and wins."
	_rebuild_result_buttons()
	result_root.visible = true
	result_table.queue_redraw()

## The line under the result title. Free-for-all shows the winner and the MVP.
func _result_line() -> String:
	if not game.is_ffa():
		return "CT  %d  -  %d  T" % [game.score["CT"], game.score["T"]]
	var order: Array = game.ffa_order()
	if order.is_empty():
		return ""
	var mvp = order[0]
	var head := "DRAW  two soldiers are tied for the lead"
	if game.ffa_winner >= 0 and game.ffa_winner < game.actors.size():
		head = "WINNER  %s" % str(game.actors[game.ffa_winner].actor_name)
	return "%s\nMVP  %s   %d kills, %d deaths" % [head, str(mvp.actor_name), int(mvp.kills), int(mvp.deaths)]

func _rebuild_result_buttons() -> void:
	for c in result_btns.get_children():
		c.queue_free()
	if not game.mp:
		result_btns.add_child(_btn("PLAY AGAIN", Vector2(240, 60), func(): game.play_again()))
	elif game.is_host:
		result_btns.add_child(_btn("BACK TO LOBBY", Vector2(240, 60), func(): game.play_again()))
	else:
		result_btns.add_child(_btn("LEAVE ROOM", Vector2(240, 60), func(): game.quit_to_menu()))
	result_btns.add_child(_btn("MAIN MENU", Vector2(240, 60), func(): game.quit_to_menu()))

func _on_buy(id: String) -> void:
	game.player_buy(id)
	_refresh_buy()

func _refresh_buy() -> void:
	var p = game.player
	if p == null:
		return
	var can: bool = game.can_buy()
	var tdm: bool = game.is_tdm_family()
	buy_money_label.text = "Free loadout" if tdm else "Money: $%d" % p.money
	for id in buy_buttons:
		var b: Button = buy_buttons[id]
		var price := 0
		var title := ""
		var owned := false
		var allowed := true
		if id == "armor":
			price = 0 if tdm else WeaponDB.ARMOR_PRICE
			title = "ARMOR\nKevlar vest"
			owned = p.armor >= 100.0
		elif id == "kit":
			price = WeaponDB.KIT_PRICE
			title = "DEFUSE KIT\nDefuse in 5s"
			owned = p.has_kit
			allowed = (p.team == "CT" and not tdm)
		elif id == "ammo":
			var cw: Dictionary = p.cur_def()
			var cst: Dictionary = p.slots.get(p.cur_slot, {})
			allowed = str(cw.get("kind", "")) == "gun"
			price = 0 if tdm or not allowed else WeaponDB.ammo_price(str(cw.get("id", "")))
			title = "AMMO\n%s  +1 MAG" % str(cw.get("name", "NO GUN")).to_upper()
			owned = allowed and int(cst.get("reserve", 0)) >= int(cw.get("reserve", 0))
		else:
			var wd := WeaponDB.get_def(id)
			price = int(game.price_of(id))
			if str(wd.kind) == "grenade":
				title = str(wd.name).to_upper()
				owned = p.grenades.has(id)
			else:
				title = "%s\nDMG %d  MAG %d" % [str(wd.name).to_upper(), int(wd.damage), int(wd.mag)]
				var s := int(wd.slot)
				owned = p.slots.has(s) and str(p.slots[s].id) == id
		var ptxt := "FREE" if price == 0 else "$%d" % price
		b.text = "%s\n%s%s" % [title, ptxt, "  (owned)" if owned else ""]
		b.disabled = (not can) or (not allowed) or (p.money < price) or owned

# ------------------------------------------------------------------ drawing
func _text(p: Vector2, t: String, sz: int, col: Color = Color.WHITE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(_font, p + Vector2(1.5, 1.5), t, align, w, sz, Color(0, 0, 0, 0.75))
	draw_string(_font, p, t, align, w, sz, col)

func _fmt_time(t: float) -> String:
	var s := maxi(0, ceili(t))
	return "%d:%02d" % [s / 60, s % 60]

func _draw() -> void:
	if game == null or game.player == null:
		return
	var s := size
	var touch := Global.is_touch()
	if dmg_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.9, 0.05, 0.05, dmg_flash * 0.22))
		var e := 70.0 * dmg_flash
		draw_rect(Rect2(0, 0, s.x, e), Color(0.8, 0, 0, dmg_flash * 0.35))
		draw_rect(Rect2(0, s.y - e, s.x, e), Color(0.8, 0, 0, dmg_flash * 0.35))
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 0.95, 0.8, flash * 0.85))
	_draw_topbar(s)
	_draw_radar()
	_draw_killfeed(s, touch)
	_draw_stats(s, touch)
	_draw_messages(s)
	_draw_crosshair(touch)
	if show_score and not result_root.visible:
		var w := minf(s.x - 80.0, 900.0)
		var r := Rect2((s.x - w) * 0.5, s.y * 0.5 - 190.0, w, 380.0)
		draw_rect(r, Color(0.03, 0.04, 0.06, 0.88))
		draw_rect(r, UiTheme.ACCENT.darkened(0.4), false, 2.0)
		_draw_scoreboard(self, r.grow(-14.0), true)
	if Global.show_fps:
		_text(Vector2(s.x - 110, s.y - 12), "%d FPS" % Engine.get_frames_per_second(), 16, Color(0.7, 1, 0.7))

## Deathmatch / Arms Race top bar: your kills (or Arms stage) against the leader, the match
## clock and the next weapon. The two boxes show soldiers instead of team scores.
func _draw_ffa_topbar(s: Vector2) -> void:
	var cx := s.x * 0.5
	var bw := 380.0
	var me = game.player
	var order: Array = game.ffa_order()
	var lead = order[0] if not order.is_empty() else null
	draw_rect(Rect2(cx - bw * 0.5, 8, bw, 56), Color(0.04, 0.05, 0.07, 0.8))
	draw_rect(Rect2(cx - bw * 0.5, 8, 96, 56), Color(0.12, 0.25, 0.5, 0.8))
	draw_rect(Rect2(cx + bw * 0.5 - 96, 8, 96, 56), Color(0.5, 0.26, 0.08, 0.8))
	_text(Vector2(cx - bw * 0.5, 50), _ffa_value(me), 28, CT_COL, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	_text(Vector2(cx + bw * 0.5 - 96, 50), _ffa_value(lead), 28, T_COL, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	var timer_txt := _fmt_time(game.match_time_left)
	var col := Color.WHITE
	if game.phase == "freeze":
		timer_txt = "STARTS %d" % ceili(game.phase_t)
		col = Color(1, 0.9, 0.5)
	elif game.phase == "match_over":
		timer_txt = "OVER"
	var sub := "DEATHMATCH   FIRST TO %d" % game.kill_limit
	if game.is_arms():
		sub = "ARMS RACE   " + _arms_next_text(me)
	_text(Vector2(cx - 90, 48), timer_txt, 36, col, HORIZONTAL_ALIGNMENT_CENTER, 180.0)
	_text(Vector2(cx - 190, 84), sub, 15, Color(0.8, 0.85, 0.92, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	# match leaderboard, top three, top left under the bar
	var y := 84.0
	for i in range(mini(3, order.size())):
		var a = order[i]
		var c := Color(1, 0.9, 0.5) if a == me else Color(0.85, 0.9, 0.95, 0.9)
		_text(Vector2(16, y), "%d.  %s   %s" % [i + 1, str(a.actor_name), _ffa_value(a)], 15, c, HORIZONTAL_ALIGNMENT_LEFT, 280.0)
		y += 20.0

## The number a soldier is judged on: kills, or the Arms Race stage in "n/10" form.
func _ffa_value(a) -> String:
	if a == null:
		return "-"
	if game.is_arms():
		var n: int = game.ARMS_LADDER.size()
		return "%d/%d" % [mini(int(a.kills), n - 1) + 1, n]
	return str(int(a.kills))

func _arms_next_text(me) -> String:
	if me == null:
		return ""
	var n: int = game.ARMS_LADDER.size()
	var cur: int = mini(int(me.kills), n - 1)
	if cur >= n - 1:
		return "LAST STAGE: KNIFE KILL WINS"
	return "NEXT %s" % str(WeaponDB.get_def(str(game.ARMS_LADDER[cur + 1])).name)

func _draw_ffa_scoreboard(ci: CanvasItem, r: Rect2) -> void:
	var x0 := r.position.x + 6.0
	var w := r.size.x - 12.0
	var grey := Color(0.6, 0.65, 0.75)
	ci.draw_rect(Rect2(x0, r.position.y, w, 36), Color(0.2, 0.22, 0.28, 0.9))
	var title := "ARMS RACE" if game.is_arms() else "DEATHMATCH"
	ci.draw_string(_font, Vector2(x0 + 10, r.position.y + 26), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	var right := "FREE FOR ALL" if game.is_arms() else "FIRST TO %d KILLS" % game.kill_limit
	ci.draw_string(_font, Vector2(x0, r.position.y + 26), right, HORIZONTAL_ALIGNMENT_RIGHT, w - 10, 16, grey)
	var y := r.position.y + 62.0
	ci.draw_string(_font, Vector2(x0 + 10, y), "PLAYER", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, grey)
	ci.draw_string(_font, Vector2(x0 + w - 190, y), "STAGE" if game.is_arms() else "K", HORIZONTAL_ALIGNMENT_RIGHT, 40, 14, grey)
	ci.draw_string(_font, Vector2(x0 + w - 140, y), "D", HORIZONTAL_ALIGNMENT_RIGHT, 40, 14, grey)
	y += 30.0
	var order: Array = game.ffa_order()
	for i in range(order.size()):
		var a = order[i]
		var rc := Color(0.95, 0.97, 1.0) if a.alive else Color(0.5, 0.52, 0.56)
		if a == game.player:
			ci.draw_rect(Rect2(x0, y - 22, w, 30), Color(1, 1, 1, 0.1))
			rc = Color(1, 0.95, 0.5) if a.alive else Color(0.6, 0.57, 0.35)
		ci.draw_string(_font, Vector2(x0 + 10, y), "%d. %s" % [i + 1, str(a.actor_name)], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, rc)
		ci.draw_string(_font, Vector2(x0 + w - 190, y), _ffa_value(a), HORIZONTAL_ALIGNMENT_RIGHT, 40, 20, rc)
		ci.draw_string(_font, Vector2(x0 + w - 140, y), str(int(a.deaths)), HORIZONTAL_ALIGNMENT_RIGHT, 40, 20, rc)
		y += 32.0

func _draw_topbar(s: Vector2) -> void:
	if game.is_ffa():
		_draw_ffa_topbar(s)
		return
	var cx := s.x * 0.5
	var bw := 380.0
	draw_rect(Rect2(cx - bw * 0.5, 8, bw, 56), Color(0.04, 0.05, 0.07, 0.8))
	draw_rect(Rect2(cx - bw * 0.5, 8, 96, 56), Color(0.12, 0.25, 0.5, 0.8))
	draw_rect(Rect2(cx + bw * 0.5 - 96, 8, 96, 56), Color(0.5, 0.26, 0.08, 0.8))
	_text(Vector2(cx - bw * 0.5, 50), str(game.score["CT"]), 40, CT_COL, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	_text(Vector2(cx + bw * 0.5 - 96, 50), str(game.score["T"]), 40, T_COL, HORIZONTAL_ALIGNMENT_CENTER, 96.0)
	var timer_txt := ""
	var col := Color.WHITE
	var sub := ""
	if game.mode == "bomb":
		if game.phase == "freeze":
			timer_txt = "BUY %d" % ceili(game.phase_t)
			col = Color(1, 0.9, 0.5)
		elif game.phase == "round_end":
			# The round clock stops when the round is over. Show the countdown to the next
			# round instead of a time that looks frozen (a dead player read it as the game hanging).
			timer_txt = "NEXT %d" % ceili(game.phase_t)
			col = Color(0.8, 0.9, 1.0)
			sub = "ROUND %d   FIRST TO %d" % [game.round_no, game.rounds_to_win]
		elif game.bomb_state == "planted":
			timer_txt = _fmt_time(game.bomb_timer)
			col = Color(1, 0.3, 0.25) if fmod(game.time, 0.6) < 0.35 else Color(1, 0.7, 0.6)
			sub = "BOMB PLANTED  SITE %s" % game.bomb_site
		else:
			timer_txt = _fmt_time(game.round_time_left)
			sub = "ROUND %d   FIRST TO %d" % [game.round_no, game.rounds_to_win]
	else:
		timer_txt = _fmt_time(game.match_time_left)
		sub = "TEAM DEATHMATCH   FIRST TO %d" % game.kill_limit
	_text(Vector2(cx - 90, 48), timer_txt, 36, col, HORIZONTAL_ALIGNMENT_CENTER, 180.0)
	_text(Vector2(cx - 190, 84), sub, 15, Color(0.8, 0.85, 0.92, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 380.0)
	var ci := 0
	var ti := 0
	for a in game.actors:
		if a.team == "CT":
			draw_circle(Vector2(cx - bw * 0.5 + 12 + ci * 16, 100), 5.0, CT_COL if a.alive else Color(0.3, 0.3, 0.3, 0.6))
			ci += 1
		else:
			draw_circle(Vector2(cx + bw * 0.5 - 12 - ti * 16, 100), 5.0, T_COL if a.alive else Color(0.3, 0.3, 0.3, 0.6))
			ti += 1

func _draw_radar() -> void:
	var m = game.map
	var rw := 200.0
	var sc: float = rw / float(m.W)
	var rh: float = float(m.H) * sc
	var o := Vector2(12, 12)
	draw_rect(Rect2(o - Vector2(3, 3), Vector2(rw + 6, rh + 6)), Color(0, 0, 0, 0.55))
	draw_texture_rect(radar_tex, Rect2(o, Vector2(rw, rh)), false)
	var k: float = sc / TILE
	if game.mode == "bomb":
		for sk in m.sites:
			var c: Vector2 = o + (m.sites[sk] as Rect2).get_center() * k
			draw_rect(Rect2(c - Vector2(8, 8), Vector2(16, 16)), Color(1, 0.85, 0.2, 0.25))
			_text(c + Vector2(-8, 6), str(sk), 15, Color(1, 0.9, 0.4, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 16.0)
		if game.bomb_state == "planted":
			var bc: Vector2 = o + game.bomb_pos * k
			draw_circle(bc, 4.0 + 3.0 * fmod(game.time, 1.0), Color(1, 0.2, 0.15, 0.9))
		elif game.bomb_state == "dropped":
			draw_circle(o + game.bomb_pos * k, 3.5, Color(1, 0.8, 0.2))
	var pt: String = game.player.team
	for a in game.actors:
		if not a.alive:
			continue
		if a.team != pt and not a.visible:
			continue
		var p: Vector2 = o + a.position * k
		var col := CT_COL if a.team == "CT" else T_COL
		if a.team != pt:
			col = Color(1, 0.25, 0.2)
		if a == game.player:
			var d := Vector2.from_angle(a.aim)
			var pts := PackedVector2Array([p + d * 6.0, p + d.rotated(2.5) * 4.5, p + d.rotated(-2.5) * 4.5])
			draw_colored_polygon(pts, Color.WHITE)
		else:
			draw_circle(p, 3.2, col)
		if a.has_bomb and a.team == pt:
			draw_arc(p, 5.0, 0.0, TAU, 12, Color(1, 0.2, 0.2), 1.5)

func _draw_killfeed(s: Vector2, touch: bool) -> void:
	var y := 112.0 if touch else 78.0
	for e in game.killfeed:
		var age: float = game.time - float(e.t)
		if age > 7.0:
			continue
		var alpha := clampf(7.0 - age, 0.0, 1.0)
		var kc := CT_COL if e.kt == "CT" else T_COL
		var vc := CT_COL if e.vt == "CT" else T_COL
		kc.a = alpha
		vc.a = alpha
		var fs := 18
		var wid := str(e.get("wid", ""))
		var headshot := bool(e.get("hs", false))
		var gk := 0.38
		var gw := GunIcon.icon_width(wid) * gk
		var wk := _font.get_string_size(str(e.k), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var hs_tex: Texture2D = Sprites.tex("icons/headshot_target.png") if headshot else null
		var hw := 0.0
		if headshot:
			hw = 37.0 if hs_tex != null else (_font.get_string_size("HS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 8.0)
		var wv := _font.get_string_size(str(e.v), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var total := wk + 10.0 + gw + hw + 10.0 + wv + 28.0
		var x := s.x - total - 16.0
		draw_rect(Rect2(x - 8, y - 20, total + 16, 28), Color(0, 0, 0, 0.55 * alpha))
		_text(Vector2(x, y), str(e.k), fs, kc)
		var gx := x + wk + 10.0
		GunIcon.draw_gun(self, wid, Vector2(gx, y - 7.0 - 20.0 * gk), gk, alpha)
		if headshot:
			if hs_tex != null:
				draw_texture_rect(hs_tex, Rect2(gx + gw + 6.0, y - 15.0, 29.0, 18.0), false, Color(1, 1, 1, alpha))
			else:
				_text(Vector2(gx + gw + 6.0, y), "HS", 14, Color(1.0, 0.35, 0.3, alpha))
		_text(Vector2(gx + gw + hw + 10.0, y), str(e.v), fs, vc)
		y += 32.0

func _draw_stats(s: Vector2, touch: bool) -> void:
	var p = game.player
	var hx := 16.0 if not touch else s.x * 0.5 - 330.0
	var hy := s.y - 96.0
	draw_rect(Rect2(hx, hy, 300, 82), Color(0.03, 0.04, 0.06, 0.75))
	var hpv := maxf(p.hp, 0.0)
	var hcol := Color(0.4, 1.0, 0.5) if hpv > 50.0 else (Color(1.0, 0.8, 0.3) if hpv > 25.0 else Color(1.0, 0.3, 0.25))
	var cross: Texture2D = Sprites.tex("ui/s2_icon_01.png")
	if cross != null:
		draw_texture_rect(cross, Rect2(hx + 10, hy + 12, 30, 30), false)
	else:
		draw_rect(Rect2(hx + 14, hy + 20, 22, 8), hcol)
		draw_rect(Rect2(hx + 21, hy + 13, 8, 22), hcol)
	_text(Vector2(hx + 48, hy + 40), str(int(ceil(hpv))), 36, hcol)
	draw_rect(Rect2(hx + 130, hy + 14, 150, 10), Color(0.15, 0.17, 0.2))
	draw_rect(Rect2(hx + 130, hy + 14, 150.0 * clampf(hpv / 100.0, 0.0, 1.0), 10), hcol)
	draw_rect(Rect2(hx + 130, hy + 30, 150, 8), Color(0.15, 0.17, 0.2))
	draw_rect(Rect2(hx + 130, hy + 30, 150.0 * clampf(p.armor / 100.0, 0.0, 1.0), 8), Color(0.45, 0.65, 1.0))
	var shield: Texture2D = Sprites.tex("ui/s2_icon_02.png")
	if shield != null:
		draw_texture_rect(shield, Rect2(hx + 109, hy + 26, 17, 18), false)
	if game.mode == "bomb":
		var mx := 14.0
		var bag: Texture2D = Sprites.tex("hud/money_bag.png")
		if bag != null:
			draw_texture_rect(bag, Rect2(hx + 12, hy + 50, 22, 19), false)
			mx = 40.0
		_text(Vector2(hx + mx, hy + 70), "$%d" % p.money, 24, Color(0.6, 1.0, 0.5))
		if p.has_kit:
			var kit: Texture2D = Sprites.tex("icons/defuse_kit.png")
			var kx := 134.0
			if kit != null:
				draw_texture_rect(kit, Rect2(hx + kx, hy + 50, 22, 22), false)
				kx += 28.0
			_text(Vector2(hx + kx, hy + 70), "KIT", 18, Color(0.6, 0.85, 1.0))
		if p.has_bomb:
			_text(Vector2(hx + 212, hy + 70), "BOMB", 18, Color(1, 0.4, 0.3))
	else:
		_text(Vector2(hx + 14, hy + 70), "K %d   D %d" % [p.kills, p.deaths], 22, Color(0.9, 0.93, 1.0))
	var ax := s.x - 316.0 if not touch else s.x * 0.5 + 40.0
	draw_rect(Rect2(ax, hy, 300, 82), Color(0.03, 0.04, 0.06, 0.75))
	var wd: Dictionary = p.cur_def()
	var st: Dictionary = p.cur_state()
	_text(Vector2(ax + 14, hy + 30), str(wd.name).to_upper(), 24, Color(0.95, 0.95, 1.0))
	if wd.kind == "gun":
		var low: bool = int(st.mag) <= int(int(wd.mag) / 4)
		_text(Vector2(ax + 14, hy + 70), str(int(st.mag)), 38, Color(1, 0.4, 0.3) if low else Color.WHITE)
		_text(Vector2(ax + 82, hy + 70), "/ %d" % int(st.reserve), 24, Color(0.7, 0.75, 0.85))
		var rounds: Texture2D = Sprites.tex("ui/s2_icon_03.png")
		if rounds != null:
			draw_texture_rect(rounds, Rect2(ax + 136, hy + 52, 18, 20), false)
	else:
		_text(Vector2(ax + 14, hy + 66), "MELEE", 24, Color(0.7, 0.75, 0.85))
	for i in range(3):
		var sl := i + 1
		var has: bool = p.slots.has(sl)
		var sc := Color(0.25, 0.28, 0.33)
		if has:
			sc = UiTheme.ACCENT if p.cur_slot == sl else Color(0.6, 0.65, 0.72)
		draw_rect(Rect2(ax + 190 + i * 34, hy + 50, 28, 22), Color(0.1, 0.12, 0.15), true)
		draw_rect(Rect2(ax + 190 + i * 34, hy + 50, 28, 22), sc, false, 2.0)
		_text(Vector2(ax + 190 + i * 34, hy + 67), str(sl), 16, sc, HORIZONTAL_ALIGNMENT_CENTER, 28.0)
	if p.reload_t > 0.0:
		var f: float = 1.0 - p.reload_t / p.reload_total
		var cx := s.x * 0.5
		draw_rect(Rect2(cx - 90, s.y - 150, 180, 12), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(cx - 90, s.y - 150, 180.0 * f, 12), Color(1, 0.85, 0.3))
		_text(Vector2(cx - 90, s.y - 158), "RELOADING", 16, Color(1, 0.9, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 180.0)

func _draw_messages(s: Vector2) -> void:
	if msg_t > 0.0 and msg != "":
		var a := clampf(msg_t / minf(msg_total, 0.8), 0.0, 1.0)
		var c: Color = msg_col
		c.a = a
		_text(Vector2(0, s.y * 0.27), msg, 52, c, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		if msg_sub != "":
			_text(Vector2(0, s.y * 0.27 + 40), msg_sub, 24, Color(0.9, 0.93, 1.0, a), HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var p = game.player
	var prompt: String = game.use_prompt()
	if prompt != "" and p.use_kind == "":
		var pulse := 0.7 + 0.3 * sin(game.time * 6.0)
		_text(Vector2(0, s.y * 0.62), prompt, 28, Color(1, 0.9, 0.4, pulse), HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if p.use_kind != "":
		var need: float = game.PLANT_TIME if p.use_kind == "plant" else (game.DEFUSE_KIT_TIME if p.has_kit else game.DEFUSE_TIME)
		var f := clampf(p.use_t / need, 0.0, 1.0)
		var cx := s.x * 0.5
		var cy := s.y * 0.66
		var ring_col: Color = T_COL if p.use_kind == "plant" else CT_COL
		draw_arc(Vector2(cx, cy), 38.0, 0.0, TAU, 64, Color(0, 0, 0, 0.55), 7.0)
		draw_arc(Vector2(cx, cy), 38.0, -PI * 0.5, -PI * 0.5 + TAU * f, 64, ring_col, 7.0)
		_text(Vector2(0, cy + 52.0), "Planting" if p.use_kind == "plant" else "Defusing", 20, Color(0.91, 0.89, 0.82), HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if not p.alive and game.phase != "match_over" and game.is_tdm_family():
		_text(Vector2(0, s.y - 120), "RESPAWNING IN %d" % ceili(maxf(p.respawn_t, 0.0)), 26, Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER, s.x)

func _draw_crosshair(touch: bool) -> void:
	var p = game.player
	if touch or p == null or not p.alive or is_blocking():
		return
	var m := get_viewport().get_mouse_position()
	var wd: Dictionary = p.cur_def()
	var spread: float = float(wd.spread) + p.bloom + float(wd.move_pen) * clampf(p.vel.length() / 215.0, 0.0, 1.0)
	if p.ads:
		spread *= 0.5
	# States from the design sheet: reloading opens the most, then firing, then idle.
	var reloading: bool = p.reload_t > 0.0
	var firing: bool = p.fire_cd > 0.0
	var moving: bool = p.vel.length() > 20.0
	var now: float = Time.get_ticks_msec() / 1000.0
	var gap: float = 6.0 + spread * 2.4
	if reloading:
		gap *= 1.6
	elif firing:
		gap *= 1.3
	# Animated states from the design sheet: firing kicks out and settles, moving breathes,
	# reloading breathes slowly.
	if firing:
		gap += 6.0 * clampf(p.fire_cd / maxf(float(wd.interval), 0.01), 0.0, 1.0)
	if moving and not reloading:
		gap += 4.0 * (0.5 - 0.5 * cos(TAU * now / 0.5))
	if reloading:
		gap *= 1.0 + 0.12 * (0.5 - 0.5 * cos(TAU * now / 2.0))
	var col := CROSS_COL
	if Global.crosshair_style == "circle":
		draw_arc(m, gap * 1.4, 0.0, TAU, 40, col, 2.0)
		if reloading:
			var prog: float = clampf(1.0 - p.reload_t / maxf(p.reload_total, 0.01), 0.0, 1.0)
			draw_arc(m, gap * 1.4 + 4.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 40, CT_COL, 3.0)
	else:
		for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(m + dir * gap, m + dir * (gap + 9.0), col, 2.0)
	draw_circle(m, 1.6, col)
	if hit_marker > 0.0:
		var hc := Color(1, 0.3, 0.25, clampf(hit_marker / 0.18, 0.0, 1.0))
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(m + d * 7.0, m + d * 15.0, hc, 2.5)

func _draw_scoreboard(ci: CanvasItem, r: Rect2, _with_bg: bool) -> void:
	if game.is_ffa():
		_draw_ffa_scoreboard(ci, r)
		return
	var half := r.size.x * 0.5
	for ti in range(2):
		var team := "CT" if ti == 0 else "T"
		var x0 := r.position.x + ti * half + 6.0
		var w := half - 12.0
		var col := CT_COL if ti == 0 else T_COL
		var title := "COUNTER-TERRORISTS" if ti == 0 else "TERRORISTS"
		ci.draw_rect(Rect2(x0, r.position.y, w, 36), col.darkened(0.6))
		var tx := x0 + 10.0
		var badge: Texture2D = Sprites.tex("icons/shield_ct.png" if ti == 0 else "icons/team_t.png")
		if badge != null:
			ci.draw_texture_rect(badge, Rect2(tx, r.position.y + 5.0, 26.0, 26.0), false)
			tx += 34.0
		ci.draw_string(_font, Vector2(tx, r.position.y + 26), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, col)
		ci.draw_string(_font, Vector2(x0, r.position.y + 26), str(game.score[team]), HORIZONTAL_ALIGNMENT_RIGHT, w - 10, 24, Color.WHITE)
		var y := r.position.y + 62.0
		ci.draw_string(_font, Vector2(x0 + 10, y), "PLAYER", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0.65, 0.75))
		ci.draw_string(_font, Vector2(x0 + w - 190, y), "K", HORIZONTAL_ALIGNMENT_RIGHT, 40, 14, Color(0.6, 0.65, 0.75))
		ci.draw_string(_font, Vector2(x0 + w - 140, y), "D", HORIZONTAL_ALIGNMENT_RIGHT, 40, 14, Color(0.6, 0.65, 0.75))
		if game.mode == "bomb":
			ci.draw_string(_font, Vector2(x0 + w - 90, y), "MONEY", HORIZONTAL_ALIGNMENT_RIGHT, 80, 14, Color(0.6, 0.65, 0.75))
		var list: Array = game.team_actors(team)
		list.sort_custom(func(a, b): return a.kills > b.kills)
		y += 30.0
		for a in list:
			var rc := Color(0.95, 0.97, 1.0) if a.alive else Color(0.5, 0.52, 0.56)
			if a == game.player:
				ci.draw_rect(Rect2(x0, y - 22, w, 30), Color(1, 1, 1, 0.1))
				rc = Color(1, 0.95, 0.5) if a.alive else Color(0.6, 0.57, 0.35)
			ci.draw_string(_font, Vector2(x0 + 10, y), a.actor_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, rc)
			ci.draw_string(_font, Vector2(x0 + w - 190, y), str(a.kills), HORIZONTAL_ALIGNMENT_RIGHT, 40, 20, rc)
			ci.draw_string(_font, Vector2(x0 + w - 140, y), str(a.deaths), HORIZONTAL_ALIGNMENT_RIGHT, 40, 20, rc)
			if game.mode == "bomb":
				ci.draw_string(_font, Vector2(x0 + w - 90, y), "$%d" % a.money, HORIZONTAL_ALIGNMENT_RIGHT, 80, 18, Color(0.6, 1.0, 0.5, rc.a))
			y += 32.0
