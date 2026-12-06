extends Node2D
## Plays a kill effect (5 frames from assets/killfx/) at the spot where a kill happened.
const FRAME_TIME := 0.09   # seconds per frame
const LIFE := 0.6         # the effect is removed after this many seconds

var _items: Array = []    # {frames, pos, t}
var _cache: Dictionary = {}

func _ready() -> void:
	z_index = 20

## key is the effect id without its kfx_ prefix, e.g. sakura_bloom.
func add(key: String, pos: Vector2) -> void:
	if key == "":
		return
	if not _cache.has(key):
		var frames: Array = []
		for i in range(1, 6):
			var path := "res://assets/killfx/%s_%d.png" % [key, i]
			if ResourceLoader.exists(path):
				frames.append(load(path))
		_cache[key] = frames
	var frames2: Array = _cache[key]
	if frames2.is_empty():
		return
	_items.append({"frames": frames2, "pos": pos, "t": 0.0})
	queue_redraw()

func _process(delta: float) -> void:
	if _items.is_empty():
		return
	for it in _items:
		it["t"] = float(it["t"]) + delta
	_items = _items.filter(func(it): return float(it["t"]) < LIFE)
	queue_redraw()

func _draw() -> void:
	for it in _items:
		var frames: Array = it["frames"]
		var idx := mini(int(float(it["t"]) / FRAME_TIME), frames.size() - 1)
		var tex: Texture2D = frames[idx]
		var sz := tex.get_size()
		draw_texture_rect(tex, Rect2(Vector2(it["pos"]) - sz * 0.5, sz), false)
