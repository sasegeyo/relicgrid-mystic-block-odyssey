extends Control
## Arkadaşlık Paneli: Oyuncu kodu, animasyonlu Davet Kartı açma,
## benzersiz isim/#kod ile arkadaş ekleme ve arkadaş listesi.

signal closed

const InviteCardModalScript := preload("res://scripts/InviteCardModal.gd")

var _closed_once: bool = false
var _list_vb: VBoxContainer = null
var _feedback_lbl: Label = null
var _invite_modal: Control = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 42
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _invite_modal != null and is_instance_valid(_invite_modal):
			_invite_modal.queue_free()
			_invite_modal = null
			return
		_close()


func _close() -> void:
	if _closed_once:
		return
	_closed_once = true
	AudioManager.play_ui_click()
	closed.emit()
	queue_free()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.05, 0.04, 0.92)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 24, 22)
	dialog.custom_minimum_size = Vector2(640, 0)
	center.add_child(dialog)
	ThemeManager.bind_backdrop_close(center, dialog, _close)
	ThemeManager.animate_modal_open(dialog, bg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	dialog.add_child(vb)

	# Üst başlık
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var title := ThemeManager.make_title("ARKADAŞLAR", 36, "gold_light", false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn := ThemeManager.make_button("", 22, "stone", 14, "close")
	close_btn.custom_minimum_size = Vector2(58, 58)
	close_btn.pressed.connect(_close)
	head.add_child(close_btn)
	vb.add_child(head)

	# Kendi oyuncu kimliği + Animasyonlu Davet Kartı
	var me_card := PanelContainer.new()
	me_card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(ThemeManager.get_color("card_dark"), ThemeManager.get_color("border_gold"), 16, 16, 12))
	var me_vb := VBoxContainer.new()
	me_vb.add_theme_constant_override("separation", 10)
	var me_top := HBoxContainer.new()
	me_top.add_theme_constant_override("separation", 8)
	var me_lbl := ThemeManager.make_label(GameState.get_display_callsign(), 22, "gold_light")
	me_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	me_top.add_child(me_lbl)
	if GameState.vip:
		var vip_badge := ThemeManager.make_label("★ VIP", 17, Color("#FDE047"))
		me_top.add_child(vip_badge)
	me_vb.add_child(me_top)

	var invite_btn := ThemeManager.make_button("ARKADAŞINI DAVET ET", 21, "purple" if GameState.vip else "gold", 16, "share")
	invite_btn.custom_minimum_size = Vector2(0, 60)
	invite_btn.pressed.connect(func() -> void:
		if _invite_modal != null and is_instance_valid(_invite_modal):
			return
		AudioManager.play_ui_click()
		var im: Control = InviteCardModalScript.new()
		_invite_modal = im
		im.closed.connect(func() -> void: _invite_modal = null)
		add_child(im)
	)
	me_vb.add_child(invite_btn)
	me_card.add_child(me_vb)
	vb.add_child(me_card)

	# Arkadaş Ekle satırı
	var add_hb := HBoxContainer.new()
	add_hb.add_theme_constant_override("separation", 8)
	var code_edit := LineEdit.new()
	code_edit.placeholder_text = ThemeManager.localize("İsim#1234 ile arkadaş ekle")
	code_edit.max_length = 22
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.custom_minimum_size = Vector2(0, 56)
	code_edit.add_theme_font_size_override("font_size", 20)
	code_edit.add_theme_color_override("font_color", ThemeManager.get_color("text_main"))
	var le_sb := StyleBoxFlat.new()
	le_sb.bg_color = ThemeManager.get_color("bg_deep")
	le_sb.border_color = ThemeManager.get_color("border_stone")
	le_sb.set_border_width_all(2)
	le_sb.set_corner_radius_all(12)
	le_sb.content_margin_left = 12
	le_sb.content_margin_right = 12
	code_edit.add_theme_stylebox_override("normal", le_sb)
	add_hb.add_child(code_edit)

	var add_btn := ThemeManager.make_button("EKLE", 20, "emerald", 14)
	add_btn.custom_minimum_size = Vector2(120, 56)
	add_btn.pressed.connect(func() -> void:
		var res: Dictionary = GameState.add_friend(code_edit.text)
		if bool(res.get("ok", false)):
			AudioManager.play_purchase()
			code_edit.text = ""
			_feedback_lbl.text = ThemeManager.localize("Arkadaş eklendi!")
			_feedback_lbl.add_theme_color_override("font_color", Color("#34D399"))
			_rebuild_list()
		else:
			AudioManager.play_invalid()
			_feedback_lbl.text = ThemeManager.localize(str(res.get("error", "")))
			_feedback_lbl.add_theme_color_override("font_color", Color("#F87171"))
	)
	add_hb.add_child(add_btn)
	vb.add_child(add_hb)

	_feedback_lbl = ThemeManager.make_label("", 15, "text_dim")
	vb.add_child(_feedback_lbl)

	# Arkadaş listesi
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 260)
	ThemeManager.enable_touch_scroll(scroll)
	_list_vb = VBoxContainer.new()
	_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vb.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_vb)
	vb.add_child(scroll)

	_rebuild_list()


func _rebuild_list() -> void:
	if _list_vb == null:
		return
	for ch in _list_vb.get_children():
		ch.queue_free()
	if GameState.friends.is_empty():
		var empty_lbl := ThemeManager.make_label("Henüz arkadaşın yok. Davet kartını paylaş veya kodla ekle!", 17, "text_dim", true)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_vb.add_child(empty_lbl)
		return
	for f_var in GameState.friends:
		if typeof(f_var) != TYPE_DICTIONARY:
			continue
		var fd: Dictionary = f_var
		var fname: String = str(fd.get("name", "Oyuncu"))
		var fcode: String = str(fd.get("code", "#0000"))
		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", ThemeManager.make_card_style(ThemeManager.get_color("card_dark"), ThemeManager.get_color("border_stone"), 12, 12, 8))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var lbl := ThemeManager.make_label("%s %s" % [fname, fcode], 19, "text_main")
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lbl)
		var rm_btn := ThemeManager.make_button("KALDIR", 15, "stone", 10)
		rm_btn.custom_minimum_size = Vector2(96, 44)
		rm_btn.pressed.connect(func() -> void:
			AudioManager.play_ui_click()
			GameState.remove_friend(fcode)
			_rebuild_list()
		)
		hb.add_child(rm_btn)
		row_card.add_child(hb)
		_list_vb.add_child(row_card)
