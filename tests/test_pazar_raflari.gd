extends SceneTree


func _initialize() -> void:
	_verify.call_deferred()


func _tap_control(ctrl: Control) -> void:
	var pt := ctrl.size * 0.5
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pt
	ctrl.gui_input.emit(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pt
	ctrl.gui_input.emit(up)


func _verify() -> void:
	var shop = load("res://scenes/ShopScene.tscn").instantiate()
	root.add_child(shop)
	await process_frame
	var tm := root.get_node("ThemeManager")
	var gs := root.get_node("GameState")
	var balances: int = gs.coins
	var collection: Button
	var supplies: Button
	var offers: Button
	for button in shop.find_children("*", "Button", true, false):
		if button.text == tm.localize("Koleksiyon"):
			collection = button
		if button.text == tm.localize("Malzemeler"):
			supplies = button
		if button.text == tm.localize("Teklifler"):
			offers = button
	if not collection or not offers or not supplies:
		print("FAIL: Pazar sekmeleri eksik")
		quit(1)
		return
	var pages: VBoxContainer
	for child in shop._scroll.get_children():
		if child is VBoxContainer:
			pages = child
	if pages == null or pages.get_child_count() != 3:
		print("FAIL: Pazar raflarının içerikleri eksik")
		quit(1)
		return
	for pair in [[collection, 1], [offers, 2], [supplies, 0]]:
		pair[0].pressed.emit()
		await process_frame
		for i in range(3):
			if pages.get_child(i).visible != (i == pair[1]):
				print("FAIL: Seçilen pazar rafı görünmeli")
				quit(1)
				return
	if balances != gs.coins:
		print("FAIL: Raf geçişinde bakiye değişti")
		quit(1)
		return
	print("PASS: Üç pazar rafı arasında gezinme ve bakiyenin korunması")

	# Satın alma sonrası kaydırma konumu korunmalı (en üste atmamalı)
	gs.coins = 5000
	shop._rebuild_shop()
	await process_frame
	await process_frame
	collection.pressed.emit()
	await process_frame
	await process_frame
	tm.sync_touch_scroll(shop._scroll, 260)
	await process_frame
	var before_y: int = shop._scroll.scroll_vertical
	shop._rebuild_shop()
	await process_frame
	await process_frame
	await process_frame
	var after_y: int = shop._scroll.scroll_vertical
	if before_y > 0 and after_y < before_y - 20:
		print("FAIL: Pazar yeniden kurulunca kaydırma konumu en üste attı (%d -> %d)" % [before_y, after_y])
		quit(1)
		return
	print("PASS: Pazar satın alma sonrası kaydırma konumunu korur")

	# Görev kutucuğunun herhangi bir yerine basınca tamamlanmış görev ödülü alınmalı
	var dq := root.get_node("DailyQuests")
	var qs: Array = dq.get_quests()
	if not qs.is_empty():
		qs[0]["progress"] = int(qs[0]["target"])
		qs[0]["claimed"] = false
		var qp: Control = load("res://scripts/QuestsPanel.gd").new()
		root.add_child(qp)
		await process_frame
		await process_frame
		var quest_card: Control = qp._list_vb.get_child(0)
		_tap_control(quest_card)
		await process_frame
		if not bool(dq.get_quests()[0]["claimed"]):
			print("FAIL: Tamamlanan görev kutucuğuna basınca ödül alınmadı")
			quit(1)
			return
		print("PASS: Tamamlanan görev kutucuğuna basınca ödül alınıyor")
		qp.queue_free()
		await process_frame

	shop.queue_free()
	await process_frame
	quit(0)
