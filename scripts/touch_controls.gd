extends Control
## Multi-touch controls: floating move stick (left), aim/fire stick (right) and the
## action buttons. Button positions, sizes and opacity come from the saved layout
## (edited in Settings > Customize buttons), separately for offline and multiplayer.

signal button_pressed(id)
## Swipe up (+1 = next weapon) or down (-1 = previous weapon) in the top-centre of the screen.
signal swiped(step)

const Sprites = preload("res://scripts/sprites.gd")
const LONG_AIM_TIME := 0.28  # seconds the aim stick must be held out before it fires
const TAP_MAX_TIME := 0.25   # a press shorter than this, barely moved, counts as a tap
const TAP_MAX_DRIFT := 40.0  # px the finger may wander and still count as a tap
const TAP_PULSE := 0.12      # seconds of fire one tap gives (one shot, or a short burst)
## Art-sheet pictures drawn in place of the letter on these buttons (the label is still in LABELS).
const ICONS := {
	"reload": ["ui/s2_icon_19.png"],
	"grenade": ["icons/grenade.png"],
	"buy": ["ui/s2_icon_14.png"],
	"radio": ["ui/s2_icon_21.png"],
	"score": ["ui/s2_icon_10.png"],
	"pause": ["ui/s2_icon_17.png", "ui/s2_icon_18.png"],
	"emote": ["emotes/emote_01.png"],
}
const IDS := ["fire", "aim", "jump", "reload", "use", "swap", "buy", "radio", "score", "pause", "lock", "crouch", "sprint", "grenade", "emote", "view"]
## The 3D view has the same buttons plus CAM (camera distance), and its own default layout.
const IDS_3D := ["fire", "aim", "jump", "reload", "use", "swap", "buy", "radio", "score", "pause", "lock", "cam", "crouch", "sprint", "grenade", "emote", "view"]
## Sticks are laid out like buttons (position, size, opacity). "aim" is the AIM button; the stick is "stick_aim".
const STICK_IDS := ["stick_move", "stick_aim"]
const LABELS := {"fire": "FIRE", "aim": "AIM", "jump": "JUMP", "reload": "R", "use": "USE", "swap": "SWAP",
	"buy": "BUY", "radio": "RAD", "score": "TAB", "pause": "II", "lock": "LOCK",
		"stick_move": "MOVE STICK", "stick_aim": "AIM / FIRE STICK", "cam": "CAM", "crouch": "CROUCH", "sprint": "SPRINT", "grenade": "NADE", "emote": "EMOTE", "view": "3D"}
const RADIUS := {"fire": 50.0, "aim": 40.0, "jump": 40.0, "reload": 38.0, "use": 50.0, "swap": 38.0,
	"buy": 32.0, "radio": 28.0, "score": 28.0, "pause": 28.0, "lock": 28.0,
		"stick_move": 95.0, "stick_aim": 95.0, "cam": 30.0, "crouch": 44.0, "sprint": 40.0, "grenade": 44.0, "emote": 36.0, "view": 34.0}
