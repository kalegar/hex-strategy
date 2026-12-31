class_name SetupScreen
extends OverlayScreen
## Where each player of a new game is given a civilization and its leader.

## civilizations and leaders hold an ID for each seat, empty for Random.
signal start_pressed(
	player_names: Array[String], ai_seats: Array[int], civilizations: Array[String],
	leaders: Array[String]
)
signal back_pressed

const RANDOM: String = "Random"

var _rows: VBoxContainer = VBoxContainer.new()
var _choices: Array[OptionButton] = []
## The civilization IDs offered, in the order listed after Random.
var _ids: Array[String] = []
## For each seat, its leader's choice, and the IDs offered after Random.
var _leader_choices: Array[OptionButton] = []
var _leader_ids: Array[Array] = []
var _rules: Ruleset
var _names: Array[String] = []
var _ai_seats: Array[int] = []


func _ready() -> void:
	color = StartScreen.BACKGROUND
	var column: VBoxContainer = add_column(14, 520.0)
	column.add_child(make_heading(32, "New game"))
	_rows.add_theme_constant_override("separation", 8)
	column.add_child(_rows)
	column.add_child(make_button("Start game", _start))
	column.add_child(make_button("Back", back_pressed.emit))


## Lists a seat for each name, all on Random.
func open_for(rules: Ruleset, player_names: Array[String], ai_seats: Array[int]) -> void:
	_rules = rules
	_names = player_names
	_ai_seats = ai_seats
	_ids.assign(rules.civilizations.keys())
	_ids.sort()
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_choices.clear()
	_leader_choices.clear()
	_leader_ids.clear()
	for i: int in player_names.size():
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		if ai_seats.has(i + 1):
			label.text = "Computer"
		elif player_names[i].is_empty():
			label.text = StartScreen.DEFAULT_NAMES[i]
		else:
			label.text = player_names[i]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var choice: OptionButton = _make_choice()
		for id: String in _ids:
			choice.add_item(rules.civilizations[id].name)
		choice.item_selected.connect(_bar_taken.unbind(1))
		choice.item_selected.connect(_list_leaders.bind(i).unbind(1))
		_choices.append(choice)
		_leader_choices.append(_make_choice())
		_leader_ids.append([])
		row.add_child(label)
		row.add_child(choice)
		row.add_child(_leader_choices[i])
		_rows.add_child(row)
		_list_leaders(i)
	show()


static func _make_choice() -> OptionButton:
	var choice: OptionButton = OptionButton.new()
	choice.focus_mode = Control.FOCUS_NONE
	choice.custom_minimum_size = Vector2(160.0, 0.0)
	choice.add_item(RANDOM)
	return choice


## Offers the leaders of the seat's civilization, back on Random.
func _list_leaders(seat: int) -> void:
	var chosen: int = _choices[seat].selected
	var ids: Array[String] = []
	if chosen > 0:
		ids = _rules.leaders_of(_ids[chosen - 1])
	var choice: OptionButton = _leader_choices[seat]
	choice.clear()
	choice.add_item(RANDOM)
	for id: String in ids:
		choice.add_item(_rules.leaders[id].name)
	choice.select(0)
	choice.disabled = ids.is_empty()
	_leader_ids[seat] = ids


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
	var leaders: Array[String] = []
	for seat: int in _leader_choices.size():
		var chosen: int = _leader_choices[seat].selected
		var id: String = "" if chosen <= 0 else _leader_ids[seat][chosen - 1]
		leaders.append(id)
	start_pressed.emit(_names, _ai_seats, civilizations, leaders)
