extends RefCounted
## Static content: characters, outfits, gun skins, rarity, bot rosters and daily offers.

const RARITY_NAMES := ["Common", "Rare", "Epic", "Legendary"]
const RARITY_COLORS := [Color(0.78, 0.8, 0.84), Color(0.38, 0.62, 1.0), Color(0.72, 0.42, 0.98), Color(1.0, 0.76, 0.14)]
const RARITY_PRICE := [300, 800, 1800, 3500]
const DAILY_PRICE_FACTOR := 0.7
const DAILY_COUNT := 4

const CT_NAMES := ["Viper", "Hawk", "Ghost", "Raptor", "Falcon", "Nova", "Titan", "Echo"]
const T_NAMES := ["Jackal", "Cobra", "Wolf", "Reaper", "Blaze", "Rogue", "Havoc", "Storm"]
const PALETTE_NAMES := ["Classic", "Alt A", "Alt B", "Alt C"]
const PALETTES := {
	"CT": [Color(0.22, 0.42, 0.86), Color(0.2, 0.62, 0.56), Color(0.4, 0.34, 0.8), Color(0.42, 0.48, 0.56)],
	"T": [Color(0.86, 0.5, 0.17), Color(0.72, 0.22, 0.2), Color(0.62, 0.5, 0.2), Color(0.42, 0.38, 0.34)],
}
const ACC_COLORS := {
	"visor": Color(0.35, 0.95, 1.0), "helmet": Color(0.7, 0.72, 0.76), "cap": Color(0.3, 0.36, 0.22),
	"mask": Color(0.08, 0.08, 0.1), "bandana": Color(0.75, 0.1, 0.1), "beard": Color(0.25, 0.17, 0.1),
}
const CHARACTERS := {
	"CT": [
		{"id": "ct_ghost", "name": "Ghost", "acc": "visor", "desc": "Balanced operator with a visor HUD. Reliable in any fight."},
		{"id": "ct_viper", "name": "Viper", "acc": "helmet", "desc": "Heavy assault helmet. Holds angles and absorbs pushes."},
		{"id": "ct_hawk", "name": "Hawk", "acc": "cap", "desc": "Light recon in a field cap. Fast to rotate and flank."},
		{"id": "ct_titan", "name": "Titan", "acc": "mask", "desc": "Breacher in a balaclava. Clears corners first."},
	],
	"T": [
		{"id": "t_jackal", "name": "Jackal", "acc": "bandana", "desc": "Scavenger with a red bandana. Quick to push a site."},
		{"id": "t_cobra", "name": "Cobra", "acc": "mask", "desc": "Stealth operator in a black mask. Moves quietly."},
		{"id": "t_wolf", "name": "Wolf", "acc": "beard", "desc": "Bearded veteran. Calm under fire and good at planting."},
		{"id": "t_reaper", "name": "Reaper", "acc": "helmet", "desc": "Armoured heavy with a dark helmet. Holds the bomb under pressure."},
	],
}
const OUTFITS := [
	{"id": "o_t_desert", "team": "T", "name": "Desert Raid", "rarity": 0, "body": Color(0.8, 0.62, 0.36)},
	{"id": "o_t_urban", "team": "T", "name": "Urban Ops", "rarity": 1, "body": Color(0.42, 0.46, 0.5)},
	{"id": "o_t_black", "team": "T", "name": "Black Market", "rarity": 2, "body": Color(0.12, 0.12, 0.14)},
	{"id": "o_ct_wood", "team": "CT", "name": "Woodland", "rarity": 0, "body": Color(0.36, 0.46, 0.3)},
	{"id": "o_ct_night", "team": "CT", "name": "Night Recon", "rarity": 1, "body": Color(0.14, 0.18, 0.3)},
	{"id": "o_ct_snow", "team": "CT", "name": "Snow Ops", "rarity": 2, "body": Color(0.86, 0.9, 0.95)},
	{"id": "o_sp_gold", "team": "*", "name": "Gold Plated", "rarity": 3, "body": Color(0.95, 0.75, 0.2)},
	{"id": "o_sp_neon", "team": "*", "name": "Neon Ghost", "rarity": 2, "body": Color(0.1, 0.9, 0.85)},
	{"id": "o_sp_lava", "team": "*", "name": "Lava Core", "rarity": 3, "body": Color(0.95, 0.3, 0.1)},
]
const GUN_SKINS := [
	{"id": "g_ak_redline", "wid": "ak47", "name": "Red Line", "rarity": 1, "col": Color(0.55, 0.12, 0.1), "fur": Color(0.6, 0.35, 0.15), "tracer": Color(1, 0.4, 0.3, 0.95)},
	{"id": "g_ak_serpent", "wid": "ak47", "name": "Fire Serpent", "rarity": 2, "col": Color(0.9, 0.4, 0.1), "fur": Color(0.2, 0.12, 0.08), "tracer": Color(1, 0.6, 0.2, 1)},
	{"id": "g_ak_gold", "wid": "ak47", "name": "Gold Rush", "rarity": 3, "col": Color(0.95, 0.78, 0.25), "fur": Color(0.85, 0.6, 0.2), "tracer": Color(1, 0.9, 0.4, 1)},
	{"id": "g_m4_silver", "wid": "m4a1", "name": "Silver Ghost", "rarity": 0, "col": Color(0.7, 0.72, 0.78), "fur": Color(0.3, 0.3, 0.34), "tracer": Color(0.9, 0.95, 1, 0.95)},
	{"id": "g_m4_hotrod", "wid": "m4a1", "name": "Hot Rod", "rarity": 1, "col": Color(0.85, 0.2, 0.15), "fur": Color(0.12, 0.12, 0.14), "tracer": Color(1, 0.5, 0.4, 0.95)},
	{"id": "g_m4_cyber", "wid": "m4a1", "name": "Cyber", "rarity": 2, "col": Color(0.1, 0.85, 0.9), "fur": Color(0.1, 0.1, 0.2), "tracer": Color(0.4, 1, 1, 1)},
	{"id": "g_awp_camo", "wid": "awp", "name": "Woodland Sniper", "rarity": 1, "col": Color(0.3, 0.42, 0.25), "fur": Color(0.2, 0.25, 0.15), "tracer": Color(0.6, 1, 0.6, 1)},
	{"id": "g_awp_frost", "wid": "awp", "name": "Frost Wing", "rarity": 2, "col": Color(0.85, 0.9, 0.98), "fur": Color(0.15, 0.2, 0.3), "tracer": Color(0.5, 0.9, 1, 1)},
	{"id": "g_awp_dragon", "wid": "awp", "name": "Dragon Lore", "rarity": 3, "col": Color(0.85, 0.55, 0.15), "fur": Color(0.2, 0.1, 0.05), "tracer": Color(1, 0.7, 0.2, 1)},
	{"id": "g_de_blaze", "wid": "deagle", "name": "Blaze", "rarity": 1, "col": Color(0.9, 0.5, 0.15), "fur": Color(0.2, 0.1, 0.05), "tracer": Color(1, 0.6, 0.2, 0.95)},
	{"id": "g_de_sapphire", "wid": "deagle", "name": "Sapphire", "rarity": 2, "col": Color(0.2, 0.45, 0.95), "fur": Color(0.1, 0.12, 0.25), "tracer": Color(0.5, 0.7, 1, 1)},
	{"id": "g_kn_blood", "wid": "knife", "name": "Bloodied", "rarity": 1, "col": Color(0.7, 0.12, 0.12), "fur": Color(0.15, 0.05, 0.05), "tracer": Color(0, 0, 0, 0)},
	{"id": "g_kn_crystal", "wid": "knife", "name": "Crystal", "rarity": 2, "col": Color(0.6, 0.95, 1), "fur": Color(0.2, 0.3, 0.4), "tracer": Color(0, 0, 0, 0)},
	{"id": "g_kn_gold", "wid": "knife", "name": "Gold Blade", "rarity": 3, "col": Color(1, 0.85, 0.3), "fur": Color(0.3, 0.2, 0.05), "tracer": Color(0, 0, 0, 0)},
	# ---- Skins for the rest of the guns (2 per gun) ----
	{"id": "g_glock_fade", "wid": "glock", "name": "Aurora", "rarity": 2, "col": Color(0.9, 0.45, 0.75), "fur": Color(0.25, 0.1, 0.3), "tracer": Color(1, 0.6, 0.85, 1)},
	{"id": "g_glock_wasteland", "wid": "glock", "name": "Dust Storm", "rarity": 1, "col": Color(0.72, 0.6, 0.38), "fur": Color(0.35, 0.28, 0.15), "tracer": Color(1, 0.85, 0.5, 0.9)},
	{"id": "g_usp_orion", "wid": "usp", "name": "Stormcloud", "rarity": 2, "col": Color(0.25, 0.3, 0.45), "fur": Color(0.1, 0.1, 0.15), "tracer": Color(0.6, 0.8, 1, 1)},
	{"id": "g_usp_torque", "wid": "usp", "name": "Lightning", "rarity": 1, "col": Color(0.9, 0.85, 0.2), "fur": Color(0.12, 0.12, 0.12), "tracer": Color(1, 0.95, 0.5, 0.9)},
	{"id": "g_p250_dune", "wid": "p250", "name": "Sandstorm", "rarity": 0, "col": Color(0.85, 0.75, 0.55), "fur": Color(0.45, 0.35, 0.2), "tracer": Color(1, 0.9, 0.6, 0.9)},
	{"id": "g_p250_hive", "wid": "p250", "name": "Sunbreak", "rarity": 2, "col": Color(0.95, 0.8, 0.15), "fur": Color(0.12, 0.1, 0.08), "tracer": Color(1, 0.9, 0.4, 1)},
	{"id": "g_fs_forest", "wid": "fiveseven", "name": "Rainfall", "rarity": 0, "col": Color(0.4, 0.45, 0.3), "fur": Color(0.2, 0.22, 0.15), "tracer": Color(0.7, 1, 0.7, 0.9)},
	{"id": "g_fs_neon", "wid": "fiveseven", "name": "Tempest", "rarity": 3, "col": Color(0.6, 0.2, 1), "fur": Color(0.1, 0.05, 0.15), "tracer": Color(0.8, 0.5, 1, 1)},
	{"id": "g_mp5_ocean", "wid": "mp5", "name": "Sea Surge", "rarity": 1, "col": Color(0.3, 0.6, 0.7), "fur": Color(0.1, 0.2, 0.25), "tracer": Color(0.5, 0.9, 1, 0.9)},
	{"id": "g_mp5_pulse", "wid": "mp5", "name": "Monsoon", "rarity": 2, "col": Color(0.2, 0.9, 0.4), "fur": Color(0.05, 0.15, 0.08), "tracer": Color(0.5, 1, 0.6, 1)},
	{"id": "g_ump_carbon", "wid": "ump45", "name": "Overcast", "rarity": 0, "col": Color(0.3, 0.3, 0.32), "fur": Color(0.45, 0.45, 0.48), "tracer": Color(1, 0.9, 0.6, 0.85)},
	{"id": "g_ump_bloodrush", "wid": "ump45", "name": "Red Sky", "rarity": 2, "col": Color(0.65, 0.05, 0.2), "fur": Color(0.1, 0.05, 0.05), "tracer": Color(1, 0.3, 0.4, 1)},
	{"id": "g_p90_ashwood", "wid": "p90", "name": "Mudslide", "rarity": 1, "col": Color(0.55, 0.45, 0.3), "fur": Color(0.3, 0.22, 0.12), "tracer": Color(1, 0.9, 0.5, 0.85)},
	{"id": "g_p90_thunder", "wid": "p90", "name": "Thunderstrike", "rarity": 3, "col": Color(0.9, 1, 0.2), "fur": Color(0.1, 0.12, 0.02), "tracer": Color(0.95, 1, 0.3, 1)},
	{"id": "g_mac_stencil", "wid": "mac10", "name": "Fog Bank", "rarity": 1, "col": Color(0.6, 0.6, 0.62), "fur": Color(0.15, 0.15, 0.15), "tracer": Color(0.9, 0.9, 1, 0.9)},
	{"id": "g_mac_toxic", "wid": "mac10", "name": "Acid Rain", "rarity": 2, "col": Color(0.4, 0.9, 0.1), "fur": Color(0.1, 0.2, 0.05), "tracer": Color(0.6, 1, 0.3, 1)},
	{"id": "g_sg_hunter", "wid": "shotgun", "name": "Landfall", "rarity": 0, "col": Color(0.5, 0.35, 0.2), "fur": Color(0.35, 0.2, 0.1), "tracer": Color(1, 0.8, 0.4, 0.7)},
	{"id": "g_sg_frostbite", "wid": "shotgun", "name": "Blizzard", "rarity": 2, "col": Color(0.7, 0.9, 1), "fur": Color(0.3, 0.4, 0.5), "tracer": Color(0.7, 0.9, 1, 0.8)},
	{"id": "g_nova_autumn", "wid": "nova", "name": "Heat Wave", "rarity": 1, "col": Color(0.7, 0.4, 0.15), "fur": Color(0.45, 0.25, 0.1), "tracer": Color(1, 0.6, 0.3, 0.7)},
	{"id": "g_nova_crest", "wid": "nova", "name": "Thunder Crown", "rarity": 3, "col": Color(0.3, 0.1, 0.5), "fur": Color(0.9, 0.75, 0.3), "tracer": Color(0.8, 0.6, 1, 0.8)},
	{"id": "g_xm_canopy", "wid": "xm1014", "name": "Rainforest", "rarity": 1, "col": Color(0.2, 0.4, 0.2), "fur": Color(0.45, 0.35, 0.2), "tracer": Color(0.7, 1, 0.5, 0.8)},
	{"id": "g_xm_chrome", "wid": "xm1014", "name": "Hail Storm", "rarity": 2, "col": Color(0.8, 0.82, 0.85), "fur": Color(0.25, 0.25, 0.28), "tracer": Color(0.9, 0.9, 1, 0.8)},
	{"id": "g_mag7_desert", "wid": "mag7", "name": "Dust Devil", "rarity": 0, "col": Color(0.85, 0.72, 0.45), "fur": Color(0.5, 0.4, 0.25), "tracer": Color(1, 0.85, 0.5, 0.8)},
	{"id": "g_mag7_blackout", "wid": "mag7", "name": "Dark Cyclone", "rarity": 2, "col": Color(0.05, 0.05, 0.07), "fur": Color(0.5, 0.1, 0.1), "tracer": Color(1, 0.3, 0.2, 0.8)},
	{"id": "g_famas_tiger", "wid": "famas", "name": "Savanna Storm", "rarity": 1, "col": Color(0.35, 0.3, 0.15), "fur": Color(0.15, 0.1, 0.05), "tracer": Color(1, 0.85, 0.4, 0.9)},
	{"id": "g_famas_cobalt", "wid": "famas", "name": "Cobalt Bolt", "rarity": 2, "col": Color(0.1, 0.25, 0.8), "fur": Color(0.05, 0.05, 0.2), "tracer": Color(0.4, 0.6, 1, 1)},
	{"id": "g_galil_camo", "wid": "galil", "name": "Sand Squall", "rarity": 1, "col": Color(0.7, 0.6, 0.4), "fur": Color(0.4, 0.3, 0.2), "tracer": Color(1, 0.9, 0.6, 0.9)},
	{"id": "g_galil_emerald", "wid": "galil", "name": "Emerald Gale", "rarity": 2, "col": Color(0.1, 0.6, 0.35), "fur": Color(0.05, 0.2, 0.12), "tracer": Color(0.5, 1, 0.7, 1)},
	{"id": "g_aug_storm", "wid": "aug", "name": "Storm Front", "rarity": 1, "col": Color(0.45, 0.55, 0.65), "fur": Color(0.15, 0.2, 0.25), "tracer": Color(0.7, 0.9, 1, 0.9)},
	{"id": "g_aug_crimson", "wid": "aug", "name": "Crimson Typhoon", "rarity": 3, "col": Color(0.6, 0.05, 0.1), "fur": Color(0.1, 0.05, 0.05), "tracer": Color(1, 0.2, 0.2, 1)},
	{"id": "g_sg553_sand", "wid": "sg553", "name": "Desert Wind", "rarity": 0, "col": Color(0.6, 0.5, 0.3), "fur": Color(0.3, 0.25, 0.15), "tracer": Color(1, 0.9, 0.6, 0.9)},
	{"id": "g_sg553_verdant", "wid": "sg553", "name": "Jade Gust", "rarity": 2, "col": Color(0.3, 0.7, 0.2), "fur": Color(0.1, 0.2, 0.1), "tracer": Color(0.6, 1, 0.5, 1)},
	{"id": "g_scout_lagoon", "wid": "scout", "name": "Coastal Gale", "rarity": 1, "col": Color(0.2, 0.7, 0.75), "fur": Color(0.08, 0.25, 0.3), "tracer": Color(0.6, 1, 1, 1)},
	{"id": "g_scout_obsidian", "wid": "scout", "name": "Obsidian Storm", "rarity": 2, "col": Color(0.1, 0.1, 0.12), "fur": Color(0.6, 0.1, 0.1), "tracer": Color(1, 0.4, 0.4, 1)},
	{"id": "g_g3_ambush", "wid": "g3sg1", "name": "Morning Mist", "rarity": 1, "col": Color(0.25, 0.35, 0.2), "fur": Color(0.3, 0.2, 0.1), "tracer": Color(0.6, 1, 0.6, 1)},
	{"id": "g_g3_violet", "wid": "g3sg1", "name": "Nightfall", "rarity": 3, "col": Color(0.5, 0.1, 0.35), "fur": Color(0.85, 0.8, 0.7), "tracer": Color(1, 0.5, 0.8, 1)},
]
const KILLFX := [
	{"id": "kfx_sakura_bloom", "name": "Sakura Bloom", "rarity": 0},
	{"id": "kfx_confetti_burst", "name": "Confetti Burst", "rarity": 0},
	{"id": "kfx_slime_splash", "name": "Slime Splash", "rarity": 1},
	{"id": "kfx_blue_flame", "name": "Blue Flame", "rarity": 1},
	{"id": "kfx_rainbow_prism", "name": "Rainbow Prism", "rarity": 2},
	{"id": "kfx_lightning_strike", "name": "Lightning Strike", "rarity": 2},
	{"id": "kfx_glitch_scan", "name": "Glitch Scan", "rarity": 2},
	{"id": "kfx_ice_shatter", "name": "Ice Shatter", "rarity": 2},
	{"id": "kfx_inferno_ring", "name": "Inferno Ring", "rarity": 3},
	{"id": "kfx_purple_vortex", "name": "Purple Vortex", "rarity": 3},
]
const GUN_FILTERS := [
	["glock", "GLOCK"], ["usp", "USP-S"], ["p250", "P250"], ["fiveseven", "FIVE-SEVEN"], ["deagle", "DEAGLE"],
	["mac10", "MAC-10"], ["ump45", "UMP-45"], ["mp5", "MP5"], ["p90", "P90"],
	["shotgun", "SHOTGUN"], ["nova", "NOVA"], ["xm1014", "XM1014"], ["mag7", "MAG-7"],
	["ak47", "AK-47"], ["m4a1", "M4A1"], ["famas", "FAMAS"], ["galil", "GALIL"], ["aug", "AUG"], ["sg553", "SG 553"],
	["awp", "AWP"], ["scout", "SCOUT"], ["g3sg1", "G3SG1"],
	["knife", "KNIFE"],
]

