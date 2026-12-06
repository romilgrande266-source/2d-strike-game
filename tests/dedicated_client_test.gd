extends SceneTree
## A test player for the dedicated server. It joins the room, readies up, waits for the match to
## start and counts the snapshots it receives. tests/run_dedicated_test.sh runs it against a server.
##
##   godot --headless --path . -s res://tests/dedicated_client_test.gd -- --room=4821 --name=Alpha --token=test-alpha --seconds=20
##
## --seconds is how long to watch after the match starts (0 = until the process is killed).
## --ip defaults to 127.0.0.1. --token is the player's identity, so a reconnect can take the same seat.

var net
var profile
var _args := {}
var _name := "Tester"
var _room := "4821"
var _limit := 20.0
var _t := 0.0
var _connected_t := -1.0
var _ready_sent := false
var _started := false
var _started_t := 0.0
var _snap0 := 0
var _tick_t := 0.0
var _done := false
var _pinged := false
var _started_join := false
var _matches := 0          # matches this player has seen start
var _want_matches := 1     # --matches=N: finish after N matches (each one must send snapshots)
var _ready_at := -1.0      # time at which READY is sent (-1 = not scheduled)
var _match_snaps := 0


## Joining happens on the first frame: in -s script mode the multiplayer API is not ready in _initialize().
func _initialize() -> void:
	net = root.get_node("Net")
	profile = root.get_node("Profile")
	for a in OS.get_cmdline_user_args():
		var s := str(a)
		if s.begins_with("--") and s.contains("="):
			var kv := s.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1]
	_name = str(_args.get("name", "Tester"))
	_room = str(_args.get("room", "4821"))
	_limit = float(_args.get("seconds", "20"))
	_want_matches = int(_args.get("matches", "1"))
	profile.token = str(_args.get("token", _name.to_lower()))
	net.join_failed.connect(func(reason: String) -> void: _finish(false, "join failed: " + str(reason)))
	net.connection_lost.connect(func(reason: String) -> void: _finish(false, "connection lost: " + str(reason)))


func _process(delta: float) -> bool:
	if _done:
		return false
	if not _started_join:
		_started_join = true
		print("CLIENT_JOINING name=%s token=%s room=%s" % [_name, profile.token, _room])
		var err: String = ""
		if _args.has("ticket"):
			err = net.join_online(str(_args.get("ip", "127.0.0.1")), _name, str(_args["ticket"]), int(_args.get("port", "443")))
		else:
			err = net.join_room(str(_args.get("ip", "127.0.0.1")), _name, _room)
		if err != "":
			_finish(false, "join: " + err)
		return false
	_t += delta
	if not _pinged and net.ping_ms >= 0:
		_pinged = true
		print("CLIENT_PING name=%s ms=%d" % [_name, net.ping_ms])
	if _connected_t < 0.0 and net._connected():
		_connected_t = _t
		_ready_at = _t + 1.0
		print("CLIENT_CONNECTED name=%s" % _name)
	if _ready_at >= 0.0 and not _ready_sent and _t >= _ready_at:
		_ready_sent = true
		net.set_local_ready(true)
		print("CLIENT_READY name=%s" % _name)
	if not _started and not net.session.is_empty():
		_started = true
		_started_t = _t
		_snap0 = net.snap_serial
		_matches += 1
		print("MATCH_STARTED name=%s number=%d" % [_name, _matches])
	if _started and net.session.is_empty():
		# The server sent everyone back to the lobby: READY again for the next match.
		_started = false
		_ready_sent = false
		_ready_at = _t + 1.0
		_match_snaps += net.snap_serial - _snap0
		print("BACK_IN_LOBBY name=%s matches=%d snapshots=%d" % [_name, _matches, _match_snaps])
		if _matches >= _want_matches:
			_finish(_match_snaps > 0, "saw %d matches" % _matches)
			return false
	if _started:
		_tick_t -= delta
		if _tick_t <= 0.0:
			_tick_t = 5.0
			print("CLIENT_TICK name=%s snapshots=%d" % [_name, net.snap_serial - _snap0])
		if _limit > 0.0 and _t - _started_t >= _limit:
			_finish(net.snap_serial - _snap0 > 0, "watched")
	elif _matches == 0 and _t > 150.0:
		_finish(false, "no match started")
	elif _matches == 0 and _connected_t < 0.0 and _t > 30.0:
		_finish(false, "could not connect")
	return false


func _finish(ok: bool, reason: String) -> void:
	if _done:
		return
	_done = true
	var snaps: int = _match_snaps + (net.snap_serial - _snap0 if _started else 0)
	print("CLIENT_RESULT name=%s ok=%s snapshots=%d reason=%s" % [_name, str(ok), snaps, reason])
	net.stop()
	quit(0 if ok else 1)
