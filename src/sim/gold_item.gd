class_name GoldItem
extends DealItem
## A sum of gold, paid once.

var amount: int


func _init(gold: int = 1) -> void:
	amount = gold


func type_name() -> String:
	return "gold"


func label(_state: GameState) -> String:
	return "Gold: %d" % amount


func has_amount() -> bool:
	return true


func fits(_state: GameState, _rules: Ruleset) -> bool:
	return amount > 0


func public_problem(_state: GameState, _rules: Ruleset, _giver: int, _receiver: int) -> String:
	return "" if amount > 0 else "The amount must be more than 0"


## A treasury is private, so only its owner's offer is checked against it.
func problem(state: GameState, rules: Ruleset, giver: int, receiver: int) -> String:
	var shared: String = public_problem(state, rules, giver, receiver)
	if not shared.is_empty():
		return shared
	return "" if state.players[giver].gold >= amount else "Not enough gold"


func apply(state: GameState, _rules: Ruleset, giver: int, receiver: int) -> void:
	state.players[giver].gold -= amount
	state.players[receiver].gold += amount


func options(_state: GameState, _rules: Ruleset, _giver: int) -> Array[DealItem]:
	return [GoldItem.new()]


func write_data(data: Dictionary) -> void:
	data["amount"] = amount


func read_data(data: Dictionary) -> bool:
	var value: Variant = PlainData.read_int(data, "amount")
	if value == null:
		return false
	amount = value
	return true
