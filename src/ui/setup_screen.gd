class_name SetupScreen
extends OverlayScreen
## Where each player of a new game is given a civilization.

## civilizations holds an ID for each seat, empty for Random.
signal start_pressed(
	player_names: Array[String], ai_seats: Array[int], civilizations: Array[String]
)
signal back_pressed

const RANDOM: String = "Random"

var _rows: VBoxContainer = VBoxContainer.new()
var _choices: Array[OptionButton] = []
## The civilization IDs offered, in the order listed after Random.
var _ids: Array[String] = []
var _names: Array[String] = []
var _ai_seats: Array[int] = []


func _ready() -> void:
	color = StartScreen.BACKGROUND
	var column: VBoxContainer = add_column(14, 420.0)
	column.add_child(make_heading(32, "New game"))
	_rows.add_theme_constant_override("separation", 8)
	column.add_child(_rows)
	column.add_child(make_button("Start game", _start))
	column.add_child(make_button("Back", back_pressed.emit))


## Lists a seat for each name, all on Random.
func open_for(rules: Ruleset, player_names: Array[String], ai_seats: Array[int]) -> void:
	_names = player_names
	_ai_seats = ai_seats
	_ids.assign(rules.civilizations.keys())
	_ids.sort()
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_choices.clear()
	for i: int in player_names.size():
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = player_names[i]
		# Not said twice of one that is only called that.
		if ai_seats.has(i + 1) and player_names[i] != StartScreen.COMPUTER_NAME:
			label.text += " (computer)"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var choice: OptionButton = OptionButton.new()
		choice.focus_mode = Control.FOCUS_NONE
		choice.custom_minimum_size = Vector2(160.0, 0.0)
		choice.add_item(RANDOM)
		for id: String in _ids:
			choice.add_item(rules.civilizations[id].name)
		choice.item_selected.connect(_bar_taken.unbind(1))
		_choices.append(choice)
		row.add_child(label)
		row.add_child(choice)
		_rows.add_child(row)
	show()


## Keeps each seat from choosing what another has.
func _bar_taken() -> void:
	for choice: OptionButton in _choices:
		for item: int in range(1, choice.item_count):
			choice.set_item_disabled(item, _choices.any(
				func(other: OptionButton) -> bool: return other != choice and other.selected == item
			))


func _start() -> void:
	var civilizations: Array[String] = []
	for choice: OptionButton in _choices:
		civilizations.append("" if choice.selected <= 0 else _ids[choice.selected - 1])
	start_pressed.emit(_names, _ai_seats, civilizations)
