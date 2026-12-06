extends Node
## Global settings, offline match configuration and helpers (autoload "Global").

const SETTINGS_PATH := "user://settings.cfg"
const UiTheme = preload("res://scripts/ui_theme.gd")

const DIFFICULTY_NAMES := ["Easy", "Normal", "Hard", "Expert"]
## reaction: seconds before a newly spotted enemy is engaged
## aim_err : aiming error in degrees (standard deviation-ish)
## turn    : aim turn speed in rad/s
## sight   : max vision distance (px), fov: half field-of-view in degrees
## strafe  : probability of strafing in combat, cover: probability of using cover
## share   : probability of calling out enemy positions to teammates
## hear    : hearing radius multiplier
## burst   : [fire_min, fire_max, pause_min, pause_max] seconds
## tactics : 0..3 gates smarter behaviours (counter-strafe, pre-aim, rotates, ...)
const DIFFICULTIES := [
	{"reaction": 0.85, "aim_err": 8.5, "turn": 3.2, "sight": 620.0, "fov": 55.0, "strafe": 0.0, "cover": 0.15, "share": 0.0, "hear": 0.6, "burst": [0.7, 1.4, 0.35, 0.8], "speed": 0.82, "tactics": 0},
	{"reaction": 0.52, "aim_err": 5.0, "turn": 5.5, "sight": 800.0, "fov": 60.0, "strafe": 0.35, "cover": 0.5, "share": 0.4, "hear": 0.85, "burst": [0.5, 1.0, 0.2, 0.5], "speed": 0.92, "tactics": 1},
	{"reaction": 0.28, "aim_err": 2.8, "turn": 9.0, "sight": 1000.0, "fov": 65.0, "strafe": 0.8, "cover": 0.8, "share": 0.85, "hear": 1.0, "burst": [0.35, 0.7, 0.12, 0.3], "speed": 1.0, "tactics": 2},
	{"reaction": 0.14, "aim_err": 1.1, "turn": 14.0, "sight": 1200.0, "fov": 70.0, "strafe": 1.0, "cover": 1.0, "share": 1.0, "hear": 1.15, "burst": [0.25, 0.5, 0.06, 0.18], "speed": 1.0, "tactics": 3},
]

# --- persistent settings -------------------------------------------------
var master_volume := 0.9
var sfx_volume := 1.0
var music_volume := 0.45
var aim_assist := true
var fog_of_war := true
var screen_shake := true
var vibration := true
var show_fps := false
var touch_mode := 0          # 0 = auto, 1 = always on, 2 = off
var control_scale := 1.0
var control_opacity := 0.6
var joy_lock_move := false
var joy_lock_fire := false
var zoom_level := 1.0
var mouse_sens := 1.5        # how quickly the soldier turns to follow the cursor
var show_cursor := true      # PC only: show the operating-system cursor
var kill_notices := true
var kill_size_mine := 1.0      # size multiplier for your own kill popups
var kill_size_other := 1.0     # size multiplier for other players' and bots' kill popups
var kill_pos := 0.2            # height of the kill popups (fraction of the screen)
var kill_voice := true
var gfx_quality := -1      # -1 = auto, 0 = low, 1 = medium, 2 = high
var crosshair_style := "line"  # crosshair look: "line" (default) or "circle"
var view_3d := false       # real 3D battlefield (view3d.gd) instead of the 2D top-down view
var long_aim := true       # aim stick: hold a moment before it fires
var control_mode := 0          # 0 = JOYSTICK FIRE (right stick aims and fires), 1 = JOYSTICK AIM (right stick aims, FIRE button shoots)
var joy_move_sens := 1.0       # left stick sensitivity
var joy_aim_sens := 1.0        # right stick: how fast the soldier turns to follow it
var joy_fire_threshold := 0.5  # JOYSTICK FIRE: how far the right stick must be pushed to fire
var player_name := "Player"
var last_ip := ""

# --- offline match configuration (chosen in the menu) ----------------------
var mode := "bomb"            # "bomb" or "tdm"
var player_team := "CT"       # "CT" or "T"
var map_index := 0
var difficulty := 1
var practice := false          # practice match: no end, targets, unlimited ammo option, practice stats
var practice_targets := 2      # 0 stationary, 1 moving, 2 both
var practice_unlimited := true
var rank_match := false        # offline ranked match: result goes to the offline rank
var team_size := 5
var rounds_to_win := 8
var kill_limit := 30
var autoplay := false         # automated tests: the player is a bot too

