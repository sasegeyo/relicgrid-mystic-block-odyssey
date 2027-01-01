extends SceneTree

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + label)


func run() -> void:
	var gs := root.get_node("GameState")
	gs.leave_clan()
	var scene = load("res://scenes/ClanScene.tscn").instantiate()
	root.add_child(scene)
	scene._active_tab = 1
	scene._rebuild()
	await process_frame
	var name_field: LineEdit = scene._name_input
	var buttons: Array[Node] = scene.find_children("*", "Button", true, false)
	var create: Button
	var colors: Array[Button] = []
	for button: Button in buttons:
		if button.toggle_mode and button.button_group != null:
			colors.append(button)
		if button.text == root.get_node("ThemeManager").localize("KLANI KUR"):
			create = button
	check(create != null and create.disabled, "Kısa adla klan kurulamaz")
	name_field.text = "Ay Taşı"
	name_field.text_changed.emit(name_field.text)
	gs.best_normal_endless = gs.CLAN_CREATE_MIN_RECORD - 1
	gs.best_special_endless = 0
	gs.coins = gs.CLAN_CREATE_MIN_COINS + 1750
	gs.state_updated.emit()
	check(create.disabled and not gs.create_clan("Ay Taşı"), "Rekor eşiğinin bir puan altında kurulum engellenir")
	gs.best_special_endless = gs.CLAN_CREATE_MIN_RECORD
	gs.coins = gs.CLAN_CREATE_MIN_COINS - 1
	gs.state_updated.emit()
	check(scene._coin_label.text == str(gs.coins), "Altın göstergesi güncel bakiye ile eşleşir")
	check(create.disabled and not gs.create_clan("Ay Taşı"), "Altın eşiğinin bir altında kurulum engellenir")
	gs.coins = gs.CLAN_CREATE_MIN_COINS + 1750
	gs.state_updated.emit()
	colors[2].pressed.emit()
	check(scene._name_input == name_field and name_field.text == "Ay Taşı" and not create.disabled, "Amblem seçiminde ad ve form korunur")
	create.pressed.emit()
	await process_frame
	check(gs.coins == 1750, "Klan kurulurken 3000 altın bir kez alınır")
	check(gs.clan_name == "Ay Taşı" and gs.clan_palette == "amethyst", "Seçilen amblem ve ad üyeliğe taşınır")
	check(not gs.create_clan("Yeni") and not gs.join_preset_clan(gs.PRESET_CLANS[0].id), "Mevcut üyelik doğrudan değiştirilemez")
	gs.load_save()
	check(gs.is_in_clan() and gs.coins == 1750, "Kayıt yeniden yüklenince ücret ve üyelik korunur")
	var start_gold: int = gs.coins
	check(not gs.equip_clan_logo(6), "Sahip olunmayan logo kuşanılamaz")
	gs.coins = gs.CLAN_LOGO_PRICE - 1
	check(not gs.buy_clan_logo(6) and gs.coins == gs.CLAN_LOGO_PRICE - 1, "Yetersiz bakiye logoya harcanmaz")
	gs.coins = gs.CLAN_LOGO_PRICE + start_gold
	check(gs.buy_clan_logo(6) and gs.coins == start_gold, "Logo bir kere satın alınır")
	check(not gs.buy_clan_logo(6) and gs.coins == start_gold, "Satın alınan logo tekrar ücretlendirilmez")
	check(gs.equip_clan_logo(6), "Satın alınan logo mevcut klanda kuşanılır")
	gs.load_save()
	check(gs.owns_clan_logo(6) and gs.clan_rune == 6, "Logo sahipliği ve kuşanılan logo kayıtla taşınır")
	scene._confirm_leave()
	scene._leave_modal._on_secondary()
	await process_frame
	check(gs.is_in_clan(), "Ayrılmayı iptal etmek üyeliği korur")
	gs.clan_weekly_contribution = 8500
	scene._rebuild()
	await process_frame
	check(not gs.claim_clan_chest(0).is_empty() and gs.claim_clan_chest(0).is_empty(), "Aynı sandık yalnızca bir kez alınır")
	scene._confirm_leave()
	scene._leave_modal._on_primary()
	await process_frame
	check(not gs.is_in_clan(), "Onayla ayrılınca klan listesine dönülür")
	scene.queue_free()
	await process_frame
	quit(1 if failures else 0)