## Every purchasable item, with kind ("gun" or "outfit") and list price.
static func all_items() -> Array:
	var out: Array = []
	for g in GUN_SKINS:
		var d: Dictionary = g.duplicate()
		d["kind"] = "gun"
		d["price"] = RARITY_PRICE[int(g.rarity)]
		out.append(d)
	for o in OUTFITS:
		var e: Dictionary = o.duplicate()
		e["kind"] = "outfit"
		e["price"] = RARITY_PRICE[int(o.rarity)]
		out.append(e)
	for k in KILLFX:
		var kf: Dictionary = k.duplicate()
		kf["kind"] = "killfx"
		kf["price"] = RARITY_PRICE[int(k.rarity)]
		out.append(kf)
	return out

static func find(id: String) -> Dictionary:
	for d in all_items():
		if str(d.id) == id:
			return d
	return {}

## Featured items per calendar day, chosen deterministically from the date.
static func daily_offers(date_str: String) -> Array:
	var items := all_items()
	var rng := RandomNumberGenerator.new()
	rng.seed = date_str.hash()
	var picked: Array = []
	var guard := 0
	while picked.size() < DAILY_COUNT and guard < 500:
		guard += 1
		var id := str(items[rng.randi_range(0, items.size() - 1)].id)
		if not picked.has(id):
			picked.append(id)
	return picked

