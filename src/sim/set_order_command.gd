class_name SetOrderCommand
extends Command
## Skips, sleeps, fortifies or alerts a unit, or wakes it with Unit.Order.NONE.

var unit_id: int
var order: int


static func create(player: int, unit: int, unit_order: Unit.Order) -> SetOrderCommand:
	var command: SetOrderCommand = SetOrderCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.order = unit_order
	return command


## Why this unit cannot be given the order, or an empty string if it can.
static func check(state: GameState, rules: Ruleset, unit: Unit, unit_order: int) -> String:
	if unit.route != null:
		return "It is on a trade route"
	# Embarked units cannot dig in, so they rest as civilians do.
	var military: bool = _digs_in(state, rules, unit)
	match unit_order:
		Unit.Order.NONE:
			return "" if unit.order != Unit.Order.NONE else "The unit has no orders"
		Unit.Order.SKIP:
			return "" if unit.moves_left > 0 else "The unit has no movement left"
		Unit.Order.SLEEP:
			return "Military units fortify instead" if military else ""
		Unit.Order.FORTIFY:
			if military:
				return ""
			if Embarking.is_embarked(state, rules, unit):
				return "Embarked units cannot fortify"
			return "Civilians cannot fortify"
		Unit.Order.ALERT:
			return ""
	return "Unknown order"


func type_name() -> String:
	return "set_order"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	return check(state, rules, unit, order)


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	unit.order = order as Unit.Order
	unit.building = ""
	# Any order but waking replaces a queued move.
	if order != Unit.Order.NONE:
		unit.goal = null
	unit.watched.clear()
	var military: bool = _digs_in(state, rules, unit)
	match order:
		Unit.Order.FORTIFY:
			unit.fortified = true
		Unit.Order.ALERT:
			unit.fortified = military
			unit.watched = Orders.enemies_in_sight(state, rules, unit)
	return [GameEvent.new("unit_ordered", {"unit_id": unit_id, "order": order}, player_id)]


static func _digs_in(state: GameState, rules: Ruleset, unit: Unit) -> bool:
	return rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY \
			and not Embarking.is_embarked(state, rules, unit)


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id
	data["order"] = order


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	var given: Variant = PlainData.read_int(data, "order")
	if unit == null or given == null:
		return false
	unit_id = unit
	order = given
	return true
