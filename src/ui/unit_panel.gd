class_name UnitPanel
extends PanelContainer
## The selected unit and the things it can be told to do.

signal order_pressed(order: Unit.Order)
signal found_city_pressed
signal build_pressed(improvement_id: String)
signal remove_road_pressed
signal cancel_move_pressed
signal route_chosen(city_id: int)
signal move_chosen(city_id: int)

## A trade unit's targets and the cities it can move to.
var route_menu: MenuButton = MenuButton.new()
var move_menu: MenuButton = MenuButton.new()

var _name: Label = Label.new()
var _stats: Label = Label.new()
var _found: Button = Button.new()
var _skip: Button = Button.new()
var _rest: Button = Button.new()
var _alert: Button = Button.new()
var _stop: Button = Button.new()
var _cancel: Button = Button.new()
var _builds: HBoxContainer = HBoxContainer.new()
var _trade: Label = Label.new()
## What the rest button orders, which depends on the unit.
var _rest_order: Unit.Order = Unit.Order.FORTIFY


func _ready() -> void:
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	var column: VBoxContainer = VBoxContainer.new()
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	for label: Label in [_name, _stats, _trade]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	_found.text = "Found city (B)"
	_found.pressed.connect(found_city_pressed.emit)
	_skip.text = "Skip (Space)"
	_skip.pressed.connect(order_pressed.emit.bind(Unit.Order.SKIP))
	_rest.pressed.connect(func() -> void: order_pressed.emit(_rest_order))
	_alert.text = "Alert (R)"
	_alert.pressed.connect(order_pressed.emit.bind(Unit.Order.ALERT))
	for button: Button in [_found, _skip, _rest, _alert]:
		# Without focus, the arrow keys keep panning the map.
		button.focus_mode = Control.FOCUS_NONE
		buttons.add_child(button)
	_stop.text = "Stop building"
	_stop.focus_mode = Control.FOCUS_NONE
	_stop.pressed.connect(order_pressed.emit.bind(Unit.Order.NONE))
	buttons.add_child(_stop)
	_cancel.text = "Cancel Queued Movement"
	_cancel.focus_mode = Control.FOCUS_NONE
	_cancel.pressed.connect(cancel_move_pressed.emit)
	buttons.add_child(_cancel)
	route_menu.text = "Trade route"
	move_menu.text = "Move to city"
	for menu: MenuButton in [route_menu, move_menu]:
		menu.focus_mode = Control.FOCUS_NONE
		menu.flat = false
		buttons.add_child(menu)
	route_menu.get_popup().id_pressed.connect(route_chosen.emit)
	move_menu.get_popup().id_pressed.connect(move_chosen.emit)
	_builds.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_builds)
	column.add_child(buttons)
	margin.add_child(column)
	add_child(margin)
	hide()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_B:
			found_city_pressed.emit()
		KEY_SPACE:
			order_pressed.emit(Unit.Order.SKIP)
		KEY_F:
			order_pressed.emit(_rest_order)
		KEY_R:
			order_pressed.emit(Unit.Order.ALERT)


