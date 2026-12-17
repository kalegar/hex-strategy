class_name OverlayScreen
extends ColorRect
## Base for screens that cover the game with a centered column of controls.


## Adds the column everything else goes in.
func add_column(separation: int, width: float = 0.0) -> VBoxContainer:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", separation)
	column.custom_minimum_size = Vector2(width, 0.0)
	center.add_child(column)
	add_child(center)
	return column


static func make_heading(size: int, text: String = "") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func make_button(text: String, pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	# Without focus, the arrow keys keep panning the map.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	return button
