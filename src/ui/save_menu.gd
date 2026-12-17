class_name SaveMenu
extends ColorRect
## Saves the game under a name, or picks a saved game to load. Keys do nothing
## behind it.

signal save_chosen(save_name: String)
signal load_chosen(save_name: String)

var _dir: String
var _saving: bool = false
## Whether choosing something here would throw something away.
var _in_game: bool = false
## The save that a second press will overwrite or load.
var _confirming: String = ""
var _title: Label = Label.new()
var _name: LineEdit = LineEdit.new()
var _save: Button = Button.new()
var _list: VBoxContainer = VBoxContainer.new()
var _message: Label = Label.new()


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.95)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size = Vector2(440.0, 0.0)
	_title.add_theme_font_size_override("font_size", 32)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.max_length = 40
	_name.placeholder_text = "Name of the save"
	_name.text_changed.connect(_forget_confirmation.unbind(1))
	_name.text_submitted.connect(_on_save_pressed.unbind(1))
	_save.pressed.connect(_on_save_pressed)
	_save.focus_mode = Control.FOCUS_NONE
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 260.0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var close: Button = Button.new()
	close.text = "Close (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	for child: Control in [_title, _name, _save, scroll, _message, close]:
		column.add_child(child)
	center.add_child(column)
	add_child(center)


func open_to_save(dir: String) -> void:
	_open(dir, true, true)


func open_to_load(dir: String, in_game: bool) -> void:
	_open(dir, false, in_game)


## Shows why the last choice failed.
func show_error(message: String) -> void:
	_message.text = message


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if visible and key and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		hide()


## Whatever the name field did not use stops here.
func _unhandled_key_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()


func _open(dir: String, saving: bool, in_game: bool) -> void:
	_dir = dir
	_saving = saving
	_in_game = in_game
	_title.text = "Save game" if saving else "Load game"
	_name.visible = saving
	_save.visible = saving
	_message.text = ""
	_forget_confirmation()
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var names: Array[String] = SaveGame.list(dir)
	for save_name: String in names:
		var button: Button = Button.new()
		button.text = save_name
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_entry_pressed.bind(save_name))
		_list.add_child(button)
	if names.is_empty():
		_message.text = "There are no saved games yet"
	show()
	if saving:
		_name.grab_focus()
	else:
		get_viewport().gui_release_focus()


func _on_entry_pressed(save_name: String) -> void:
	if _saving:
		_name.text = save_name
		_forget_confirmation()
	elif _in_game and _confirming != save_name:
		_confirming = save_name
		_message.text = "Press '%s' again to load it. Unsaved progress is lost." % save_name
	else:
		load_chosen.emit(save_name)


func _on_save_pressed() -> void:
	var save_name: String = _name.text.strip_edges()
	var problem: String = SaveGame.check_name(save_name)
	if not problem.is_empty():
		_message.text = problem
	elif FileAccess.file_exists(SaveGame.path_for(_dir, save_name)) and _confirming != save_name:
		_confirming = save_name
		_save.text = "Overwrite '%s'?" % save_name
	else:
		save_chosen.emit(save_name)


func _forget_confirmation() -> void:
	_confirming = ""
	_save.text = "Save"
