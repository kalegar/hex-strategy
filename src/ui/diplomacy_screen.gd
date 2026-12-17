class_name DiplomacyScreen
extends OverlayScreen
## Dealings with one met player: whether there is war, and the buttons to start or
## end it. Reads only the view it is given. Keys do nothing behind it.

signal declare_war_pressed(target_id: int)
## Offers peace, or accepts the other player's offer.
signal make_peace_pressed(target_id: int)

## The player being dealt with.
var other_id: int = 0

var _title: Label
var _status: Label = Label.new()
var _war: Button
var _peace: Button


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.92)
	var column: VBoxContainer = add_column(12, 320.0)
	_title = make_heading(32)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_war = make_button("Declare war", func() -> void: declare_war_pressed.emit(other_id))
	_peace = make_button("Offer peace", func() -> void: make_peace_pressed.emit(other_id))
	var close: Button = make_button("Close (Esc)", hide)
	for child: Control in [_title, _status, _war, _peace, close]:
		column.add_child(child)


func open_for(state: GameState, viewer_id: int, player_id: int) -> void:
	other_id = player_id
	show()
	show_state(state, viewer_id)


## Brings an open screen up to date, closing it if there is nothing left to deal
## with.
func show_state(state: GameState, viewer_id: int) -> void:
	if not visible:
		return
	if state.winner != 0 or not state.players.has(other_id) or state.players[other_id].eliminated:
		hide()
		return
	var other: PlayerState = state.players[other_id]
	var at_war: bool = state.diplomacy.at_war(viewer_id, other_id)
	var offered: bool = state.diplomacy.has_offered(viewer_id, other_id)
	var asked: bool = state.diplomacy.has_offered(other_id, viewer_id)
	_title.text = other.name
	_status.text = "At war" if at_war else "At peace"
	if asked:
		_status.text += "\n%s offers peace" % other.name
	_war.visible = not at_war
	_peace.visible = at_war
	if asked:
		_peace.text = "Accept peace"
	else:
		_peace.text = "Peace offered" if offered else "Offer peace"
	var waiting: bool = not state.turns.can_act(viewer_id)
	_war.disabled = waiting
	_peace.disabled = waiting or offered


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()
