class_name OutcomeScreen
extends OverlayScreen
## Announces an elimination or the end of the game, over the whole screen.

signal new_game_pressed

var _title: Label
var _detail: Label = Label.new()
var _continue: Button
var _new_game: Button


func _ready() -> void:
	color = Color(0.0, 0.0, 0.0, 0.75)
	var column: VBoxContainer = add_column(16)
	_title = make_heading(40)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_continue = make_button("Continue", hide)
	_new_game = make_button("New game", new_game_pressed.emit)
	for child: Control in [_title, _detail, _continue, _new_game]:
		column.add_child(child)
	for button: Button in [_continue, _new_game]:
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func show_victory(state: GameState) -> void:
	var losers: PackedStringArray = []
	for id: int in state.players:
		if id != state.winner:
			losers.append(state.players[id].name)
	_title.text = "%s wins" % state.players[state.winner].name
	_detail.text = "Domination victory. Defeated: %s" % ", ".join(losers)
	_continue.visible = false
	_new_game.visible = true
	show()


func show_defeat(player_name: String) -> void:
	_title.text = "%s has been defeated" % player_name
	_detail.text = "They have no cities and no way to found one."
	_continue.visible = true
	_new_game.visible = false
	show()
