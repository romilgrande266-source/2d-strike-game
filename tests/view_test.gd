extends SceneTree

## Checks the VIEW button (2D <-> 3D during a match), the first-person camera, the CAM steps
## and the touch layout for each view.


var checks := 0
var fails := 0

func check(label: String, ok: bool) -> void:
    checks += 1
    print(("PASS " if ok else "FAIL ") + label)
    if not ok:
        fails += 1

func _initialize() -> void:
    # The Global autoload reads settings.cfg on its first frame, so wait for it before setting match options.
    await process_frame
    await process_frame
    # Loaded at run time: scripts that use the autoloads cannot be compiled before they exist.
    var View3D = load("res://scripts/view3d.gd")
    var TouchControls = load("res://scripts/touch_controls.gd")
    var G = root.get_node("Global")
    G.mode = "tdm"
    G.map_index = 1
    G.difficulty = 0
    G.team_size = 2
    G.player_team = "CT"
    G.rounds_to_win = 99
    G.kill_limit = 30
    G.autoplay = false
    G.view_3d = false
    var packed: PackedScene = load("res://scenes/game.tscn")
    var game = packed.instantiate()
    game.test_mode = true
    root.add_child(game)
    game.set_process(false)
    await process_frame
    await process_frame
    for _i in range(30):
        game.step(1.0 / 60.0)
    var guard := 0
    while game.phase != "live" and guard < 1200:
        game.step(1.0 / 60.0)
        guard += 1
    var player = game.player
    check("reached live phase", game.phase == "live")
    check("player exists", player != null)
    check("starts in 2D", game.view3d == null and not G.view_3d)

    var l2: Dictionary = TouchControls.merged({}, false)
    var l3: Dictionary = TouchControls.merged({}, true)
    check("VIEW button in the 2D and 3D layouts", TouchControls.IDS.has("view") and TouchControls.IDS_3D.has("view"))
    check("VIEW starts on the arrow spot in 2D", absf(float(l2["view"]["x"]) - 0.14) < 0.001 and absf(float(l2["view"]["y"]) - 0.4) < 0.001)
    check("VIEW has a default in the 3D layout", l3.has("view"))

    # Switch to 3D in the middle of the match.
    game.toggle_view_3d()
    check("VIEW switches to 3D", G.view_3d and game.view3d != null and game.view3d.visible)
    check("3D camera is the current camera", game.view3d.cam.current)
    check("2D layers hidden in 3D", not game.fx.visible and not game.actor_layer.visible and not game.world_layer.visible)
    var map_shown: bool = game.map_sprite.visible if game.map_sprite != null else game.map.visible
    check("2D map hidden in 3D", not map_shown)

    # First person is the default 3D camera: eyes at the soldier, looking along its aim.
    game._update_camera(1.0 / 60.0)
    var cam: Camera3D = game.view3d.cam
    check("first person is the default 3D camera", game.view3d.first_person())
    check("own soldier hidden in first person", not game.view3d.figures[player].root.visible)
    var eye: float = View3D.EYE_CROUCH_H if player.crouch else View3D.EYE_H
    var at := Vector3(player.position.x * View3D.M, eye, player.position.y * View3D.M)
    check("camera sits at the soldier's eyes", cam.global_position.distance_to(at) < 0.01)
    var fwd := Vector3(cos(player.aim), 0.0, sin(player.aim))
    check("camera looks along the aim", (-cam.global_transform.basis.z).dot(fwd) > 0.999)
    player.aim = player.aim + 1.2
    game._update_camera(1.0 / 60.0)
    fwd = Vector3(cos(player.aim), 0.0, sin(player.aim))
    check("camera turns with the aim", (-cam.global_transform.basis.z).dot(fwd) > 0.999)

    # A dead soldier is followed from behind, and first person comes back when it lives again.
    player.alive = false
    game._update_camera(1.0 / 60.0)
    check("dead soldier is followed from behind", not game.view3d._fp_active() and cam.global_position.distance_to(at) > 5.0)
    player.alive = true
    game._update_camera(1.0 / 60.0)
    check("first person returns when the soldier lives", game.view3d._fp_active() and cam.global_position.distance_to(at) < 0.01)

    # CAM: first person -> close -> normal -> far -> first person.
    game.view3d.cycle_cam()
    check("CAM leaves first person for the close chase camera", not game.view3d.first_person() and game.view3d.cam_step == 0)
    game._update_camera(1.0 / 60.0)
    check("chase camera is above and behind the soldier", cam.global_position.y > 10.0 and cam.global_position.distance_to(at) > 5.0)
    game.view3d.cycle_cam()
    game.view3d.cycle_cam()
    game.view3d.cycle_cam()
    check("CAM cycles back to first person", game.view3d.first_person())
    game._update_camera(1.0 / 60.0)
    check("first person again after the CAM cycle", cam.global_position.distance_to(at) < 0.01)

    # Back to 2D, then 3D again.
    game.toggle_view_3d()
    check("VIEW switches back to 2D", not G.view_3d and not game.view3d.visible and not game.view3d.cam.current)
    check("2D layers shown again in 2D", game.fx.visible and game.actor_layer.visible and game.world_layer.visible)
    map_shown = game.map_sprite.visible if game.map_sprite != null else game.map.visible
    check("2D map shown again in 2D", map_shown)
    game.toggle_view_3d()
    check("VIEW switches to 3D again", G.view_3d and game.view3d.visible and game.view3d.cam.current)

    # First-person controls: the left stick walks the way the soldier looks, the right stick turns it,
    # and FIRE is a button (the stick does not fire).
    check("view_relative: stick up walks forward", View3D.view_relative(Vector2(0.0, -1.0), 0.0).distance_to(Vector2(1.0, 0.0)) < 0.001)
    check("view_relative: stick right strafes right", View3D.view_relative(Vector2(1.0, 0.0), 0.0).distance_to(Vector2(0.0, 1.0)) < 0.001)
    check("view_relative: stick up follows a turned view", View3D.view_relative(Vector2(0.0, -1.0), PI * 0.5).distance_to(Vector2(0.0, 1.0)) < 0.001)
    check("view_relative: strafe is to the soldier's right", View3D.view_relative(Vector2(1.0, 0.0), PI * 0.5).distance_to(Vector2(-1.0, 0.0)) < 0.001)
    # The buy menu can be open at round start, and an open panel blocks movement: close them for these checks.
    for panel in ["pause_root", "radio_root", "result_root", "buy_root", "recon_root", "confirm_root"]:
        game.hud.get(panel).visible = false
    var pad = TouchControls.new()
    pad.game = game
    game.touch = pad
    root.add_child(pad)
    G.last_input = "touch"
    player.aim = 0.0
    pad.aim_active = false
    pad.move_vec = Vector2(0.0, -1.0)
    game._update_player_input(1.0 / 60.0)
    check("left stick up moves where the soldier looks", player.move_dir.distance_to(Vector2(1.0, 0.0)) < 0.001)
    player.aim = PI * 0.5
    game._update_player_input(1.0 / 60.0)
    check("left stick up follows the turned view", player.move_dir.distance_to(Vector2(0.0, 1.0)) < 0.001)
    check("moving alone does not turn the soldier", absf(player.aim - PI * 0.5) < 0.001)
    pad.move_vec = Vector2.ZERO
    player.aim = 0.0
    var W: float = pad.size.x
    var H: float = pad.size.y
    pad._down(7, Vector2(W * 0.62, H * 0.5))
    pad._drag(7, Vector2(W * 0.62 + W * 0.25, H * 0.5))
    game._update_player_input(0.1)
    check("a drag across a quarter of the screen turns the soldier by a quarter of the look turn", absf(player.aim - 0.25 * TouchControls.LOOK_TURN_PER_WIDTH * G.joy_aim_sens) < 0.001)
    check("the look drag is used up after the frame", pad.look_px == 0.0)
    pad._up(7)
    player.aim = 0.0
    pad._down(8, Vector2(W * 0.6, H * 0.9))
    pad._drag(8, Vector2(W * 0.9, H * 0.9))
    game._update_player_input(0.1)
    check("a press on a button does not look around", absf(player.aim) < 0.001)
    pad._up(8)
    G.control_mode = 0
    check("FIRE button shown in first person, even in stick-fire mode", pad._ids().has("fire"))
    G.view_3d = false
    check("2D keeps the stick-fire rule (no FIRE button in mode 0)", not pad._ids().has("fire"))
    G.view_3d = true
    game.touch = null
    root.remove_child(pad)
    pad.free()

    # The button caption names the view it switches to.
    var tc = TouchControls.new()
    check("VIEW caption says 2D while in 3D", tc._label("view") == "2D")
    G.view_3d = false
    check("VIEW caption says 3D while in 2D", tc._label("view") == "3D")
    G.view_3d = true
    tc.free()

    print("VIEW_TEST_DONE checks=%d failures=%d" % [checks, fails])
    quit(1 if fails > 0 else 0)
