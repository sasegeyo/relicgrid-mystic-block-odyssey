extends SceneTree

const MENU := "res://scenes/MainMenu.tscn"
var failed := false


func _initialize() -> void:
	_verify.call_deferred()


func _drag(start: Vector2, end: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = start if down else end
		root.push_input(event, true)
	await create_timer(0.45).timeout


func _check(path: String, description: String) -> void:
	var ok := current_scene != null and current_scene.scene_file_path == path
	print(("PASS " if ok else "FAIL ") + description)
	failed = failed or not ok


func _verify() -> void:
	Engine.set_meta("first_menu_session", true)
	change_scene_to_file(MENU)
	await scene_changed
	var start: Vector2 = current_scene.size * Vector2(0.5, 0.23)
	await _drag(start, start + Vector2(28, 0))
	_check(MENU, "Kısa hareket menüde kalır")
	await _drag(start, start + Vector2(130, 260))
	_check(MENU, "Dikey ağırlıklı hareket menüde kalır")
	current_scene._exit_modal.show()
	await _drag(start, start + Vector2(220, 0))
	_check(MENU, "Çıkış penceresi kaydırmayı engeller")
	current_scene._exit_modal.hide()
	await _drag(start, start + Vector2(220, 25))
	_check("res://scenes/ClanScene.tscn", "Sağa kaydırma Klan ekranını açar")
	change_scene_to_file(MENU)
	await scene_changed
	await _drag(start, start - Vector2(220, 25))
	_check("res://scenes/ShopScene.tscn", "Sola kaydırma Pazarı açar")
	quit(1 if failed else 0)
