extends Control
## LAN lobby: create a room or join one found on the local network (or by IP), pick a
## team, and as host choose the match settings and start. Reconnects after a dropped
## connection. Everything runs over the local network; no internet is used.

const MapData = preload("res://scripts/map_data.gd")
const UiFx = preload("res://scripts/ui_fx.gd")
const Sprites = preload("res://scripts/sprites.gd")

const SETTING_KEYS := ["mode", "map", "team_size", "rounds", "kill_limit", "difficulty"]
const CT_TEAM_COL := Color(0.45, 0.7, 1.0)
const T_TEAM_COL := Color(1.0, 0.68, 0.32)
const SETTING_NAMES := {"mode": "Mode", "map": "Map", "team_size": "Team size", "rounds": "Rounds to win",
	"kill_limit": "TDM kill limit", "difficulty": "Bot difficulty", "bots": "Bots"}

var _status: Label
var _menu_box: VBoxContainer
var _room_box: VBoxContainer
var _name_e: LineEdit
var _ip_e: LineEdit
var _rooms_box: VBoxContainer
var _reconnect_btn: Button
var _ip_label: Label
var _room_title: Label
var _title: Label  # top title: LAN or online, see _refresh
var _roster: VBoxContainer
var _set_btns := {}
var _start_btn: Button
var _ready_btn: Button
var _hint_label: Label
var _ip_t := 0.0
var _bots_on: Button
var _bots_off: Button
var _last_online := false
var _rooms_t := 0.0
var _code_e: LineEdit
var _code_label: Label

