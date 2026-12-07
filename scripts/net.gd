extends Node
## LAN networking (autoload "Net"). The host is authoritative: it simulates the whole
## match (including bots) and streams snapshots. Clients send inputs and commands and
## render what the host sends. Rooms are found with UDP broadcast on the local network.
## Nothing here touches the internet.

const Catalog = preload("res://scripts/catalog.gd")
const MapData = preload("res://scripts/map_data.gd")

signal lobby_updated
signal join_failed(reason)
signal connection_lost(reason)
signal peer_notice(text)
signal seat_removed(peer_id, token)
signal seat_resumed(peer_id, token)
signal countdown_changed(secs)
signal cmd_received(peer_id, cmd)
signal event_received(ev)
signal shot_received(d)
signal returned_to_lobby
signal online_changed
signal join_status(text)

const GAME_PORT := 24580
const DISCOVERY_PORT := 24590
const MAGIC := "2DSTRIKE2"
const MAX_PLAYERS := 10
const ROOM_TTL_MS := 3500
const HOLD_INPUT_MS := 600
const SEARCH_S := 10.0          # how long a join by Room ID looks for the room
const ONLINE_CONNECT_TIMEOUT_S := 90.0  # a free Render instance can take about a minute to wake up
const CONNECT_TIMEOUT_S := 10.0  # how long a join waits for the host to answer

const DEDI_COUNTDOWN_S := 10.0  # dedicated server: countdown once everyone is READY
const DEDI_RESULT_S := 15.0     # dedicated server: result screen time before the room reopens
const DEDI_RETRY_S := 15.0      # dedicated server: wait before retrying a start that was blocked
var dedicated := false          # true on a headless dedicated server (scripts/dedicated_server.gd)
var _dedi_start_t := -1.0       # dedicated: seconds until the next automatic match (-1 = not counting)
var _dedi_end_t := -1.0         # dedicated: seconds until the room returns to the lobby (-1 = not counting)
var _dedi_shown_secs := 0       # dedicated: last countdown value sent to clients (0 = nothing shown)
var role := "none"            # none | host | client
var my_peer := 1
var net_peer: MultiplayerPeer = null
var session: Dictionary = {}  # the running match configuration (see _enter_match)
var in_match := false
var host_ip := ""
var ticket_secret := ""     # online game server: STRIKE_TICKET_SECRET (empty = room-code mode)
var _online_ticket := ""    # online client: the ticket from the online API, sent when joining
var _online_mode := false   # online client: the last join went through join_online
var online_leave_pending := false  # set when the player leaves an online room from the lobby; the Internet hub then removes them from the room
var hub_message := ""  # shown on the Internet hub once, after a game server join fails and the hub reopens
var online_room_id := ""  # the Internet room this player was in last; kept after leaving so REJOIN ROOM can join it again
var player_name := "Player"
var ping_ms := -1            # client: round-trip time to the host in ms, -1 = not measured yet
var _ping_t := 0.0           # client: seconds until the next ping
var _ping_label: Label = null

var lobby_seats: Array = []
var lobby_settings: Dictionary = {"mode": "bomb", "map": 0, "team_size": 5, "rounds": 8, "kill_limit": 30, "difficulty": 1, "bots": true}

var players: Dictionary = {}  # host only: peer id -> {name, token, team, look}
var held: Dictionary = {}     # host only: token -> {peer, name, team} for seats kept for a player who left a match (online rejoin)
var inputs: Dictionary = {}   # host only: peer id -> {v, t}

var snap_serial := 0
var latest_snap: Array = []
var found_rooms: Dictionary = {}  # ip -> {name, humans, max, mode, map, state, t}
var lobby_view := "wifi"          # set by the menu before the lobby opens: wifi | find | list

var _listen: PacketPeerUDP = null
var _bcast: PacketPeerUDP = null
var _announce_t := 0.0
var room_code := ""      # 4-digit ID of the room this device hosts
var joined_code := ""    # 4-digit ID of the room this device joined last
var _pending_code := ""  # room ID being looked for (join by ID)
var _pending_name := ""
var _pending_t := 0.0
var _connect_t := 0.0    # counts down while a join waits for the host to answer

func _ready() -> void:
	_build_ping_label()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISCOVERY_PORT) != OK:
		_listen = null

## Rank of a private IPv4 address: 0 = hotspot / home Wi-Fi range (192.168.x.x),
## 1 = 172.16-31.x.x (some hotspots), 2 = 10.x.x.x, -1 = not a LAN address.
func _lan_rank(addr: String) -> int:
	if addr.begins_with("192.168."):
		return 0
	if addr.begins_with("172."):
		var second := int(addr.split(".")[1])
		if second >= 16 and second <= 31:
			return 1
	if addr.begins_with("10."):
		return 2
	if addr.contains(":") or addr.begins_with("127.") or addr.begins_with("169.254.") or addr.begins_with("0."):
		return -1
	return 3

