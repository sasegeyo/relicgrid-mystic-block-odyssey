extends Control
## Clash Royale tarzı yatay menü kaydırma tabanı.
## Sayfalar soldan sağa: Klan (0) · Ana Menü (1) · Pazar (2).
## Yalnızca görünen komşuyu oluşturur; parmakla canlı takip, X/Y eksen kilidi,
## buton tıklama koruması, navbar ölçek senkronu ve yumuşak oturtma (snap) sağlar.

const PAGES := [
	"res://scenes/ClanScene.tscn",
	"res://scenes/MainMenu.tscn",
	"res://scenes/ShopScene.tscn",
]
const PRELOADER := preload("res://scripts/ScenePreloader.gd")
const TouchScrollHelperScript := preload("res://scripts/TouchScrollHelper.gd")

const LOCK_DISTANCE := 14.0
const FLICK_DISTANCE := 50.0
const FLICK_SPEED := 500.0
const SNAP_DURATION := 0.25

static var _active_horizontal_paging: bool = false
static var _scene_cache: Dictionary = {}

var _press_start := Vector2.INF
var _press_raw := Vector2.INF
var _last_x := 0.0
var _last_ms := 0
var _speed := 0.0
var _horizontal := false
var _neighbor: Control
var _direction := 0
var _snap: Tween
var _preview := false
var _sending_cancel := false
var _silent_settle := false
var _indicator_bar: Control = null
var _last_progress := 0.0


static func is_horizontal_paging() -> bool:
	return _active_horizontal_paging


func _page_blocked() -> bool:
	return false


func _page_entered() -> void:
	pass


func _on_page_scroll_progress(_progress: float) -> void:
	pass


func _paging() -> bool:
	return _preview or _horizontal or (_snap != null and _snap.is_running())


