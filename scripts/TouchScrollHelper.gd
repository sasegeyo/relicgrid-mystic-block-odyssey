extends Node
## Parmağınla basılı tutup aşağı/yukarı sürükleyerek akıcı kaydırma (120Hz bağımsız atalet,
## üst modal koruması, yanlış tıklama engeli ve kenar gölge kaydırma ipucu) sağlar.

const DRAG_THRESHOLD_PX: float = 10.0
const FRICTION: float = 7.0
const EDGE_FADE_H: float = 26.0

static var _last_drag_end_msec: int = -10000
static var _active_vertical_count: int = 0
static var _cancel_generation: int = 0

var _scroll: ScrollContainer = null
var _fade_overlay: Control = null
var _dragging: bool = false
var _moved: bool = false
var _touch_idx: int = -1
var _last_cancel_gen: int = 0
var _start_x: float = 0.0
var _start_y: float = 0.0
var _last_y: float = 0.0
var _last_move_usec: int = 0
var _velocity_y: float = 0.0
var _scroll_accum: float = 0.0
var _last_fade_top: bool = false
var _last_fade_bot: bool = false


static func was_recent_drag(window_ms: int = 120) -> bool:
	return (Time.get_ticks_msec() - _last_drag_end_msec) < window_ms


static func is_vertical_scrolling() -> bool:
	return _active_vertical_count > 0


static func cancel_all_drags() -> void:
	_cancel_generation += 1
	_active_vertical_count = 0


func _set_moved(val: bool) -> void:
	if _moved == val:
		return
	_moved = val
	_active_vertical_count = maxi(0, _active_vertical_count + (1 if val else -1))


func _exit_tree() -> void:
	_set_moved(false)
	_dragging = false
	_touch_idx = -1


func attach(scroll: ScrollContainer) -> void:
	_scroll = scroll
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = int(DRAG_THRESHOLD_PX)
	_setup_edge_fade.call_deferred()


func _setup_edge_fade() -> void:
	if _scroll == null or not is_instance_valid(_scroll) or _fade_overlay != null:
		return
	if _scroll.get_parent() == null:
		return
	_fade_overlay = Control.new()
	_fade_overlay.name = "ScrollEdgeFade"
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_overlay.top_level = true
	_fade_overlay.z_index = 2
	_fade_overlay.draw.connect(_draw_edge_fades)
	_scroll.add_child(_fade_overlay)
	_sync_overlay_rect()


func _sync_overlay_rect() -> void:
	if _fade_overlay == null or not is_instance_valid(_fade_overlay):
		return
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		_fade_overlay.visible = false
		return
	_fade_overlay.visible = true
	var gr: Rect2 = _scroll.get_global_rect()
	if _fade_overlay.global_position != gr.position or _fade_overlay.size != gr.size:
		_fade_overlay.global_position = gr.position
		_fade_overlay.size = gr.size
		_fade_overlay.queue_redraw()


func _draw_edge_fades() -> void:
	if _scroll == null or not is_instance_valid(_scroll) or _fade_overlay == null:
		return
	var vbar: VScrollBar = _scroll.get_v_scroll_bar()
	if vbar == null:
		return
	var max_y: float = maxf(0.0, vbar.max_value - vbar.page)
	if max_y <= 4.0:
		return
	var cur_y: float = float(_scroll.scroll_vertical)
	var bg_col: Color = ThemeManager.get_color("bg_deep")
	var w: float = _fade_overlay.size.x
	var h: float = _fade_overlay.size.y
	if w <= 2.0 or h <= EDGE_FADE_H * 2.0:
		return
	var bands: int = 5
	var step_h: float = EDGE_FADE_H / float(bands)
	# Üst kenar fade ipucu (yukarı kaydırılabilir)
	if cur_y > 4.0:
		var strength: float = clampf(cur_y / 36.0, 0.0, 1.0)
		for i in range(bands):
			var t: float = 1.0 - float(i) / float(bands)
			var a: float = t * t * 0.62 * strength
			_fade_overlay.draw_rect(Rect2(0.0, float(i) * step_h, w, step_h + 0.5), Color(bg_col.r, bg_col.g, bg_col.b, a), true)
	# Alt kenar fade ipucu (aşağı kaydırılabilir)
	if cur_y < max_y - 4.0:
		var strength_b: float = clampf((max_y - cur_y) / 36.0, 0.0, 1.0)
		for i in range(bands):
			var t: float = float(i + 1) / float(bands)
			var a: float = t * t * 0.68 * strength_b
			var y0: float = h - EDGE_FADE_H + float(i) * step_h
			_fade_overlay.draw_rect(Rect2(0.0, y0, w, step_h + 0.5), Color(bg_col.r, bg_col.g, bg_col.b, a), true)


