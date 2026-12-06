extends Control
## Draws one soldier (look, team, weapon) centred in this control. Used by the loadout
## and the shop so previews match the in-game drawing exactly.

const Actor = preload("res://scripts/actor.gd")
const WeaponDB = preload("res://scripts/weapon_db.gd")

var look: Dictionary = {}
var team := "CT"
var weapon := "ak47"
var pscale := 3.0

func _draw() -> void:
	Actor.draw_soldier(self, look, team, 15.0, WeaponDB.get_def(weapon), 0.0, {"scale": pscale, "pos": size * 0.5, "ring": false})
