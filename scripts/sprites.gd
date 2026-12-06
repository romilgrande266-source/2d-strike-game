extends RefCounted
## Sprites sliced from the 2D Strike art sheet and stored in res://assets/sprites
## (the full list is in assets/sprites/sprites_manifest.json). tex() returns null when a
## file is missing, so every caller keeps the code-drawn art it already had as a fallback.

const ROOT := "res://assets/sprites/"

## Buy menu picture for the equipment ids. Guns use their own sprite (weapons/s2_<id>.png).
const BUY_ART := {
	"armor": "items/armor_vest.png",
	"kit": "icons/defuse_kit.png",
	"he": "items/grenade_frag.png",
	"smoke": "items/grenade_smoke.png",
	"flash": "items/grenade_flash.png",
	"molotov": "items/molotov.png",
}

## Button labels that have a matching 3D-style button on sheet 1. Only labels whose meaning
## the art shows are listed, so a button never shows a picture that says something else.
const BUTTON_ART := {
	"PLAY (OFFLINE)": "ui/btn_play.png",
	"WIFI MULTIPLAYER": "ui/btn_multiplayer.png",
	"LOADOUT & SHOP": "ui/btn_shop.png",
	"SETTINGS": "ui/btn_settings.png",
	"QUIT": "ui/btn_exit.png",
	"BACK": "ui/btn_back.png",
	"CANCEL": "ui/btn_cancel.png",
	"OK": "ui/btn_ok.png",
}

## Rarity 0..3 (Common, Rare, Epic, Legendary) shown as rank chevrons and medals.
const RARITY_BADGE := [
	"rank/chevron_blue.png",
	"rank/chevron_gold.png",
	"rank/medal_blue_star.png",
	"rank/medal_gold_star.png",
]

## The five rifle skin pictures on the art sheet, in file order (weapons/skins/s2_skin_01..05),
## with the hue of each: red, gold, pink, green and a pale blue sniper.
const SKIN_HUES := [0.0, 0.11, 0.9, 0.3, 0.6]

## Guns that get a rifle skin picture (see skin_for_colour).
const SKIN_GUNS := ["ak47", "m4a1", "famas", "galil", "aug", "sg553", "awp", "scout", "g3sg1"]

## Tracer streaks on the art sheet (ammo/ammo_22..28), in file order, with their hues.
const STREAK_HUES := [0.11, 0.0, 0.6, 0.75, 0.07, 0.3, 0.37]

static var _cache: Dictionary = {}

## Texture for a path relative to assets/sprites, e.g. "items/grenade_frag.png". Null if missing.
static func tex(rel: String) -> Texture2D:
	if _cache.has(rel):
		return _cache[rel]
	var t: Texture2D = null
	var path := ROOT + rel
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_cache[rel] = t
	return t

## Frames 1..n of a numbered sequence, e.g. seq("fx/fire_frame_%02d.png", 7). Missing frames are skipped.
static func seq(pattern: String, n: int) -> Array:
	var out: Array = []
	for i in range(1, n + 1):
		var t := tex(pattern % i)
		if t != null:
			out.append(t)
	return out

## One texture as a one-item array, or an empty array when the file is missing.
static func one(rel: String) -> Array:
	var t := tex(rel)
	return [] if t == null else [t]

## Picture for a buy menu button: the equipment art, or the gun's own sprite. Null if missing.
static func buy_icon(id: String) -> Texture2D:
	if BUY_ART.has(id):
		return tex(str(BUY_ART[id]))
	return tex("weapons/s2_%s.png" % id)

## 3D-style button art for a label that has one (see BUTTON_ART), else null.
static func button_art(label: String) -> Texture2D:
	if not BUTTON_ART.has(label):
		return null
	return tex(str(BUTTON_ART[label]))

## Rank chevron or medal for a rarity from 0 (Common) to 3 (Legendary).
static func rarity_badge(rarity: int) -> Texture2D:
	return tex(str(RARITY_BADGE[clampi(rarity, 0, RARITY_BADGE.size() - 1)]))

## Rifle skin picture whose colour is closest to col. Pale or grey colours use the sniper skin.
static func skin_for_colour(col: Color) -> Texture2D:
	if col.s < 0.2:
		return tex("weapons/skins/s2_skin_05.png")
	return tex("weapons/skins/s2_skin_%02d.png" % (_closest_hue(col.h, SKIN_HUES) + 1))

## Tracer streak (ammo/ammo_22..28) whose hue is closest to col.
static func streak_for_colour(col: Color) -> Texture2D:
	return tex("ammo/ammo_%02d.png" % (_closest_hue(col.h, STREAK_HUES) + 22))

## Index of the hue in hues that is closest to h, going round the colour wheel.
static func _closest_hue(h: float, hues: Array) -> int:
	var best := 0
	var best_d := 2.0
	for i in range(hues.size()):
		var d := absf(h - float(hues[i]))
		d = minf(d, 1.0 - d)
		if d < best_d:
			best_d = d
			best = i
	return best