const DEFAULTS := {
	"fire": {"x": 0.76, "y": 0.9, "s": 1.0, "a": 0.7},
	"aim": {"x": 0.76, "y": 0.66, "s": 1.0, "a": 0.7},
	"jump": {"x": 0.66, "y": 0.82, "s": 1.0, "a": 0.7},
	"reload": {"x": 0.84, "y": 0.47, "s": 1.0, "a": 0.7},
	"use": {"x": 0.928, "y": 0.4, "s": 1.0, "a": 0.7},
	"swap": {"x": 0.928, "y": 0.57, "s": 1.0, "a": 0.7},
	"buy": {"x": 0.84, "y": 0.33, "s": 1.0, "a": 0.7},
	"radio": {"x": 0.859, "y": 0.061, "s": 1.0, "a": 0.7},
	"score": {"x": 0.912, "y": 0.061, "s": 1.0, "a": 0.7},
	"pause": {"x": 0.966, "y": 0.061, "s": 1.0, "a": 0.7},
	"lock": {"x": 0.806, "y": 0.061, "s": 1.0, "a": 0.7},
	"stick_move": {"x": 0.12, "y": 0.79, "s": 1.0, "a": 0.6},
	"stick_aim": {"x": 0.88, "y": 0.79, "s": 1.0, "a": 0.6},
	"crouch": {"x": 0.27, "y": 0.66, "s": 1.0, "a": 0.7},
	"sprint": {"x": 0.12, "y": 0.55, "s": 1.0, "a": 0.7},
	"grenade": {"x": 0.84, "y": 0.6, "s": 1.0, "a": 0.7},
	"emote": {"x": 0.66, "y": 0.5, "s": 1.0, "a": 0.7},
	"view": {"x": 0.14, "y": 0.4, "s": 1.0, "a": 0.7},
}
const DEFAULTS_3D := {
	"fire": {"x": 0.9, "y": 0.86, "s": 1.2, "a": 0.7},
	"aim": {"x": 0.74, "y": 0.9, "s": 1.0, "a": 0.7},
	"jump": {"x": 0.6, "y": 0.9, "s": 0.95, "a": 0.7},
	"reload": {"x": 0.76, "y": 0.66, "s": 0.95, "a": 0.7},
	"use": {"x": 0.92, "y": 0.54, "s": 1.0, "a": 0.7},
	"swap": {"x": 0.8, "y": 0.52, "s": 0.95, "a": 0.7},
	"buy": {"x": 0.6, "y": 0.66, "s": 0.95, "a": 0.7},
	"cam": {"x": 0.9, "y": 0.3, "s": 1.0, "a": 0.7},
	"radio": {"x": 0.859, "y": 0.061, "s": 1.0, "a": 0.7},
	"score": {"x": 0.912, "y": 0.061, "s": 1.0, "a": 0.7},
	"pause": {"x": 0.966, "y": 0.061, "s": 1.0, "a": 0.7},
	"lock": {"x": 0.806, "y": 0.061, "s": 1.0, "a": 0.7},
	"stick_move": {"x": 0.12, "y": 0.8, "s": 1.05, "a": 0.6},
	"stick_aim": {"x": 0.86, "y": 0.6, "s": 1.05, "a": 0.6},
	"crouch": {"x": 0.5, "y": 0.9, "s": 1.0, "a": 0.7},
	"sprint": {"x": 0.46, "y": 0.72, "s": 1.0, "a": 0.7},
	"grenade": {"x": 0.7, "y": 0.74, "s": 1.0, "a": 0.7},
	"emote": {"x": 0.5, "y": 0.55, "s": 1.0, "a": 0.7},
	"view": {"x": 0.14, "y": 0.4, "s": 1.0, "a": 0.7},
}

## Swipe zone: a free finger that starts here (and not on a button) is a swipe, not a stick.
const SWIPE_ZONE_X := Vector2(0.25, 0.75)  # left and right edge, as a share of the width
const SWIPE_ZONE_BOTTOM := 0.4  # the zone runs from the top down to this share of the height
const SWIPE_STEP := 55.0  # px a finger travels (at scale 1) for each weapon change
const LOOK_TURN_PER_WIDTH := 3.2  # first person: radians of turn for a finger drag across the full screen width

var game
var enabled := true
var use_hint := false
var move_vec := Vector2.ZERO
var aim_vec := Vector2.ZERO
var aim_active := false
var aim_time := 0.0
var firing := false
var fire_held := false
var look_py := 0.0                   # first person: vertical finger travel since the game last took it
var look_px := 0.0                   # first person: finger travel (px) since the game last took it
var _look_touch := -1                # the finger that is looking around (first person)
var _look_last := Vector2.ZERO
var ads_held := false
var use_held := false
var crouch_held := false
var sprint_held := false
var _fire_down := false      # the FIRE button is under a finger
var _tap_t := 0.0            # time left on a tap's fire pulse

var _move_touch := -1
var _aim_touch := -1
var _move_origin := Vector2.ZERO
var _move_cur := Vector2.ZERO
var _aim_origin := Vector2.ZERO
var _aim_cur := Vector2.ZERO
var _swipe_touch := -1
var _swipe_origin := Vector2.ZERO
var _btn_touch := {}
var _btn_t0 := {}            # touch index -> time the button was pressed (ms)
var _aim_t0 := 0             # time the aim/fire stick was pressed (ms)
var _aim_start := Vector2.ZERO
var _aim_drift := 0.0        # farthest the aim/fire finger has moved from where it landed
var _font: Font
var _lay: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_lay = merged(Profile.get_layout(Profile.layout_key()), Global.view_3d)

