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
	surface.bg_color = [Color("#122A38"), Color("#152E36"), Color("#1B283C")][hall]
	surface.set_corner_radius_all(14)
	surface.border_width_left = 2
	surface.border_width_right = 2
	surface.border_width_top = 2
	surface.border_width_bottom = 4
	surface.border_color = Color("#C9A45B")
	surface.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	surface.shadow_size = 6
	surface.shadow_offset = Vector2(0, 3)
	frame.draw.connect(func() -> void:
		frame.draw_style_box(surface, Rect2(Vector2.ZERO, frame.size))
		var edge := minf(frame.size.y * 1.18, frame.size.x * 0.43)
		var center := Vector2(frame.size.x * 0.76, frame.size.y * 0.5)
		var cut := frame.size.x * 0.49
		var h := frame.size.y
		frame.draw_colored_polygon(PackedVector2Array([Vector2(cut, h - 3), Vector2(cut + h * 0.50, 3), Vector2(cut + h * 0.88, 3), Vector2(cut + h * 0.38, h - 3)]), Color(0.65, 0.93, 0.85, 0.065))
		frame.draw_line(Vector2(24, 5), Vector2(frame.size.x - 24, 5), Color(1, 0.89, 0.59, 0.30), 2, true)
		var radius := minf(frame.size.y * 0.41, edge * 0.42)
		frame.draw_arc(center, radius, 0.0, TAU, 80, Color(0.9, 0.78, 0.52, 0.17), 1.4, true)
		frame.draw_texture_rect_region(ART, Rect2(center - Vector2.ONE * edge * 0.5, Vector2.ONE * edge), Rect2(0, int(hall) * 384, 384, 384))
	)
	frame.add_child(content)
	return frame
