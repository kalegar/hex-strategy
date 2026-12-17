class_name StartScreen
extends ColorRect
## Where a new game is started.

signal start_pressed(player_names: Array[String])
signal settings_pressed
signal load_pressed

const DEFAULT_NAMES: Array[String] = ["Player 1", "Player 2"]
const BACKGROUND: Color = Color("14141c")

var _names: Array[LineEdit] = []


func _ready() -> void:
	color = BACKGROUND
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.custom_minimum_size = Vector2(320.0, 0.0)
	var title: Label = Label.new()
	title.text = "Hex Strategy"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	for default_name: String in DEFAULT_NAMES:
		var edit: LineEdit = LineEdit.new()
		edit.placeholder_text = default_name
		edit.max_length = 20
		edit.text_submitted.connect(_start.unbind(1))
		_names.append(edit)
		column.add_child(edit)
	var start: Button = Button.new()
	start.text = "New two-player game"
	start.pressed.connect(_start)
	column.add_child(start)
	var load_button: Button = Button.new()
	load_button.text = "Load game"
	load_button.pressed.connect(load_pressed.emit)
	column.add_child(load_button)
	var settings: Button = Button.new()
	settings.text = "Settings"
	settings.pressed.connect(settings_pressed.emit)
	column.add_child(settings)
	var quit: Button = Button.new()
	quit.text = "Quit"
	quit.pressed.connect(func() -> void: get_tree().quit())
	column.add_child(quit)
	center.add_child(column)
	add_child(center)


## The names entered, with the default for any left blank.
func player_names() -> Array[String]:
	var result: Array[String] = []
	for i: int in _names.size():
		var entered: String = _names[i].text.strip_edges()
		result.append(DEFAULT_NAMES[i] if entered.is_empty() else entered)
	return result


func _start() -> void:
	start_pressed.emit(player_names())