## This device's LAN addresses, best first. The one other players should type is first.
func get_lan_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for rank in [0, 1, 2, 3]:
		for addr in IP.get_local_addresses():
			var a := str(addr)
			if _lan_rank(a) == rank and not out.has(a):
				out.append(a)
	return out

## Ping: the client sends its clock, the host sends it back, and the client measures the round trip.
@rpc("any_peer", "unreliable")
func rpc_ping(t: int) -> void:
	if not is_host():
		return
	rpc_pong.rpc_id(multiplayer.get_remote_sender_id(), t)

@rpc("authority", "unreliable")
func rpc_pong(t: int) -> void:
	ping_ms = int(Time.get_ticks_msec() - t)

## A small label in the top-right corner. Shown only while this device is a client.
func _build_ping_label() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	_ping_label = Label.new()
	_ping_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_ping_label.offset_left = -220.0
	_ping_label.offset_right = -14.0
	_ping_label.offset_top = 10.0
	_ping_label.offset_bottom = 44.0
	_ping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ping_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ping_label.add_theme_font_size_override("font_size", 20)
	_ping_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_ping_label.add_theme_constant_override("outline_size", 6)
	_ping_label.visible = false
	layer.add_child(_ping_label)
	get_tree().root.call_deferred("add_child", layer)

func _update_ping_label() -> void:
	if _ping_label == null:
		return
	if role != "client":
		_ping_label.visible = false
		return
	_ping_label.visible = true
	if ping_ms < 0:
		_ping_label.text = "PING --"
		_ping_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		return
	_ping_label.text = "PING %d ms" % ping_ms
	var col := Color(0.35, 1.0, 0.45)
	if ping_ms >= 150:
		col = Color(1.0, 0.35, 0.35)
	elif ping_ms >= 80:
		col = Color(1.0, 0.85, 0.25)
	_ping_label.add_theme_color_override("font_color", col)

func is_host() -> bool:
	return role == "host"

func is_client() -> bool:
	return role == "client"

func is_online() -> bool:
	return role != "none"

## True when the current (or last) join went through the Internet hub's game ticket, not a LAN room.
func is_online_room() -> bool:
	return _online_mode

func _clean(s: String) -> String:
	var t := s.replace("|", "").strip_edges().substr(0, 14)
	return t if t != "" else "Player"

func _looks() -> Dictionary:
	return {"CT": Profile.look_for("CT"), "T": Profile.look_for("T")}

# ------------------------------------------------------------ discovery
func _process(delta: float) -> void:
	if role == "client" and _connected():
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 1.0
			rpc_ping.rpc_id(1, Time.get_ticks_msec())
	_update_ping_label()
	if dedicated:
		_dedicated_tick(delta)
	if _connect_t > 0.0:
		_connect_t -= delta
		if _connect_t <= 0.0 and is_client() and not _connected():
			var addr := host_ip
			stop()
			join_failed.emit(_join_fail_text(addr))
	if _pending_code != "":
		var code := _pending_code
		var found := _ips_for_code(code)
		if found.size() == 1:
			_pending_code = ""
			var err := join_room(str(found[0]), _pending_name, code)
			if err != "":
				join_failed.emit(err)
		elif found.size() > 1:
			_pending_code = ""
			join_failed.emit(_ambiguous_text(code))
		else:
			_pending_t -= delta
			if _pending_t <= 0.0:
				_pending_code = ""
				join_failed.emit(_not_found_text(code))
	if _listen != null:
		while _listen.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _listen.get_packet()
			_parse_announce(pkt.get_string_from_utf8(), _listen.get_packet_ip())
	var now := Time.get_ticks_msec()
	for ip in found_rooms.keys():
		if now - int(found_rooms[ip]["t"]) > ROOM_TTL_MS:
			found_rooms.erase(ip)
	if _bcast != null:
		_announce_t -= delta
		if _announce_t <= 0.0:
			_announce_t = 1.0
			var st := "in match" if in_match else "lobby"
			var msg := "%s|%s|%d|%d|%s|%d|%s|%s" % [MAGIC, player_name, players.size(), MAX_PLAYERS, str(lobby_settings.mode), int(lobby_settings.map), st, room_code]
			var pkt := msg.to_utf8_buffer()
			for dest in _announce_targets():
				_bcast.set_dest_address(dest, DISCOVERY_PORT)
				_bcast.put_packet(pkt)

func _parse_announce(text: String, ip: String) -> void:
	var parts := text.split("|")
	if parts.size() < 8 or parts[0] != MAGIC:
		return
	if ip in IP.get_local_addresses():
		return
	found_rooms[ip] = {"name": parts[1], "humans": int(parts[2]), "max": int(parts[3]),
		"mode": parts[4], "map": int(parts[5]), "state": parts[6], "code": parts[7], "t": Time.get_ticks_msec()}

