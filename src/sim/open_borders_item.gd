class_name OpenBordersItem
extends DealItem
## Lets the receiver's units into the giver's territory.


func type_name() -> String:
	return Agreement.OPEN_BORDERS


func label(_state: GameState) -> String:
	return "Open borders"


func public_problem(_state: GameState, _rules: Ruleset, _giver: int, _receiver: int) -> String:
	return ""


func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void:
	state.diplomacy.add_agreement(Agreement.new(
		Agreement.OPEN_BORDERS, giver, receiver, 0, rules.trade.duration
	))


func options(_state: GameState, _rules: Ruleset, _giver: int) -> Array[DealItem]:
	return [OpenBordersItem.new()]
