class_name SettingsMenu
extends ColorRect
## Lists every setting, over whatever is on screen. Keys do nothing behind it.

var _settings: UserSettings
var _toggles: Dictionary[String, CheckButton] = {}


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.92)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	var title: Label = Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	for option: Dictionary in UserSettings.OPTIONS:
		var key: String = option["key"]
		var toggle: CheckButton = CheckButton.new()
		toggle.text = option["label"]
		toggle.focus_mode = Control.FOCUS_NONE
		toggle.toggled.connect(func(on: bool) -> void: _settings.set_on(key, on))
		_toggles[key] = toggle
		column.add_child(toggle)
		var description: Label = Label.new()
		description.text = option["description"]
		description.modulate = Color(1.0, 1.0, 1.0, 0.65)
		column.add_child(description)
	var close: Button = Button.new()
	close.text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(hide)
	column.add_child(close)
	center.add_child(column)
	add_child(center)


func open(settings: UserSettings) -> void:
	_settings = settings
	for key: String in _toggles:
		_toggles[key].set_pressed_no_signal(settings.is_on(key))
	show()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()
