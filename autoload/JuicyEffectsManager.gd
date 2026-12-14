extends Node
## Görsel Efekt & Juice yöneticisi: Camera2D sarsıntısı, prosedürel yumuşak kare
## CPUParticles2D patlamaları, satır/sütun ışık dalgaları ve All-Clear konfetisi.

const PHI: float = 1.6180339887
const INV_PHI: float = 0.6180339887
const INV_PHI2: float = 0.3819660113
const GOLDEN_ANGLE: float = 2.3999632297 # 137.508° (Phyllotaxis Altın Açı)

var _fx_layer: CanvasLayer
var _soft_square_tex: ImageTexture
var _rng := RandomNumberGenerator.new()

var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0
var _active_camera: Camera2D = null

## --- Efekt önceliği (aynı anda çok efekt patlayınca ekran boğulmasın) ---
## Her efekt kısa bir "yük" ekler; yük zamanla erir. Yük eşiği aşınca düşük
## öncelikli efektler (kıvılcım, halka) atlanır. Yüksek öncelikliler (satır ışığı,
## kombo yıldızı, tam temizlik, rekor) her zaman çizilir. Oynanışa ve puana etkisi yok.
enum FxPrio { LOW, MID, HIGH }
const FX_DECAY_PER_SEC: float = 9.0
const FX_LIMIT_LOW: float = 4.0
const FX_LIMIT_MID: float = 7.0
const SHAKE_MAX: float = 9.0
var fx_load: float = 0.0
var fx_skipped: int = 0


## Az hareket ayarı (Ayarlar > Ses & Oynanış). Açıkken sarsıntı, hit-stop, büyük
## parlamalar ve uçan küreler kapanır; satır ışığı kısa ve sade kalır.
func reduced_motion() -> bool:
	return ThemeManager.reduced_motion


## Efekt bütçesi: çizilmesine izin verilirse true döner ve yükü ekler.
func fx_admit(cost: float, prio: int) -> bool:
	if prio == FxPrio.HIGH:
		fx_load += cost
		return true
	var limit: float = FX_LIMIT_MID if prio == FxPrio.MID else FX_LIMIT_LOW
	if reduced_motion():
		limit *= 0.5
	if fx_load + cost > limit:
		fx_skipped += 1
		return false
	fx_load += cost
	return true


func _ready() -> void:
	_rng.randomize()
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 35
	add_child(_fx_layer)
	_soft_square_tex = _build_soft_square_texture(16)


func _process(delta: float) -> void:
	if fx_load > 0.0:
		fx_load = maxf(0.0, fx_load - delta * FX_DECAY_PER_SEC)
	if _shake_duration <= 0.0:
		return

	_shake_elapsed += delta
	var cam: Camera2D = _resolve_camera()
	if _shake_elapsed >= _shake_duration:
		_shake_duration = 0.0
		_shake_intensity = 0.0
		_shake_elapsed = 0.0
		if cam != null and is_instance_valid(cam):
			cam.offset = Vector2.ZERO
		return

	var remain_t: float = 1.0 - clampf(_shake_elapsed / _shake_duration, 0.0, 1.0)
	var cur_strength: float = _shake_intensity * remain_t * remain_t
	if cam != null and is_instance_valid(cam):
		cam.offset = Vector2(
			_rng.randf_range(-cur_strength, cur_strength),
			_rng.randf_range(-cur_strength, cur_strength)
		)


func _resolve_camera() -> Camera2D:
	if _active_camera != null and is_instance_valid(_active_camera):
		return _active_camera
	var vp: Viewport = get_viewport()
	if vp != null:
		_active_camera = vp.get_camera_2d()
	return _active_camera


func shake(intensity: float, duration: float = 0.18) -> void:
	if reduced_motion():
		return
	_active_camera = _resolve_camera()
	# Üst üste binen sarsıntılar toplanmaz; en güçlüsü geçerli, üst sınırlı.
	_shake_intensity = minf(SHAKE_MAX, maxf(_shake_intensity, intensity * 0.55))
	_shake_duration = maxf(_shake_duration - _shake_elapsed, duration)
	_shake_elapsed = 0.0


