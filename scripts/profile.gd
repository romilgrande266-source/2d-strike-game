extends Node
## Local player profile (autoload "Profile"): coins, owned items, equipped skins,
## character choice and on-screen button layouts. Saved to user://profile.json.

const Catalog = preload("res://scripts/catalog.gd")
const PATH := "user://profile.json"
const START_COINS := 1000
## Offline rank tiers: name and the points needed to reach it.
const RANK_TIERS := [["Recruit", 0], ["Private", 100], ["Specialist", 250], ["Sergeant", 450], ["Lieutenant", 700], ["Captain", 1000], ["Major", 1400], ["Colonel", 1900], ["Legend", 2500]]

var coins := START_COINS
var _dirty := false   # coins changed since the last write (see flush)
var owned: Array = []
var gun_equip: Dictionary = {}
var killfx_equip := ""   # the kill effect shown on your kills
var outfit_equip: Dictionary = {"CT": "", "T": ""}
var char_pick: Dictionary = {"CT": "ct_ghost", "T": "t_jackal"}
var palette_pick: Dictionary = {"CT": 0, "T": 0}
var token := ""
var layouts: Dictionary = {}
## Offline rank only. Online rank will be stored separately and verified by a server.
var rank_offline: Dictionary = {"points": 0, "wins": 0, "losses": 0, "kills": 0, "deaths": 0, "matches": []}
var practice: Dictionary = {"sessions": 0, "shots": 0, "hits": 0, "kills": 0}

func _ready() -> void:
	load_profile()
	if token == "":
		token = "%08x%08x" % [randi(), randi()]
		save_profile()

func _read_json(p: String):
	if not FileAccess.file_exists(p):
		return null
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed

func load_profile() -> void:
	# The main file first; if it is missing or damaged, fall back to the last good backup.
	var data = _read_json(PATH)
	if not (data is Dictionary):
		data = _read_json(PATH + ".bak")
	if not (data is Dictionary):
		return
	coins = int(data.get("coins", START_COINS))
	if data.get("owned") is Array:
		owned = data.owned
	if data.get("gun_equip") is Dictionary:
		gun_equip = data.gun_equip
	if data.get("killfx_equip") is String:
		killfx_equip = str(data.killfx_equip)
	if data.get("outfit_equip") is Dictionary:
		outfit_equip = data.outfit_equip
	if data.get("char_pick") is Dictionary:
		char_pick = data.char_pick
	if data.get("palette_pick") is Dictionary:
		palette_pick = data.palette_pick
	if data.get("layouts") is Dictionary:
		layouts = data.layouts
	if data.get("rank_offline") is Dictionary:
		rank_offline = _merge_rank(data.rank_offline)
	if data.get("practice") is Dictionary:
		practice = _merge_practice(data.practice)
	token = str(data.get("token", ""))

func _merge_rank(d: Dictionary) -> Dictionary:
	var out := {"points": int(d.get("points", 0)), "wins": int(d.get("wins", 0)), "losses": int(d.get("losses", 0)),
		"kills": int(d.get("kills", 0)), "deaths": int(d.get("deaths", 0)), "matches": []}
	if d.get("matches") is Array:
		out.matches = d.matches
	return out

func _merge_practice(d: Dictionary) -> Dictionary:
	return {"sessions": int(d.get("sessions", 0)), "shots": int(d.get("shots", 0)),
		"hits": int(d.get("hits", 0)), "kills": int(d.get("kills", 0))}

func save_profile() -> void:
	_dirty = false
	var data := {"coins": coins, "owned": owned, "gun_equip": gun_equip, "outfit_equip": outfit_equip, "killfx_equip": killfx_equip,
		"char_pick": char_pick, "palette_pick": palette_pick, "token": token, "layouts": layouts,
		"rank_offline": rank_offline, "practice": practice}
	var text := JSON.stringify(data, "  ")
	# Write a temp file, check it reads back, then swap it in and keep the previous file as .bak.
	# A crash or a full disk in the middle can therefore never leave the only copy half written.
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text)
	f.close()
	if _read_json(tmp) == null:
		DirAccess.remove_absolute(tmp)
		return
	if FileAccess.file_exists(PATH):
		DirAccess.copy_absolute(PATH, PATH + ".bak")
		DirAccess.remove_absolute(PATH)
	DirAccess.rename_absolute(tmp, PATH)