# ------------------------------------------------------------ connect / host
## Where the room announcement goes: everyone on the network, plus each LAN's own broadcast
## address (x.x.x.255). Android hotspots and some routers pass the second one more reliably.
func _announce_targets() -> PackedStringArray:
	var out := PackedStringArray(["255.255.255.255"])
	for a in get_lan_ips():
		var addr := str(a)
		var rank := _lan_rank(addr)
		if rank < 0 or rank > 2:
			continue
		var p := addr.split(".")
		var bcast := "%s.%s.%s.255" % [p[0], p[1], p[2]]
		if not out.has(bcast):
			out.append(bcast)
	return out

## True for a 4-digit room ID such as 4821.
func _valid_code(c: String) -> bool:
	if c.length() != 4:
		return false
	for i in 4:
		var ch := c.substr(i, 1)
		if ch < "0" or ch > "9":
			return false
	return true

## A 4-digit room ID that no other room on this network is already using.
func _fresh_code() -> String:
	var code := ""
	for i in 30:
		code = "%04d" % randi_range(1000, 9999)
		if _ips_for_code(code).is_empty():
			break
	return code

## Addresses of the distinct rooms (by name) that announce this room ID.
func _ips_for_code(code: String) -> Array:
	var seen := {}
	var out: Array = []
	for ip in found_rooms:
		var r: Dictionary = found_rooms[ip]
		if str(r.get("code", "")) != code:
			continue
		var key := str(r.get("name", ""))
		if not seen.has(key):
			seen[key] = true
			out.append(str(ip))
	return out

func _code_at(addr: String) -> String:
	var known: Dictionary = found_rooms.get(addr, {})
	return str(known.get("code", ""))

func _join_fail_text(addr: String) -> String:
	if _online_mode:
		return "Could not reach the game server. It may be waking up after a while, so try again in a minute."
	return _unreachable_text(addr)

func _unreachable_text(addr: String) -> String:
	return "Could not reach the host at %s. Check that both phones are on the same hotspot or Wi-Fi (mobile data does not matter), that the host's hotspot or Wi-Fi is still on, and that the IP or Room ID is right. Then tap RECONNECT." % addr

func _not_found_text(code: String) -> String:
	return "Room %s was not found on this network. Check the 4-digit Room ID, make sure both phones are on the host's hotspot or Wi-Fi (mobile data does not matter), then try again. You can also type the host's IP address." % code

func _ambiguous_text(code: String) -> String:
	return "More than one room uses ID %s. Pick the room from the list instead." % code

## Joins the room with this 4-digit ID: finds it on the local network (hotspot or Wi-Fi) and
## connects as soon as it appears. Returns an error text, or "" when the join has started.
func join_by_code(code: String, nm: String) -> String:
	var c := code.strip_edges()
	if not _valid_code(c):
		return "The Room ID has 4 digits, like 4821."
	stop()
	var found := _ips_for_code(c)
	if found.size() > 1:
		return _ambiguous_text(c)
	if found.size() == 1:
		join_status.emit("Connecting to room %s..." % c)
		return join_room(str(found[0]), nm, c)
	_pending_code = c
	_pending_name = nm
	_pending_t = SEARCH_S
	join_status.emit("Looking for room %s on your network..." % c)
	return ""

## Headless dedicated server (see scripts/dedicated_server.gd). It hosts one room on a fixed UDP
## port with no local player. The 4-digit Room ID is required, and a match starts by itself once
## every human is READY. The match runs on this process: clients send inputs and receive snapshots.
func start_dedicated(port: int, room_id: String, settings: Dictionary, transport := "enet") -> String:
	stop()
	if ticket_secret == "":
		if not _valid_code(room_id):
			return "The Room ID must be exactly 4 digits."
	else:
		room_id = ""  # online: the room comes from the first valid ticket
	if transport == "ws":
		var ws := WebSocketMultiplayerPeer.new()
		if ws.create_server(port) != OK:
			return "Could not open WebSocket port %d. Is another server already using it?" % port
		net_peer = ws
	else:
		var enet := ENetMultiplayerPeer.new()
		if enet.create_server(port, MAX_PLAYERS) != OK:
			return "Could not open UDP port %d. Is another server already using it?" % port
		net_peer = enet
	if multiplayer == null:
		net_peer = null
		return "Networking is not ready yet. Try again in a moment."
	multiplayer.multiplayer_peer = net_peer
	dedicated = true
	role = "host"
	my_peer = 1
	player_name = "Server"
	room_code = room_id
	players = {}
	held = {}
	inputs = {}
	for key in settings:
		lobby_settings[key] = settings[key]
	_broadcast_lobby()
	online_changed.emit()
	return ""

## Humans in the room. A dedicated server has no seat 1, so any player counts.
func _has_remote() -> bool:
	return players.size() > (0 if dedicated else 1)