## Hides the panel for null. `founding_problem` is null for a unit that cannot
## found cities, and otherwise why it cannot do so here, or an empty string.
## `build_choices` holds the same for each improvement a worker could build, and
## `tile` is where the unit stands, and `afloat` the movement its owner's units
## have when embarked, if not the usual. `removal_problem` is null if there is no
## road it could remove, and otherwise why it cannot, or an empty string.
func show_unit(
	unit: Unit, rules: Ruleset, founding_problem: Variant,
	build_choices: Dictionary = {}, tile: Tile = null, afloat: int = 0,
	removal_problem: Variant = null
) -> void:
	visible = unit != null
	if unit == null:
		return
	var unit_type: UnitType = rules.units[unit.type_id]
	var military: bool = unit_type.unit_class == UnitType.UnitClass.MILITARY
	var embarked: bool = not unit_type.naval and tile != null and rules.terrain.is_water(tile)
	# Embarked units cannot dig in.
	military = military and not embarked
	_name.text = unit_type.name + (" (embarked)" if embarked else "")
	var on_water: int = afloat if afloat > 0 else rules.embark.movement
	_stats.text = describe(unit, unit_type, on_water if embarked else unit_type.movement)
	var building: ImprovementType = rules.terrain.improvements.get(unit.building)
	if building != null and tile != null:
		_stats.text += "   Building %s %d/%d" % [
			building.name, tile.work.get(unit.building, 0), building.turns
		]
	var removing: bool = unit.order == Unit.Order.REMOVE_ROAD
	if removing and tile != null and rules.terrain.improvements.has(tile.road_id):
		_stats.text += "   Removing road %d/%d" % [
			tile.work.get(tile.road_id, 0), rules.terrain.improvements[tile.road_id].removal_turns
		]
	_stop.visible = building != null or removing
	_cancel.visible = unit.goal != null
	for child: Node in _builds.get_children():
		_builds.remove_child(child)
		child.queue_free()
	for id: String in build_choices:
		var button: Button = Button.new()
		button.text = "Build " + rules.terrain.improvements[id].name
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = build_choices[id]
		button.disabled = not button.tooltip_text.is_empty()
		button.pressed.connect(build_pressed.emit.bind(id))
		_builds.add_child(button)
	if removal_problem != null:
		var remove: Button = Button.new()
		remove.text = "Remove road"
		remove.focus_mode = Control.FOCUS_NONE
		remove.tooltip_text = removal_problem
		remove.disabled = not remove.tooltip_text.is_empty()
		remove.pressed.connect(remove_road_pressed.emit)
		_builds.add_child(remove)
	_rest_order = Unit.Order.FORTIFY if military else Unit.Order.SLEEP
	_rest.text = "Fortify (F)" if military else "Sleep (F)"
	_skip.disabled = unit.moves_left <= 0
	# A unit on a route takes no orders, and a trade unit has nothing to watch for.
	var travelling: bool = unit.route != null
	_skip.visible = not travelling
	_rest.visible = not travelling
	_alert.visible = unit_type.unit_class != UnitType.UnitClass.TRADE
	show_trade({})
	_found.visible = founding_problem != null
	if founding_problem != null:
		var reason: String = founding_problem
		_found.disabled = not reason.is_empty()
		_found.tooltip_text = reason


## Takes what SelectionController.trade_choices gives, after show_unit.
func show_trade(choices: Dictionary) -> void:
	_trade.text = choices.get("status", "")
	_trade.visible = not _trade.text.is_empty()
	_fill(route_menu, choices.get("routes", []))
	_fill(move_menu, choices.get("moves", []))


## Hides the menu if there is nothing to choose.
static func _fill(menu: MenuButton, entries: Array) -> void:
	var popup: PopupMenu = menu.get_popup()
	popup.clear()
	for entry: Array in entries:
		var id: int = entry[0]
		var text: String = entry[1]
		popup.add_item(text, id)
	menu.visible = not entries.is_empty()


func can_cancel_move() -> bool:
	return visible and _cancel.visible


## `movement` is the points per turn where the unit is, if not the usual.
static func describe(unit: Unit, unit_type: UnitType, movement: int = 0) -> String:
	var parts: PackedStringArray = [
		"Moves %s/%d" % [points(unit.moves_left), movement if movement > 0 else unit_type.movement],
		"Health %d/%d" % [unit.health, unit_type.health],
	]
	if unit_type.strength > 0:
		parts.append("Strength %d" % unit_type.strength)
	if unit_type.ranged_strength > 0:
		parts.append("Ranged %d, range %d" % [unit_type.ranged_strength, unit_type.attack_range])
	var status: String = {
		Unit.Order.SKIP: "Skipping this turn",
		Unit.Order.SLEEP: "Sleeping",
		Unit.Order.FORTIFY: "Fortified",
		Unit.Order.ALERT: "On alert",
	}.get(unit.order, "Fortified" if unit.fortified else "")
	if not status.is_empty():
		parts.append(status)
	return "   ".join(parts)


## Movement points, without a needless decimal.
static func points(amount: float) -> String:
	return str(int(amount)) if amount == floorf(amount) else String.num(amount, 2)