## Rebuilds the layout after the view changes between 2D and 3D. Each view has its own saved layout.
func reload_layout() -> void:
	_lay = merged(Profile.get_layout(Profile.layout_key()), Global.view_3d)
	_reset()

## Full layout: the saved values, with defaults for anything not saved.
static func merged(saved: Dictionary, three_d := false) -> Dictionary:
	var defs: Dictionary = DEFAULTS_3D if three_d else DEFAULTS
	var ids: Array = (IDS_3D if three_d else IDS) + STICK_IDS
	var out := {}
	for id in ids:
		var d: Dictionary = defs[id].duplicate()
		if saved.has(id) and saved[id] is Dictionary:
			var sv: Dictionary = saved[id]
			for k in ["x", "y", "s", "a"]:
				if sv.has(k):
					d[k] = float(sv[k])
		out[id] = d
	return out

## Scale of the on-screen controls for a screen of this height. The editor uses the same rule.
static func scale_for(h: float) -> float:
	return clampf(h / 720.0, 0.8, 1.5) * Global.control_scale

func _scale() -> float:
	return scale_for(size.y)

## Where a stick sits: its centre at rest, or its anchor while the stick is locked (pixels).
func _stick_home(id: String) -> Vector2:
	var L: Dictionary = _lay[id]
	return Vector2(float(L.x) * size.x, float(L.y) * size.y)

## Radius of a stick in pixels, from its saved size.
func _stick_r(id: String) -> float:
	return float(RADIUS[id]) * float(_lay[id].s) * _scale()

## Opacity of a stick, from its saved opacity and the global control opacity.
func _stick_op(id: String) -> float:
	return clampf(float(_lay[id].a) * Global.control_opacity / 0.6, 0.1, 1.0)

## Button ids on screen: the 2D set, or the 3D set when Settings > 3D view is on.
## JOYSTICK FIRE: the right stick fires, so the FIRE button is not used and is not shown.
## True in first person: the right stick looks, so FIRE is always a button there.
func _fps() -> bool:
	return game != null and game.fps_controls()

func _ids() -> Array:
	var base: Array = IDS_3D if Global.view_3d else IDS
	if Global.control_mode == 0 and not _fps():
		return base.filter(func(id): return id != "fire")
	return base

## Caption of a button. The VIEW button names the view it switches to.
func _label(id: String) -> String:
	if id == "view":
		return "2D" if Global.view_3d else "3D"
	return str(LABELS[id])

func _buttons() -> Dictionary:
	var out := {}
	var k := _scale()
	for id in _ids():
		var L: Dictionary = _lay[id]
		var r: float = float(RADIUS[id]) * float(L.s) * k
		out[id] = [Vector2(float(L.x) * size.x, float(L.y) * size.y), r, _label(id)]
	return out

## True when a touch at p would start a locked stick at its anchor.
func _fixed_stick_hit(p: Vector2) -> bool:
	if Global.joy_lock_move and p.distance_to(_stick_home("stick_move")) <= _stick_r("stick_move") * 1.9:
		return true
	return Global.joy_lock_fire and p.distance_to(_stick_home("stick_aim")) <= _stick_r("stick_aim") * 1.9

## First person: the turn, in radians, that the look drag made since the last call. Clears it.
## First person: vertical finger travel as a look-up / look-down amount in radians.
func take_look_pitch() -> float:
	var r := look_py * LOOK_TURN_PER_WIDTH / maxf(size.y, 1.0) * Global.joy_aim_sens
	look_py = 0.0
	return r

func take_look_turn() -> float:
	var r := look_px * LOOK_TURN_PER_WIDTH / maxf(size.x, 1.0) * Global.joy_aim_sens
	look_px = 0.0
	return r

func _reset() -> void:
	_look_touch = -1
	look_px = 0.0
	move_vec = Vector2.ZERO
	aim_vec = Vector2.ZERO
	aim_active = false
	firing = false
	_fire_down = false
	_tap_t = 0.0
	ads_held = false
	use_held = false
	crouch_held = false
	sprint_held = false
	_move_touch = -1
	_aim_touch = -1
	_swipe_touch = -1
	_btn_touch.clear()
	_btn_t0.clear()

func _input(event: InputEvent) -> void:
	if not enabled:
		if _move_touch != -1 or _aim_touch != -1 or _swipe_touch != -1 or not _btn_touch.is_empty():
			_reset()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)