func _all_ready() -> bool:
	for id in players:
		if not bool(players[id].get("ready", false)):
			return false
	return true

## Dedicated server timers: start the match once everyone is ready, and reopen the room after a result.
func _dedicated_tick(delta: float) -> void:
	if _dedi_end_t >= 0.0:
		_dedi_end_t -= delta
		if _dedi_end_t < 0.0:
			_dedi_end_t = -1.0
			return_to_lobby()
		return
	if in_match or players.is_empty() or not _all_ready():
		_dedi_start_t = -1.0
		_set_countdown_shown(0)
		return
	if _dedi_start_t < 0.0:
		_dedi_start_t = DEDI_COUNTDOWN_S
		_notice("Everyone is ready. The match starts in %d seconds." % int(DEDI_COUNTDOWN_S))
	_dedi_start_t -= delta
	if _dedi_start_t < 0.0:
		_dedi_start_t = -1.0
		_set_countdown_shown(0)
		var err := start_match()
		if err != "":
			_notice(err)
			_dedi_start_t = DEDI_RETRY_S
	else:
		_set_countdown_shown(int(ceil(_dedi_start_t)))

## Sends the live countdown to every client, but only when the displayed second changes.
func _set_countdown_shown(secs: int) -> void:
	if secs == _dedi_shown_secs:
		return
	_dedi_shown_secs = secs
	countdown_changed.emit(secs)
	for id in players:
		if id != 1:
			rpc_countdown.rpc_id(id, secs)

## Called by the match when it ends. A dedicated server shows the result, then reopens the lobby.
func match_ended() -> void:
	if dedicated and in_match:
		_dedi_end_t = DEDI_RESULT_S

func host_room(name: String) -> String:
	stop()
	_online_mode = false  # a LAN room is not an Internet room, even after an Internet match on this device
	net_peer = ENetMultiplayerPeer.new()
	if net_peer.create_server(GAME_PORT, MAX_PLAYERS - 1) != OK:
		net_peer = null
		return "Could not open network port %d. Close other apps using it and try again." % GAME_PORT
	multiplayer.multiplayer_peer = net_peer
	role = "host"
	my_peer = 1
	player_name = _clean(name)
	players = {1: {"name": player_name, "token": Profile.token, "team": "", "look": _looks(), "ready": false}}
	players[1]["team"] = _auto_team()
	_bcast = PacketPeerUDP.new()
	_bcast.set_broadcast_enabled(true)
	_bcast.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_announce_t = 0.0
	room_code = _fresh_code()
	_broadcast_lobby()
	online_changed.emit()
	return ""

func join_room(ip: String, name: String, code := "") -> String:
	stop()
	var addr := ip.strip_edges()
	if addr == "":
		return "Enter the host's IP address first."
	net_peer = ENetMultiplayerPeer.new()
	if net_peer.create_client(addr, GAME_PORT) != OK:
		net_peer = null
		return "Could not connect to %s." % addr
	multiplayer.multiplayer_peer = net_peer
	role = "client"
	host_ip = addr
	_online_mode = false
	joined_code = code if code != "" else _code_at(addr)
	_connect_t = CONNECT_TIMEOUT_S
	player_name = _clean(name)
	Global.last_ip = addr
	Global.player_name = player_name
	Global.save_settings()
	online_changed.emit()
	return ""

## Online play (no VPS): joins the game server that the online API sent a ticket for. The server
## checks the ticket, so the room and the player come from the API, not from the joiner.
func join_online(address: String, username: String, ticket: String, port: int) -> String:
	stop()
	var addr := address.strip_edges()
	if addr == "" or ticket == "":
		return "The game server did not send an address or a ticket."
	var url := ("wss://%s" % addr) if port == 443 else ("ws://%s:%d" % [addr, port])
	var ws := WebSocketMultiplayerPeer.new()
	if ws.create_client(url) != OK:
		return "Could not connect to the game server."
	net_peer = ws
	multiplayer.multiplayer_peer = ws
	role = "client"
	host_ip = addr
	_online_mode = true
	_online_ticket = ticket
	joined_code = ""
	_connect_t = ONLINE_CONNECT_TIMEOUT_S
	player_name = _clean(username)
	online_changed.emit()
	return ""

## Reconnects to the last room. If the room is visible again under a new address (the
## hotspot restarted, or the host changed network), it follows the room by its Room ID.
func retry_join() -> String:
	if _online_mode:
		return "Go back to the Internet hub and tap JOIN MATCH to get a new game ticket."
	if joined_code != "":
		var found := _ips_for_code(joined_code)
		if found.size() == 1:
			return join_room(str(found[0]), player_name, joined_code)
	return join_room(host_ip, player_name, joined_code)

