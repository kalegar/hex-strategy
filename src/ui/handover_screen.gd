class_name HandoverScreen
extends ColorRect
## Covers the whole screen while the device passes to the next player, so that
## nobody sees another player's view. Keys do nothing while it is up.

signal continued

var _title: Label = Label.new()
var _detail: Label = Label.new()


func _ready() -> void:
	# Opaque: nothing of the game may show through.
	color = StartScreen.BACKGROUND
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	_title.add_theme_font_size_override("font_size", 40)
	for label: Label in [_title, _detail]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	var button: Button = Button.new()
	button.text = "Start turn (Enter)"
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(dismiss)
	column.add_child(button)
	center.add_child(column)
	add_child(center)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		dismiss()


func show_for(player_name: String, turn: int) -> void:
	_title.text = "%s's turn" % player_name
	_detail.text = "Turn %d. Pass the device to %s." % [turn, player_name]
	show()


func dismiss() -> void:
	hide()
	continued.emit()
