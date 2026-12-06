extends SceneTree
const MapData = preload("res://scripts/map_data.gd")
const GameMap = preload("res://scripts/game_map.gd")

func _initialize() -> void:
	var ok := true
	for i in range(MapData.count()):
		var m = GameMap.new()
		m.build(MapData.get_map(i))
		print("=== ", m.data.name, " ", m.W, "x", m.H)
		print(m.to_ascii())
		var t0: Vector2 = m.spawn_pts["T"][0]
		var c0: Vector2 = m.spawn_pts["CT"][0]
		print("T spawn pts: ", m.spawn_pts["T"].size(), " CT: ", m.spawn_pts["CT"].size())
		var targets := {"CT spawn": c0}
		for k in m.sites:
			targets["site " + k] = m.site_center(k)
		for k in targets:
			var p: PackedVector2Array = m.find_path(t0, targets[k])
			var p2: PackedVector2Array = m.find_path(c0, targets[k])
			print("path T->", k, " len ", p.size(), "   CT->", k, " len ", p2.size())
			if p.size() == 0 or p2.size() == 0:
				ok = false
		# every walkable tile reachable from T spawn?
		var unreachable := 0
		for w in m.walkable:
			if m.find_path(t0, w).size() == 0:
				unreachable += 1
		print("unreachable walkable tiles: ", unreachable)
		if unreachable > 0: ok = false
		m.free()
	print("MAP_CHECK ", "PASS" if ok else "FAIL")
	quit()