func stop() -> void:
	ping_ms = -1
	if net_peer != null:
		net_peer.close()
	net_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = "none"
	my_peer = 1
	in_match = false
	session = {}
	players.clear()
	held.clear()
	inputs.clear()
	lobby_seats.clear()
	latest_snap = []
	room_code = ""
	_pending_code = ""
	_connect_t = 0.0
	dedicated = false
	_dedi_start_t = -1.0
	_dedi_end_t = -1.0
	if _bcast != null:
		_bcast.close()
		_bcast = null
	online_changed.emit()

func _connected() -> bool:
	return net_peer != null and net_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _on_connected() -> void:
	_connect_t = 0.0
	my_peer = multiplayer.get_unique_id()
	rpc_hello.rpc_id(1, player_name, Profile.token, _looks(), _online_ticket if _online_mode else joined_code)

func _on_connection_failed() -> void:
	stop()
	join_failed.emit(_join_fail_text(host_ip))

func _on_server_disconnected() -> void:
	if role != "client":
		return
	var online := _online_mode  # read before stop(), so the right message is used
	stop()
	if online:
		# Internet room: the hub has no RECONNECT button, so point to JOIN MATCH instead.
		connection_lost.emit("Lost the connection to the game server.")
	else:
		connection_lost.emit("Lost the connection to the host. If the hotspot or Wi-Fi is still on, tap RECONNECT.")

func _on_peer_connected(_id: int) -> void:
	pass

func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not players.has(id):
		return
	var p: Dictionary = players[id]
	players.erase(id)
	inputs.erase(id)
	var nm := str(p.name)
	if in_match:
		if ticket_secret != "":
			# Online: keep the seat for this login, so the same player can JOIN MATCH again and continue.
			held[str(p.token)] = {"peer": id, "name": nm, "team": str(p.team)}
		seat_removed.emit(id, str(p.token))
		_notice("%s left the match. %s" % [nm, "Their seat is kept if they rejoin." if ticket_secret != "" else "Their seat stays empty."])
	else:
		_broadcast_lobby()
		_notice("%s left the room." % nm)
	if ticket_secret != "" and players.is_empty() and not in_match:
		room_code = ""  # the online server is empty again: the next ticket picks the room

func _reject(s: int, reason: String) -> void:
	rpc_welcome.rpc_id(s, false, reason)
	get_tree().create_timer(0.6).timeout.connect(func(): _drop(s))

func _drop(s: int) -> void:
	if net_peer != null and multiplayer.get_peers().has(s):  # the client may have left already
		net_peer.disconnect_peer(s)

func _auto_team() -> String:
	var counts := _team_counts()
	var ts := int(lobby_settings.team_size)
	if counts.CT <= counts.T and counts.CT < ts:
		return "CT"
	if counts.T < ts:
		return "T"
	if counts.CT < ts:
		return "CT"
	return ""

func _team_counts() -> Dictionary:
	var c := {"CT": 0, "T": 0}
	for id in players:
		var t := str(players[id].team)
		if c.has(t):
			c[t] += 1
	return c

# ------------------------------------------------------------ lobby
@rpc("any_peer", "reliable")
func rpc_hello(nm: String, tok: String, looks: Dictionary, code: String) -> void:
	if not is_host():
		return
	var s := multiplayer.get_remote_sender_id()
	var clean := _clean(nm)
	if ticket_secret != "":
		_online_hello(s, tok, looks, code)
		return
	if dedicated and code != room_code:
		_reject(s, "Wrong Room ID. Check the 4-digit ID for this server.")
		return
	if in_match:
		if not held.has(tok):
			_reject(s, "A match is already running. Wait for it to finish, then join again.")
			return
		var rec: Dictionary = held[tok]
		held.erase(tok)
		players[s] = {"name": clean, "token": tok, "team": str(rec.team), "look": looks, "ready": false}
		for r in session.roster:
			if str(r.token) == tok:
				r["peer"] = s
		rpc_welcome.rpc_id(s, true, "")
		rpc_start.rpc_id(s, session)
		seat_resumed.emit(s, tok)
		_notice("%s reconnected and took back their seat." % clean)
		return
	if players.size() >= MAX_PLAYERS:
		_reject(s, "This room is full (10 players).")
		return
	var team := _auto_team()
	if team == "":
		_reject(s, "Both teams are full for this team size.")
		return
	players[s] = {"name": clean, "token": tok, "team": team, "look": looks, "ready": false}
	rpc_welcome.rpc_id(s, true, "")
	_broadcast_lobby()
	_notice("%s joined the room." % clean)

