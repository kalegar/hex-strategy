class_name WarPrompt
extends OverlayScreen
## Asks whether to declare war, for an order into closed territory. The map and
## the keys do nothing behind it.

signal confirmed(target_id: int, hex: Vector2i)

var _title: Label
var _detail: Label = Label.new()
var _target_id: int = 0
var _hex: Vector2i


func _ready() -> void:
	# The map stays in view, so that the player sees what they are asked about.
	color = Color(0.0, 0.0, 0.0, 0.25)
	var panel: PanelContainer = PanelContainer.new()
	# High up and small, clear of the tiles in the middle.
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 56.0
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.08, 0.11, 0.96)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(12.0)
	panel.add_theme_stylebox_override("panel", box)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(360.0, 0.0)
	_title = make_heading(22)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_child(make_button("Declare war", _confirm))
	buttons.add_child(make_button("Cancel (Esc)", hide))
	for child: Control in [_title, _detail, buttons]:
		column.add_child(child)
	panel.add_child(column)
	add_child(panel)


func ask(target_name: String, target_id: int, hex: Vector2i) -> void:
	_target_id = target_id
	_hex = hex
	_title.text = "Declare war on %s?" % target_name
	_detail.text = "Their land is closed to you. To give this order you must be at war."
	show()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()


func _confirm() -> void:
	hide()
	confirmed.emit(_target_id, _hex)
