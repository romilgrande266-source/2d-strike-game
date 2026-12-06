extends Control
## Loops one kill effect in the shop so the player can see it before buying it.
const FRAME_TIME := 0.09

var key := ""
var _frames: Array = []
var _t := 0.0

func _ready() -> void:
	for i in range(1, 6):
		var path := "res://assets/killfx/%s_%d.png" % [key, i]
		if ResourceLoader.exists(path):
			_frames.append(load(path))

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	if _frames.is_empty():
		return
	# play the five frames, hold the last one for a moment, then start again
	var n := int(_t / FRAME_TIME) % (_frames.size() + 3)
	var idx := mini(n, _frames.size() - 1)
	var tex: Texture2D = _frames[idx]
	var sz := tex.get_size() * 1.6
	draw_texture_rect(tex, Rect2(size * 0.5 - sz * 0.5, sz), false)
