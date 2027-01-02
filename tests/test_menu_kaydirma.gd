extends SceneTree

const MENU := "res://scenes/MainMenu.tscn"
const CLAN := "res://scenes/ClanScene.tscn"
const SHOP := "res://scenes/ShopScene.tscn"
var failed := false


func _initialize() -> void:
	_verify.call_deferred()


func _pass_or_fail(ok: bool, description: String) -> void:
	print(("PASS " if ok else "FAIL ") + description)
	failed = failed or not ok


func _drag(start: Vector2, end: Vector2, hold := false, on_hold: Callable = Callable()) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = start if down else end
		root.push_input(event, true)
		if down:
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.position = end
			motion.relative = end - start
			root.push_input(motion, true)
			if hold:
				await process_frame
				await process_frame
				await create_timer(0.15).timeout
				var follows := is_equal_approx(current_scene.position.x, clampf(end.x - start.x, -current_scene.size.x, current_scene.size.x))
				_pass_or_fail(follows, "Sayfa parmağı takip eder")
				if on_hold.is_valid():
					on_hold.call()
	await create_timer(0.45).timeout


func _check(path: String, description: String) -> void:
	var ok := current_scene != null and current_scene.scene_file_path == path
	_pass_or_fail(ok, description)


func _verify() -> void:
	Engine.set_meta("first_menu_session", true)
	root.get_node("ThemeManager").reduced_motion = false
	change_scene_to_file(MENU)
	await scene_changed
	await process_frame

	var w: float = current_scene.size.x
	var start: Vector2 = current_scene.size * Vector2(0.5, 0.23)

	# 1) Canlı takip + kısa hareket menüde kalır + navbar ölçek senkronu
	var clan_scaled := [false]
	await _drag(start, start + Vector2(w * 0.2, 0), true, func() -> void:
		if is_instance_valid(current_scene._nav_clan_btn):
			clan_scaled[0] = current_scene._nav_clan_btn.scale.x > 1.01
	)
	_pass_or_fail(clan_scaled[0], "Sağa sürüklerken Klan sekmesi ölçeklenir")
	_check(MENU, "Kısa hareket menüde kalır")
	_pass_or_fail(is_equal_approx(current_scene.position.x, 0.0), "Sayfa başlangıç konumuna dönmedi kontrolü")
	_pass_or_fail(is_instance_valid(current_scene._nav_clan_btn) and is_equal_approx(current_scene._nav_clan_btn.scale.x, 1.0), "Geri oturunca Klan sekmesi eski ölçeğine döner")

	# 2) Buton tıklama koruması: buton üzerinde başlayan yatay sürükleme tıklama tetiklemez
	var chip_btn: Button = null
	var tm := root.get_node("ThemeManager")
	for b in current_scene.find_children("*", "Button", true, false):
		if b is Button and b.text == tm.localize("ÖZEL"):
			chip_btn = b
			break
	if chip_btn != null:
		var pressed_count := [0]
		chip_btn.pressed.connect(func() -> void: pressed_count[0] += 1)
		var btn_center := chip_btn.get_global_rect().get_center()
		await _drag(btn_center, btn_center + Vector2(110, 0), true)
		_pass_or_fail(pressed_count[0] == 0 and not chip_btn.is_pressed(), "Buton üzerinde yatay kaydırma tıklamayı iptal eder")
	else:
		_pass_or_fail(false, "ÖZEL butonu bulunamadı")

	# 3) Dikey ağırlıklı hareket menüde kalır
	await _drag(start, start + Vector2(130, 260))
	_check(MENU, "Dikey ağırlıklı hareket menüde kalır")

	# 4) Çıkış penceresi kaydırmayı engeller
	current_scene._exit_modal.show()
	await _drag(start, start + Vector2(220, 0))
	_check(MENU, "Çıkış penceresi kaydırmayı engeller")
	current_scene._exit_modal.hide()

	# 5) Hızlı kaydırma (flick): Ana Menü -> Klan -> Ana Menü -> Pazar
	await _drag(start, start + Vector2(220, 25))
	_check(CLAN, "Sağa kaydırma Klan ekranını açar")
	await _drag(start, start - Vector2(220, 0))
	_check(MENU, "Klandan sola kaydırarak ana menüye dönülür")
	await _drag(start, start - Vector2(220, 25))
	_check(SHOP, "Sola kaydırma Pazarı açar")
	await process_frame

	# 6) Yatay / Dikey Kaydırma Kilidi (Pazar ScrollContainer içinde)
	var scroll: ScrollContainer = current_scene._scroll
	var scroll_center := scroll.get_global_rect().get_center()
	scroll.scroll_vertical = 0
	# 6a) Dikey sürükleme Pazarı aşağı kaydırır ve sayfayı değiştirmez
	await _drag(scroll_center, scroll_center + Vector2(18, -220))
	_check(SHOP, "Pazarda dikey sürükleme sayfayı değiştirmez")
	_pass_or_fail(scroll.scroll_vertical > 0, "Pazarda dikey sürükleme listeyi kaydırır")

	# 6b) Yatay sürükleme (hafif dikey sapmayla) listeyi kaydırmadan sayfayı yavaşça yarıyı geçerek ana menüye döndürür
	var before_v: int = scroll.scroll_vertical
	var half_plus: float = w * 0.55
	var drag_start := Vector2(scroll_center.x * 0.5, scroll_center.y)
	var scrolled_during_horiz := [false]
	await _drag(drag_start, drag_start + Vector2(half_plus, 20), true, func() -> void:
		if is_instance_valid(scroll) and scroll.scroll_vertical != before_v:
			scrolled_during_horiz[0] = true
	)
	_pass_or_fail(not scrolled_during_horiz[0], "Yatay kaydırma sırasında Pazar dikey listesi kilitli kalır")
	_check(MENU, "Pazardan yavaşça yarıyı geçince ana menüye dönülür")

	# 7) Programatik slide_to_page ile geçiş (go_to_page)
	current_scene.slide_to_page(SHOP)
	await create_timer(0.1).timeout
	_check(SHOP, "slide_to_page Pazar ekranına geçer")
	current_scene.slide_to_page(MENU)
	await create_timer(0.1).timeout
	_check(MENU, "slide_to_page Ana Menüye döner")

	# 8) Siyah 1 kare flaş koruması: _finish_page(true) aynı karede current_scene'i ağaçta tutar
	current_scene._prepare_neighbor(-1)
	current_scene._finish_page(true)
	var no_black_frame := current_scene != null and current_scene.is_inside_tree() and current_scene.scene_file_path == SHOP
	_pass_or_fail(no_black_frame, "Sayfa geçişi boş/siyah kare bırakmadan aynı karede tamamlanır")

	quit(1 if failed else 0)
