extends ColorRect

const MENU := "res://scenes/MainMenu.tscn"
const MARK := preload("res://assets/icons/app_icon.png")


func _ready() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 18)
	center.add_child(stack)

	var logo := TextureRect.new()
	logo.texture = MARK
	logo.custom_minimum_size = Vector2(172, 172)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(logo)
	stack.add_child(ThemeManager.make_title("RelicGrid", 56, Color("#F5EBD2"), true))
	var studio_name: String = ProjectSettings.get_setting("application/config/studio_name", "")
	if not studio_name.is_empty():
		stack.add_child(ThemeManager.make_label(studio_name, 23, Color("#CBC3A9"), true))

	var intro := create_tween()
	intro.tween_interval(0.85)
	if not ThemeManager.reduced_motion:
		intro.tween_property(stack, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	intro.tween_callback(func() -> void: get_tree().change_scene_to_file.call_deferred(MENU))