func _ready() -> void:
	theme = Global.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.043, 0.055, 0.075)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(940, 0)
	cc.add_child(pc)
	var root := VBoxContainer.new()
	pc.add_child(root)
	var title := Label.new()
	_title = title
	title.text = "MULTIPLAYER  (LAN, up to 10 players)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
	root.add_child(title)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	root.add_child(_status)
	var body_scroll: ScrollContainer = preload("res://scripts/touch_scroll.gd").new()
	body_scroll.custom_minimum_size = Vector2(0, clampf(get_viewport_rect().size.y - 130.0, 360.0, 640.0))
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(body_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(body)
	_menu_box = VBoxContainer.new()
	body.add_child(_menu_box)
	_room_box = VBoxContainer.new()
	body.add_child(_room_box)
	_build_menu()
	_build_room()
	Net.lobby_updated.connect(_refresh_room)
	Net.join_failed.connect(_on_failed)
	Net.online_changed.connect(_refresh)
	Net.join_status.connect(func(t): _status.text = t)
	Net.connection_lost.connect(_on_failed)
	Net.peer_notice.connect(func(t): _status.text = t)
	if not Net.countdown_changed.is_connected(_on_countdown):
		Net.countdown_changed.connect(_on_countdown)
	_refresh()
	if not Net.is_online():
		_apply_view(Net.lobby_view)
	Net.lobby_view = "wifi"

## Live auto-start countdown from the server. Updates once per second.
func _on_countdown(secs: int) -> void:
	if secs > 0:
		_status.text = "Everyone is ready. The match starts in %d seconds." % secs
	elif _status.text.begins_with("Everyone is ready"):
		_status.text = ""

func _btn(text: String, cb: Callable, h := 48.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.pressed.connect(func(): Sfx.play("ui_click", 0.8))
	b.pressed.connect(cb)
	return b

## A _btn with the team's badge from the art sheet in front of its label (no badge if missing).
func _team_btn(text: String, art: String, cb: Callable) -> Button:
	var b := _btn(text, cb)
	b.icon = Sprites.tex(art)
	b.add_theme_constant_override("icon_max_width", 34)
	return b

func _build_menu() -> void:
	var row := HBoxContainer.new()
	_menu_box.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var name_row := HBoxContainer.new()
	left.add_child(name_row)
	var nl := Label.new()
	nl.text = "Your name"
	nl.custom_minimum_size = Vector2(130, 0)
	name_row.add_child(nl)
	_name_e = LineEdit.new()
	_name_e.text = Global.player_name
	_name_e.max_length = 14
	_name_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_e.text_changed.connect(func(t): Global.player_name = t.strip_edges() if t.strip_edges() != "" else "Player")
	name_row.add_child(_name_e)
	left.add_child(_btn("CREATE ROOM  (I AM THE HOST)", func(): _create()))
	var code_row := HBoxContainer.new()
	left.add_child(code_row)
	var cl := Label.new()
	cl.text = "Room ID"
	cl.custom_minimum_size = Vector2(130, 0)
	code_row.add_child(cl)
	_code_e = LineEdit.new()
	_code_e.placeholder_text = "4 digits, e.g. 4821"
	_code_e.max_length = 4
	_code_e.virtual_keyboard_type = 2  # 2 = number keypad on Android
	_code_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_e.text_changed.connect(func(_t): _digits_only(_code_e))
	code_row.add_child(_code_e)
	code_row.add_child(_btn("JOIN", func(): _join_code(), 48.0))
	var ip_row := HBoxContainer.new()
	left.add_child(ip_row)
	_ip_e = LineEdit.new()
	_ip_e.placeholder_text = "Or the host's IP, e.g. 192.168.43.1"
	_ip_e.text = Global.last_ip
	_ip_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_e)
	ip_row.add_child(_btn("JOIN BY IP", func(): _join(_ip_e.text), 48.0))
	_reconnect_btn = _btn("RECONNECT", func(): _reconnect(), 48.0)
	left.add_child(_reconnect_btn)
	left.add_child(_btn("BACK TO MENU", func(): _back()))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var rl := Label.new()
	rl.text = "ROOMS ON YOUR NETWORK"
	right.add_child(rl)
	_rooms_box = VBoxContainer.new()
	right.add_child(_rooms_box)

func _build_room() -> void:
	var row := HBoxContainer.new()
	_room_box.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	_room_title = Label.new()
	left.add_child(_room_title)
	_code_label = Label.new()
	_code_label.add_theme_font_size_override("font_size", 40)
	_code_label.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
	left.add_child(_code_label)
	_ip_label = Label.new()
	_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ip_label.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	left.add_child(_ip_label)
	_roster = VBoxContainer.new()
	left.add_child(_roster)
	var tr := HBoxContainer.new()
	left.add_child(tr)
	tr.add_child(_team_btn("JOIN COUNTER-TERRORISTS", "icons/shield_ct.png", func(): _team("CT")))
	tr.add_child(_team_btn("JOIN TERRORISTS", "icons/team_t.png", func(): _team("T")))
	_ready_btn = _btn("READY", func(): _toggle_ready(), 52.0)
	left.add_child(_ready_btn)
	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_color_override("font_color", Color(0.6, 0.66, 0.62))
	left.add_child(_hint_label)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var bots_row := HBoxContainer.new()
	bots_row.add_theme_constant_override("separation", 6)
	var bl := Label.new()
	bl.text = "Bots"
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bots_row.add_child(bl)
	_bots_on = Button.new()
	_bots_on.text = "On"
	_bots_on.toggle_mode = true
	_bots_on.custom_minimum_size = Vector2(70, 40)
	_bots_on.pressed.connect(_set_bots.bind(true))
	bots_row.add_child(_bots_on)
	_bots_off = Button.new()
	_bots_off.text = "Off"
	_bots_off.toggle_mode = true
	_bots_off.custom_minimum_size = Vector2(70, 40)
	_bots_off.pressed.connect(_set_bots.bind(false))
	bots_row.add_child(_bots_off)
	right.add_child(bots_row)
	var sl := Label.new()
	sl.text = "MATCH SETTINGS  (host)"
	right.add_child(sl)
	for key in SETTING_KEYS:
		var b := _btn("", func(): _cycle(key), 42.0)
		_set_btns[key] = b
		right.add_child(b)
	_start_btn = _btn("START MATCH", func(): _start(), 58.0)
	right.add_child(_start_btn)
	right.add_child(_btn("Leave lobby", func(): _leave(), 44.0))

func _process(delta: float) -> void:
	if Net.is_online() and Net.is_host() and _ip_label != null:
		_ip_t -= delta
		if _ip_t <= 0.0:
			_ip_t = 2.0
			_ip_label.text = _host_address_text()
	if _menu_box.visible:
		_rooms_t -= delta
		if _rooms_t <= 0.0:
			_rooms_t = 0.5
			_rebuild_rooms()

func _rebuild_rooms() -> void:
	for c in _rooms_box.get_children():
		_rooms_box.remove_child(c)
		c.queue_free()
	if Net.found_rooms.is_empty():
		var l := Label.new()
		l.text = "No rooms yet. Create one here, or ask the host for their IP address."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rooms_box.add_child(l)
		return
	for ip in Net.found_rooms:
		var r: Dictionary = Net.found_rooms[ip]
		var addr := str(ip)
		var code := str(r.get("code", ""))
		var b := _btn("JOIN  %s   ID %s   (%d/%d, %s, %s)" % [str(r.name), code, int(r.humans), int(r.max), str(r.mode), str(r.state)], func(): _join(addr, code), 46.0)
		_rooms_box.add_child(b)

func _refresh() -> void:
	var online := Net.is_online()
	if not online and Net.is_online_room():
		return  # an Internet room is leaving for the Internet hub: do not flash the LAN menu
	_menu_box.visible = not online
	_room_box.visible = online
	_title.text = "ONLINE MULTIPLAYER SERVER" if (online and Net.is_online_room()) else "MULTIPLAYER  (LAN, up to 10 players)"
	if online != _last_online:
		_last_online = online
		UiFx.pop_in(_room_box if online else _menu_box)
	_reconnect_btn.visible = (not online) and Net.host_ip != ""
	_reconnect_btn.text = ("RECONNECT TO ROOM %s" % Net.joined_code) if Net.joined_code != "" else ("RECONNECT TO %s" % Net.host_ip)
	if online:
		_refresh_room()

func _refresh_room() -> void:
	if not Net.is_online():
		return
	var n_ready := 0
	for s in Net.lobby_seats:
		if bool(s.get("ready", false)):
			n_ready += 1
	var shown_code := Net.room_code if Net.is_host() else Net.joined_code
	if Net.is_online_room():
		shown_code = Net.online_room_id  # an Internet room has its ID from the Internet hub
	_code_label.text = "ROOM ID  %s" % shown_code
	var who := "you are the host" if Net.is_host() else "hosted by another player"
	_room_title.text = "ROOM  -  %s     READY %d/%d" % [who, n_ready, Net.lobby_seats.size()]
	if Net.is_host():
		_ip_label.text = _host_address_text()
	else:
		_ip_label.text = "Connected to %s, port %d" % [Net.host_ip, Net.GAME_PORT]
	for c in _roster.get_children():
		_roster.remove_child(c)
		c.queue_free()
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 12)
	_roster.add_child(pair)
	pair.add_child(_team_panel("CT", "Counter-terrorists", CT_TEAM_COL))
	pair.add_child(_team_panel("T", "Terrorists", T_TEAM_COL))
	var loose := PackedStringArray()
	for s in Net.lobby_seats:
		if str(s.team) == "":
			loose.append(str(s.name))
	if not loose.is_empty():
		var nl := Label.new()
		nl.text = "Not on a team yet: %s" % ", ".join(loose)
		_roster.add_child(nl)
	_ready_btn.text = "Set not ready" if _my_ready() else "Set ready"
	var bots_on: bool = bool(Net.lobby_settings["bots"])
	_bots_on.button_pressed = bots_on
	_bots_off.button_pressed = not bots_on
	if bots_on:
		_hint_label.text = "Bots on: empty seats are filled with bots."
	else:
		_hint_label.text = "Bots off: empty seats stay empty. Each team needs at least one player to start."
	var host := Net.is_host()
	# Online rooms: the host sets bots, mode, map, teams, rounds, kills and bot level on the online room screen,
	# so the match settings here are read-only for everyone. Only the LAN host can change them here.
	# is_online() is also true for a LAN host (any network role), so the Internet check is the one that counts here.
	var can_edit := host and not Net.is_online_room()
	_start_btn.disabled = not host
	_bots_on.disabled = not can_edit
	_bots_off.disabled = not can_edit
	for key in SETTING_KEYS:
		var b: Button = _set_btns[key]
		b.text = "%s:   %s" % [SETTING_NAMES[key], _setting_text(key)]
		b.disabled = not can_edit