## Online game server: the code argument carries the signed ticket from the online API instead of
## a Room ID. The ticket names the room, the player and the team. Players are ready once they join.
func _online_hello(s: int, tok: String, looks: Dictionary, ticket: String) -> void:
	var data := _read_ticket(ticket)
	if data.is_empty():
		_reject(s, "Your game ticket is invalid or has expired. Go back to the room and try again.")
		return
	var rid := str(data.get("r", ""))
	var uname := _clean(str(data.get("u", "")))
	if not _valid_code(rid):
		_reject(s, "Your game ticket is invalid. Go back to the room and try again.")
		return
	if room_code == "":
		room_code = rid
		_apply_ticket_settings(data.get("s", {}))
	elif rid != room_code:
		_reject(s, "This game server is busy with another room. Try again when its match ends.")
		return
	if in_match:
		if not held.has(tok):
			_reject(s, "A match is already running. Wait for it to finish, then join again.")
			return
		var rec: Dictionary = held[tok]
		held.erase(tok)
		players[s] = {"name": uname, "token": tok, "team": str(rec.team), "look": looks, "ready": false}
		for r in session.roster:
			if str(r.token) == tok:
				r["peer"] = s
		rpc_welcome.rpc_id(s, true, "")
		rpc_start.rpc_id(s, session)
		seat_resumed.emit(s, tok)
		_notice("%s reconnected and took back their seat." % uname)
		return
	for id in players:
		if str(players[id].name) == uname:
			_reject(s, "%s is already connected from another device." % uname)
			return
	if players.size() >= MAX_PLAYERS:
		_reject(s, "This room is full (10 players).")
		return
	var team := _ticket_team(str(data.get("t", "")))
	if team == "":
		team = _auto_team()
	if team == "":
		_reject(s, "Both teams are full for this team size.")
		return
	players[s] = {"name": uname, "token": tok, "team": team, "look": looks, "ready": true}
	rpc_welcome.rpc_id(s, true, "")
	_broadcast_lobby()
	_notice("%s joined the room." % uname)

## The room's settings (mode, bots, team size and more) come from the host's choices in the API.
## They are signed inside the ticket, and the first valid ticket of a room sets them for the match.
func _apply_ticket_settings(s) -> void:
	if typeof(s) != TYPE_DICTIONARY:
		return
	var mode := str(s.get("mode", "bomb"))
	if mode != "bomb" and mode != "tdm":
		mode = "bomb"
	lobby_settings["mode"] = mode
	lobby_settings["bots"] = bool(s.get("bots", true))
	lobby_settings["team_size"] = clampi(int(s.get("team_size", 2)), 1, 5)
	lobby_settings["rounds"] = clampi(int(s.get("rounds", 8)), 1, 15)
	lobby_settings["kill_limit"] = clampi(int(s.get("kill_limit", 30)), 5, 100)
	lobby_settings["difficulty"] = clampi(int(s.get("difficulty", 2)), 0, 3)
	lobby_settings["map"] = clampi(int(s.get("map", 0)), 0, MapData.count() - 1)
	print("DEDICATED_ROOM_SETTINGS mode=%s bots=%s team_size=%d kill_limit=%d" % [mode, str(lobby_settings.bots), int(lobby_settings.team_size), int(lobby_settings.kill_limit)])

## The online API uses BLUE and RED; the match uses CT and T. Empty means "pick one automatically".
func _ticket_team(t: String) -> String:
	var want := "CT" if t == "BLUE" else ("T" if t == "RED" else "")
	if want == "" or _team_counts()[want] >= int(lobby_settings.team_size):
		return ""
	return want

## Checks a ticket from the online API: "<base64 payload>.<hex HMAC-SHA256 of the payload>".
## Returns the payload ({r: room, u: player, t: team, e: expiry}) or an empty dictionary.
func _read_ticket(ticket: String) -> Dictionary:
	var parts := ticket.split(".")
	if parts.size() != 2 or ticket_secret == "":
		return {}
	var payload_b64: String = parts[0]
	var expected := Crypto.new().hmac_digest(HashingContext.HASH_SHA256, ticket_secret.to_utf8_buffer(), payload_b64.to_utf8_buffer()).hex_encode()
	if expected != parts[1]:
		return {}
	var parsed = JSON.parse_string(Marshalls.base64_to_utf8(payload_b64))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	if int(parsed.get("e", 0)) < int(Time.get_unix_time_from_system()):
		return {}
	return parsed

@rpc("authority", "reliable")
func rpc_welcome(ok: bool, reason: String) -> void:
	if not ok:
		stop()
		join_failed.emit(reason)

func _broadcast_lobby() -> void:
	var seats: Array = []
	for id in players:
		var p: Dictionary = players[id]
		seats.append({"peer": id, "name": str(p.name), "team": str(p.team), "host": id == 1, "ready": bool(p.get("ready", false))})
	lobby_seats = seats
	lobby_updated.emit()
	for id in players:
		if id != 1:
			rpc_lobby.rpc_id(id, seats, lobby_settings)

@rpc("authority", "reliable")
func rpc_lobby(seats: Array, settings: Dictionary) -> void:
	lobby_seats = seats
	lobby_settings = settings
	lobby_updated.emit()

