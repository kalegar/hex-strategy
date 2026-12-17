class_name TurnBar
extends VBoxContainer
## Turn number, the player now at the screen, and the turn and war buttons.
## A stand-in until the full HUD (#15).

signal end_turn_pressed
signal declare_war_pressed(target_id: int)
signal found_city_pressed
signal order_pressed(order: Unit.Order)

var _title: Label = Label.new()
var _gold: Label = Label.new()
var _wars: VBoxContainer = VBoxContainer.new()
var _end_turn: Button = Button.new()
var _found: Button = Button.new()
var _skip: Button = Button.new()
var _rest: Button = Button.new()
var _alert: Button = Button.new()
## What the rest button orders, which depends on the unit.
var _rest_order: Unit.Order = Unit.Order.FORTIFY


func _ready() -> void:
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_end_turn.text = "End turn (Enter)"
	# Without focus, the arrow keys keep panning the map.
	_end_turn.focus_mode = Control.FOCUS_NONE
	_end_turn.pressed.connect(end_turn_pressed.emit)
	_found.text = "Found city (B)"
	_found.focus_mode = Control.FOCUS_NONE
	_found.visible = false
	_found.pressed.connect(found_city_pressed.emit)
	add_child(_title)
	add_child(_gold)
	add_child(_found)
	_skip.text = "Skip (Space)"
	_skip.pressed.connect(order_pressed.emit.bind(Unit.Order.SKIP))
	_rest.pressed.connect(func() -> void: order_pressed.emit(_rest_order))
	_alert.text = "Alert (R)"
	_alert.pressed.connect(order_pressed.emit.bind(Unit.Order.ALERT))
	for button: Button in [_skip, _rest, _alert]:
		button.focus_mode = Control.FOCUS_NONE
		button.visible = false
		add_child(button)
	add_child(_wars)
	add_child(_end_turn)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		end_turn_pressed.emit()
	elif key and key.pressed and not key.echo and key.keycode == KEY_B:
		found_city_pressed.emit()
	elif key and key.pressed and not key.echo and key.keycode == KEY_SPACE:
		order_pressed.emit(Unit.Order.SKIP)
	elif key and key.pressed and not key.echo and key.keycode == KEY_F:
		order_pressed.emit(_rest_order)
	elif key and key.pressed and not key.echo and key.keycode == KEY_R:
		order_pressed.emit(Unit.Order.ALERT)


## Shows the button only for a unit that founds cities, with the reason if it
## cannot do so here. `problem` is null for any other selection.
func show_founding(problem: Variant) -> void:
	_found.visible = problem != null
	if problem != null:
		var reason: String = problem
		_found.disabled = not reason.is_empty()
		_found.tooltip_text = reason


## Shows the order buttons for a selected unit; hides them for null.
func show_orders(unit: Unit, rules: Ruleset) -> void:
	for button: Button in [_skip, _rest, _alert]:
		button.visible = unit != null
	if unit == null:
		return
	var military: bool = rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY
	_rest_order = Unit.Order.FORTIFY if military else Unit.Order.SLEEP
	_rest.text = "Fortify (F)" if military else "Sleep (F)"
	_skip.disabled = unit.moves_left <= 0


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
