extends ScrollContainer
## A ScrollContainer you can drag anywhere to scroll up and down, even when the finger
## lands on a button. A plain ScrollContainer only scrolls from the empty gaps, because
## every Button swallows the touch. Sliders and text fields keep their own drag.
## A tap (no real movement) still presses the button as usual.

const DEADZONE := 12.0  # px the finger must travel up / down before it counts as a scroll
const FRICTION := 4.0   # how quickly the fling after a swipe slows down

var _pressing := false
var _dragging := false
var _start := Vector2.ZERO
var _start_scroll := 0.0
var _scroll_f := 0.0
var _btn: BaseButton = null
var _vel := 0.0
var _last_ms := 0

func _ready() -> void:
	# The built-in touch drag only works from empty gaps and would fight with ours.
	gui_input.connect(_on_gui_input)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag or event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		_pressing = false
		_dragging = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event)
		else:
			_release()
	elif event is InputEventMouseMotion and _pressing:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_release()
			return
		_motion(event)

func _local(event: InputEvent) -> Vector2:
	return (make_input_local(event) as InputEventMouse).position

func _press(event: InputEvent) -> void:
	_vel = 0.0
	_pressing = false
	_dragging = false
	_btn = null
	var lp := _local(event)
	if not Rect2(Vector2.ZERO, size).has_point(lp):
		return
	var target := _hit(self, get_global_transform() * lp)
	# Sliders and text boxes need the drag for themselves.
	var n: Node = target
	while n != null and n != self:
		if n is Range or n is LineEdit or n is TextEdit or n is ItemList:
			return
		if _btn == null and n is BaseButton:
			_btn = n
		n = n.get_parent()
	_pressing = true
	_start = lp
	_scroll_f = float(scroll_vertical)
	_start_scroll = _scroll_f
	_last_ms = Time.get_ticks_msec()

func _motion(event: InputEvent) -> void:
	var lp := _local(event)
	if not _dragging:
		var d := lp - _start
		if absf(d.y) <= DEADZONE or absf(d.y) <= absf(d.x):
			return
		_dragging = true
		_start = lp
		_start_scroll = float(scroll_vertical)
		_cancel_button()
	var now := Time.get_ticks_msec()
	var dt := maxf(float(now - _last_ms) / 1000.0, 0.001)
	_last_ms = now
	var prev := _scroll_f
	_scroll_f = _start_scroll - (lp.y - _start.y)
	scroll_vertical = int(_scroll_f)
	if scroll_vertical != int(_scroll_f):
		# Hit the top or bottom: re-anchor here so pulling back the other way scrolls at once.
		_scroll_f = float(scroll_vertical)
		_start = lp
		_start_scroll = _scroll_f
	_vel = lerpf(_vel, (_scroll_f - prev) / dt, 0.5)

func _release() -> void:
	_pressing = false
	if _dragging and Time.get_ticks_msec() - _last_ms > 90:
		_vel = 0.0  # finger rested before lifting: no fling
	_dragging = false
	_btn = null

## The finger started on a button but turned into a scroll: drop the press so that
## lifting the finger does not also fire the button.
func _cancel_button() -> void:
	if _btn != null and is_instance_valid(_btn) and not _btn.disabled:
		_btn.disabled = true
		_btn.disabled = false

func _process(delta: float) -> void:
	if _pressing or absf(_vel) < 15.0:
		return
	_scroll_f += _vel * delta
	var before := scroll_vertical
	scroll_vertical = int(_scroll_f)
	if scroll_vertical == before and absf(_scroll_f - float(before)) >= 1.0:
		# Hit the top or bottom.
		_vel = 0.0
		_scroll_f = float(scroll_vertical)
		return
	_vel *= exp(-FRICTION * delta)

## Deepest visible control under a point (global coordinates), or null.
func _hit(node: Node, gp: Vector2) -> Control:
	var best: Control = null
	for ch in node.get_children():
		if ch is Control and ch.visible and ch.get_global_rect().has_point(gp):
			var deeper := _hit(ch, gp)
			best = deeper if deeper != null else ch
	return best
