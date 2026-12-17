class_name HandoverScreen
extends OverlayScreen
## Covers the whole screen while the device passes to the next player, so that
## nobody sees another player's view. Keys do nothing while it is up.

signal continued

var _title: Label
var _detail: Label = Label.new()


func _ready() -> void:
	# Opaque: nothing of the game may show through.
	color = StartScreen.BACKGROUND
	var column: VBoxContainer = add_column(16)
	_title = make_heading(40)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var button: Button = make_button("Start turn (Enter)", dismiss)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for child: Control in [_title, _detail, button]:
		column.add_child(child)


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