## Büyük kombolarda kısa mikro-duraksama (hit-stop) ile patlama hissini güçlendirir;
## 0.25 hız ve 0.024sn ile sonraki parça sürüklemesini asla ağırlaştırmaz.
func hit_stop(duration: float = 0.024) -> void:
	if DisplayServer.get_name() == "headless" or reduced_motion():
		return
	if Engine.time_scale < 0.5:
		return
	Engine.time_scale = 0.25
	get_tree().create_timer(minf(duration, 0.028), true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
	)


var _burst_pool: Array[CPUParticles2D] = []
var _burst_cursor: int = 0
const BURST_POOL_SIZE: int = 24

var _shatter_pool: Array[Sprite2D] = []
var _shatter_tweens: Array[Tween] = []
var _shatter_cursor: int = 0
const SHATTER_POOL_SIZE: int = 64


func clear_active_fx() -> void:
	_shake_intensity = 0.0
	_shake_duration = 0.0
	_shake_elapsed = 0.0
	if _active_camera != null and is_instance_valid(_active_camera):
		_active_camera.offset = Vector2.ZERO
	Engine.time_scale = 1.0
	for i in range(_shatter_tweens.size()):
		if _shatter_tweens[i] != null and _shatter_tweens[i].is_valid():
			_shatter_tweens[i].kill()
		_shatter_tweens[i] = null
	for sp in _shatter_pool:
		if is_instance_valid(sp):
			sp.visible = false
	for bp in _burst_pool:
		if is_instance_valid(bp):
			bp.emitting = false


