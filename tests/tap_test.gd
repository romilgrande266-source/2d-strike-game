extends SceneTree
## Headless checks for tap-to-fire on the touch controls and for the deferred coin save.
## Run with: godot --headless --path . -s res://tests/tap_test.gd
## Prints TAP_TEST_DONE failures=N. CI also fails on any SCRIPT ERROR.

# Loaded at run time, not preloaded: touch_controls.gd uses the Profile autoload, which only
# exists once the engine is running (a preload here fails to compile and the test hangs).
var TouchControlsScript

var fails := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("    %s  %s" % ["ok  " if ok else "FAIL", what])

func _settle(tc, seconds: float) -> void:
	var frames := int(seconds / 0.02)
	for i in range(frames):
		tc._process(0.02)

func _run() -> void:
	TouchControlsScript = load("res://scripts/touch_controls.gd")
	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	root.add_child(holder)
	var tc = TouchControlsScript.new()
	holder.add_child(tc)
	tc.enabled = true
	# JOYSTICK FIRE (mode 0): the aim/fire stick fires, and there is no FIRE button.
	var G = root.get_node("Global")
	G.control_mode = 0
	var btns: Dictionary = tc._buttons()

	# A spot on the right half that no button covers (and below the top swipe zone), for the aim/fire stick.
	var aim_pt := Vector2(-1, -1)
	for cand in [Vector2(1000, 420), Vector2(1100, 480), Vector2(900, 540), Vector2(1150, 360), Vector2(800, 500)]:
		var clear := true
		for id in btns:
			if cand.distance_to(btns[id][0]) <= float(btns[id][1]) * 1.2:
				clear = false
		if clear:
			aim_pt = cand
			break
	_check(aim_pt.x >= 0.0, "found an open spot for the aim/fire stick")

	# A quick tap on the aim/fire stick fires for a moment, then stops.
	tc._down(3, aim_pt)
	tc._up(3)
	tc._process(0.016)
	_check(tc.fire_held, "a quick tap on the aim/fire stick fires")
	_settle(tc, 0.6)
	_check(not tc.fire_held, "the fire from a tap stops after a short while")

	# A quick tap on the FIRE button fires too (JOYSTICK AIM, mode 1, has the FIRE button).
	G.control_mode = 1
	btns = tc._buttons()
	tc._down(4, btns["fire"][0])
	tc._up(4)
	tc._process(0.016)
	_check(tc.fire_held, "a quick tap on the FIRE button fires")
	_settle(tc, 0.6)

	# Holding FIRE fires while it is held.
	tc._down(5, btns["fire"][0])
	tc._process(0.016)
	_check(tc.fire_held, "holding FIRE fires")
	OS.delay_msec(320)
	tc._process(0.016)
	tc._up(5)
	_settle(tc, 0.6)
	_check(not tc.fire_held, "a long hold on FIRE does not leave a tap behind")

	# Coins from a kill are not written at once: flush() writes them.
	var P = root.get_node("Profile")
	var before: int = int(P.coins)
	P.add_coins(7)
	_check(int(P.coins) == before + 7, "a kill's coins are counted at once")
	_check(P._dirty, "the save waits for flush instead of writing on every kill")
	P.flush()
	_check(not P._dirty, "flush writes the pending coins")
	P.coins = before
	P.save_profile()

	root.remove_child(holder)
	holder.free()
	print("TAP_TEST_DONE failures=%d" % fails)
	quit(1 if fails > 0 else 0)
