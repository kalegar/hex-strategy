class_name TurnBar
extends VBoxContainer
## Turn number, the player now at the screen, their gold, the turn button and a
## list of the players they have met.

signal end_turn_pressed
signal diplomacy_pressed(player_id: int)

var _title: Label = Label.new()
var _gold: Label = Label.new()
var _diplomacy: Button = Button.new()
var _met: VBoxContainer = VBoxContainer.new()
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
	_diplomacy.focus_mode = Control.FOCUS_NONE
	_diplomacy.toggle_mode = true
	_diplomacy.toggled.connect(func(open: bool) -> void: _met.visible = open)
	_met.visible = false
	add_child(_diplomacy)
	add_child(_met)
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


func show_state(state: GameState, rules: Ruleset, viewer_id: int) -> void:
	_title.text = "Turn %d: %s" % [state.turn, state.players[viewer_id].name]
	_title.add_theme_color_override("font_color", player_color(state, rules, viewer_id).lightened(0.35))
	_gold.text = describe_gold(state, rules, viewer_id)
	_show_met(state, viewer_id)


## One button for each living player the viewer has met.
func _show_met(state: GameState, viewer_id: int) -> void:
	for child: Node in _met.get_children():
		child.queue_free()
	var offers: bool = false
	var others: int = 0
	for other: int in state.living_player_ids():
		if other == viewer_id or not state.diplomacy.has_met(viewer_id, other):
			continue
		others += 1
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = state.players[other].name
		if state.diplomacy.has_offered(other, viewer_id):
			button.text += " (offers peace)"
			offers = true
		elif state.diplomacy.at_war(viewer_id, other):
			button.text += " (at war)"
		button.pressed.connect(diplomacy_pressed.emit.bind(other))
		_met.add_child(button)
	_diplomacy.visible = others > 0
	_diplomacy.text = "Diplomacy (peace offered)" if offers else "Diplomacy"
	if others == 0:
		_diplomacy.button_pressed = false


## The color a player's units are drawn in.
static func player_color(state: GameState, rules: Ruleset, player_id: int) -> Color:
	return UnitLayer.owner_color(state, rules, player_id)


## The treasury, and what it gains and loses each turn.
static func describe_gold(state: GameState, rules: Ruleset, player_id: int) -> String:
	var income: int = Economy.income(state, rules, player_id)
	var upkeep: int = Economy.upkeep(state, rules, player_id)
	var text: String = "Gold %d (%+d a turn)\nIncome %d, upkeep %d" % [
		state.players[player_id].gold, income - upkeep, income, upkeep
	]
	var unpaid: int = state.players[player_id].unpaid_turns
	if unpaid > 0:
		text += "\nUpkeep unpaid for %d %s: -%d%% damage" % [
			unpaid, "turn" if unpaid == 1 else "turns", Economy.damage_penalty(state, rules, player_id)
		]
		var production: int = Economy.production_penalty(state, rules, player_id)
		if production > 0:
			text += ", -%d%% production" % production
	return text