func _to_canvas_pos(pos: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return pos
	return vp.get_canvas_transform().affine_inverse() * pos


func _ensure_indicator() -> void:
	if _preview or _indicator_bar != null and is_instance_valid(_indicator_bar):
		return
	if PAGES.find(scene_file_path) == -1:
		return
	_indicator_bar = Control.new()
	_indicator_bar.name = "PageSwipeIndicator"
	_indicator_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicator_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_indicator_bar.offset_top = -18
	_indicator_bar.offset_bottom = -4
	_indicator_bar.z_index = 25
	_indicator_bar.draw.connect(_draw_page_indicator)
	add_child(_indicator_bar)


func _draw_page_indicator() -> void:
	if _indicator_bar == null or not is_instance_valid(_indicator_bar):
		return
	var page_idx := PAGES.find(scene_file_path)
	if page_idx == -1:
		return
	# Kesirli sayfa indeksi: 0 (Klan) .. 1 (Ana Menü) .. 2 (Pazar)
	var frac_page := clampf(float(page_idx) - _last_progress, 0.0, float(PAGES.size() - 1))
	var w := _indicator_bar.size.x
	var h := _indicator_bar.size.y
	var spacing := 22.0
	var start_x := (w - spacing * float(PAGES.size() - 1)) * 0.5
	var cy := h * 0.5
	var active_col: Color = ThemeManager.get_color("gold_light")
	var dim_col: Color = ThemeManager.get_color("text_dim")
	dim_col.a = 0.38
	for i in range(PAGES.size()):
		var dist := absf(frac_page - float(i))
		var weight := clampf(1.0 - dist, 0.0, 1.0)
		var radius := lerpf(3.2, 5.2, weight)
		var pill_half := lerpf(0.0, 7.0, weight)
		var col := dim_col.lerp(active_col, weight)
		var cx := start_x + float(i) * spacing
		if pill_half > 0.5:
			var r := Rect2(Vector2(cx - pill_half - radius, cy - radius), Vector2((pill_half + radius) * 2.0, radius * 2.0))
			_indicator_bar.draw_rect(r, col, true)
		else:
			_indicator_bar.draw_circle(Vector2(cx, cy), radius, col)


func _update_scroll_sync() -> void:
	var progress := clampf(position.x / maxf(size.x, 1.0), -1.0, 1.0)
	_last_progress = progress
	_on_page_scroll_progress(progress)
	if _neighbor != null and is_instance_valid(_neighbor):
		var neighbor_progress := clampf(progress - float(_direction), -1.0, 1.0)
		_neighbor._last_progress = neighbor_progress
		_neighbor._on_page_scroll_progress(neighbor_progress)
	if _indicator_bar != null and is_instance_valid(_indicator_bar):
		_indicator_bar.queue_redraw()


func _set_page_x(x: float) -> void:
	position.x = x
	_update_scroll_sync()


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		RenderingServer.set_default_clear_color(ThemeManager.get_color("bg_deep"))
		_ensure_indicator.call_deferred()
	elif what == NOTIFICATION_EXIT_TREE:
		if get_tree() != null and get_tree().current_scene == self:
			_active_horizontal_paging = false


func _cancel_pressed_controls() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	vp.gui_release_focus()
	if _sending_cancel:
		return
	_sending_cancel = true
	var cancel_ev := InputEventMouseButton.new()
	cancel_ev.button_index = MOUSE_BUTTON_LEFT
	cancel_ev.pressed = false
	cancel_ev.canceled = true
	cancel_ev.position = Vector2(-9999.0, -9999.0)
	vp.push_input(cancel_ev, true)
	_sending_cancel = false


func slide_to_page(target_path: String) -> bool:
	if _preview or get_tree() == null or get_tree().current_scene != self:
		return false
	if AdManager.is_showing() or _page_blocked():
		return false
	var current_idx := PAGES.find(scene_file_path)
	var target_idx := PAGES.find(target_path)
	if current_idx == -1 or target_idx == -1 or target_idx == current_idx:
		return false
	# Doğrudan komşu sayfalar yatay kayarak geçer; uzak sayfa veya reduced_motion/headless hemen geçer.
	var step := current_idx - target_idx
	if abs(step) != 1 or ThemeManager.reduced_motion or DisplayServer.get_name() == "headless":
		_reset_page()
		PRELOADER.wait_done()
		ThemeManager.change_scene_smooth(target_path)
		return true
	if _snap != null and _snap.is_running():
		_snap.kill()
	_press_start = Vector2.INF
	_press_raw = Vector2.INF
	_horizontal = false
	_prepare_neighbor(step)
	if _neighbor == null:
		return false
	_active_horizontal_paging = true
	_silent_settle = true
	_settle(true)
	return true


func _input(event: InputEvent) -> void:
	if _preview or _sending_cancel or get_tree() == null or get_tree().current_scene != self:
		return
	# Yatay sürükleme aktifken dokunmatik sürükleme/bırakma olaylarını tüket ki alt ScrollContainer çakışmasın.
	if event is InputEventScreenDrag or event is InputEventScreenTouch:
		if _horizontal:
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	if AdManager.is_showing() or _page_blocked():
		if _paging() or _press_start != Vector2.INF:
			_reset_page()
		return

	var cpos := _to_canvas_pos(event.position)
	if event is InputEventMouseButton and event.pressed:
		if _snap != null and _snap.is_running():
			_snap.kill()
			_horizontal = true
			_active_horizontal_paging = true
			get_viewport().set_input_as_handled()
		_press_start = cpos - position
		_press_raw = cpos
		_last_x = cpos.x
		_last_ms = Time.get_ticks_msec()
		_speed = 0.0
		return
	if _press_start == Vector2.INF:
		return

	# Alt listede dikey kaydırma zaten kilitlendiyse yatay sayfa kaydırmayı başlatma.
	if not _horizontal and TouchScrollHelperScript.is_vertical_scrolling():
		_press_start = Vector2.INF
		_press_raw = Vector2.INF
		return

	var delta_pos: Vector2 = cpos - _press_start
	var raw_delta: Vector2 = cpos - _press_raw
	var released := event is InputEventMouseButton
	if released:
		_press_start = Vector2.INF
		_press_raw = Vector2.INF
	if not _horizontal:
		if raw_delta.length() < LOCK_DISTANCE:
			return
		if absf(raw_delta.x) < absf(raw_delta.y) * 1.25:
			_press_start = Vector2.INF
			_press_raw = Vector2.INF
			return
		_horizontal = true
		_active_horizontal_paging = true
		TouchScrollHelperScript.cancel_all_drags()
		_cancel_pressed_controls()

	get_viewport().set_input_as_handled()
	var now := Time.get_ticks_msec()
	var elapsed := now - _last_ms
	var step_dx := cpos.x - _last_x
	# Bırakma anındaki 1-2 px parmak titremesi hızlı kaydırma (flick) hızını bozmasın.
	if absf(step_dx) >= (2.0 if released else 0.5):
		var inst_speed := step_dx * 1000.0 / maxf(float(elapsed), 1.0)
		_speed = inst_speed if _speed == 0.0 else lerpf(_speed, inst_speed, 0.65)
		_last_ms = now
		_last_x = cpos.x
	elif elapsed > 90:
		_speed = 0.0

	var direction := int(signf(delta_pos.x))
	if direction != 0 and direction != _direction:
		_prepare_neighbor(direction)
		# Sahne yükleme süresini parmak beklemesi olarak sayma.
		_last_ms = Time.get_ticks_msec()
	var distance := minf(absf(delta_pos.x), size.x)
	if not ThemeManager.reduced_motion and _neighbor != null:
		position.x = float(_direction) * distance
		_update_scroll_sync()
	if released:
		var flick: bool = distance >= FLICK_DISTANCE and _speed * float(_direction) >= FLICK_SPEED
		var canceled: bool = (event as InputEventMouseButton).canceled
		var should_advance: bool = not canceled and _neighbor != null and (distance >= size.x * 0.5 or flick)
		_settle(should_advance)


func _prepare_neighbor(direction: int) -> void:
	_clear_neighbor()
	var index := PAGES.find(scene_file_path) - direction
	if index < 0 or index >= PAGES.size():
		return
	PRELOADER.wait_done()
	var path: String = PAGES[index]
	var packed: PackedScene = _scene_cache.get(path)
	if packed == null:
		packed = load(path) as PackedScene
		if packed != null:
			_scene_cache[path] = packed
	if packed == null:
		return
	_neighbor = packed.instantiate()
	_neighbor._preview = true
	_direction = direction
	add_child(_neighbor)
	_neighbor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_neighbor.position = Vector2(-float(direction) * size.x, 0.0)


func _settle(advance: bool) -> void:
	_horizontal = false
	if _neighbor == null:
		_active_horizontal_paging = false
		_update_scroll_sync()
		return
	if ThemeManager.reduced_motion:
		_finish_page(advance)
		return
	var target := float(_direction) * size.x if advance else 0.0
	var rem_ratio := clampf(absf(target - position.x) / maxf(size.x, 1.0), 0.25, 1.0)
	var dur := SNAP_DURATION * lerpf(0.65, 1.0, rem_ratio)
	_snap = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_snap.tween_method(_set_page_x, position.x, target, dur)
	_snap.tween_callback(_finish_page.bind(advance))


func _finish_page(advance: bool) -> void:
	_active_horizontal_paging = false
	if not advance:
		_clear_neighbor()
		_update_scroll_sync()
		return
	var next := _neighbor
	_neighbor = null
	if next == null or not is_instance_valid(next):
		_reset_page()
		return
	var tree := get_tree()
	# Siyah 1 kare flaşı engelle: next hiç boş kareye düşmeden aynı karede root'a taşınıp aktif sahne olur.
	next.reparent(tree.root, false)
	next.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	next.position = Vector2.ZERO
	next._preview = false
	next._last_progress = 0.0
	tree.current_scene = next
	if not _silent_settle:
		AudioManager.play_sfx("ui_click")
	_silent_settle = false
	next._ensure_indicator.call_deferred()
	next._page_entered.call_deferred()
	visible = false
	queue_free()


func _clear_neighbor() -> void:
	position.x = 0.0
	_direction = 0
	if _neighbor != null and is_instance_valid(_neighbor):
		if _neighbor.get_parent() == self:
			remove_child(_neighbor)
		_neighbor.queue_free()
	_neighbor = null


func _reset_page() -> void:
	_press_start = Vector2.INF
	_press_raw = Vector2.INF
	_horizontal = false
	_active_horizontal_paging = false
	if _snap != null and _snap.is_running():
		_snap.kill()
	_clear_neighbor()
	_update_scroll_sync()
