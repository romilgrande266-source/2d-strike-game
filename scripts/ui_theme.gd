extends RefCounted
## Builds the shared UI theme in code (no external assets required).

const ACCENT := Color(0.96, 0.63, 0.16)
const BG := Color(0.065, 0.08, 0.105, 0.95)

static func box(bg: Color, border: Color, bw: int = 2, radius: int = 8, pad: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 4
	s.content_margin_right = pad + 4
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s

## A raised, 3D-looking button: a thick lower edge and a drop shadow. When pressed, the
## shadow shrinks and the label sinks, so the press reads like a key going down. The
## height stays the same, so buttons do not jump when pressed.
static func key(bg: Color, border: Color, pressed: bool = false) -> StyleBoxFlat:
	var s := box(bg, border, 2, 8, 6)
	s.border_width_bottom = 4
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 2 if pressed else 5
	s.shadow_offset = Vector2(0.0, 1.0 if pressed else 3.0)
	if pressed:
		s.content_margin_top += 3.0
		s.content_margin_bottom -= 3.0
	return s

## Adds a soft drop shadow so a panel floats above the background.
static func lift(s: StyleBoxFlat) -> StyleBoxFlat:
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 14
	s.shadow_offset = Vector2(0.0, 8.0)
	return s

static func circle_texture(radius: int, color: Color, ring: Color) -> ImageTexture:
	var size := radius * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(radius - 0.5, radius - 0.5)
	for y in range(size):
		for x in range(size):
			var d := Vector2(x, y).distance_to(c)
			if d <= radius - 3.0:
				img.set_pixel(x, y, color)
			elif d <= radius - 0.5:
				img.set_pixel(x, y, ring)
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)

static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	# Buttons
	t.set_stylebox("normal", "Button", key(Color(0.13, 0.16, 0.21), Color(0.3, 0.35, 0.43)))
	t.set_stylebox("hover", "Button", key(Color(0.19, 0.24, 0.31), ACCENT))
	t.set_stylebox("pressed", "Button", key(ACCENT.darkened(0.45), ACCENT, true))
	t.set_stylebox("disabled", "Button", box(Color(0.09, 0.1, 0.12), Color(0.18, 0.2, 0.23)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(0.92, 0.94, 0.97))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", Color(1, 0.9, 0.7))
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.45, 0.5))
	# Panels
	t.set_stylebox("panel", "PanelContainer", lift(box(BG, ACCENT.darkened(0.35), 2, 14, 16)))
	t.set_stylebox("panel", "Panel", lift(box(BG, ACCENT.darkened(0.35), 2, 14, 16)))
	# Labels
	t.set_color("font_color", "Label", Color(0.9, 0.93, 0.97))
	# Sliders
	var track := box(Color(0.15, 0.18, 0.23), Color(0.3, 0.35, 0.43), 1, 6, 4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var fill := box(ACCENT.darkened(0.2), ACCENT, 1, 6, 4)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := circle_texture(16, ACCENT, Color(1, 1, 1))
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	t.set_icon("grabber_disabled", "HSlider", grab)
	# Separators / containers
	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("h_separation", "GridContainer", 10)
	t.set_constant("v_separation", "GridContainer", 8)
	return t
