extends SceneTree


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var shop = load("res://scenes/ShopScene.tscn").instantiate()
	root.add_child(shop)
	await process_frame
	var tm := root.get_node("ThemeManager")
	var balances: int = root.get_node("GameState").coins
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
	if balances != root.get_node("GameState").coins:
		print("FAIL: Raf geçişinde bakiye değişti")
		quit(1)
		return
	print("PASS: Üç pazar rafı arasında gezinme ve bakiyenin korunması")
	shop.queue_free()
	await process_frame
	quit()