func _is_blocked_by_upper_overlay() -> bool:
	if _scroll == null or not is_instance_valid(_scroll):
		return true
	var hovered: Control = _scroll.get_viewport().gui_get_hovered_control()
	if hovered == null:
		return false
	if hovered == _scroll or _scroll.is_ancestor_of(hovered):
		return false
	# Üstte daha yüksek z_index'li bir modal/overlay varsa alttaki liste kaymasın
	var cur: Node = hovered
	while cur != null:
		if cur is Control and (cur as Control).z_index > _scroll.z_index:
			return true
		if cur == _scroll:
			return false
		cur = cur.get_parent()
	return false


func _to_canvas_pos(screen_pos: Vector2) -> Vector2:
	if _scroll == null or not is_instance_valid(_scroll):
		return screen_pos
	var vp: Viewport = _scroll.get_viewport()
	if vp == null:
		return screen_pos
	return vp.get_canvas_transform().affine_inverse() * screen_pos


func _to_canvas_y(screen_pos: Vector2) -> float:
	return _to_canvas_pos(screen_pos).y


func _is_horizontal_paging() -> bool:
	if _scroll == null or not is_instance_valid(_scroll):
		return false
	var tree := _scroll.get_tree()
	if tree == null or tree.current_scene == null:
		return false
	if tree.current_scene.has_method("_paging") and bool(tree.current_scene.call("_paging")):
		return true
	return false


func _cancel_drag() -> void:
	_dragging = false
	_set_moved(false)
	_touch_idx = -1


func _is_point_inside(pos: Vector2) -> bool:
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		return false
	var to_canvas: Transform2D = _scroll.get_viewport().get_canvas_transform().affine_inverse()
	var cpos: Vector2 = to_canvas * pos
	if not _scroll.get_global_rect().has_point(cpos):
		return false
	return not _is_blocked_by_upper_overlay()


func _cancel_focused_button() -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	var vp: Viewport = _scroll.get_viewport()
	if vp == null:
		return
	var foc: Control = vp.gui_get_focus_owner()
	if foc != null and _scroll.is_ancestor_of(foc):
		foc.release_focus()


func _record_drag_step(dy: float) -> void:
	var now_us: int = Time.get_ticks_usec()
	var dt: float = clampf(float(now_us - _last_move_usec) / 1000000.0, 0.004, 0.05)
	_last_move_usec = now_us
	_scroll_accum -= dy
	_apply_scroll(_scroll_accum)
	# Kare hızından (60/90/120Hz) tamamen bağımsız ivme
	var inst_v: float = -dy / dt
	_velocity_y = lerpf(_velocity_y, clampf(inst_v, -3200.0, 3200.0), 0.55)