static func character_def(team: String, cid: String) -> Dictionary:
	var list: Array = CHARACTERS[team]
	for c in list:
		if str(c.id) == cid:
			return c
	return list[0]

## Full look for one soldier: character, palette, outfit and equipped gun skins.
static func make_look(team: String, cid: String, pal: int, outfit_id: String, gun_equip: Dictionary) -> Dictionary:
	var ch := character_def(team, cid)
	var pals: Array = PALETTES[team]
	var body: Color = pals[clampi(pal, 0, pals.size() - 1)]
	if outfit_id != "":
		var o := find(outfit_id)
		if not o.is_empty() and str(o.kind) == "outfit":
			body = o.body
	var gun := {}
	for wid in gun_equip.keys():
		var sk := find(str(gun_equip[wid]))
		if not sk.is_empty() and str(sk.kind) == "gun":
			gun[str(wid)] = {"col": sk.col, "fur": sk.fur, "tracer": sk.tracer}
	return {"id": ch.id, "name": ch.name, "body": body, "dark": body.darkened(0.45), "helm": body.darkened(0.3),
		"skin": Color(0.92, 0.74, 0.58), "acc": ch.acc, "acc_col": ACC_COLORS[str(ch.acc)], "gun": gun}

static func bot_look(team: String, rng: RandomNumberGenerator) -> Dictionary:
	var list: Array = CHARACTERS[team]
	var ch: Dictionary = list[rng.randi_range(0, list.size() - 1)]
	return make_look(team, str(ch.id), rng.randi_range(0, 3), "", {})

