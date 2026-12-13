extends Control
## Genel amaçlı küçük pencere: başlık, açıklama satırları, ana buton, isteğe bağlı ikinci buton.
## Hediyeli reklam ön ekranı, kalıcı ödül bildirimi ve başlangıç paketi teklifi bunu kullanır.
## Özellikleri add_child'dan ÖNCE ayarla.
##   countdown > 0 ise ana butonda geri sayım görünür; sıfıra inince ana buton kendiliğinden basılır.

signal primary_pressed
signal secondary_pressed
signal closed

var title_text: String = ""
var body_lines: Array = []
var primary_text: String = "TAMAM"
var secondary_text: String = ""
var icon_name: String = "gift"
var accent_variant: String = "amber_solid"
var countdown: int = 0

var _primary_btn: Button
var _time_left: float = 0.0
var _last_shown_sec: int = -1
var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	_build()
	_time_left = float(countdown)
	_refresh_primary()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _done:
		if secondary_text != "":
			_on_secondary()
		else:
			_on_primary()


func _process(delta: float) -> void:
	if countdown <= 0 or _done:
		return
	_time_left -= delta
	var cur_sec: int = maxi(0, int(ceil(_time_left)))
	if cur_sec != _last_shown_sec:
		_refresh_primary()
	if _time_left <= 0.0:
		_on_primary()


func _refresh_primary() -> void:
	if _primary_btn == null:
		return
	var t: String = ThemeManager.localize(primary_text)
	if countdown > 0:
		_last_shown_sec = maxi(0, int(ceil(_time_left)))
		t += " (%d)" % _last_shown_sec
	_primary_btn.text = t


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.04, 0.05, 0.86)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := ThemeManager.make_card_panel(true, 28, 26)
	dialog.custom_minimum_size = Vector2(600, 0)
	center.add_child(dialog)
	ThemeManager.animate_modal_open(dialog, bg)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16)
	dialog.add_child(vb)

	var icon := ThemeManager.make_icon(icon_name, 72, "gold_light")
	icon.custom_minimum_size = Vector2(0, 84)
	vb.add_child(icon)

	var title := ThemeManager.make_title(title_text, 36, "gold_light", true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title)

	for line in body_lines:
		var lbl := ThemeManager.make_label(str(line), 22, "text_main", true)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(540, 0)
		vb.add_child(lbl)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	vb.add_child(gap)

	_primary_btn = ThemeManager.make_button(primary_text, 28, accent_variant, 18)
	_primary_btn.custom_minimum_size = Vector2(540, 92)
	_primary_btn.pressed.connect(_on_primary)
	vb.add_child(_primary_btn)

	if secondary_text != "":
		var sec := ThemeManager.make_button(secondary_text, 20, "stone", 14)
		sec.custom_minimum_size = Vector2(540, 64)
		sec.pressed.connect(_on_secondary)
		vb.add_child(sec)


func _on_primary() -> void:
	if _done:
		return
	_done = true
	AudioManager.play_ui_click()
	primary_pressed.emit()
	closed.emit()
	queue_free()


func _on_secondary() -> void:
	if _done:
		return
	_done = true
	AudioManager.play_ui_click()
	secondary_pressed.emit()
	closed.emit()
	queue_free()
