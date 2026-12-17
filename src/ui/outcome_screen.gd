class_name OutcomeScreen
extends ColorRect
## Announces an elimination or the end of the game, over the whole screen.

signal new_game_pressed

var _title: Label = Label.new()
var _detail: Label = Label.new()
var _continue: Button = Button.new()
var _new_game: Button = Button.new()


func _ready() -> void:
	color = Color(0.0, 0.0, 0.0, 0.75)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	_title.add_theme_font_size_override("font_size", 40)
	for label: Label in [_title, _detail]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	_continue.text = "Continue"
	_continue.pressed.connect(hide)
	_new_game.text = "New game"
	_new_game.pressed.connect(new_game_pressed.emit)
	for button: Button in [_continue, _new_game]:
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(button)
	center.add_child(column)
	add_child(center)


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
