extends RefCounted
## Small side-view silhouettes of every weapon, drawn in code for the kill feed and the
## kill popups. Shapes are drawn in a 100 x 40 unit box facing right; the caller picks the
## scale and the top-left origin. Colours come from the weapon's own colours in WeaponDB.

const WeaponDB = preload("res://scripts/weapon_db.gd")
const Sprites = preload("res://scripts/sprites.gd")

const PISTOLS := ["glock", "usp", "p250", "fiveseven", "deagle"]
const SMGS := ["mp5", "ump45", "p90", "mac10"]
const SHOTGUNS := ["shotgun", "nova", "xm1014", "mag7"]
const RIFLES := ["ak47", "m4a1", "famas", "galil", "aug", "sg553"]
const SNIPERS := ["awp", "scout", "g3sg1"]

## Width in units of the drawn icon, so the caller can reserve room for it.
static func icon_width(wid: String) -> float:
	match _class_of(wid):
		"pistol": return 66.0
		"smg": return 88.0
		"shotgun", "rifle": return 100.0
		"sniper": return 104.0
		"knife": return 84.0
		"molotov": return 26.0
		"bomb": return 40.0
		"grenade": return 30.0
	return 100.0

static func _class_of(wid: String) -> String:
	if PISTOLS.has(wid):
		return "pistol"
	if SMGS.has(wid):
		return "smg"
	if SHOTGUNS.has(wid):
		return "shotgun"
	if RIFLES.has(wid):
		return "rifle"
	if SNIPERS.has(wid):
		return "sniper"
	match wid:
		"knife": return "knife"
		"molotov": return "molotov"
		"bomb": return "bomb"
		"he", "smoke", "flash": return "grenade"
	return "rifle"

## Art-sheet sprite used for a gun, grenade, molotov or C4 icon. Empty string = keep the drawing.
static func _sprite_path(wid: String) -> String:
	match wid:
		"he": return "items/grenade_frag.png"
		"smoke": return "items/grenade_smoke.png"
		"flash": return "items/grenade_flash.png"
		"molotov": return "items/molotov.png"
		"bomb": return "bomb/c4_pack.png"
	if PISTOLS.has(wid) or SMGS.has(wid) or SHOTGUNS.has(wid) or RIFLES.has(wid) or SNIPERS.has(wid):
		return "weapons/s2_%s.png" % wid
	return ""

