class_name StartScreen
extends OverlayScreen
## Where a new game is begun. SetupScreen finishes setting it up.

## ai_seats holds the players, numbered from 1, the computer plays.
signal start_pressed(player_names: Array[String], ai_seats: Array[int])
signal settings_pressed
signal load_pressed

const DEFAULT_NAMES: Array[String] = ["Player 1", "Player 2"]
## The opponent's name against the computer, if none is entered.
const COMPUTER_NAME: String = "Computer"
const BACKGROUND: Color = Color("14141c")

var _names: Array[LineEdit] = []
var _problem: Label = Label.new()


func _ready() -> void:
	color = BACKGROUND
	var column: VBoxContainer = add_column(14, 320.0)
	column.add_child(make_heading(40, "Hex Strategy"))
	for default_name: String in DEFAULT_NAMES:
		var edit: LineEdit = LineEdit.new()
		edit.placeholder_text = default_name
		edit.max_length = 20
		edit.text_submitted.connect(_start.unbind(1))
		_names.append(edit)
		column.add_child(edit)
	column.add_child(make_button("New two-player game", _start))
	column.add_child(make_button("New game against the computer", _start_against_computer))
	column.add_child(make_button("Load game", load_pressed.emit))
	column.add_child(make_button("Settings", settings_pressed.emit))
	column.add_child(make_button("Quit", func() -> void: get_tree().quit()))
	_problem.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problem.hide()
	column.add_child(_problem)


## Says why no game can be started.
func show_problem(text: String) -> void:
	_problem.text = text
	_problem.show()


## The names entered, with the default for any left blank.
func player_names() -> Array[String]:
	var result: Array[String] = []
	for i: int in _names.size():
		var entered: String = _names[i].text.strip_edges()
		result.append(DEFAULT_NAMES[i] if entered.is_empty() else entered)
	return result


func _start() -> void:
	start_pressed.emit(player_names(), [] as Array[int])


## The person takes the first seat and the computer the second.
func _start_against_computer() -> void:
	var names: Array[String] = player_names()
	if _names[1].text.strip_edges().is_empty():
		names[1] = COMPUTER_NAME
	start_pressed.emit(names, [2] as Array[int])