func _down(i: int, p: Vector2) -> void:
	var btns := _buttons()
	for id in btns:
		var b: Array = btns[id]
		if p.distance_to(b[0]) <= float(b[1]) * 1.2:
			_btn_touch[i] = id
			_btn_t0[i] = Time.get_ticks_msec()
			if id == "fire":
				_fire_down = true
			elif id == "aim":
				ads_held = true
			elif id == "use":
				use_held = true
			elif id == "crouch":
				crouch_held = true
			elif id == "sprint":
				sprint_held = true
			else:
				button_pressed.emit(id)
				Global.vibrate(12)
			return
	# A free finger in the swipe zone (top centre) is a swipe, unless a locked stick sits there.
	if _swipe_touch == -1 and _in_swipe_zone(p) and not _fixed_stick_hit(p):
		_swipe_touch = i
		_swipe_origin = p
		return
	if p.x < size.x * 0.5:
		if _move_touch == -1:
			if Global.joy_lock_move:
				var fo := _stick_home("stick_move")
				if p.distance_to(fo) > _stick_r("stick_move") * 1.9:
					return
				_move_origin = fo
			else:
				_move_origin = p
			_move_touch = i
			_move_cur = _move_origin
			move_vec = Vector2.ZERO
	else:
		if _fps():
			# First person: any free finger on the right half drags to look around. There is no aim stick.
			if _look_touch == -1:
				_look_touch = i
				_look_last = p
		elif _aim_touch == -1:
			if Global.joy_lock_fire:
				var fo2 := _stick_home("stick_aim")
				if p.distance_to(fo2) > _stick_r("stick_aim") * 1.9:
					return
				_aim_origin = fo2
			else:
				_aim_origin = p
			_aim_touch = i
			_aim_cur = _aim_origin
			_aim_t0 = Time.get_ticks_msec()
			_aim_start = p
			_aim_drift = 0.0
			aim_active = true
			aim_vec = Vector2.ZERO

func _up(i: int) -> void:
	if i == _look_touch:
		_look_touch = -1

	if i == _swipe_touch:
		_swipe_touch = -1
	if _btn_touch.has(i):
		var id: String = _btn_touch[i]
		if id == "fire":
			_fire_down = false
			if _held_short(int(_btn_t0.get(i, 0))):
				_tap_t = TAP_PULSE
		elif id == "aim":
			ads_held = false
		elif id == "use":
			use_held = false
		elif id == "crouch":
			crouch_held = false
		elif id == "sprint":
			sprint_held = false
		_btn_touch.erase(i)
		_btn_t0.erase(i)
	if i == _move_touch:
		_move_touch = -1
		move_vec = Vector2.ZERO
	if i == _aim_touch:
		if Global.control_mode == 0 and not _fps() and _held_short(_aim_t0) and _aim_drift <= TAP_MAX_DRIFT * _scale():
			_tap_t = TAP_PULSE
		_aim_touch = -1
		aim_active = false
		aim_vec = Vector2.ZERO
		firing = false

func _drag(i: int, p: Vector2) -> void:
	if i == _move_touch:
		var r := _stick_r("stick_move")
		var v := p - _move_origin
		if v.length() > r:
			if Global.joy_lock_move:
				v = v.normalized() * r
			else:
				_move_origin = p - v.normalized() * r
				v = p - _move_origin
		_move_cur = p
		move_vec = ((v / r) * Global.joy_move_sens).limit_length(1.0)
		if move_vec.length() < 0.12:
			move_vec = Vector2.ZERO
	elif i == _aim_touch:
		var ra := _stick_r("stick_aim")
		var v2 := p - _aim_origin
		if v2.length() > ra:
			if Global.joy_lock_fire:
				v2 = v2.normalized() * ra
			else:
				_aim_origin = p - v2.normalized() * ra
				v2 = p - _aim_origin
		_aim_cur = p
		_aim_drift = maxf(_aim_drift, p.distance_to(_aim_start))
		aim_vec = (v2 / ra).limit_length(1.0)
	elif i == _look_touch:
		look_px += p.x - _look_last.x
		look_py += p.y - _look_last.y
		_look_last = p
	elif i == _swipe_touch:
		_swipe_track(p)

func _in_swipe_zone(p: Vector2) -> bool:
	return p.x >= size.x * SWIPE_ZONE_X.x and p.x <= size.x * SWIPE_ZONE_X.y and p.y <= size.y * SWIPE_ZONE_BOTTOM

