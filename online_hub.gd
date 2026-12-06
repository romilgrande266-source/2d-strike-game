extends Control
## Internet social/matchmaking lobby. Requires online_server/server.js deployed over HTTPS.
const UiFx = preload("res://scripts/ui_fx.gd")
const CFG_PATH := "user://mini_strike_online.cfg"
var api_base := "https://twod-strike-online-api.onrender.com"
var token := ""
var username := "Player"
var room_id := ""
var room_data: Dictionary = {}
var _http: HTTPRequest
var _callback: Callable
var _status: Label
var _username: LineEdit
var _api: LineEdit
var _search: LineEdit
var _results: VBoxContainer
var _friends: VBoxContainer
var _requests: VBoxContainer
var _room_panel: VBoxContainer
var _room_info: Label
var _timer: Timer
var _busy := false
var _joining := false
var _joining_ms := 0
const WAKE_RETRY_S := [3.0, 5.0, 8.0, 12.0, 15.0, 15.0, 15.0]  # waits between tries while a free Render server wakes up (about a minute)
var _last: Dictionary = {}       # the request in flight, kept so it can be sent again
var _retry_req: Dictionary = {}  # the request that got a 401, sent again after logging in
var _wake_try := 0               # wake-up retries used by the current request

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Global.ui_theme
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.047, 0.065)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 0)
	center.add_child(panel)
	var root := VBoxContainer.new()
	panel.add_child(root)
	var title := Label.new()
	title.text = "MINI STRIKE 2D  /  INTERNET OPERATIONS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.96,0.63,0.16))
	root.add_child(title)
	_status = Label.new()
	_status.text = "Connect to your deployed online service."
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, clampf(get_viewport_rect().size.y-160,400,620))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var server_row := HBoxContainer.new()
	content.add_child(server_row)
	_api = LineEdit.new()
	_api.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_api.placeholder_text = "https://your-online-api.onrender.com"
	_api.text = api_base
	server_row.add_child(_api)
	server_row.add_child(_button("SET SERVER", _set_server))
	var profile := HBoxContainer.new()
	content.add_child(profile)
	_username = LineEdit.new()
	_username.placeholder_text = "Username (3–16 characters)"
	_username.text = username
	_username.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile.add_child(_username)
	profile.add_child(_button("CONNECT / REGISTER", _register))
	content.add_child(_section("PLAYER SEARCH"))
	var sr := HBoxContainer.new()
	content.add_child(sr)
	_search = LineEdit.new()
	_search.placeholder_text = "Search exact or partial username"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sr.add_child(_search)
	sr.add_child(_button("SEARCH", _search_players))
	_results = VBoxContainer.new()
	content.add_child(_results)
	content.add_child(_section("FRIENDS"))
	content.add_child(_button("REFRESH FRIENDS", _refresh_friends))
	_friends = VBoxContainer.new()
	content.add_child(_friends)
	content.add_child(_section("INCOMING REQUESTS"))
	_requests = VBoxContainer.new()
	content.add_child(_requests)
	content.add_child(_section("ROOM MATCHMAKING  /  MAX 10"))
	var room_actions := HBoxContainer.new()
	content.add_child(room_actions)
	room_actions.add_child(_button("CREATE ROOM", _create_room))
	var join_id := LineEdit.new()
	join_id.name = "JoinRoomId"
	join_id.placeholder_text = "4-digit ID"
	join_id.max_length = 4
	join_id.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	join_id.custom_minimum_size.x = 130
	room_actions.add_child(join_id)
	room_actions.add_child(_button("JOIN ROOM", func(): _join_room(join_id.text)))
	_room_panel = VBoxContainer.new()
	content.add_child(_room_panel)
	_room_info = Label.new()
	_room_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_panel.add_child(_room_info)
	var backrow := HBoxContainer.new()
	root.add_child(backrow)
	backrow.add_child(_button("BACK TO MAIN MENU", func(): get_tree().change_scene_to_file("res://scenes/menu.tscn")))
	_load_config()
	if token != "":
		_status.text = "Connecting as %s..." % username
		_register()  # reconnect with the saved session, so the player does not have to tap CONNECT again
	_timer = Timer.new()
	_timer.wait_time = 15.0
	_timer.timeout.connect(_poll)
	add_child(_timer)
	_timer.start()
	_refresh_visibility()