func set_local_team(team: String) -> String:
	if is_host():
		return _host_set_team(1, team)
	if is_client():
		rpc_set_team.rpc_id(1, team)
	return ""

func _host_set_team(peer_id: int, team: String) -> String:
	if not players.has(peer_id) or str(players[peer_id].team) == team:
		return ""
	var count := 0
	for id in players:
		if id != peer_id and str(players[id].team) == team:
			count += 1
	if count >= int(lobby_settings.team_size):
		return "That team is full for this team size."
	players[peer_id]["team"] = team
	_broadcast_lobby()
	return ""

@rpc("any_peer", "reliable")
func rpc_set_team(team: String) -> void:
	if is_host():
		_host_set_team(multiplayer.get_remote_sender_id(), team)

## READY is a signal only: it shows the others that a player is set. It does not block
## START MATCH, so the host can still start with anyone who is not ready.
func set_local_ready(on: bool) -> void:
	if is_host():
		_host_set_ready(1, on)
	elif is_client():
		rpc_set_ready.rpc_id(1, on)

func _host_set_ready(peer_id: int, on: bool) -> void:
	if not players.has(peer_id) or bool(players[peer_id].get("ready", false)) == on:
		return
	players[peer_id]["ready"] = on
	_broadcast_lobby()

@rpc("any_peer", "reliable")
func rpc_set_ready(on: bool) -> void:
	if is_host():
		_host_set_ready(multiplayer.get_remote_sender_id(), on)

func set_setting(key: String, value) -> String:
	if not is_host():
		return "Only the host can change match settings."
	if key == "team_size":
		var counts := _team_counts()
		if counts.CT > int(value) or counts.T > int(value):
			return "Move players off a team first (%d on CT, %d on T)." % [counts.CT, counts.T]
	lobby_settings[key] = value
	_broadcast_lobby()
	return ""

func _notice(text: String) -> void:
	peer_notice.emit(text)
	for id in players:
		if id != 1:
			rpc_notice.rpc_id(id, text)

@rpc("authority", "reliable")
func rpc_notice(text: String) -> void:
	peer_notice.emit(text)

## Server -> clients: seconds left before the auto-start (0 = countdown cancelled or started).
@rpc("authority", "reliable")
func rpc_countdown(secs: int) -> void:
	countdown_changed.emit(secs)

# ------------------------------------------------------------ match start / end
func start_match() -> String:
	if not is_host():
		return "Only the host can start the match."
	for id in players:
		if str(players[id].team) == "":
			return "Every player must pick a team first."
	var ts := int(lobby_settings.team_size)
	var counts := _team_counts()
	if counts.CT > ts or counts.T > ts:
		return "Too many players on one team for %d v %d." % [ts, ts]
	var bots := bool(lobby_settings.bots)
	if not bots and (counts.CT == 0 or counts.T == 0):
		return "With bots off, each team needs at least one player."
	var seats: Array = []
	for id in players:
		var p: Dictionary = players[id]
		seats.append({"peer": id, "name": p.name, "team": p.team, "token": p.token, "look": p.look})
	var cfg := {"mode": lobby_settings.mode, "map": lobby_settings.map, "team_size": ts,
		"rounds": lobby_settings.rounds, "kill_limit": lobby_settings.kill_limit,
		"difficulty": lobby_settings.difficulty, "seed": randi(), "roster": [], "bots": bots}
	cfg["roster"] = Catalog.make_roster(ts, seats, int(cfg.seed), bots)
	in_match = true
	for id in players:
		if id != 1:
			rpc_start.rpc_id(id, cfg)
	_enter_match(cfg)
	return ""

@rpc("authority", "reliable")
func rpc_start(cfg: Dictionary) -> void:
	my_peer = multiplayer.get_unique_id()
	in_match = true
	_enter_match(cfg)

func _enter_match(cfg: Dictionary) -> void:
	Global.practice = false
	Global.rank_match = false
	session = cfg
	Global.mode = str(cfg.mode)
	Global.map_index = int(cfg.map)
	Global.team_size = int(cfg.team_size)
	Global.rounds_to_win = int(cfg.rounds)
	Global.kill_limit = int(cfg.kill_limit)
	Global.difficulty = int(cfg.difficulty)
	Global.autoplay = false
	latest_snap = []
	snap_serial = 0
	get_tree().change_scene_to_file("res://scenes/game.tscn")

