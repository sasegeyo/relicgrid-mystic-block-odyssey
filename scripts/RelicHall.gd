extends RefCounted
## Üç mekânı tek dokuda tutar; her ekranda ilgili pano çizilir.
const ART := preload("res://assets/art/relic_halls.png")
enum Hall { SANCTUARY, GUILD, ARENA }


static func make(hall: Hall, height: float, content: Control) -> MarginContainer:
	var frame := MarginContainer.new()
	frame.custom_minimum_size.y = height
	for side in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 24)
	for side in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 12)
	frame.draw.connect(func() -> void:
		var area := Rect2(Vector2.ZERO, frame.size)
		var source := Rect2(0, int(hall) * 512 + 4, 1024, 504)
		var scale_factor := maxf(area.size.x / source.size.x, area.size.y / source.size.y)
		if scale_factor <= 0.0:
			return
		var visible := area.size / scale_factor
		source.position += (source.size - visible) * 0.5
		source.size = visible
		frame.draw_texture_rect_region(ART, area, source)
		frame.draw_rect(area.grow(-1), Color(0.86, 0.72, 0.45, 0.7), false, 2)
	)
	frame.add_child(content)
	return frame