## Each SWIPE_STEP of vertical travel gives one weapon change. Mostly-horizontal moves are ignored.
func _swipe_track(p: Vector2) -> void:
	var d := p - _swipe_origin
	var step := SWIPE_STEP * _scale()
	if absf(d.y) < step:
		return
	_swipe_origin = p
	if absf(d.x) >= absf(d.y):
		return
	Global.vibrate(8)
	swiped.emit(1 if d.y < 0.0 else -1)

func _process(delta: float) -> void:
	# A tap keeps fire on for TAP_PULSE even though the finger is already up.
	_tap_t = maxf(0.0, _tap_t - delta)
	fire_held = _fire_down or _tap_t > 0.0
	# Long aim: the aim stick fires only after it has been pushed out for a moment.
	var pushed := _aim_touch != -1 and aim_vec.length() > Global.joy_fire_threshold
	aim_time = aim_time + delta if pushed else 0.0
	# JOYSTICK AIM never fires from the stick: only the FIRE button does.
	firing = Global.control_mode == 0 and not _fps() and pushed and aim_charge() >= 1.0
	queue_redraw()

## True when a press that started at t0 (ms) was quick enough to be a tap.
func _held_short(t0: int) -> bool:
	return float(Time.get_ticks_msec() - t0) / 1000.0 <= TAP_MAX_TIME

## 0..1: how far the long aim has charged (1 = the stick fires).
func aim_charge() -> float:
	var need := LONG_AIM_TIME if Global.long_aim else 0.0
	if need <= 0.0:
		return 1.0
	return clampf(aim_time / need, 0.0, 1.0)

func _draw() -> void:
	if not enabled:
		return
	var k := _scale()
	var mr := _stick_r("stick_move")
	var mo := _move_origin if _move_touch != -1 else _stick_home("stick_move")
	var mc := _move_cur if _move_touch != -1 else mo
	_draw_stick_art(mo, mc, mr, _stick_op("stick_move"), "move", Color(0.7, 0.85, 1.0), "MOVE" if _move_touch == -1 else "")
	var ar := _stick_r("stick_aim")
	var ao := _aim_origin if _aim_touch != -1 else _stick_home("stick_aim")
	var ac := _aim_cur if _aim_touch != -1 else ao
	var acol := Color(1.0, 0.5, 0.4) if firing else Color(1.0, 0.8, 0.6)
	if not _fps():
		_draw_stick_art(ao, ac, ar, _stick_op("stick_aim"), "aim", acol, _aim_caption() if _aim_touch == -1 else "")
	if Global.joy_lock_move:
		_draw_lock_icon(mo + Vector2(0, -mr * 0.75), 15.0 * k, Color(0.75, 0.9, 1.0, 0.9))
	if Global.joy_lock_fire and not _fps():
		_draw_lock_icon(ao + Vector2(0, -ar * 0.75), 15.0 * k, Color(1.0, 0.85, 0.6, 0.9))
	var btns := _buttons()
	for id in btns:
		var b: Array = btns[id]
		var c: Vector2 = b[0]
		var rad: float = b[1]
		var pressed := false
		for t in _btn_touch:
			if _btn_touch[t] == id:
				pressed = true
		var L: Dictionary = _lay[id]
		var op := clampf(float(L.a) * Global.control_opacity / 0.6, 0.1, 1.0)
		var fill := Color(0.1, 0.13, 0.18, op * (1.4 if pressed else 1.0))
		var line := Color(0.8, 0.85, 0.95, minf(op + 0.25, 1.0))
		if id == "use" and use_hint:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 130.0)
			fill = Color(0.2, 0.7, 0.3, 0.5 + pulse * 0.4)
			line = Color(0.6, 1.0, 0.7, 1.0)
		draw_circle(c, rad, fill)
		draw_arc(c, rad, 0.0, TAU, 32, line, 2.5)
		var art := _icon_textures(id)
		if art.is_empty():
			var fs := int(maxf(14.0, rad * 0.5))
			draw_string(_font, c + Vector2(-rad, fs * 0.35), str(b[2]), HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0, fs, Color(1, 1, 1, minf(op + 0.35, 1.0)))
		else:
			_draw_icons(c, rad, art, Color(1, 1, 1, minf(op + 0.35, 1.0)))

