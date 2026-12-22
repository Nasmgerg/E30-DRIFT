class_name UiStyle
## Shared look for the HUD and menus: white text with a dark outline,
## so it reads on the bright sunset sky and on the dark road.

static func label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	var s := LabelSettings.new()
	s.font_size = size
	s.font_color = color
	s.outline_size = maxi(4, roundi(size / 6.0))
	s.outline_color = Color(0, 0, 0, 0.85)
	l.label_settings = s
	return l


static func button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 48)
	b.add_theme_font_size_override(&"font_size", 22)
	b.pressed.connect(on_pressed)
	return b


static func panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.07, 0.82)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(24)
	p.add_theme_stylebox_override(&"panel", sb)
	return p