## The address other players type to join this room, or the hotspot hint when no network is up.
func _host_address_text() -> String:
	var ips := Net.get_lan_ips()
	var port: int = Net.GAME_PORT
	if ips.is_empty():
		return "No network address yet. Turn on your hotspot or connect to Wi-Fi, then wait a moment. Android hotspot usually uses 192.168.43.1, Windows 192.168.137.1. Port %d." % port
	var shown := PackedStringArray()
	for a in ips:
		shown.append(str(a))
	return "Others: type Room ID %s and tap JOIN, or type IP %s (port %d)." % [Net.room_code, ", ".join(shown), port]

func _team_panel(team: String, title: String, col: Color) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var size_n: int = int(Net.lobby_settings["team_size"])
	var humans: Array = []
	for s in Net.lobby_seats:
		if str(s.team) == team:
			humans.append(s)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := Label.new()
	t.text = title
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", col)
	head.add_child(t)
	var cnt := Label.new()
	cnt.text = "%d of %d" % [humans.size(), size_n]
	head.add_child(cnt)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 2)
	line.color = col
	vb.add_child(line)
	for s in humans:
		vb.add_child(_seat_row(s, col))
	for i in range(maxi(size_n - humans.size(), 0)):
		vb.add_child(_empty_seat())
	return pc