## Caption of the right stick.
func _aim_caption() -> String:
	return "AIM / FIRE" if Global.control_mode == 0 else "AIM"

## The art-sheet pictures for a button id that are loaded. Empty when it has none.
func _icon_textures(id: String) -> Array:
	var out: Array = []
	for p in ICONS.get(id, []):
		var t: Texture2D = Sprites.tex(str(p))
		if t != null:
			out.append(t)
	return out

## Draws the pictures side by side, centred on c, each about as tall as the button.
func _draw_icons(c: Vector2, rad: float, art: Array, col: Color) -> void:
	var ih := rad * 0.95
	var gap := ih * 0.2
	var ws: Array = []
	var total := gap * float(art.size() - 1)
	for t in art:
		var w := ih * float(t.get_width()) / float(t.get_height())
		ws.append(w)
		total += w
	var x := c.x - total * 0.5
	for i in range(art.size()):
		draw_texture_rect(art[i], Rect2(x, c.y - ih * 0.5, float(ws[i]), ih), false, col)
		x += float(ws[i]) + gap

func _draw_lock_icon(c: Vector2, s: float, col: Color) -> void:
	draw_rect(Rect2(c - Vector2(s * 0.5, 0.0), Vector2(s, s * 0.72)), col)
	draw_arc(c + Vector2(0, -s * 0.05), s * 0.3, PI, TAU, 12, col, 2.0)
	draw_circle(c, s * 0.12, Color(0.05, 0.07, 0.1, 0.9))

const ART_DIR := "res://assets/joystick/"
var _art_loaded := false
var _art_move: Array = []
var _art_aim: Array = []

func _load_art() -> void:
	_art_loaded = true
	for n in ["move_idle", "move_active"]:
		if ResourceLoader.exists(ART_DIR + n + ".png"):
			_art_move.append(load(ART_DIR + n + ".png"))
	for n in ["aim_idle", "aim_pressed", "aim_aiming", "aim_firing"]:
		if ResourceLoader.exists(ART_DIR + n + ".png"):
			_art_aim.append(load(ART_DIR + n + ".png"))

## A stick drawn with the joystick artwork. The aim stick shows its state (idle, pressed, aiming,
## firing); the move stick shows idle or active with a moving knob. Falls back to _draw_stick.
func _draw_stick_art(origin: Vector2, cur: Vector2, r: float, op: float, kind: String, col: Color, label: String) -> void:
	if not _art_loaded:
		_load_art()
	var list: Array = _art_aim if kind == "aim" else _art_move
	if list.is_empty():
		_draw_stick(origin, cur, r, op, col, label)
		return
	var idx := 0
	if kind == "aim":
		if firing:
			idx = 3
		elif _aim_touch != -1 and aim_vec.length() > 0.5:
			idx = 2
		elif _aim_touch != -1:
			idx = 1
	else:
		idx = 1 if _move_touch != -1 else 0
	idx = mini(idx, list.size() - 1)
	var tex: Texture2D = list[idx]
	var w := r * 2.3
	var h := w * float(tex.get_height()) / float(tex.get_width())
	draw_texture_rect(tex, Rect2(origin - Vector2(w * 0.5, h * 0.5), Vector2(w, h)), false, Color(1, 1, 1, clampf(op + 0.25, 0.0, 1.0)))
	if kind == "move":
		var kc := col
		kc.a = clampf(op + 0.3, 0.0, 1.0)
		draw_circle(origin + (cur - origin).limit_length(r), r * 0.42, kc)
	if label != "":
		draw_string(_font, origin + Vector2(-r, r * 1.35), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 15, Color(1, 1, 1, op + 0.2))

func _draw_stick(origin: Vector2, cur: Vector2, r: float, op: float, col: Color, label: String) -> void:
	var base := col
	base.a = op * 0.5
	draw_circle(origin, r, Color(0.05, 0.07, 0.1, op * 0.6))
	draw_arc(origin, r, 0.0, TAU, 40, base, 3.0)
	var knob := (cur - origin).limit_length(r)
	var kc := col
	kc.a = clampf(op + 0.3, 0.0, 1.0)
	draw_circle(origin + knob, r * 0.42, kc)
	if label != "":
		draw_string(_font, origin + Vector2(-r, 7), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 15, Color(1, 1, 1, op + 0.2))