func rank_tier_index() -> int:
	var idx := 0
	for i in range(RANK_TIERS.size()):
		if int(rank_offline.points) >= int(RANK_TIERS[i][1]):
			idx = i
	return idx

func rank_tier_name() -> String:
	return str(RANK_TIERS[rank_tier_index()][0])

## Records one finished OFFLINE ranked match. Returns what changed so the screens can show it.
func record_rank_match(won: bool, drew: bool, kills_n: int, deaths_n: int, mode_name: String, map_idx: int, difficulty_i: int) -> Dictionary:
	var before := rank_tier_index()
	var mult: float = [0.5, 1.0, 1.5, 2.0][clampi(difficulty_i, 0, 3)]
	var gain := 0
	if won:
		gain = int(round(25.0 * mult)) + mini(kills_n, 10)
		rank_offline.wins = int(rank_offline.wins) + 1
	elif drew:
		gain = 0
	else:
		gain = -int(round(15.0 * mult))
		rank_offline.losses = int(rank_offline.losses) + 1
	rank_offline.points = maxi(0, int(rank_offline.points) + gain)
	rank_offline.kills = int(rank_offline.kills) + kills_n
	rank_offline.deaths = int(rank_offline.deaths) + deaths_n
	var result := "WIN" if won else ("DRAW" if drew else "LOSS")
	var m: Array = rank_offline.matches
	m.push_front({"date": Time.get_date_string_from_system(), "result": result, "gain": gain,
		"kills": kills_n, "deaths": deaths_n, "mode": mode_name, "map": map_idx, "difficulty": difficulty_i})
	while m.size() > 50:
		m.pop_back()
	rank_offline.matches = m
	var after := rank_tier_index()
	var reward := (300 if won else (150 if drew else 100)) + (500 if after > before else 0)
	coins += reward
	save_profile()
	return {"gain": gain, "tier": rank_tier_name(), "tier_up": after > before, "coins": reward, "result": result}

## Adds one finished practice session to the saved practice statistics.
func commit_practice(shots_n: int, hits_n: int, kills_n: int) -> void:
	practice.sessions = int(practice.sessions) + 1
	practice.shots = int(practice.shots) + shots_n
	practice.hits = int(practice.hits) + hits_n
	practice.kills = int(practice.kills) + kills_n
	save_profile()

## Clears every saved HUD and button layout, so the defaults apply again.
func reset_layouts() -> void:
	layouts = {}
	save_profile()

func add_coins(n: int) -> void:
	coins += n
	# Not written here: a save is a slow file write, and kills happen mid-fight, which made
	# the game stall and the kill voice lag. flush() writes it at match end, on pause or exit.
	_dirty = true

## Writes pending coin changes now.
func flush() -> void:
	if _dirty:
		save_profile()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		flush()

func _exit_tree() -> void:
	flush()

func has_item(id: String) -> bool:
	return owned.has(id)

func buy(item: Dictionary) -> bool:
	var id := str(item.id)
	if has_item(id) or coins < int(item.price):
		return false
	coins -= int(item.price)
	owned.append(id)
	save_profile()
	return true

## Equips a gun skin (on its weapon) or an outfit (on the given side).
func equip(item: Dictionary, side: String) -> void:
	if str(item.kind) == "killfx":
		killfx_equip = str(item.id)
		save_profile()
		return
	if str(item.kind) == "gun":
		gun_equip[str(item.wid)] = str(item.id)
	else:
		outfit_equip[side] = str(item.id)
	save_profile()

func unequip(item: Dictionary, side: String) -> void:
	if str(item.kind) == "killfx":
		if killfx_equip == str(item.id):
			killfx_equip = ""
		save_profile()
		return
	if str(item.kind) == "gun":
		gun_equip.erase(str(item.wid))
	else:
		if str(outfit_equip.get(side, "")) == str(item.id):
			outfit_equip[side] = ""
	save_profile()

func look_for(team: String) -> Dictionary:
	var lk: Dictionary = Catalog.make_look(team, str(char_pick[team]), int(palette_pick[team]), str(outfit_equip[team]), gun_equip)
	lk["killfx"] = killfx_equip  # sent with the look, so every player's kill effect is known to all peers
	return lk

func layout_key() -> String:
	var base := "mp" if Net.is_online() else "offline"
	return "3d_" + base if Global.view_3d else base

func get_layout(key: String) -> Dictionary:
	var d = layouts.get(key, {})
	return d if d is Dictionary else {}

func set_layout(key: String, d: Dictionary) -> void:
	layouts[key] = d
	save_profile()
