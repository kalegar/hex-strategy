class_name PeaceItem
extends DealItem
## Ends the war between the two. Both sides have to agree to it.


func type_name() -> String:
	return "peace"


func label(_state: GameState) -> String:
	return "Peace Treaty"


func is_mutual() -> bool:
	return true


func public_problem(state: GameState, _rules: Ruleset, giver: int, receiver: int) -> String:
	return "" if state.diplomacy.at_war(giver, receiver) else "You are not at war"


func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void:
	# The item is on both sides, so the second time there is nothing to end.
	if state.diplomacy.at_war(giver, receiver):
		state.diplomacy.make_peace(giver, receiver, rules.trade.peace_turns)


func options(_state: GameState, _rules: Ruleset, _giver: int) -> Array[DealItem]:
	return [PeaceItem.new()]
