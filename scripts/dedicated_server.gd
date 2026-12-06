extends SceneTree
## Headless dedicated server for 2D Strike. No window and no local player: it hosts one room on a
## UDP port, runs the matches and sends snapshots to every connected player.
##
##   godot --headless --path . -s res://scripts/dedicated_server.gd -- --room=4821 --port=24580
##
## Options after "--". Each one can also be set with the environment variable in brackets.
##   --room=NNNN       4-digit Room ID players must type [STRIKE_ROOM]. Random if left out; it is printed.
##   --port=24580      UDP port [STRIKE_PORT]
##   --mode=bomb       bomb or tdm [STRIKE_MODE]. Deathmatch and Arms Race are offline-only modes.
##   --map=0           0 to 12 (the playable maps in the match list) [STRIKE_MAP]
##   --team-size=5     players per side, 1 to 5 [STRIKE_TEAM_SIZE]
##   --rounds=8        rounds to win in bomb mode [STRIKE_ROUNDS]
##   --kill-limit=30   kills to win in team deathmatch [STRIKE_KILL_LIMIT]
##   --difficulty=2    bot difficulty, 0 to 3 [STRIKE_DIFFICULTY]
##   --bots=1          fill empty seats with bots, or 0 to leave them empty [STRIKE_BOTS]
##   --transport=enet  enet (UDP) or ws (WebSocket, used on Render) [STRIKE_TRANSPORT]
##
## Online play without a VPS: set STRIKE_TICKET_SECRET to the online API's GAME_TICKET_SECRET.
## Rooms then come from players' tickets, so --room is not needed. Render sets PORT; the server
## uses it when STRIKE_PORT is not set and the transport is ws.
##
## Log lines start with DEDICATED_ so they are easy to find.

const MapData = preload("res://scripts/map_data.gd")
const DEFAULTS := {"room": "", "port": "24580", "mode": "bomb", "map": "0", "team-size": "5", "rounds": "8", "kill-limit": "30", "difficulty": "2", "bots": "1", "transport": "enet"}
const ENV_NAMES := {"room": "STRIKE_ROOM", "port": "STRIKE_PORT", "mode": "STRIKE_MODE", "map": "STRIKE_MAP", "team-size": "STRIKE_TEAM_SIZE", "rounds": "STRIKE_ROUNDS", "kill-limit": "STRIKE_KILL_LIMIT", "difficulty": "STRIKE_DIFFICULTY", "bots": "STRIKE_BOTS", "transport": "STRIKE_TRANSPORT"}

var net
var _status_t := 0.0
var _started := false


## In -s script mode the autoloads are not attached to the scene tree yet during _initialize(),
## so the server starts on the first frame, when networking is available.
func _process(delta: float) -> bool:
	if not _started:
		_started = true
		_start()
		return false
	_status_t -= delta
	if _status_t <= 0.0:
		_status_t = 30.0
		print("DEDICATED_STATUS humans=%d in_match=%s fps=%d" % [net.players.size(), str(net.in_match), int(Engine.get_frames_per_second())])
	return false


func _start() -> void:
	Engine.max_fps = 60
	net = root.get_node("Net")
	var args := _parse_args()
	var mode := _opt(args, "mode")
	if mode != "bomb" and mode != "tdm":
		_fail("Dedicated servers run bomb or tdm, not '%s'." % mode)
		return
	var settings := {
		"mode": mode,
		"map": clampi(int(_opt(args, "map")), 0, MapData.count() - 1),
		"team_size": clampi(int(_opt(args, "team-size")), 1, 5),
		"rounds": clampi(int(_opt(args, "rounds")), 1, 15),
		"kill_limit": clampi(int(_opt(args, "kill-limit")), 5, 100),
		"difficulty": clampi(int(_opt(args, "difficulty")), 0, 3),
		"bots": _opt(args, "bots") != "0",
	}
	var transport := _opt(args, "transport")
	if transport != "enet" and transport != "ws":
		_fail("Transport must be enet or ws, not '%s'." % transport)
		return
	net.ticket_secret = OS.get_environment("STRIKE_TICKET_SECRET")
	var room := _opt(args, "room")
	if room == "" and net.ticket_secret == "":
		room = net._fresh_code()
	var port := int(_opt(args, "port"))
	if transport == "ws" and not args.has("port") and OS.get_environment("STRIKE_PORT") == "" and OS.get_environment("PORT") != "":
		port = int(OS.get_environment("PORT"))  # Render sets PORT for web services
	var err: String = net.start_dedicated(port, room, settings, transport)
	if err != "":
		_fail(err)
		return
	net.peer_notice.connect(func(text: String) -> void: print("DEDICATED_EVENT ", text))
	var room_text := "online (room from tickets)" if net.ticket_secret != "" else "room=%s" % room
	print("DEDICATED_SERVER_READY port=%d transport=%s %s mode=%s map=%d team_size=%d rounds=%d kill_limit=%d difficulty=%d bots=%s" % [port, transport, room_text, mode, settings.map, settings.team_size, settings.rounds, settings.kill_limit, settings.difficulty, str(settings.bots)])


## Command line first, then the environment variable, then the default.
func _opt(args: Dictionary, key: String) -> String:
	if args.has(key):
		return str(args[key])
	var from_env := OS.get_environment(str(ENV_NAMES[key]))
	return from_env if from_env != "" else str(DEFAULTS[key])


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var s := str(a)
		if s.begins_with("--") and s.contains("="):
			var kv := s.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
	return out


func _fail(msg: String) -> void:
	print("DEDICATED_SERVER_FAILED ", msg)
	push_error(msg)
	quit(1)
