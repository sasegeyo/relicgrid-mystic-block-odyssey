extends Node
## Parmağınla basılı tutup aşağı/yukarı sürükleyerek akıcı kaydırma (inertia dahil)
## sağlar ve masaüstü çubuğu yerine mobil dokunmatik deneyimi verir.

const DRAG_THRESHOLD_PX: float = 10.0
const FRICTION: float = 6.5

var _scroll: ScrollContainer = null
var _dragging: bool = false
var _moved: bool = false
var _touch_idx: int = -1
var _start_y: float = 0.0
var _last_y: float = 0.0
var _velocity_y: float = 0.0
var _scroll_accum: float = 0.0


func attach(scroll: ScrollContainer) -> void:
	_scroll = scroll
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = int(DRAG_THRESHOLD_PX)


func _is_point_inside(pos: Vector2) -> bool:
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		return false
	var to_canvas: Transform2D = _scroll.get_viewport().get_canvas_transform().affine_inverse()
	return _scroll.get_global_rect().has_point(to_canvas * pos)


func _input(event: InputEvent) -> void:
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			if not _dragging and _is_point_inside(st.position):
				_dragging = true
				_moved = false
				_touch_idx = st.index
				_start_y = st.position.y
				_last_y = st.position.y
				_velocity_y = 0.0
				_scroll_accum = float(_scroll.scroll_vertical)
		else:
			if _dragging and (_touch_idx < 0 or st.index == _touch_idx):
				_dragging = false
				_touch_idx = -1
				if _moved:
					get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _dragging and (_touch_idx < 0 or sd.index == _touch_idx):
			var dy: float = sd.position.y - _last_y
			_last_y = sd.position.y
			if not _moved and absf(sd.position.y - _start_y) >= DRAG_THRESHOLD_PX:
				_moved = true
			if _moved:
				_scroll_accum -= dy
				_apply_scroll(_scroll_accum)
				_velocity_y = -dy * 55.0
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _dragging and _is_point_inside(mb.position):
					_dragging = true
					_moved = false
					_touch_idx = -1
					_start_y = mb.position.y
					_last_y = mb.position.y
					_velocity_y = 0.0
					_scroll_accum = float(_scroll.scroll_vertical)
			else:
				if _dragging and _touch_idx < 0:
					_dragging = false
					if _moved:
						get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _dragging and _touch_idx < 0 and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var dy: float = mm.position.y - _last_y
			_last_y = mm.position.y
			if not _moved and absf(mm.position.y - _start_y) >= DRAG_THRESHOLD_PX:
				_moved = true
			if _moved:
				_scroll_accum -= dy
				_apply_scroll(_scroll_accum)
				_velocity_y = -dy * 55.0
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _scroll == null or not is_instance_valid(_scroll) or _dragging:
		return
	if absf(_velocity_y) < 12.0:
		_velocity_y = 0.0
		return
	_scroll_accum += _velocity_y * delta
	_apply_scroll(_scroll_accum)
	_velocity_y = lerpf(_velocity_y, 0.0, clampf(FRICTION * delta, 0.0, 1.0))


func _apply_scroll(target_y: float) -> void:
	var vbar: VScrollBar = _scroll.get_v_scroll_bar()
	var max_y: float = maxf(0.0, vbar.max_value - vbar.page) if vbar != null else 99999.0
	var clamped: float = clampf(target_y, 0.0, max_y)
	_scroll_accum = clamped
	_scroll.scroll_vertical = int(round(clamped))
