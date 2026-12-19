extends SceneTree
## Grup 11 (48 dp dokunma alanı) doğrulama testleri.
## Çalıştırma: Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/test_group11.gd

var _failures: Array[String] = []
var _hits: Dictionary = {}


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _buttons(n: Node) -> Array:
	var out: Array = []
	var st: Array = [n]
	while not st.is_empty():
		var x: Node = st.pop_back()
		for ch in x.get_children():
			st.append(ch)
		if x is BaseButton and x.is_visible_in_tree() and not x.disabled:
			out.append(x)
	return out


func _click(at: Vector2, move_to: Variant = null) -> void:
	var vp: Viewport = root
	var dn := InputEventMouseButton.new()
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	dn.position = at
	dn.global_position = at
	vp.push_input(dn, true)
	var up_at: Vector2 = at
	if move_to != null:
		var mm := InputEventMouseMotion.new()
		mm.position = move_to
		mm.global_position = move_to
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		vp.push_input(mm, true)
		up_at = move_to
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = up_at
	up.global_position = up_at
	vp.push_input(up, true)


## Bir sahnedeki küçük düğmeler: hedef kenarına dokununca doğru düğme tetikleniyor mu;
## halka bölgeleri çakışıyor mu, başka düğmeye / tahtaya / tepsiye taşıyor mu.
func _audit_scene(scene_path: String, tm) -> Dictionary:
	var sc: Node = (load(scene_path) as PackedScene).instantiate()
	root.add_child(sc)
	await _frames(8)
	var vp_rect: Rect2 = root.get_visible_rect()
	var btns: Array = _buttons(sc)
	var need: float = tm.hit_min_units()
	# Taklit: düğmelerin pressed sinyalini say, gerçek işleyicilerin yan etkisi olmasın diye sinyali bağlantısız test etmek yerine sayaç ekle
	_hits.clear()
	# Gerçek işleyiciler (sahne değiştirme vb.) test boyunca ayrılır, yerine sayaç bağlanır
	var saved: Array = []
	for b in btns:
		var bb: BaseButton = b
		for sig in ["pressed", "toggled", "button_down", "button_up"]:
			for c in bb.get_signal_connection_list(sig):
				bb.disconnect(sig, c["callable"])
				saved.append([bb, sig, c["callable"], c["flags"]])
		var iid: int = bb.get_instance_id()
		bb.pressed.connect(func() -> void: _hits[iid] = int(_hits.get(iid, 0)) + 1)
	var small: int = 0
	var no_pad: int = 0
	var edge_ok: int = 0
	var edge_tested: int = 0
	var wrong: Array = []
	var occluded: int = 0
	for b in btns:
		var bb: BaseButton = b
		var r: Rect2 = bb.get_global_rect()
		if r.size.y >= need and r.size.x >= need:
			# Tam boyutlu hedefin kendi kenarını dene. Bu düğmelerde HitPad gerekmez.
			var inside := Vector2(r.get_center().x, r.end.y - 5.0)
			if scene_path.ends_with("GameScene.tscn") and vp_rect.has_point(inside) and _top_at(inside) == bb:
				edge_tested += 1
				_hits.clear()
				_click(inside)
				await _frames(1)
				if int(_hits.get(bb.get_instance_id(), 0)) == 1 and _hits.size() == 1:
					edge_ok += 1
				else:
					wrong.append(str(bb.name))
			continue
		small += 1
		var pad: Control = bb.get_node_or_null("HitPad")
		if pad == null or not pad.visible:
			no_pad += 1
			continue
		# Halkanın içinde, düğmenin hemen altında/üstünde bir nokta (sahibi bu düğmeyse)
		# Düğme bir pencerenin altında kalıyorsa (en üstte değilse) atla
		if _top_at(r.get_center()) != bb:
			continue
		var probe: Vector2 = Vector2.ZERO
		var found: bool = false
		for cand in [Vector2(r.get_center().x, r.end.y + 4.0), Vector2(r.get_center().x, r.position.y - 4.0), Vector2(r.end.x + 4.0, r.get_center().y), Vector2(r.position.x - 4.0, r.get_center().y)]:
			if vp_rect.has_point(cand) and tm.hit_owner_at(cand) == bb:
				if _top_at(cand) == pad:
					probe = cand
					found = true
					break
				occluded += 1
		if not found:
			continue
		edge_tested += 1
		_hits.clear()
		_click(probe)
		await _frames(1)
		if int(_hits.get(bb.get_instance_id(), 0)) == 1 and _hits.size() == 1:
			edge_ok += 1
		else:
			var mm := InputEventMouseMotion.new()
			mm.position = probe
			mm.global_position = probe
			root.push_input(mm, true)
			var hov: Control = root.gui_get_hovered_control()
			wrong.append("%s @%s → %s üstte: %s" % [(bb as Button).text if bb is Button else str(bb.name), probe, str(_hits), str(hov.get_path()) + " filter=" + str(hov.mouse_filter) if hov != null else "yok"])
	# Örnekleme: halka bölgesindeki her nokta en fazla bir düğmeye ait, başka düğmenin gerçek alanına taşmıyor
	var overlap_bad: int = 0
	var samples: int = 0
	var step: float = 6.0
	var y: float = 0.0
	while y < vp_rect.size.y:
		var x: float = 0.0
		while x < vp_rect.size.x:
			var gp := Vector2(x, y)
			var owner: BaseButton = tm.hit_owner_at(gp)
			if owner != null and is_instance_valid(owner):
				samples += 1
				for b in btns:
					var bb: BaseButton = b
					if bb != owner and bb.get_global_rect().has_point(gp) and not owner.get_global_rect().has_point(gp):
						overlap_bad += 1
			x += step
		y += step
	if is_instance_valid(sc):
		sc.queue_free()
	await _frames(3)
	return {"occluded": occluded, "small": small, "no_pad": no_pad, "edge_ok": edge_ok, "edge_tested": edge_tested, "wrong": wrong, "overlap_bad": overlap_bad, "samples": samples}


