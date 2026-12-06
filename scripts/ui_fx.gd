extends RefCounted
## Small UI animations built on Tween. Panels pop in with their buttons fading in one
## after another, and scene changes fade through black. Used by the main menu and the
## LAN lobby, so the menus no longer snap from one screen to the next.

const FADE_IN := 0.22
const FADE_OUT := 0.18
const STAGGER := 0.03
const MAX_STAGGERED_BUTTONS := 12

## Pops a panel in: it grows from a little smaller and fades in with a slight overshoot.
## The first buttons inside it fade in one after another.
static func pop_in(c: Control) -> void:
	if c == null:
		return
	if c.has_meta("ui_fx_tween"):
		var old = c.get_meta("ui_fx_tween")
		if old is Tween and old.is_valid():
			old.kill()
	# A control that was hidden may not have its size yet; then pivot on the screen centre.
	var box_size: Vector2 = c.size if c.size != Vector2.ZERO else c.get_viewport_rect().size
	c.pivot_offset = box_size * 0.5
	c.modulate.a = 0.0
	c.scale = Vector2(0.94, 0.94)
	var t := c.create_tween()
	t.set_parallel(true)
	t.tween_property(c, "modulate:a", 1.0, FADE_IN)
	t.tween_property(c, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	c.set_meta("ui_fx_tween", t)
	var i := 0
	for n in c.find_children("*", "Button", true, false):
		if i >= MAX_STAGGERED_BUTTONS:
			break
		var b := n as Button
		b.modulate.a = 0.0
		var bt := b.create_tween()
		bt.tween_interval(STAGGER * i)
		bt.tween_property(b, "modulate:a", 1.0, 0.18)
		i += 1

## Changes scene with a fade through black. The cover sits on the root, so it stays on
## screen while the next scene loads, then fades out.
static func change_scene(tree: SceneTree, path: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var cover := ColorRect.new()
	cover.color = Color(0.02, 0.025, 0.035, 0.0)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	tree.root.add_child(layer)
	var out := tree.create_tween()
	out.tween_property(cover, "color:a", 1.0, FADE_OUT)
	out.tween_callback(func():
		tree.change_scene_to_file(path)
		var back := tree.create_tween()
		back.tween_property(cover, "color:a", 0.0, FADE_IN)
		back.tween_callback(layer.queue_free))