func _ensure_shatter_pool() -> void:
	if _fx_layer == null or _soft_square_tex == null or not _shatter_pool.is_empty():
		return
	for _i in range(SHATTER_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = _soft_square_tex
		sp.visible = false
		_fx_layer.add_child(sp)
		_shatter_pool.append(sp)
		_shatter_tweens.append(null)


## Block Blast tarzı 4'lü dönen küp parçalanma efekti (sıfır tahsisli 64'lü havuz, 60 FPS).
func shatter_tile_at(world_pos: Vector2, tile_size: float, color: Color) -> void:
	if not fx_admit(0.12, FxPrio.LOW):
		return
	if _fx_layer == null or _soft_square_tex == null or DisplayServer.get_name() == "headless":
		return
	_ensure_shatter_pool()
	if _shatter_pool.is_empty():
		return
	var tex_sz: float = maxf(1.0, float(_soft_square_tex.get_width()))
	var quad_sz: float = maxf(10.0, tile_size * 0.46)
	var base_sc: float = quad_sz / tex_sz
	var offsets: Array[Vector2] = [
		Vector2(-quad_sz * 0.52, -quad_sz * 0.52),
		Vector2(quad_sz * 0.52, -quad_sz * 0.52),
		Vector2(-quad_sz * 0.52, quad_sz * 0.52),
		Vector2(quad_sz * 0.52, quad_sz * 0.52)
	]
	for q in range(4):
		var slot_idx: int = _shatter_cursor
		var sp: Sprite2D = _shatter_pool[slot_idx]
		_shatter_cursor = (_shatter_cursor + 1) % _shatter_pool.size()
		if slot_idx < _shatter_tweens.size() and _shatter_tweens[slot_idx] != null and _shatter_tweens[slot_idx].is_valid():
			_shatter_tweens[slot_idx].kill()
		var start_p: Vector2 = world_pos + offsets[q]
		sp.position = start_p
		sp.rotation = 0.0
		sp.scale = Vector2(base_sc, base_sc)
		sp.modulate = color.lightened(0.18) if q < 2 else color
		sp.visible = true

		var dir_x: float = (-1.0 if q % 2 == 0 else 1.0) * randf_range(55.0, 155.0)
		var peak_y: float = randf_range(-135.0, -65.0) if q < 2 else randf_range(-85.0, -35.0)
		var fall_y: float = randf_range(120.0, 230.0)
		var spin: float = (-1.0 if q % 2 == 0 else 1.0) * randf_range(4.5, 9.5)
		var dur: float = randf_range(0.34, 0.46)
		var tw := sp.create_tween()
		if slot_idx < _shatter_tweens.size():
			_shatter_tweens[slot_idx] = tw
		tw.set_parallel(true)
		tw.tween_method(func(t: float) -> void:
			if not is_instance_valid(sp):
				return
			# Parabolik sıçrama + yerçekimi düşüşü
			var px: float = start_p.x + dir_x * t
			var py: float = start_p.y + peak_y * t + fall_y * t * t
			sp.position = Vector2(px, py)
		, 0.0, 1.0, dur)
		tw.tween_property(sp, "rotation", spin, dur)
		tw.tween_property(sp, "scale", Vector2(base_sc * 0.15, base_sc * 0.15), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(sp, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			if is_instance_valid(sp):
				sp.visible = false
		)


## Büyük kombo yazısının arkasında dönen altın yıldız ışınları (Block Blast starburst).
func spawn_starburst(center: Vector2, color: Color = Color("#FDE047")) -> void:
	if reduced_motion() or not fx_admit(1.5, FxPrio.HIGH):
		return
	if _fx_layer == null or DisplayServer.get_name() == "headless":
		return
	var sb := Control.new()
	sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb.position = center
	var state := {"rot": 0.0, "sc": 0.25, "a": 0.85}
	sb.draw.connect(func() -> void:
		var r_out: float = 175.0 * float(state["sc"])
		var r_in: float = 34.0 * float(state["sc"])
		var a: float = float(state["a"])
		var rot: float = float(state["rot"])
		for i in range(10):
			var ang: float = rot + float(i) * TAU / 10.0
			var d1 := Vector2(cos(ang), sin(ang))
			var d2 := Vector2(cos(ang + 0.19), sin(ang + 0.19))
			var poly := PackedVector2Array([d1 * r_in, d1 * r_out, d2 * r_out, d2 * r_in])
			sb.draw_colored_polygon(poly, Color(color.r, color.g, color.b, a * 0.55))
		sb.draw_circle(Vector2.ZERO, r_in * 1.4, Color(1.0, 0.98, 0.82, a * 0.5))
	)
	_fx_layer.add_child(sb)
	var tw := sb.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void:
		state["sc"] = v
		sb.queue_redraw()
	, 0.25, 1.15, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void:
		state["rot"] = v
		sb.queue_redraw()
	, 0.0, 0.9, 0.55)
	tw.tween_method(func(v: float) -> void:
		state["a"] = v
		sb.queue_redraw()
	, 0.85, 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(sb.queue_free)


func _ensure_burst_pool() -> void:
	if _fx_layer == null or not _burst_pool.is_empty():
		return
	var v_max: float = 280.0
	for _i in range(BURST_POOL_SIZE):
		var p := CPUParticles2D.new()
		p.texture = _soft_square_tex
		p.emitting = false
		p.one_shot = true
		p.amount = 8
		p.lifetime = 0.30
		p.explosiveness = 0.96
		p.spread = 180.0
		p.gravity = Vector2(0.0, 340.0)
		p.initial_velocity_min = v_max * INV_PHI2
		p.initial_velocity_max = v_max
		p.scale_amount_max = 1.0
		p.scale_amount_min = INV_PHI2
		_fx_layer.add_child(p)
		_burst_pool.append(p)


func burst_at(world_pos: Vector2, color: Color, amount: int = 8) -> void:
	if not fx_admit(0.4, FxPrio.LOW):
		return
	if reduced_motion():
		amount = amount / 2
	if _fx_layer == null:
		return
	_ensure_burst_pool()
	if _burst_pool.is_empty():
		return
	var p: CPUParticles2D = _burst_pool[_burst_cursor]
	_burst_cursor = (_burst_cursor + 1) % _burst_pool.size()
	p.position = world_pos
	p.amount = clampi(amount, 5, 16)
	p.color = color
	p.restart()
	p.emitting = true


func spawn_golden_ring(center: Vector2, max_radius: float, color: Color) -> void:
	if reduced_motion() or not fx_admit(0.8, FxPrio.MID):
		return
	if _fx_layer == null:
		return
	var ring := Control.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.position = center
	var state := {"r": max_radius * INV_PHI2 * 0.5, "a": 0.42}
	ring.draw.connect(func() -> void:
		var r_cur: float = float(state["r"])
		var a_cur: float = float(state["a"])
		ring.draw_arc(Vector2.ZERO, r_cur, 0.0, TAU, 48, Color(color.r, color.g, color.b, a_cur), 2.0, true)
		ring.draw_arc(Vector2.ZERO, r_cur * INV_PHI, 0.0, TAU, 40, Color(0.92, 0.88, 0.78, a_cur * INV_PHI), 1.2, true)
	)
	_fx_layer.add_child(ring)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void:
		state["r"] = v
		ring.queue_redraw()
	, max_radius * INV_PHI2 * 0.5, max_radius, INV_PHI2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a: float) -> void:
		state["a"] = a
		ring.queue_redraw()
	, 0.42, 0.0, INV_PHI2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(ring.queue_free)


func flash_line(center: Vector2, size: Vector2, color: Color) -> void:
	# Satır ışığı oyuncuya hangi satırın gittiğini gösterir: her zaman çizilir.
	fx_admit(0.6, FxPrio.HIGH)
	if _fx_layer == null or _soft_square_tex == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = _soft_square_tex
	sprite.position = center
	var tex_sz: float = maxf(1.0, float(_soft_square_tex.get_width()))
	var start_scale := Vector2(maxf(1.0, size.x) / tex_sz, maxf(1.0, size.y) / tex_sz)
	sprite.scale = start_scale
	sprite.modulate = Color(color.r, color.g, color.b, 0.82)
	_fx_layer.add_child(sprite)

	# Beyaz-parlak çekirdek şimşek şeridi (Block Blast neon beam sweep)
	var core := Sprite2D.new()
	core.texture = _soft_square_tex
	core.position = center
	var is_horizontal: bool = size.x >= size.y
	core.scale = Vector2(start_scale.x, start_scale.y * 0.42) if is_horizontal else Vector2(start_scale.x * 0.42, start_scale.y)
	core.modulate = Color(1.0, 0.99, 0.90, 0.95)
	_fx_layer.add_child(core)

	var end_scale := Vector2(start_scale.x * 1.08, 0.04) if is_horizontal else Vector2(0.04, start_scale.y * 1.08)

	var dur: float = 0.16 if reduced_motion() else 0.24
	var tw := sprite.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "scale", end_scale, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(core, "scale", end_scale * 0.5, dur * 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(core, "modulate:a", 0.0, dur * 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(sprite):
			sprite.queue_free()
		if is_instance_valid(core):
			core.queue_free()
	)
	spawn_golden_ring(center, minf(size.x, size.y) * PHI * 1.3, color)


func play_all_clear_celebration(board_center: Vector2) -> void:
	fx_admit(2.0, FxPrio.HIGH)
	shake(10.0, INV_PHI2)
	spawn_golden_ring(board_center, 220.0, Color("#FDE68A"))
	if reduced_motion():
		burst_at(board_center, Color("#FEF08A"), 12)
		return
	var colors: Array[Color] = [
		Color("#FDE68A"),
		Color("#4AE3A7"),
		Color("#F59E0B"),
		Color("#C084FC"),
		Color("#60A5FA"),
		Color("#F87171"),
		Color("#34D399"),
		Color("#FBBF24")
	]
	# Altın Açı (137.508°) Phyllotaxis spiral patlaması
	for i in range(colors.size()):
		var angle: float = float(i) * GOLDEN_ANGLE
		var dist: float = 34.0 * sqrt(float(i + 1)) * INV_PHI * 1.6
		var offset := Vector2(cos(angle), sin(angle)) * dist
		burst_at(board_center + offset, colors[i], 13)
	burst_at(board_center, Color("#FEF08A"), 21)


func _build_soft_square_texture(px_size: int) -> ImageTexture:
	var img := Image.create(px_size, px_size, false, Image.FORMAT_RGBA8)
	var half: float = float(px_size - 1) * 0.5
	for y in range(px_size):
		for x in range(px_size):
			var dx: float = absf(float(x) - half) / maxf(1.0, half)
			var dy: float = absf(float(y) - half) / maxf(1.0, half)
			# Altın oranlı yumuşak kristal baklava/kare parçacık
			var diamond: float = (dx + dy) * INV_PHI + maxf(dx, dy) * INV_PHI2
			var alpha: float = clampf(1.0 - maxf(0.0, diamond - INV_PHI) / INV_PHI2, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha * alpha))
	return ImageTexture.create_from_image(img)


## Patlayan satırlardan yukarıdaki SKOR/ALTIN sayacına kavis çizerek uçan parıltı küreleri.
func fly_orbs_to(from_pos: Vector2, target_pos: Vector2, color: Color, count: int = 5, on_arrive: Callable = Callable()) -> void:
	if _fx_layer == null or DisplayServer.get_name() == "headless":
		return
	if reduced_motion():
		if on_arrive.is_valid():
			on_arrive.call()
		return
	var n: int = clampi(count, 2, 10)
	for i in range(n):
		var orb := Control.new()
		orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		orb.position = from_pos + Vector2(_rng.randf_range(-42.0, 42.0), _rng.randf_range(-16.0, 16.0))
		var orb_col: Color = color
		orb.draw.connect(func() -> void:
			orb.draw_circle(Vector2.ZERO, 9.5, Color(orb_col.r, orb_col.g, orb_col.b, 0.35))
			orb.draw_circle(Vector2.ZERO, 5.5, orb_col)
			orb.draw_circle(Vector2(-1.5, -1.5), 2.2, Color(1.0, 1.0, 1.0, 0.85))
		)
		_fx_layer.add_child(orb)
		var start_p: Vector2 = orb.position
		var ctrl_p: Vector2 = (start_p + target_pos) * 0.5 + Vector2(_rng.randf_range(-90.0, 90.0), -60.0)
		var dur: float = 0.28 + float(i) * 0.032
		var is_last: bool = (i == n - 1)
		var tw := orb.create_tween()
		tw.tween_method(func(t: float) -> void:
			var u: float = 1.0 - t
			orb.position = u * u * start_p + 2.0 * u * t * ctrl_p + t * t * target_pos
		, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			if is_last and on_arrive.is_valid():
				on_arrive.call()
			orb.queue_free()
		)


## Oyun içi anlık Yeni Rekor konfetisi (oyunu durdurmadan üstten yağar).
func play_record_confetti() -> void:
	if _fx_layer == null or DisplayServer.get_name() == "headless" or reduced_motion():
		return
	fx_admit(2.0, FxPrio.HIGH)
	var vp: Viewport = get_viewport()
	var w: float = vp.get_visible_rect().size.x if vp != null else 720.0
	var cols: Array[Color] = [Color("#FDE047"), Color("#4AE3A7"), Color("#F59E0B"), Color("#C084FC"), Color("#60A5FA")]
	for i in range(5):
		var pos := Vector2(w * (0.15 + float(i) * 0.175), 90.0)
		burst_at(pos, cols[i], 14)