func _top_at(p: Vector2) -> Control:
	var mm := InputEventMouseMotion.new()
	mm.position = p
	mm.global_position = p
	root.push_input(mm, true)
	return root.gui_get_hovered_control()


func _run() -> void:
	var tm = root.get_node("ThemeManager")
	var gs = root.get_node("GameState")
	var an = root.get_node("AnalyticsManager")
	tm.lang = "tr"
	an.consent_granted = true
	an.has_consent_decision = true
	gs.first_launch_done = true
	gs.endless_tutorial_done = true

	_assert(is_equal_approx(tm.hit_min_units(), 96.0), "Hedef: masaüstünde 48 dp ≈ 96 birim (360 dp referans telefon)")

	# Saf kurallar: yapay iki düğme
	var holder := Control.new()
	holder.size = Vector2(720, 1280)
	root.add_child(holder)
	var a := Button.new()
	a.position = Vector2(100, 100)
	a.size = Vector2(200, 64)
	holder.add_child(a)
	var b2 := Button.new()
	b2.position = Vector2(100, 176)  # 12 birim boşluk: halkalar çakışır
	b2.size = Vector2(200, 64)
	holder.add_child(b2)
	await _frames(3)
	_assert(a.get_node_or_null("HitPad") != null, "Halka: küçük düğmeye otomatik eklendi")
	_assert(a.size == Vector2(200, 64) and a.get_combined_minimum_size().y <= 64.0, "Halka: düğmenin boyutu ve görünüşü değişmedi")
	_assert(a.get_child_count() == 0, "Halka: iç düğüm (get_children'da görünmüyor)")
	_assert(tm.hit_owner_at(Vector2(200, 168)) == a, "Çakışma: boşluğun üst yarısı üstteki düğmenin")
	_assert(tm.hit_owner_at(Vector2(200, 172)) == b2, "Çakışma: boşluğun alt yarısı alttaki düğmenin")
	_assert(tm.hit_owner_at(Vector2(200, 92)) == a, "Halka: düğmenin 8 birim üstü düğmeye ait")
	_assert(tm.hit_owner_at(Vector2(200, 80)) == null, "Halka: 10 birimden uzak nokta kimsenin değil")
	_assert(tm.hit_owner_at(Vector2(200, 130)) == a and tm.hit_owner_at(Vector2(200, 200)) == b2, "Halka: gerçek düğme alanı her zaman o düğmenin")
	var cnt: Array = [0, 0]
	a.pressed.connect(func() -> void: cnt[0] += 1)
	b2.pressed.connect(func() -> void: cnt[1] += 1)
	_click(Vector2(200, 94))
	await _frames(1)
	_assert(cnt == [1, 0], "Dokunuş: halkaya dokununca düğme bir kez tetiklendi (%s)" % str(cnt))
	_click(Vector2(200, 172))
	await _frames(1)
	_assert(cnt == [1, 1], "Dokunuş: çakışan bölgede en yakın düğme tetiklendi (%s)" % str(cnt))
	_click(Vector2(200, 94), Vector2(200, 60))
	await _frames(1)
	_assert(cnt == [1, 1], "Dokunuş: basıp sürükleyince (kaydırma) tetiklenmedi")
	a.disabled = true
	_click(Vector2(200, 94))
	await _frames(1)
	_assert(cnt == [1, 1], "Dokunuş: devre dışı düğme halkadan da tetiklenmiyor")
	a.disabled = false
	var blocker := Control.new()
	blocker.position = Vector2(100, 40)
	blocker.size = Vector2(200, 56)
	holder.add_child(blocker)
	tm.register_hit_blocker(blocker)
	_assert(tm.hit_owner_at(Vector2(200, 94)) == null, "Engel: tahta/tepsi alanına halka taşmıyor")
	blocker.queue_free()
	var tog := Button.new()
	tog.toggle_mode = true
	tog.position = Vector2(400, 400)
	tog.size = Vector2(64, 64)
	holder.add_child(tog)
	await _frames(2)
	_click(Vector2(432, 470))
	await _frames(1)
	_assert(tog.button_pressed, "Dokunuş: açma/kapama düğmesi halkadan da değişiyor")
	holder.queue_free()
	await _frames(2)

	# Gerçek ekranlar
	for sp in ["res://scenes/MainMenu.tscn", "res://scenes/GameScene.tscn", "res://scenes/ShopScene.tscn", "res://scenes/BattlePassScene.tscn", "res://scenes/WeeklyCohort.tscn", "res://scenes/ClanScene.tscn", "res://scenes/CampaignMap.tscn"]:
		if sp == "res://scenes/GameScene.tscn":
			gs.active_mode = gs.PlayMode.MODE_SPECIAL_ENDLESS
			gs.selected_stage = 0
		var res: Dictionary = await _audit_scene(sp, tm)
		var nm: String = sp.get_file().get_basename()
		_assert(int(res["no_pad"]) == 0, "%s: 48 dp altındaki %d düğmenin hepsinde halka var" % [nm, int(res["small"])])
		_assert(int(res["overlap_bad"]) == 0, "%s: halkalar başka düğmenin alanına taşmıyor (%d örnek nokta)" % [nm, int(res["samples"])])
		print("INFO: %s: başka bir kontrolün örttüğü halka kenarı: %d" % [nm, int(res["occluded"])])
		_assert(int(res["edge_tested"]) >= 1 and (res["wrong"] as Array).is_empty(), "%s: hedef kenarına dokununca doğru düğme tetiklendi (%d/%d)%s" % [nm, int(res["edge_ok"]), int(res["edge_tested"]), "" if (res["wrong"] as Array).is_empty() else " " + "
   ".join(res["wrong"])])
		# Oyun ekranı: tahta ve tepsi halkalardan korunuyor
		await _frames(1)

	gs.active_mode = gs.PlayMode.MODE_SPECIAL_ENDLESS
	var g: Control = (load("res://scenes/GameScene.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _frames(6)
	var stolen: int = 0
	for rect in [g.grid_board.get_global_rect(), g.piece_tray.get_global_rect()]:
		var r: Rect2 = rect
		var yy: float = r.position.y
		while yy < r.end.y:
			var xx: float = r.position.x
			while xx < r.end.x:
				var o: BaseButton = tm.hit_owner_at(Vector2(xx, yy))
				if o != null and not o.get_global_rect().has_point(Vector2(xx, yy)):
					stolen += 1
				xx += 8.0
			yy += 8.0
	_assert(stolen == 0, "Oyun: tahta ve tepsi alanına hiçbir halka taşmıyor")
	g.session_ended = true
	g.queue_free()
	await _frames(2)

	# ---- Cihaz testi ölçeri (PerfProbe) ----
	var pp = root.get_node("PerfProbe")
	_assert(pp != null and not pp.enabled, "Ölçer: istenmedikçe kapalı (mağaza sürümünü etkilemez)")
	var PP = load("res://autoload/PerfProbe.gd")
	var vals := PackedFloat32Array()
	for i in range(100):
		vals.append(float(i + 1))
	_assert(is_equal_approx(PP.percentile(vals, 0.5), 50.0) and is_equal_approx(PP.percentile(vals, 0.95), 95.0) and is_equal_approx(PP.percentile(vals, 0.99), 99.0), "Ölçer: yüzdelik hesap doğru (p50/p95/p99)")
	pp._scene_name = "Deneme"
	for v in [16.0, 16.0, 17.0, 50.0]:
		pp._samples.append(v)
	var rep: Dictionary = pp.report()
	_assert(int(rep.get("frames", 0)) == 4 and int(rep.get("jank", -1)) == 1 and is_equal_approx(float(rep.get("max", 0.0)), 50.0), "Ölçer: özet kare/takılma/maks doğru")
	_assert(pp._samples.is_empty(), "Ölçer: özet sonrası örnekler sıfırlandı")
	var bsm = root.get_node("BoardSaveManager")
	bsm.save_run({"mode": 0, "stage": 0, "probe": true})
	await _frames(2)
	# Grup 13: kayıt arka planda yazılıyor; bitip sonucu toplanana kadar bekle
	for _w in range(200):
		if int(bsm.last_save_usec) > 0:
			break
		await _frames(1)
	_assert(int(bsm.last_save_usec) > 0, "Ölçer: kayıt süresi ölçülüyor (%.2f ms)" % (float(bsm.last_save_usec) / 1000.0))
	bsm.clear_saved_run(0, 0)

	print("\n=== GRUP 11: %d hata ===" % _failures.size())
	quit(1 if _failures.size() > 0 else 0)