## Most players in an offline match (you included). Bots are capped at 9 so 10 players is the limit.
const MAX_PLAYERS := 10

## Team sizes for an offline match, {"CT": n, "T": m}. You are on player_team.
## Deathmatch and Arms Race: bot_count bots plus you, split as evenly as possible (the side
## only chooses the spawn area there). Team modes: with auto balance both sides get team_size;
## without it your side is you alone and the other side gets team_size bots.
## Offline side sizes from the AI bot setup. The bot count is the number of AI soldiers (1 to 9);
## the human is always one extra, so a match never has more than 10 soldiers.
##   Deathmatch / Arms Race: one free-for-all pool, split evenly between the two sides for spawns.
##   Team modes, auto balance on: the two sides differ by at most one soldier.
##   Team modes, auto balance off: every bot joins the enemy side and you stand alone.
static func offline_sizes(mode: String, bot_count: int, player_team: String, auto_balance: bool) -> Dictionary:
	var other := "T" if player_team == "CT" else "CT"
	var bots := clampi(bot_count, 1, MAX_PLAYERS - 1)
	var total := bots + 1
	if mode == "ffa" or mode == "arms" or auto_balance:
		var mine := int(ceil(total / 2.0))
		return {player_team: mine, other: total - mine}
	return {player_team: 1, other: bots}

