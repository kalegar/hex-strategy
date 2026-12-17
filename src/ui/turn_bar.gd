class_name TurnBar
extends VBoxContainer
## Turn number, the player now at the screen, their gold, and the turn and war
## buttons.

signal end_turn_pressed
signal declare_war_pressed(target_id: int)

var _title: Label = Label.new()
var _gold: Label = Label.new()
var _wars: VBoxContainer = VBoxContainer.new()
var _end_turn: Button = Button.new()


func _ready() -> void:
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_end_turn.text = "End turn (Enter)"
	# Without focus, the arrow keys keep panning the map.
	_end_turn.focus_mode = Control.FOCUS_NONE
	_end_turn.pressed.connect(end_turn_pressed.emit)
	add_child(_title)
	add_child(_gold)
	add_child(_wars)
	add_child(_end_turn)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		end_turn_pressed.emit()


## Names what the end turn button will do while something is still waiting.
func show_waiting(city: City, unit: Unit) -> void:
	if city != null:
		_end_turn.text = "Choose production (Enter)"
	elif unit != null:
		_end_turn.text = "Next unit (Enter)"
	else:
		_end_turn.text = "End turn (Enter)"


func show_state(state: GameState, viewer_id: int) -> void:
	_title.text = "Turn %d: %s" % [state.turn, state.players[viewer_id].name]
	_title.add_theme_color_override("font_color", player_color(state, viewer_id).lightened(0.35))
	_gold.text = "Gold %d" % state.players[viewer_id].gold
	for child: Node in _wars.get_children():
		child.queue_free()
	for other: int in state.living_player_ids():
		if other == viewer_id:
			continue
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		if state.diplomacy.at_war(viewer_id, other):
			button.text = "At war with " + state.players[other].name
			button.disabled = true
		else:
			button.text = "Declare war on " + state.players[other].name
			button.pressed.connect(declare_war_pressed.emit.bind(other))
		_wars.add_child(button)


## The color a player's units are drawn in.
static func player_color(state: GameState, player_id: int) -> Color:
	var ids: Array[int] = state.players.keys()
	ids.sort()
	return UnitLayer.OWNER_COLORS[ids.find(player_id) % UnitLayer.OWNER_COLORS.size()]