func _input(event: InputEvent) -> void:
	if _scroll == null or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		return
	if _last_cancel_gen != _cancel_generation:
		_last_cancel_gen = _cancel_generation
		if _dragging or _moved:
			_cancel_drag()
	if _is_horizontal_paging():
		if _dragging or _moved:
			_cancel_drag()
		return

	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			if not _dragging and _is_point_inside(st.position):
				_dragging = true
				_set_moved(false)
				_touch_idx = st.index
				var cpos: Vector2 = _to_canvas_pos(st.position)
				_start_x = cpos.x
				_start_y = cpos.y
				_last_y = cpos.y
				_last_move_usec = Time.get_ticks_usec()
				_velocity_y = 0.0
				_scroll_accum = float(_scroll.scroll_vertical)
		else:
			if _dragging and (_touch_idx < 0 or st.index == _touch_idx):
				var was_moved := _moved
				_cancel_drag()
				if was_moved:
					_last_drag_end_msec = Time.get_ticks_msec()
					get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _dragging and (_touch_idx < 0 or sd.index == _touch_idx):
			var cpos: Vector2 = _to_canvas_pos(sd.position)
			var dy: float = cpos.y - _last_y
			_last_y = cpos.y
			if not _moved:
				var total_dx: float = absf(cpos.x - _start_x)
				var total_dy: float = absf(cpos.y - _start_y)
				if Vector2(total_dx, total_dy).length() >= DRAG_THRESHOLD_PX:
					if total_dx > total_dy * 1.15:
						_cancel_drag()
						return
					_set_moved(true)
					_cancel_focused_button()
			if _moved:
				_record_drag_step(dy)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _dragging and _is_point_inside(mb.position):
					_dragging = true
					_set_moved(false)
					_touch_idx = -1
					var cpos: Vector2 = _to_canvas_pos(mb.position)
					_start_x = cpos.x
					_start_y = cpos.y
					_last_y = cpos.y
					_last_move_usec = Time.get_ticks_usec()
					_velocity_y = 0.0
					_scroll_accum = float(_scroll.scroll_vertical)
			else:
				if _dragging and _touch_idx < 0:
					var was_moved := _moved
					_cancel_drag()
					if was_moved:
						_last_drag_end_msec = Time.get_ticks_msec()
						get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _dragging and _touch_idx < 0 and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var cpos: Vector2 = _to_canvas_pos(mm.position)
			var dy: float = cpos.y - _last_y
			_last_y = cpos.y
			if not _moved:
				var total_dx: float = absf(cpos.x - _start_x)
				var total_dy: float = absf(cpos.y - _start_y)
				if Vector2(total_dx, total_dy).length() >= DRAG_THRESHOLD_PX:
					if total_dx > total_dy * 1.15:
						_cancel_drag()
						return
					_set_moved(true)
					_cancel_focused_button()
			if _moved:
				_record_drag_step(dy)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	if _last_cancel_gen != _cancel_generation:
		_last_cancel_gen = _cancel_generation
		if _dragging or _moved:
			_cancel_drag()
	if _is_horizontal_paging() and (_dragging or _moved):
		_cancel_drag()
	_sync_overlay_rect()
	if not _dragging and absf(_velocity_y) >= 12.0:
		_scroll_accum += _velocity_y * delta
		_apply_scroll(_scroll_accum)
		_velocity_y = lerpf(_velocity_y, 0.0, clampf(FRICTION * delta, 0.0, 1.0))
	elif not _dragging:
		_velocity_y = 0.0

	if _fade_overlay != null and _fade_overlay.visible:
		var vbar: VScrollBar = _scroll.get_v_scroll_bar()
		if vbar != null:
			var max_y: float = maxf(0.0, vbar.max_value - vbar.page)
			var cur_y: float = float(_scroll.scroll_vertical)
			var want_top: bool = cur_y > 4.0
			var want_bot: bool = cur_y < max_y - 4.0
			if want_top != _last_fade_top or want_bot != _last_fade_bot or _dragging or absf(_velocity_y) >= 12.0:
				_last_fade_top = want_top
				_last_fade_bot = want_bot
				_fade_overlay.queue_redraw()


func set_scroll_vertical(target_y: int) -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	_velocity_y = 0.0
	_apply_scroll(float(target_y))


func _apply_scroll(target_y: float) -> void:
	var vbar: VScrollBar = _scroll.get_v_scroll_bar()
	var max_y: float = maxf(0.0, vbar.max_value - vbar.page) if vbar != null else 99999.0
	var clamped: float = clampf(target_y, 0.0, max_y)
	_scroll_accum = clamped
	_scroll.scroll_vertical = int(round(clamped))
