extends RefCounted

const ART := preload("res://assets/art/hall_emblems.svg")
enum Hall { SANCTUARY, GUILD, ARENA }


static func make(hall: Hall, height: float, content: Control) -> MarginContainer:
	var frame := MarginContainer.new()
	frame.custom_minimum_size.y = height
	for side in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 26)
	for side in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 14)
	var surface := StyleBoxFlat.new()
	surface.bg_color = [Color("#173e3d"), Color("#183735"), Color("#253345")][hall]
	surface.set_corner_radius_all(20)
	surface.set_border_width_all(2)
	surface.border_color = Color("#aa9365")
	frame.draw.connect(func() -> void:
		frame.draw_style_box(surface, Rect2(Vector2.ZERO, frame.size))
		var edge := minf(frame.size.y * 1.18, frame.size.x * 0.43)
		var center := Vector2(frame.size.x * 0.76, frame.size.y * 0.5)
		var radius := minf(frame.size.y * 0.41, edge * 0.42)
		frame.draw_arc(center, radius, 0.0, TAU, 80, Color(0.9, 0.78, 0.52, 0.17), 1.4, true)
		frame.draw_texture_rect_region(ART, Rect2(center - Vector2.ONE * edge * 0.5, Vector2.ONE * edge), Rect2(0, int(hall) * 384, 384, 384))
	)
	frame.add_child(content)
	return frame
