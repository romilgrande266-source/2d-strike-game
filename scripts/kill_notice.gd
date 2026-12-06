extends Control
## Kill notifications: FIRST KILL, KILL, HEADSHOT, DOUBLE KILL, TRIPLE KILL, MULTI KILL and ELIMINATION ACE.
## Each popup plays its banner artwork from assets/kill_fx/: effect, effect, empty banner, full banner.
## ANCHORS puts every frame's banner centre on the same point, so the animation does not jump.
## Without the artwork the text popup is drawn, so the game still works either way.

const GunIcon = preload("res://scripts/gun_icon.gd")

const COLORS := {
	"FIRST KILL": Color(0.45, 0.95, 1.0),
	"KILL": Color(1.0, 0.95, 0.8),
	"HEADSHOT": Color(1.0, 0.3, 0.25),
	"DOUBLE KILL": Color(0.45, 0.7, 1.0),
	"TRIPLE KILL": Color(0.75, 0.45, 1.0),
	"MULTI KILL": Color(1.0, 0.6, 0.2),
	"ELIMINATION": Color(1.0, 0.85, 0.35),
}

## Artwork sequences: names are files in assets/kill_fx/. Frames play in order; the last one is held.
const FX_SEQUENCES := {
	"FIRST KILL": ["fk_1", "fk_2", "fk_3", "fk_4"],
	"KILL": ["kill_badge_1", "kill_badge_2", "kill_badge_3", "kill_badge_4", "kill_badge_5"],
	"HEADSHOT": ["headshot_1", "headshot_2", "headshot_3", "headshot_4", "headshot_5", "headshot_6"],
	"DOUBLE KILL": ["dk_1", "dk_2", "dk_3", "dk_4"],
	"TRIPLE KILL": ["tk_1", "tk_2", "tk_3", "tk_4"],
	"MULTI KILL": ["mk_1", "mk_2", "mk_3", "mk_4"],
	"ELIMINATION": ["ek_1", "ek_2", "ek_3", "ek_4"],
}

## Where the banner centre sits inside each cropped frame (pixels in the file).
const ANCHORS := {
	"fk_1": Vector2(110, 110),
	"fk_2": Vector2(110, 110),
	"fk_3": Vector2(157, 47),
	"fk_4": Vector2(167, 79),
	"dk_1": Vector2(110, 110),
	"dk_2": Vector2(110, 110),
	"dk_3": Vector2(157, 44),
	"dk_4": Vector2(167, 80),
	"tk_1": Vector2(110, 110),
	"tk_2": Vector2(110, 110),
	"tk_3": Vector2(157, 43),
	"tk_4": Vector2(167, 74),
	"mk_1": Vector2(110, 110),
	"mk_2": Vector2(110, 110),
	"mk_3": Vector2(158, 53),
	"mk_4": Vector2(168, 94),
	"ek_1": Vector2(110, 110),
	"ek_2": Vector2(110, 110),
	"ek_3": Vector2(155, 43),
	"ek_4": Vector2(177, 79)
}

const FX_FRAME_TIME := 0.09     # seconds per artwork frame
const FX_SCALE_MINE := 0.95     # your own kills: big banner
const FX_SCALE_OTHER := 0.92    # other players' kills: smaller banner

var items: Array = []
var _font: Font
var _fx: Dictionary = {}        # popup name -> Array of {tex, anchor}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_load_fx()

func _load_fx() -> void:
	for key in FX_SEQUENCES.keys():
		var frames: Array = []
		for fname in FX_SEQUENCES[key]:
			var path := "res://assets/kill_fx/%s.png" % str(fname)
			if ResourceLoader.exists(path):
				var tex: Texture2D = load(path)
				var anchor: Vector2 = ANCHORS.get(str(fname), Vector2(tex.get_width() * 0.5, tex.get_height() * 0.5))
				frames.append({"tex": tex, "anchor": anchor})
		_fx[key] = frames

## The artwork frame for a popup of this age: {tex, anchor}, or {} when there is no artwork.
func _fx_frame(main: String, age: float) -> Dictionary:
	var frames: Array = _fx.get(main, [])
	if frames.is_empty():
		return {}
	var idx := mini(int(age / FX_FRAME_TIME), frames.size() - 1)
	return frames[idx]

func show_kill(killer: String, victim: String, notice: String, hs: bool, mine: bool, wid := "") -> void:
	if not Global.kill_notices:
		return
	if not mine and notice == "KILL" and not hs:
		return
	var col: Color = COLORS.get(notice, COLORS["KILL"])
	items.push_front({"main": notice, "sub": "%s  >  %s" % [killer, victim], "hs": hs, "col": col,
		"mine": mine, "age": 0.0, "life": 2.6 if mine else 1.6, "wid": wid})
	while items.size() > 4:
		items.pop_back()

func _process(delta: float) -> void:
	for it in items:
		it["age"] = float(it["age"]) + delta
	while not items.is_empty() and float(items.back()["age"]) > float(items.back()["life"]):
		items.pop_back()
	if not items.is_empty():
		queue_redraw()

func _draw() -> void:
	var s := size
	var y := s.y * Global.kill_pos
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var age: float = it["age"]
		var life: float = it["life"]
		var mine: bool = it["mine"]
		var col: Color = it["col"]
		var a := clampf((life - age) / 0.5, 0.0, 1.0)
		var pop := 1.0 + 0.6 * maxf(0.0, 1.0 - age / 0.18)
		var main: String = it["main"]
		var base_sc: float = (FX_SCALE_MINE * Global.kill_size_mine) if mine else (FX_SCALE_OTHER * Global.kill_size_other)
		var fs := int(round((72.0 if mine else 50.0) * (Global.kill_size_mine if mine else Global.kill_size_other)))
		var base := Vector2(s.x * 0.5, y + float(i) * (125.0 if mine else 115.0))
		if mine and age < 0.6:
			draw_arc(base + Vector2(0, -18), 40.0 + age * 260.0, 0.0, TAU, 40,
				Color(col.r, col.g, col.b, a * 0.5 * (1.0 - age / 0.6)), 3.0)
		var sub_y: float = base.y + (52.0 if mine else 50.0) * base_sc
		var frame: Dictionary = _fx_frame(main, age)
		if not frame.is_empty():
			var tex: Texture2D = frame["tex"]
			var anchor: Vector2 = frame["anchor"]
			var sc: float = base_sc * pop
			var px := Vector2(tex.get_width(), tex.get_height()) * sc
			draw_texture_rect(tex, Rect2(base - anchor * sc, px), false, Color(1, 1, 1, a))
		else:
			draw_set_transform(base, 0.0, Vector2(pop, pop))
			var w := _font.get_string_size(main, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(_font, Vector2(-w * 0.5 + 2, 2), main, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7 * a))
			draw_string(_font, Vector2(-w * 0.5, 0), main, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.r, col.g, col.b, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var sub: String = it["sub"]
		var sw := _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var wid: String = str(it.get("wid", ""))
		var gk := 0.45 if mine else 0.32
		var gw := GunIcon.icon_width(wid) * gk
		var total := sw + 10.0 + gw
		draw_string(_font, Vector2(s.x * 0.5 - total * 0.5, sub_y), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.9, 0.93, 1.0, a))
		if wid != "":
			GunIcon.draw_gun(self, wid, Vector2(s.x * 0.5 - total * 0.5 + sw + 10.0, sub_y - 7.0 - 20.0 * gk), gk, a)
		if bool(it["hs"]) and main != "HEADSHOT":
			draw_string(_font, Vector2(s.x * 0.5 - 40, sub_y + 22.0), "HEADSHOT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.35, 0.3, a))