## AI BOT SETUP. The bot count is used by Deathmatch and Arms Race; team modes use team_size.
## Bots plus you can never exceed 10 players, so bots are capped at 9.
const MAX_BOTS := 9
const PERSONALITY_IDS := ["aggressive", "defensive", "tactical", "balanced", "support"]
const PERSONALITY_NAMES := ["Aggressive", "Defensive", "Tactical", "Balanced", "Support"]
var bot_count := 9
var bot_personality := "balanced"
var auto_balance := true       # team modes: split bots evenly between the two sides
var ffa_minutes := 5           # Deathmatch: match length in minutes
var ffa_score_limit := 30      # Deathmatch: kills that end the match early
var rank_seed := 0             # ranked lobby roster seed, so the lobby and the match show the same soldiers

var last_input := "mouse"     # "mouse" or "touch": whichever was used last
var ui_theme: Theme

func _ready() -> void:
	_setup_inputs()
	load_settings()
	apply_graphics()
	ui_theme = UiTheme.build()
	apply_audio()

func _input(event: InputEvent) -> void:
	if OS.has_feature("mobile"):
		last_input = "touch"
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		last_input = "touch"
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		last_input = "mouse"

func diff() -> Dictionary:
	return DIFFICULTIES[difficulty]

## Effective graphics level: 0 = Low, 1 = Medium, 2 = High.
## Auto picks Low on phones with 4 or fewer cores, Medium on other phones, High elsewhere.
func gfx() -> int:
	if gfx_quality >= 0:
		return clampi(gfx_quality, 0, 2)
	if OS.has_feature("mobile"):
		return 0 if OS.get_processor_count() <= 4 else 1
	return 2

## Frame-rate cap for the current graphics level (0 = uncapped).
func apply_graphics() -> void:
	Engine.max_fps = [40, 60, 0][gfx()]

func is_touch() -> bool:
	if touch_mode == 1:
		return true
	if touch_mode == 2:
		return false
	if OS.has_feature("mobile"):
		return true
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		return true
	return false

## Shows or hides the PC mouse cursor. Menus and panels always show it.
func apply_mouse(blocking: bool) -> void:
	if is_touch():
		return
	var want := Input.MOUSE_MODE_VISIBLE if (blocking or show_cursor) else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func vibrate(ms: int) -> void:
	if vibration and is_touch():
		Input.vibrate_handheld(ms)

func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))

func _add_key(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)

func _setup_inputs() -> void:
	_add_key("move_left", KEY_A)
	_add_key("move_left", KEY_LEFT)
	_add_key("move_right", KEY_D)
	_add_key("move_right", KEY_RIGHT)
	_add_key("move_up", KEY_W)
	_add_key("move_up", KEY_UP)
	_add_key("move_down", KEY_S)
	_add_key("move_down", KEY_DOWN)
	_add_key("reload", KEY_R)
	_add_key("use", KEY_E)
	_add_key("use", KEY_F)
	_add_key("buy", KEY_B)
	_add_key("scoreboard", KEY_TAB)
	_add_key("pause", KEY_ESCAPE)
	_add_key("pause", KEY_P)
	_add_key("radio", KEY_Z)
	_add_key("walk", KEY_SHIFT)
	_add_key("crouch", KEY_C)
	_add_key("sprint", KEY_CTRL)
	_add_key("emote", KEY_V)
	_add_key("grenade", KEY_G)
	_add_key("jump", KEY_SPACE)
	_add_key("slot1", KEY_1)
	_add_key("slot2", KEY_2)
	_add_key("slot3", KEY_3)
	_add_key("last_weapon", KEY_Q)

