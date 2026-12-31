class_name GoldPerTurnItem
extends DealItem
## Gold paid each turn for as long as the agreement lasts.

var amount: int


func _init(gold: int = 1) -> void:
	amount = gold


func type_name() -> String:
	return Agreement.GOLD_PER_TURN


func label(_state: GameState) -> String:
	return "Gold per turn: %d" % amount


func has_amount() -> bool:
	return true


func fits(_state: GameState, _rules: Ruleset) -> bool:
	return amount > 0


func public_problem(_state: GameState, _rules: Ruleset, _giver: int, _receiver: int) -> String:
	return "" if amount > 0 else "The amount must be more than 0"


## Only as much as the giver gains each turn can be promised. What they gain is
## private, like their treasury.
func problem(state: GameState, rules: Ruleset, giver: int, receiver: int) -> String:
	var shared: String = public_problem(state, rules, giver, receiver)
	if not shared.is_empty():
		return shared
	var gained: int = Economy.gain(state, rules, giver)
	return "" if amount <= gained else "You only gain %d gold a turn" % gained


func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void:
	state.diplomacy.add_agreement(Agreement.new(
		Agreement.GOLD_PER_TURN, giver, receiver, amount, rules.trade.duration, paid_for
	))


func options(_state: GameState, _rules: Ruleset, _giver: int) -> Array[DealItem]:
	return [GoldPerTurnItem.new()]


func write_data(data: Dictionary) -> void:
	data["amount"] = amount


func read_data(data: Dictionary) -> bool:
	var value: Variant = PlainData.read_int(data, "amount")
	if value == null:
		return false
	amount = value
	return true