func _button(caption: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(0,46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	return b

func _section(caption: String) -> Label:
	var l := Label.new()
	l.text = "—  "+caption+"  —"
	l.add_theme_font_size_override("font_size",20)
	l.add_theme_color_override("font_color",Color(0.45,0.72,1.0))
	return l

## Keeps only printable ASCII and drops a trailing slash. Copy-paste often adds spaces or invisible
## characters in front of the URL, and Godot then refuses the request with error 31 (invalid parameter).
static func _clean_url(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 33 and c <= 126:
			out += String.chr(c)
	return out.trim_suffix("/")

func _load_config() -> void:
	var c := ConfigFile.new()
	if c.load(CFG_PATH)==OK:
		var saved := _clean_url(str(c.get_value("online","api",api_base)))
		if saved.begins_with("https://") or saved.begins_with("http://"):
			api_base=saved
		token=str(c.get_value("online","token",""))
		username=str(c.get_value("online","username",username))
	_api.text=api_base
	_username.text=username

func _save_config() -> void:
	var c:=ConfigFile.new()
	c.set_value("online","api",api_base)
	c.set_value("online","token",token)
	c.set_value("online","username",username)
	c.save(CFG_PATH)

func _set_server() -> void:
	api_base=_clean_url(_api.text)
	if not api_base.begins_with("https://") and not api_base.begins_with("http://"):
		_status.text="Server URL must begin with https://"
		return
	_save_config()
	_status.text="Server URL saved."

func _request(method: int, path: String, data: Dictionary, callback: Callable) -> void:
	if _busy:
		_status.text="Please wait for the current request."
		return
	if api_base.contains("YOUR-SERVER"):
		_status.text="Set your deployed server URL first."
		return
	_last={"method":method,"path":path,"data":data,"callback":callback}
	_wake_try=0
	_send_last()

## Sends the request in _last. It is sent again while the server wakes up, and after logging in again.
func _send_last() -> void:
	_busy=true
	_callback=_last.callback
	var headers=PackedStringArray(["Content-Type: application/json"])
	if token!="": headers.append("X-Player-Token: "+token)
	var method: int = _last.method
	var payload="" if method==HTTPClient.METHOD_GET or method==HTTPClient.METHOD_DELETE else JSON.stringify(_last.data)
	var err=_http.request(_clean_url(api_base)+str(_last.path),headers,method,payload)
	if err!=OK:
		_busy=false
		_status.text="Could not start request (error %d)." % err

## A request that can be sent again while the server wakes up: reads, and the login itself.
func _can_wake_retry() -> bool:
	var safe: bool = _last.method==HTTPClient.METHOD_GET or _last.path=="/api/register"
	return safe and _wake_try < WAKE_RETRY_S.size()

## The server forgot this player (it restarted or slept, and that clears its memory). Logs in again
## with the saved username and token, then sends the request that failed.
func _relog() -> void:
	_retry_req = _last.duplicate()
	_retry_req["relogged"] = true
	_last = {"method": HTTPClient.METHOD_POST, "path": "/api/register", "data": {"username": username, "token": token}, "callback": _relog_done}
	_wake_try = 0
	_send_last()

func _relog_done(d: Dictionary) -> void:
	token = str(d.token)
	_save_config()
	_status.text = "Reconnected as %s." % username
	_restore_room(d)
	_last = _retry_req
	_send_last()

## The room is gone on the server (it restarted, or it closed). Drops it on this screen too.
func _forget_room() -> void:
	room_data = {}
	room_id = ""
	_clear(_room_panel)
	_status.text = "That room is gone. The server may have restarted. Create or join a room again."

func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	# A free Render server sleeps and takes about a minute to wake up. Wait and send again instead of failing.
	var unreachable := result!=HTTPRequest.RESULT_SUCCESS or code==502 or code==503 or code==504
	if unreachable and _can_wake_retry():
		_wake_try+=1
		_status.text="Server is waking up. Retrying (%d/%d)..." % [_wake_try, WAKE_RETRY_S.size()]
		get_tree().create_timer(WAKE_RETRY_S[_wake_try-1]).timeout.connect(func():
			if is_instance_valid(self): _send_last())
		return  # _busy stays true while waiting, so no other request can take this one's place
	_busy=false
	if unreachable:
		_status.text="No answer from the server. It may be waking up, so try again in a minute."
		return
	if code==401 and token!="" and _last.path!="/api/register" and not _last.get("relogged",false):
		_relog()
		return
	var parsed=JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		_status.text="Server returned an invalid response."
		return
	if code<200 or code>=300:
		if code==404 and _last.method==HTTPClient.METHOD_GET and str(_last.path).begins_with("/api/rooms/"):
			_forget_room()
		else:
			_status.text=str(parsed.get("error","Request failed."))
		return
	if _callback.is_valid(): _callback.call(parsed)

func _register() -> void:
	username=_username.text.strip_edges()
	_request(HTTPClient.METHOD_POST,"/api/register",{"username":username,"token":token},func(d):
		token=str(d.token)
		_save_config()
		_status.text="Connected as %s. Internet social services are online." % username
		_restore_room(d)
		_refresh_friends()
	)

func _search_players() -> void:
	if token=="": _status.text="Connect / register first."; return
	var q=_search.text.uri_encode()
	_request(HTTPClient.METHOD_GET,"/api/players?username="+q,{},func(d):
		_clear(_results)
		for p in d.get("players",[]):
			var row=HBoxContainer.new()
			var l=Label.new()
			l.text="%s   •   %s" % [p.username,"ONLINE" if p.online else "OFFLINE"]
			l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var name=str(p.username)
			row.add_child(_button("ADD FRIEND",func(): _friend_request(name)))
			_results.add_child(row)
		if _results.get_child_count()==0: _results.add_child(_plain("No matching players found."))
	)

func _friend_request(name: String) -> void:
	_request(HTTPClient.METHOD_POST,"/api/friends/request",{"username":name},func(d): _status.text=str(d.get("message","Request sent."));_refresh_friends())

func _refresh_friends() -> void:
	if token=="": return
	_request(HTTPClient.METHOD_GET,"/api/friends",{},func(d):
		_clear(_friends);_clear(_requests)
		for p in d.get("friends",[]):
			var row=HBoxContainer.new()
			var l=Label.new()
			l.text="%s   •   %s" % [p.username,"ONLINE" if p.online else "OFFLINE"]
			l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var n=str(p.username)
			if p.online: row.add_child(_button("INVITE TO ROOM",func(): _invite(n)))
			row.add_child(_button("REMOVE",func(): _remove_friend(n)))
			_friends.add_child(row)
		for req in d.get("requests",[]):
			var row=HBoxContainer.new()
			var l=Label.new()
			l.text=("Room invite from " if bool(req.get("invite",false)) else "Friend request from ")+str(req.get("fromName","Player"))
			l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			row.add_child(l)
			if bool(req.get("invite",false)):
				var invited_room=str(req.get("roomId",""))
				row.add_child(_button("JOIN ROOM",func(): _join_room(invited_room)))
			else:
				var from=str(req.get("fromToken",""))
				row.add_child(_button("ACCEPT",func(): _respond(from,true)))
				row.add_child(_button("REJECT",func(): _respond(from,false)))
			_requests.add_child(row)
		if _friends.get_child_count()==0:_friends.add_child(_plain("No friends yet. Search a username to add friends."))
		if _requests.get_child_count()==0:_requests.add_child(_plain("No pending requests."))
	)

func _respond(from: String, accept: bool) -> void:
	_request(HTTPClient.METHOD_POST,"/api/friends/respond",{"fromToken":from,"accept":accept},func(d): _status.text=str(d.message);_refresh_friends())

func _remove_friend(name: String) -> void:
	_request(HTTPClient.METHOD_DELETE,"/api/friends/"+name.uri_encode(),{},func(_d):_refresh_friends())

func _create_room() -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms",{},func(d):_set_room(d.room);_status.text="Room created. Share the 4-digit ID.")

func _join_room(id: String) -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/join",{"id":id.strip_edges()},func(d):_set_room(d.room);_status.text="Joined room.")

func _set_room(r: Dictionary) -> void:
	var was_starting := str(room_data.get("state", "")) == "starting"
	_show_room(r)
	# Only a room that has just changed to "starting" sends the player into the match. Polls and a room
	# restored after a restart must not, or a room left over from a finished match would pull the player back in.
	if not was_starting:
		_maybe_go_game()

## Shows the room without joining its match.
func _show_room(r: Dictionary) -> void:
	room_data=r
	room_id=str(r.get("id",""))
	_draw_room()

## The server says which room this player is in. It is still there after a match, so the hub shows it
## again instead of a blank screen. The player can then leave it or join its match.
func _restore_room(d: Dictionary) -> void:
	if d.get("room") is Dictionary:
		_show_room(d.room)
	elif room_id!="":
		_forget_room()

## Joins the match of a room that is still "starting" (the hub was reopened while a match runs).
func _join_match() -> void:
	_joining=false
	_maybe_go_game()

## The room is starting: every member gets a ticket from the online API and joins the game server.
func _maybe_go_game() -> void:
	if str(room_data.get("state", "")) != "starting" or not _is_member():
		return
	if _joining and Time.get_ticks_msec() - _joining_ms < 10000:
		return
	_joining = true
	_joining_ms = Time.get_ticks_msec()
	_status.text = "Room starting. Getting your game ticket..."
	_request(HTTPClient.METHOD_POST, "/api/rooms/ticket", {}, _enter_game)

func _is_member() -> bool:
	for p in room_data.get("members", []):
		if str(p.username) == username:
			return true
	return false

func _enter_game(d: Dictionary) -> void:
	_joining = false
	var err: String = Net.join_online(str(d.address), username, str(d.ticket), int(d.port))
	if err != "":
		_status.text = err
		return
	_status.text = "Connecting to the game server..."
	UiFx.change_scene(get_tree(), "res://scenes/lobby.tscn")

func _draw_room() -> void:
	_clear(_room_panel)
	_room_info=Label.new()
	_room_info.text="ROOM ID  "+room_id+"    HOST  "+str(room_data.get("host",""))
	_room_info.add_theme_font_size_override("font_size",25)
	_room_panel.add_child(_room_info)
	_room_panel.add_child(_button("COPY ROOM ID",func():DisplayServer.clipboard_set(room_id);_status.text="Room ID copied."))
	for p in room_data.get("members",[]):
		var row=HBoxContainer.new()
		var l=Label.new()
		l.text="%s  |  %s  |  %s  |  %s" % [p.username,p.team,"READY" if p.ready else "NOT READY","HOST" if p.host else "PLAYER"]
		l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if str(room_data.get("host",""))==username and not p.host:
			var n=str(p.username)
			row.add_child(_button("KICK",func():_kick(n)))
		_room_panel.add_child(row)
	var st: Dictionary = room_data.get("settings", {})
	var mode_name := "BOMB" if str(st.get("mode", "bomb")) == "bomb" else "TDM"
	var bots_on := bool(st.get("bots", true))
	var ts := int(st.get("team_size", 2))
	var info := Label.new()
	info.text = "MODE  %s   |   BOTS  %s   |   TEAM  %d v %d" % [mode_name, "ON" if bots_on else "OFF", ts, ts]
	_room_panel.add_child(info)
	if str(room_data.get("host", "")) == username:
		var srow := HBoxContainer.new()
		srow.add_child(_button("MODE: " + mode_name, func(): _set_settings({"mode": "tdm" if mode_name == "BOMB" else "bomb"})))
		srow.add_child(_button("BOTS: " + ("ON" if bots_on else "OFF"), func(): _set_settings({"bots": not bots_on})))
		srow.add_child(_button("TEAM: %d" % ts, func(): _set_settings({"team_size": (ts % 5) + 1})))
		_room_panel.add_child(srow)
	var teams=HBoxContainer.new()
	teams.add_child(_button("BLUE TEAM",func():_team("BLUE")))
	teams.add_child(_button("RED TEAM",func():_team("RED")))
	_room_panel.add_child(teams)
	var me_ready=false
	for p in room_data.get("members",[]):
		if str(p.username)==username: me_ready=bool(p.ready)
	_room_panel.add_child(_button("SET NOT READY" if me_ready else "READY",func():_ready_toggle(not me_ready)))
	if str(room_data.get("host",""))==username:
		_room_panel.add_child(_button("START MATCH",_start_room))
	if str(room_data.get("state",""))=="starting":
		_room_panel.add_child(_button("JOIN MATCH",_join_match))
	_room_panel.add_child(_button("LEAVE ROOM",_leave_room))
	_refresh_visibility()

func _set_settings(patch: Dictionary) -> void:
	_request(HTTPClient.METHOD_POST, "/api/rooms/settings", patch, func(d): _set_room(d.room))
func _team(t: String) -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/team",{"team":t},func(d):_set_room(d.room))
func _ready_toggle(v: bool) -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/ready",{"ready":v},func(d):_set_room(d.room))
func _kick(n: String) -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/kick",{"username":n},func(d):_set_room(d.room))
func _invite(n: String) -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/invite",{"username":n},func(d):_status.text=str(d.get("message","Invite sent.")))
func _start_room() -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/start",{},func(d):_set_room(d.room);_status.text=str(d.get("message","Room starting.")))
func _leave_room() -> void:
	_request(HTTPClient.METHOD_POST,"/api/rooms/leave",{},func(_d):room_data={};room_id="";_clear(_room_panel);_status.text="Left room.")

func _poll() -> void:
	if token=="" or _busy:return
	if room_id!="":
		_request(HTTPClient.METHOD_GET,"/api/rooms/"+room_id,{},func(d):_set_room(d.room))
	else:
		_request(HTTPClient.METHOD_GET,"/api/me",{},func(_d):pass)

func _plain(s: String) -> Label:
	var l=Label.new();l.text=s;l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;return l
func _clear(node: Node) -> void:
	for c in node.get_children():node.remove_child(c);c.queue_free()
func _refresh_visibility() -> void:
	pass