func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("game", "aim_assist", aim_assist)
	cf.set_value("game", "fog_of_war", fog_of_war)
	cf.set_value("game", "screen_shake", screen_shake)
	cf.set_value("game", "vibration", vibration)
	cf.set_value("game", "show_fps", show_fps)
	cf.set_value("game", "touch_mode", touch_mode)
	cf.set_value("game", "control_scale", control_scale)
	cf.set_value("game", "control_opacity", control_opacity)
	cf.set_value("game", "joy_lock_move", joy_lock_move)
	cf.set_value("game", "joy_lock_fire", joy_lock_fire)
	cf.set_value("game", "zoom", zoom_level)
	cf.set_value("game", "mouse_sens", mouse_sens)
	cf.set_value("game", "show_cursor", show_cursor)
	cf.set_value("game", "kill_notices", kill_notices)
	cf.set_value("game", "kill_size_mine", kill_size_mine)
	cf.set_value("game", "kill_size_other", kill_size_other)
	cf.set_value("game", "kill_pos", kill_pos)
	cf.set_value("game", "kill_voice", kill_voice)
	cf.set_value("game", "gfx", gfx_quality)
	cf.set_value("game", "view_3d", view_3d)
	cf.set_value("game", "long_aim", long_aim)
	cf.set_value("game", "control_mode", control_mode)
	cf.set_value("game", "joy_move_sens", joy_move_sens)
	cf.set_value("game", "joy_aim_sens", joy_aim_sens)
	cf.set_value("game", "joy_fire_threshold", joy_fire_threshold)
	cf.set_value("game", "crosshair", crosshair_style)
	cf.set_value("player", "name", player_name)
	cf.set_value("player", "last_ip", last_ip)
	cf.set_value("match", "mode", mode)
	cf.set_value("match", "team", player_team)
	cf.set_value("match", "map", map_index)
	cf.set_value("match", "difficulty", difficulty)
	cf.set_value("match", "team_size", team_size)
	cf.set_value("match", "rounds", rounds_to_win)
	cf.set_value("match", "kill_limit", kill_limit)
	cf.set_value("bots", "count", bot_count)
	cf.set_value("bots", "personality", bot_personality)
	cf.set_value("bots", "auto_balance", auto_balance)
	cf.set_value("match", "ffa_minutes", ffa_minutes)
	cf.set_value("match", "ffa_score_limit", ffa_score_limit)
	cf.save(SETTINGS_PATH)

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK:
		return
	master_volume = float(cf.get_value("audio", "master", master_volume))
	sfx_volume = float(cf.get_value("audio", "sfx", sfx_volume))
	music_volume = float(cf.get_value("audio", "music", music_volume))
	aim_assist = bool(cf.get_value("game", "aim_assist", aim_assist))
	fog_of_war = bool(cf.get_value("game", "fog_of_war", fog_of_war))
	screen_shake = bool(cf.get_value("game", "screen_shake", screen_shake))
	vibration = bool(cf.get_value("game", "vibration", vibration))
	show_fps = bool(cf.get_value("game", "show_fps", show_fps))
	touch_mode = int(cf.get_value("game", "touch_mode", touch_mode))
	control_scale = float(cf.get_value("game", "control_scale", control_scale))
	control_opacity = float(cf.get_value("game", "control_opacity", control_opacity))
	joy_lock_move = bool(cf.get_value("game", "joy_lock_move", joy_lock_move))
	joy_lock_fire = bool(cf.get_value("game", "joy_lock_fire", joy_lock_fire))
	zoom_level = float(cf.get_value("game", "zoom", zoom_level))
	mouse_sens = float(cf.get_value("game", "mouse_sens", mouse_sens))
	show_cursor = bool(cf.get_value("game", "show_cursor", show_cursor))
	kill_notices = bool(cf.get_value("game", "kill_notices", kill_notices))
	kill_size_mine = clampf(float(cf.get_value("game", "kill_size_mine", kill_size_mine)), 0.5, 1.6)
	kill_size_other = clampf(float(cf.get_value("game", "kill_size_other", kill_size_other)), 0.5, 1.6)
	kill_pos = clampf(float(cf.get_value("game", "kill_pos", kill_pos)), 0.05, 0.6)
	kill_voice = bool(cf.get_value("game", "kill_voice", kill_voice))
	gfx_quality = int(cf.get_value("game", "gfx", gfx_quality))
	view_3d = bool(cf.get_value("game", "view_3d", view_3d))
	long_aim = bool(cf.get_value("game", "long_aim", long_aim))
	control_mode = clampi(int(cf.get_value("game", "control_mode", control_mode)), 0, 1)
	joy_move_sens = clampf(float(cf.get_value("game", "joy_move_sens", joy_move_sens)), 0.5, 1.5)
	joy_aim_sens = clampf(float(cf.get_value("game", "joy_aim_sens", joy_aim_sens)), 0.3, 2.5)
	joy_fire_threshold = clampf(float(cf.get_value("game", "joy_fire_threshold", joy_fire_threshold)), 0.3, 0.9)
	player_name = str(cf.get_value("player", "name", player_name))
	last_ip = str(cf.get_value("player", "last_ip", last_ip))
	mode = str(cf.get_value("match", "mode", mode))
	player_team = str(cf.get_value("match", "team", player_team))
	map_index = int(cf.get_value("match", "map", map_index))
	difficulty = clampi(int(cf.get_value("match", "difficulty", difficulty)), 0, 3)
	team_size = clampi(int(cf.get_value("match", "team_size", team_size)), 2, 5)
	rounds_to_win = int(cf.get_value("match", "rounds", rounds_to_win))
	kill_limit = int(cf.get_value("match", "kill_limit", kill_limit))
	bot_count = clampi(int(cf.get_value("bots", "count", bot_count)), 1, MAX_BOTS)
	bot_personality = str(cf.get_value("bots", "personality", bot_personality))
	if not PERSONALITY_IDS.has(bot_personality):
		bot_personality = "balanced"
	auto_balance = bool(cf.get_value("bots", "auto_balance", auto_balance))
	ffa_minutes = clampi(int(cf.get_value("match", "ffa_minutes", ffa_minutes)), 1, 15)
	ffa_score_limit = clampi(int(cf.get_value("match", "ffa_score_limit", ffa_score_limit)), 5, 100)
	crosshair_style = str(cf.get_value("game", "crosshair", crosshair_style))