## Builds the full player list for a match. Index in the result = actor index on
## every machine, so the host and clients always agree who is who.
## seats: [{peer, name, team, token, look: {CT: look, T: look}}]  (humans only)
static func make_roster(team_size: int, seats: Array, seed_val: int, bots: bool = true) -> Array:
	return make_roster_sized({"CT": team_size, "T": team_size}, seats, seed_val, bots)

## Same as make_roster, but each side can have its own size (AI bot setup, unequal teams).
## sizes: {"CT": n, "T": m}. Humans fill the first seats of their side, bots fill the rest.
static func make_roster_sized(sizes: Dictionary, seats: Array, seed_val: int, bots: bool = true) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var out: Array = []
	var used_names := {}
	for s in seats:
		used_names[str(s.name)] = true
	for team in ["CT", "T"]:
		var humans: Array = []
		for s in seats:
			if str(s.team) == team:
				humans.append(s)
		var pool: Array = (CT_NAMES if team == "CT" else T_NAMES).duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
		var team_size: int = int(sizes.get(team, 0))
		for i in range(maxi(team_size, humans.size())):
			if i < humans.size():
				var h: Dictionary = humans[i]
				var hl: Dictionary = h.look
				out.append({"team": team, "name": str(h.name), "peer": int(h.peer), "token": str(h.token), "look": hl[team]})
			elif bots and i < team_size:
				# names never repeat in one roster: a second lap through the pool gets a number
				var nm := str(pool[i % pool.size()])
				if i >= pool.size():
					nm = "%s %d" % [nm, i / pool.size() + 1]
				while used_names.has(nm):
					nm += "'"
				used_names[nm] = true
				out.append({"team": team, "name": nm, "peer": 0, "token": "", "look": bot_look(team, rng)})
	return out
