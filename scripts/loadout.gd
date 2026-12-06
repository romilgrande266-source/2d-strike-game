extends Control
## Loadout screen: character selection per side (with colour options and a live preview)
## and the shop (gun skins, character skins, owned inventory, daily offers). All purchases
## and choices are saved on this device. No real money is involved.

signal closed

const Catalog = preload("res://scripts/catalog.gd")
const SoldierPreview = preload("res://scripts/soldier_preview.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const Sprites = preload("res://scripts/sprites.gd")

var _tab := "chars"
var _side := "CT"
var _char_sel := ""
var _pal := 0
var _shop := "guns"
var _wid := "ak47"
var _item: Dictionary = {}
var _body: VBoxContainer
var _coins: Label

func _ready() -> void:
	theme = Global.ui_theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.06, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(940, 0)
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	pc.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := Label.new()
	title.text = "LOADOUT & SHOP"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_coins = Label.new()
	_coins.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	head.add_child(_coins)
	var x := Button.new()
	x.text = "X"
	x.custom_minimum_size = Vector2(46, 46)
	x.pressed.connect(func(): closed.emit())
	head.add_child(x)
	var tabs := HBoxContainer.new()
	vb.add_child(tabs)
	tabs.add_child(_tab_button("CHARACTERS", "chars"))
	tabs.add_child(_tab_button("SHOP", "shop"))
	_body = VBoxContainer.new()
	var body_scroll := TouchScroll.new()
	body_scroll.custom_minimum_size = Vector2(0, 520)
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(body_scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(_body)
	visible = false

func _tab_button(text: String, id: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 44)
	b.pressed.connect(func():
		_tab = id
		_item = {}
		_rebuild())
	return b

func open() -> void:
	_tab = "chars"
	_side = "CT"
	_rebuild()

func _rebuild() -> void:
	_coins.text = "Coins: %d" % Profile.coins
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	if _tab == "chars":
		_build_chars()
	else:
		_build_shop()

# ------------------------------------------------------------ characters
func _build_chars() -> void:
	if _char_sel == "" or not _char_in_side(_char_sel):
		_char_sel = str(Profile.char_pick[_side])
	_pal = int(Profile.palette_pick[_side])
	var row := HBoxContainer.new()
	_body.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	row.add_child(left)
	var sides := HBoxContainer.new()
	left.add_child(sides)
	for s in ["CT", "T"]:
		var b := Button.new()
		b.text = "COUNTER-TERRORISTS" if s == "CT" else "TERRORISTS"
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_side = s
			_char_sel = ""
			_rebuild())
		sides.add_child(b)
	for ch in Catalog.CHARACTERS[_side]:
		var cb := Button.new()
		cb.text = "%s  -  %s" % [str(ch.name), str(ch.acc).to_upper()]
		cb.custom_minimum_size = Vector2(0, 46)
		if str(ch.id) == _char_sel:
			cb.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
		var cid := str(ch.id)
		cb.pressed.connect(func():
			_char_sel = cid
			_rebuild())
		left.add_child(cb)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(560, 0)
	row.add_child(right)
	var prev := SoldierPreview.new()
	prev.custom_minimum_size = Vector2(0, 250)
	prev.team = _side
	prev.look = Catalog.make_look(_side, _char_sel, _pal, str(Profile.outfit_equip[_side]), Profile.gun_equip)
	prev.pscale = 4.0
	right.add_child(prev)
	var ch_def := Catalog.character_def(_side, _char_sel)
	var name_l := Label.new()
	name_l.text = str(ch_def.name)
	name_l.add_theme_font_size_override("font_size", 28)
	right.add_child(name_l)
	var desc := Label.new()
	desc.text = str(ch_def.desc)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(desc)
	var pal_row := HBoxContainer.new()
	right.add_child(pal_row)
	var pal_cols: Array = Catalog.PALETTES[_side]
	for i in range(pal_cols.size()):
		var pb := Button.new()
		pb.text = ("[X] " if i == _pal else "") + Catalog.PALETTE_NAMES[i]
		pb.add_theme_color_override("font_color", pal_cols[i])
		pb.pressed.connect(func():
			_pal = i
			_rebuild())
		pal_row.add_child(pb)
	var pick := Button.new()
	var picked := str(Profile.char_pick[_side]) == _char_sel and int(Profile.palette_pick[_side]) == _pal
	pick.text = "SELECTED" if picked else "SELECT THIS CHARACTER"
	pick.disabled = picked
	pick.custom_minimum_size = Vector2(0, 52)
	pick.pressed.connect(func():
		Profile.char_pick[_side] = _char_sel
		Profile.palette_pick[_side] = _pal
		Profile.save_profile()
		_rebuild())
	right.add_child(pick)
	var outfit := str(Profile.outfit_equip[_side])
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Shop outfit %s is equipped and overrides these colours." % Catalog.find(outfit).get("name", "") if outfit != "" else "Tip: equip an outfit in the shop to override these colours."
	right.add_child(note)

func _char_in_side(cid: String) -> bool:
	for c in Catalog.CHARACTERS[_side]:
		if str(c.id) == cid:
			return true
	return false

# ------------------------------------------------------------------- shop
func _daily_ids() -> Array:
	return Catalog.daily_offers(Time.get_date_string_from_system())

func _price_of(it: Dictionary) -> int:
	var base := int(it.price)
	if _daily_ids().has(str(it.id)):
		return int(base * Catalog.DAILY_PRICE_FACTOR)
	return base

func _equipped(it: Dictionary) -> bool:
	if str(it.kind) == "killfx":
		return str(Profile.killfx_equip) == str(it.id)
	if str(it.kind) == "gun":
		return str(Profile.gun_equip.get(str(it.wid), "")) == str(it.id)
	return str(Profile.outfit_equip.get(_side, "")) == str(it.id)

func _build_shop() -> void:
	var top := HBoxContainer.new()
	_body.add_child(top)
	for pair in [["GUN SKINS", "guns"], ["CHARACTER SKINS", "outfits"], ["KILL EFFECTS", "killfx"], ["OWNED", "owned"]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mode: String = pair[1]
		b.pressed.connect(func():
			_shop = mode
			_item = {}
			_rebuild())
		if _shop == mode:
			b.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
		top.add_child(b)
	var filt := HFlowContainer.new()  # wraps onto several rows when there are many guns
	_body.add_child(filt)
	if _shop == "guns":
		for f in Catalog.GUN_FILTERS:
			var fb := Button.new()
			fb.text = str(f[1])
			var wid_f := str(f[0])
			if wid_f == _wid:
				fb.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
			fb.pressed.connect(func():
				_wid = wid_f
				_item = {}
				_rebuild())
			filt.add_child(fb)
	elif _shop == "outfits":
		for s in ["CT", "T"]:
			var sb := Button.new()
			sb.text = "Equip for %s" % ("CT" if s == "CT" else "T")
			if s == _side:
				sb.add_theme_color_override("font_color", Color(0.96, 0.63, 0.16))
			var side_v: String = s
			sb.pressed.connect(func():
				_side = side_v
				_item = {}
				_rebuild())
			filt.add_child(sb)
	var daily := HBoxContainer.new()
	_body.add_child(daily)
	var dl := Label.new()
	dl.text = "DAILY OFFERS (30% off):  "
	daily.add_child(dl)
	for id in _daily_ids():
		var d := Catalog.find(str(id))
		var db := Button.new()
		db.text = "%s  $%d" % [str(d.name), _price_of(d)]
		db.add_theme_color_override("font_color", Catalog.RARITY_COLORS[int(d.rarity)])
		var did := str(id)
		db.pressed.connect(func():
			_item = Catalog.find(did)
			_rebuild())
		daily.add_child(db)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(cols)
	var scroll := TouchScroll.new()
	scroll.custom_minimum_size = Vector2(470, 300)
	cols.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for it in _shop_items():
		var ib := Button.new()
		var st := "OWNED" if Profile.has_item(str(it.id)) else "$%d" % _price_of(it)
		if _equipped(it):
			st = "EQUIPPED"
		ib.text = "%s   [%s]   %s" % [str(it.name), Catalog.RARITY_NAMES[int(it.rarity)], st]
		ib.add_theme_color_override("font_color", Catalog.RARITY_COLORS[int(it.rarity)])
		ib.custom_minimum_size = Vector2(0, 40)
		ib.icon = Sprites.rarity_badge(int(it.rarity))
		ib.add_theme_constant_override("icon_max_width", 30)
		var iid := str(it.id)
		ib.pressed.connect(func():
			_item = Catalog.find(iid)
			_rebuild())
		list.add_child(ib)
	cols.add_child(_item_panel())

## Shop panel for a kill effect: a looping preview, name, price and buy / equip / unequip.
func _killfx_panel() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(400, 300)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kp: Control = load("res://scripts/killfx_preview.gd").new()
	kp.key = str(_item.id).trim_prefix("kfx_")
	kp.custom_minimum_size = Vector2(0, 200)
	box.add_child(kp)
	var nm := Label.new()
	nm.text = str(_item.name)
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", Catalog.RARITY_COLORS[int(_item.rarity)])
	box.add_child(nm)
	var price := _price_of(_item)
	var info := Label.new()
	info.text = "%s  |  KILL EFFECT  |  $%d" % [Catalog.RARITY_NAMES[int(_item.rarity)], price]
	box.add_child(info)
	var hint := Label.new()
	hint.text = "Plays where you kill a player or a bot."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var acts := HBoxContainer.new()
	box.add_child(acts)
	var it := _item
	if not Profile.has_item(str(it.id)):
		var buy := Button.new()
		buy.text = "BUY  ($%d)" % price
		buy.disabled = Profile.coins < price
		buy.custom_minimum_size = Vector2(200, 48)
		buy.pressed.connect(func():
			var priced := it.duplicate()
			priced["price"] = price
			if Profile.buy(priced):
				Sfx.play("buy")
			_rebuild())
		acts.add_child(buy)
	elif _equipped(it):
		var un := Button.new()
		un.text = "UNEQUIP"
		un.custom_minimum_size = Vector2(200, 48)
		un.pressed.connect(func():
			Profile.unequip(it, _side)
			_rebuild())
		acts.add_child(un)
	else:
		var eq := Button.new()
		eq.text = "EQUIP"
		eq.custom_minimum_size = Vector2(200, 48)
		eq.pressed.connect(func():
			Profile.equip(it, _side)
			_rebuild())
		acts.add_child(eq)
	return box

func _shop_items() -> Array:
	var out: Array = []
	for it in Catalog.all_items():
		if _shop == "guns" and str(it.kind) == "gun" and str(it.wid) == _wid:
			out.append(it)
		elif _shop == "outfits" and str(it.kind) == "outfit" and (str(it.team) == _side or str(it.team) == "*"):
			out.append(it)
		elif _shop == "killfx" and str(it.kind) == "killfx":
			out.append(it)
		elif _shop == "owned" and Profile.has_item(str(it.id)):
			out.append(it)
	return out

func _item_panel() -> Control:
	var box := VBoxContainer.new()
	if not _item.is_empty() and str(_item.kind) == "killfx":
		return _killfx_panel()
	box.custom_minimum_size = Vector2(400, 300)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _item.is_empty():
		var hint := Label.new()
		hint.text = "Pick an item to preview it.\nGun skins change the colour of one weapon.\nOutfits change a soldier's colours.\nAll purchases are saved on this device."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
		return box
	var prev := SoldierPreview.new()
	prev.custom_minimum_size = Vector2(0, 200)
	prev.team = _side
	if str(_item.kind) == "gun":
		var lk := Profile.look_for(_side)
		var g: Dictionary = lk.gun.duplicate()
		g[str(_item.wid)] = {"col": _item.col, "fur": _item.fur, "tracer": _item.tracer}
		lk.gun = g
		prev.look = lk
		prev.weapon = str(_item.wid)
	else:
		prev.look = Catalog.make_look(_side, str(Profile.char_pick[_side]), int(Profile.palette_pick[_side]), str(_item.id), Profile.gun_equip)
		prev.weapon = "ak47"
	prev.pscale = 3.0
	box.add_child(prev)
	if str(_item.kind) == "gun" and Sprites.SKIN_GUNS.has(str(_item.wid)):
		var sk := TextureRect.new()
		sk.texture = Sprites.skin_for_colour(_item.col)
		sk.custom_minimum_size = Vector2(0, 90)
		sk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.add_child(sk)
	var nm := Label.new()
	nm.text = str(_item.name)
	nm.add_theme_font_size_override("font_size", 26)
	nm.add_theme_color_override("font_color", Catalog.RARITY_COLORS[int(_item.rarity)])
	box.add_child(nm)
	var price := _price_of(_item)
	var info := Label.new()
	info.text = "%s  |  %s  |  $%d" % [Catalog.RARITY_NAMES[int(_item.rarity)], "GUN SKIN" if str(_item.kind) == "gun" else "OUTFIT", price]
	box.add_child(info)
	var acts := HBoxContainer.new()
	box.add_child(acts)
	var it := _item
	if not Profile.has_item(str(it.id)):
		var buy := Button.new()
		buy.text = "BUY  ($%d)" % price
		buy.disabled = Profile.coins < price
		buy.custom_minimum_size = Vector2(200, 48)
		buy.pressed.connect(func():
			var priced := it.duplicate()
			priced["price"] = price
			if Profile.buy(priced):
				Sfx.play("buy")
			_rebuild())
		acts.add_child(buy)
	elif _equipped(it):
		var un := Button.new()
		un.text = "UNEQUIP"
		un.custom_minimum_size = Vector2(200, 48)
		un.pressed.connect(func():
			Profile.unequip(it, _side)
			_rebuild())
		acts.add_child(un)
	else:
		var eq := Button.new()
		var ok := str(it.kind) == "gun" or str(it.team) == "*" or str(it.team) == _side
		eq.text = "EQUIP" if ok else "ONLY FOR %s" % str(it.team)
		eq.disabled = not ok
		eq.custom_minimum_size = Vector2(200, 48)
		eq.pressed.connect(func():
			Profile.equip(it, _side)
			_rebuild())
		acts.add_child(eq)
	return box
