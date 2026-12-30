extends Node2D
## Tek çizim katmanı. Bir sonraki temizleme önceki izi devralır.
const DURATION := 0.34
var _rays: Array[Vector2] = []
var _elapsed := 0.0
var _unit := 0.0
var _tint := Color.WHITE
var _consecutive := false


func _ready() -> void:
	reset()


func reset() -> void:
	set_process(false)
	hide()
	_rays.clear()


func play(lines: Array, columns: Array, origin: Vector2, first: Vector2, step: float, rows: int, cols: int, fever: bool, gem_color := Color("#45F4D5"), consecutive := false) -> void:
	_rays.clear()
	_unit = step
	_elapsed = 0.0
	_tint = gem_color.lerp(Color("#FFB636"), 0.6) if fever else gem_color
	_consecutive = consecutive
	for row in lines:
		var start := first + Vector2(origin.x, row) * step
		_rays.append_array([start, Vector2(first.x, start.y), start, Vector2(first.x + (cols - 1) * step, start.y)])
	for col in columns:
		var start := first + Vector2(col, origin.y) * step
		_rays.append_array([start, Vector2(start.x, first.y), start, Vector2(start.x, first.y + (rows - 1) * step)])
	show()
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION or JuicyEffectsManager.reduced_motion():
		reset()
	else:
		queue_redraw()


static func draw_mark(canvas: CanvasItem, at: Vector2, radius: float, opacity: float) -> void:
	# Sabit koyu zemin, açık taşın üstünde de rünü okunur tutar.
	canvas.draw_circle(at, radius * 1.32, Color(0.09, 0.04, 0.16, 0.72))
	canvas.draw_circle(at, radius * 1.14, Color(1.0, 0.69, 0.22, 0.16 + 0.38 * opacity))
	opacity = 0.8 + 0.2 * opacity
	var dx := Vector2.RIGHT * radius * 0.72
	var dy := Vector2.DOWN * radius
	var diamond := PackedVector2Array([at - dy, at + dx, at + dy, at - dx, at - dy])
	canvas.draw_polyline(diamond, Color(0.10, 0.06, 0.21, opacity), radius * 0.48, true)
	canvas.draw_polyline(diamond, Color(1, 0.89, 0.54, opacity), radius * 0.24, true)
	canvas.draw_circle(at, radius * 0.23, Color(1, 1, 0.96, opacity))


func _draw() -> void:
	var t := _elapsed / DURATION
	var alpha := 1.0 - smoothstep(0.52, 1.0, t)
	for i in range(0, _rays.size(), 2):
		var start := _rays[i]
		var end := _rays[i + 1]
		var length := start.distance_to(end)
		if length < 1.0:
			continue
		var head := start.move_toward(end, _elapsed * _unit * 36.0)
		var tail := start.move_toward(end, maxf(0.0, _elapsed - 0.09) * _unit * 36.0)
		if head != tail:
			draw_line(tail, head, Color(_tint, alpha * 0.35), _unit * 0.18, true)
			draw_line(tail, head, Color(1, 0.95, 0.70, alpha), _unit * 0.05, true)
		if _consecutive and head.distance_to(start) > _unit * 0.6:
			var echo := head.move_toward(start, _unit * 0.6)
			draw_mark(self, echo, _unit * 0.11, alpha * 0.72)
		draw_circle(head, _unit * 0.29, Color(_tint, alpha * 0.26))
		draw_mark(self, head, _unit * (0.16 + 0.09 * t), alpha)