## Draws the weapon. origin = top-left of the icon box, s = unit scale, alpha = fade (0..1).
static func draw_gun(ci: CanvasItem, wid: String, origin: Vector2, s: float, alpha: float = 1.0) -> void:
	var sp := _sprite_path(wid)
	if sp != "":
		var sprite_tex: Texture2D = Sprites.tex(sp)
		if sprite_tex != null:
			_draw_sprite(ci, sprite_tex, wid, origin, s, alpha)
			return
	var d: Dictionary = WeaponDB.WEAPONS.get(wid, {})
	var base: Color = d.get("color", Color(0.6, 0.6, 0.6))
	var fur: Color = d.get("furniture", Color(0.3, 0.3, 0.3))
	var c := base.lightened(0.3)
	var f := fur.lightened(0.15)
	c.a = alpha
	f.a = alpha
	ci.draw_set_transform(origin, 0.0, Vector2(s, s))
	match _class_of(wid):
		"pistol": _pistol(ci, c, f)
		"smg": _smg(ci, c, f)
		"shotgun": _shotgun(ci, c, f)
		"rifle": _rifle(ci, c, f)
		"sniper": _sniper(ci, c, f)
		"knife": _knife(ci, c, f)
		"grenade": _grenade(ci, c, f)
		"molotov": _molotov(ci, c, f)
		"bomb": _bomb(ci, Color(0.85, 0.15, 0.12, alpha), Color(0.1, 0.1, 0.1, alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Fits a sprite into the 40-unit-tall icon box, no wider than the width reserved for this item.
static func _draw_sprite(ci: CanvasItem, sprite_tex: Texture2D, wid: String, origin: Vector2, s: float, alpha: float) -> void:
	var sz := sprite_tex.get_size()
	var k := minf(40.0 / sz.y, icon_width(wid) / sz.x)
	var w := sz.x * k
	var h := sz.y * k
	ci.draw_set_transform(origin, 0.0, Vector2(s, s))
	ci.draw_texture_rect(sprite_tex, Rect2(0.0, (40.0 - h) * 0.5, w, h), false, Color(1, 1, 1, alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array(pts), col)

static func _pistol(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(0, 6, 62, 11), c)                      # slide
	ci.draw_rect(Rect2(56, 9, 8, 4), c.darkened(0.2))          # muzzle
	_poly(ci, [Vector2(14, 17), Vector2(30, 17), Vector2(25, 40), Vector2(12, 40)], f)  # grip

static func _smg(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(14, 4, 56, 12), c)                     # receiver
	ci.draw_rect(Rect2(68, 6, 20, 6), c.darkened(0.15))        # barrel
	_poly(ci, [Vector2(0, 6), Vector2(14, 4), Vector2(14, 16), Vector2(0, 14)], f)     # stock
	_poly(ci, [Vector2(38, 16), Vector2(48, 16), Vector2(44, 36), Vector2(34, 36)], f) # magazine
	_poly(ci, [Vector2(24, 16), Vector2(32, 16), Vector2(29, 30), Vector2(21, 30)], f) # grip

static func _shotgun(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(40, 4, 58, 6), c)                      # barrel
	ci.draw_rect(Rect2(20, 2, 26, 12), c)                     # receiver
	ci.draw_rect(Rect2(46, 10, 26, 6), f)                     # pump
	_poly(ci, [Vector2(0, 6), Vector2(20, 4), Vector2(20, 16), Vector2(0, 18)], f)     # stock
	_poly(ci, [Vector2(24, 14), Vector2(32, 14), Vector2(28, 32), Vector2(20, 32)], f) # grip

static func _rifle(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(14, 6, 62, 11), c)                     # receiver
	ci.draw_rect(Rect2(74, 8, 24, 5), c.darkened(0.15))        # barrel
	ci.draw_rect(Rect2(40, 3, 8, 3), c.darkened(0.1))          # sight
	_poly(ci, [Vector2(14, 6), Vector2(0, 4), Vector2(0, 16), Vector2(14, 17)], f)     # stock
	_poly(ci, [Vector2(38, 17), Vector2(49, 17), Vector2(45, 36), Vector2(34, 36)], f) # magazine
	_poly(ci, [Vector2(56, 17), Vector2(64, 17), Vector2(60, 30), Vector2(52, 30)], f) # grip

static func _sniper(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(20, 8, 66, 9), c)                      # body
	ci.draw_rect(Rect2(84, 9, 20, 5), c.darkened(0.15))        # barrel
	ci.draw_rect(Rect2(32, 1, 28, 7), f.darkened(0.2))         # scope
	_poly(ci, [Vector2(20, 9), Vector2(0, 7), Vector2(0, 18), Vector2(20, 17)], f)    # stock
	ci.draw_rect(Rect2(52, 17, 8, 9), f)                       # magazine
	_poly(ci, [Vector2(36, 17), Vector2(44, 17), Vector2(41, 30), Vector2(33, 30)], f) # grip

static func _knife(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(0, 12, 22, 9), f)                      # handle
	ci.draw_rect(Rect2(20, 10, 4, 13), f.darkened(0.2))        # guard
	_poly(ci, [Vector2(24, 11), Vector2(74, 11), Vector2(84, 16), Vector2(74, 21), Vector2(24, 21)], c)  # blade

static func _grenade(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_circle(Vector2(14, 22), 12.0, c)                  # body
	ci.draw_rect(Rect2(10, 6, 8, 6), f)                       # lever

static func _molotov(ci: CanvasItem, c: Color, f: Color) -> void:
	ci.draw_rect(Rect2(2, 14, 18, 22), c)                     # bottle
	ci.draw_rect(Rect2(8, 6, 6, 9), f)                        # neck
	ci.draw_rect(Rect2(10, 2, 4, 4), Color(1, 0.6, 0.2, c.a))  # rag flame

static func _bomb(ci: CanvasItem, red: Color, dark: Color) -> void:
	ci.draw_rect(Rect2(0, 8, 40, 24), red)                    # case
	ci.draw_rect(Rect2(4, 14, 32, 4), dark)                   # stripe