func _seat_row(s: Dictionary, col: Color) -> Control:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.1, 0.1)
	sb.set_corner_radius_all(4)
	pc.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)
	var nm := str(s.name)
	var letter := Label.new()
	letter.text = nm.substr(0, 1).to_upper() if nm != "" else "?"
	letter.add_theme_color_override("font_color", col)
	letter.add_theme_font_size_override("font_size", 22)
	hb.add_child(letter)
	var who_l := Label.new()
	who_l.text = "You" if int(s.peer) == Net.my_peer else nm
	who_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who_l.add_theme_font_size_override("font_size", 20)
	hb.add_child(who_l)
	var ready: bool = bool(s.get("ready", false))
	var status := ""
	if bool(s.host):
		status = "Host, ready" if ready else "Host"
	else:
		status = "Ready" if ready else "Not ready"
	var st := Label.new()
	st.text = status
	st.add_theme_color_override("font_color", Color(0.6, 0.66, 0.62))
	hb.add_child(st)
	return pc

func _empty_seat() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 40)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.draw.connect(_paint_empty.bind(c))
	return c

## Dashed box for a free seat: "Bot" when bots will fill it, otherwise "Empty seat".
func _paint_empty(c: Control) -> void:
	var label := "Bot" if bool(Net.lobby_settings["bots"]) else "Empty seat"
	var col := Color(0.55, 0.58, 0.56, 0.75)
	var r := Rect2(Vector2(1, 1), c.size - Vector2(2, 2))
	var a := r.position
	var b := r.position + Vector2(r.size.x, 0.0)
	var d := r.position + r.size
	var e := r.position + Vector2(0.0, r.size.y)
	c.draw_dashed_line(a, b, col, 1.5, 6.0)
	c.draw_dashed_line(b, d, col, 1.5, 6.0)
	c.draw_dashed_line(d, e, col, 1.5, 6.0)
	c.draw_dashed_line(e, a, col, 1.5, 6.0)
	c.draw_string(ThemeDB.fallback_font, Vector2(12.0, c.size.y * 0.5 + 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)

func _set_bots(v: bool) -> void:
	var err := Net.set_setting("bots", v)
	if err != "":
		_status.text = err
	_refresh_room()

func _setting_text(key: String) -> String:
	var v = Net.lobby_settings[key]
	match key:
		"mode":
			return "Bomb Defusal" if str(v) == "bomb" else "Team Deathmatch"
		"bots":
			return "On" if bool(v) else "Off (humans only)"
		"map":
			return MapData.get_map(int(v)).name
		"team_size":
			return "%d v %d" % [int(v), int(v)]
		"rounds":
			return "first to %d" % int(v)
		"kill_limit":
			return "%d kills" % int(v)
		"difficulty":
			return Global.DIFFICULTY_NAMES[int(v)]
	return str(v)

func _options(key: String) -> Array:
	match key:
		"mode":
			return ["bomb", "tdm"]
		"bots":
			return [true, false]
		"map":
			var out: Array = []
			for i in range(MapData.count()):
				out.append(i)
			return out
		"team_size":
			return [2, 3, 4, 5]
		"rounds":
			return [5, 8, 12]
		"kill_limit":
			return [20, 30, 50]
		"difficulty":
			return [0, 1, 2, 3]
	return []

func _cycle(key: String) -> void:
	var opts := _options(key)
	var cur = Net.lobby_settings[key]
	var i := opts.find(cur)
	var nxt = opts[(i + 1) % opts.size()]
	var err := Net.set_setting(key, nxt)
	if err != "":
		_status.text = err

func _team(t: String) -> void:
	var err := Net.set_local_team(t)
	if err != "":
		_status.text = err

func _toggle_ready() -> void:
	Net.set_local_ready(not _my_ready())

func _my_ready() -> bool:
	for s in Net.lobby_seats:
		if int(s.peer) == Net.my_peer:
			return bool(s.get("ready", false))
	return false

## Sets the status line for the view the menu asked for: WIFI MULTIPLAYER, FIND LOCAL
## PLAYERS (clears old results so the scan starts fresh) or SERVER LIST.
func _apply_view(view: String) -> void:
	match view:
		"find":
			Net.found_rooms.clear()
			_rooms_t = 0.0
			_rebuild_rooms()
			_status.text = "Searching your Wi-Fi for players. Rooms appear here within a second or two."
		"list":
			_status.text = "Rooms on your network. Tap JOIN, or type the host's IP above."
		_:
			_status.text = "Create a room, or join one on your Wi-Fi."

func _start() -> void:
	var err := Net.start_match()
	if err != "":
		_status.text = err

func _create() -> void:
	var err := Net.host_room(_name_e.text)
	_status.text = err if err != "" else "Room created. Your Room ID is %s. Others type it in JOIN, or pick the room from the list." % Net.room_code
	_refresh()

func _join(ip: String, code := "") -> void:
	# Join by IP can also carry the Room ID box. A dedicated server needs it; LAN hosts ignore it.
	var typed := _code_e.text.strip_edges()
	if code == "" and Net._valid_code(typed):
		code = typed
	var err := Net.join_room(ip, _name_e.text, code)
	_status.text = err if err != "" else "Connecting to %s..." % ip
	_refresh()

func _join_code() -> void:
	var err := Net.join_by_code(_code_e.text.strip_edges(), _name_e.text)
	if err != "":
		_status.text = err
	_refresh()

## Keeps the Room ID box to digits only (up to 4), so it is easy to type on a phone.
func _digits_only(le: LineEdit) -> void:
	var digits := ""
	for i in le.text.length():
		var ch := le.text.substr(i, 1)
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != le.text:
		le.text = digits
		le.caret_column = digits.length()

func _reconnect() -> void:
	if Net.is_online_room():
		UiFx.change_scene(get_tree(), "res://scenes/online_hub.tscn")  # Internet match: JOIN MATCH on the hub
		return
	var err := Net.retry_join()
	_status.text = err if err != "" else "Reconnecting to %s..." % Net.host_ip
	_refresh()

## Leave lobby. An Internet room leaves the room on the server and opens the Internet hub.
## A LAN room stays on the LAN menu, as before.
func _leave() -> void:
	var online_room := Net.is_online_room()
	if online_room:
		Net.online_leave_pending = true  # the hub removes this account from the room when it opens
		Net.stop()
		UiFx.change_scene(get_tree(), "res://scenes/online_hub.tscn")
		return
	Net.stop()
	_status.text = "You left the room."
	_refresh()

func _back() -> void:
	Net.stop()
	UiFx.change_scene(get_tree(), "res://scenes/menu.tscn")

## The join or the connection failed. An Internet room goes back to the Internet hub, where JOIN MATCH tries
## again and the room stays in place. A LAN room shows the LAN menu as before.
func _on_failed(reason: String) -> void:
	if Net.is_online_room():
		Net.hub_message = reason + " Then tap JOIN MATCH."
		UiFx.change_scene(get_tree(), "res://scenes/online_hub.tscn")
		return
	_status.text = reason
	_refresh()