## Offline match: the same roster format, with one local human on peer 1.
func offline_config() -> Dictionary:
	var look := {"CT": Profile.look_for("CT"), "T": Profile.look_for("T")}
	var seats := [{"peer": 1, "name": Global.player_name, "team": Global.player_team, "token": Profile.token, "look": look}]
	# Practice always uses the plain balanced teams; the bot setup applies to ordinary offline matches.
	var mode_name: String = Global.mode
	var sizes: Dictionary
	if Global.practice:
		# practice: plain balanced teams of the practice size, always team deathmatch
		mode_name = "tdm"
		sizes = {"CT": Global.team_size, "T": Global.team_size}
	elif Global.rank_match:
		# ranked: exactly 5 Counter-Terrorists and 5 Terrorists, always 10 soldiers
		mode_name = "bomb"
		sizes = {"CT": 5, "T": 5}
	else:
		sizes = Catalog.offline_sizes(mode_name, Global.bot_count, Global.player_team, Global.auto_balance)
	var ts := maxi(int(sizes.CT), int(sizes.T))
	var roster_seed: int = Global.rank_seed if (Global.rank_match and Global.rank_seed != 0) else randi()
	var roster: Array = Catalog.make_roster_sized(sizes, seats, roster_seed)
	var map_i: int = Global.map_index
	var kill_limit: int = Global.kill_limit
	if mode_name == "ffa" or mode_name == "arms":
		kill_limit = Global.ffa_score_limit
	if Global.practice:
		roster.append_array(_practice_targets(look))
		map_i = MapData.training_index()
		kill_limit = 9999
	return {"mode": mode_name, "map": map_i, "team_size": ts, "rounds": Global.rounds_to_win,
		"kill_limit": kill_limit, "difficulty": Global.difficulty, "seed": randi(), "roster": roster,
		"ffa_minutes": Global.ffa_minutes, "ffa_score_limit": Global.ffa_score_limit,
		"personality": Global.bot_personality}

## Practice targets: bot-shaped soldiers on the enemy side that never think or shoot.
## Stationary ones stand still, moving ones patrol (the game drives them).
func _practice_targets(look: Dictionary) -> Array:
	var out: Array = []
	if Global.practice_targets != 1:
		for i in range(4):
			out.append({"peer": 0, "name": "Target %d" % (i + 1), "team": "T", "token": "tgt_s%d" % i,
				"look": look["T"], "target": true, "moving": false})
	if Global.practice_targets != 0:
		for i in range(3):
			out.append({"peer": 0, "name": "Mover %d" % (i + 1), "team": "T", "token": "tgt_m%d" % i,
				"look": look["T"], "target": true, "moving": true})
	return out

func return_to_lobby() -> void:
	if not is_host():
		return
	in_match = false
	held.clear()
	if ticket_secret != "" and players.is_empty():
		room_code = ""  # nobody is left on this game server: the next ticket may pick another room
	for id in players:
		players[id]["ready"] = false
	_broadcast_lobby()
	for id in players:
		if id != 1:
			rpc_to_lobby.rpc_id(id)
	_enter_lobby()

@rpc("authority", "reliable")
func rpc_to_lobby() -> void:
	in_match = false
	_enter_lobby()

func _enter_lobby() -> void:
	session = {}
	latest_snap = []
	returned_to_lobby.emit()
	if dedicated:
		# The server keeps its room open and starts the next match itself (see _dedicated_tick).
		_dedi_end_t = -1.0
		get_tree().change_scene_to_file("res://scenes/dedicated_idle.tscn")
		return
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")

# ------------------------------------------------------------ in-match channels
func send_input(v: Array) -> void:
	if is_client() and _connected():
		rpc_input.rpc_id(1, v)

@rpc("any_peer", "unreliable_ordered")
func rpc_input(v: Array) -> void:
	if is_host():
		inputs[multiplayer.get_remote_sender_id()] = {"v": v, "t": Time.get_ticks_msec()}

func send_cmd(c: Dictionary) -> void:
	if is_client() and _connected():
		rpc_cmd.rpc_id(1, c)

@rpc("any_peer", "reliable")
func rpc_cmd(c: Dictionary) -> void:
	if is_host():
		cmd_received.emit(multiplayer.get_remote_sender_id(), c)

func send_snapshot(data: Array) -> void:
	if is_host() and _has_remote():
		rpc_snap.rpc(data)

@rpc("authority", "unreliable_ordered")
func rpc_snap(data: Array) -> void:
	latest_snap = data
	snap_serial += 1

func send_event(ev: Dictionary) -> void:
	if is_host() and _has_remote():
		rpc_event.rpc(ev)

@rpc("authority", "reliable")
func rpc_event(ev: Dictionary) -> void:
	event_received.emit(ev)

func send_shot(d: Array) -> void:
	if is_host() and _has_remote():
		rpc_shot.rpc(d)

@rpc("authority", "unreliable")
func rpc_shot(d: Array) -> void:
	shot_received.emit(d)

## Host helper used by the match to hold the input of a remote player.
func input_for(peer_id: int) -> Dictionary:
	var rec: Dictionary = inputs.get(peer_id, {})
	if rec.is_empty() or Time.get_ticks_msec() - int(rec.t) > HOLD_INPUT_MS:
		return {}
	return rec
