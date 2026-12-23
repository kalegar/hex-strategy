class_name AiPlayer
extends RefCounted
## Chooses what an AI player does, from that player's own view of the game.
##
## It only returns commands. The session submits them, one at a time, and asks
## again with a fresh view, until the turn has ended. This makes the simplest
## choices that let a turn end. It uses no randomness, so the same view always
## gives the same answer.


## The commands to try, best first. The session submits the first that has not
## been refused this turn.
func commands(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	var city: City = Orders.waiting_city(view, player_id)
	if city != null:
		result.append_array(_production(view, rules, player_id, city))
	if Research.needs_choice(view, rules, player_id):
		result.append_array(_research(view, rules, player_id))
	var unit: Unit = Orders.waiting_unit(view, player_id)
	if unit != null:
		result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.SKIP))
	result.append(EndTurnCommand.create(player_id))
	return result


## The answer to the offer another player has standing with this one. Only a plain
## peace treaty is accepted, until the AI can judge what a deal is worth.
func answer(view: GameState, _rules: Ruleset, player_id: int, other_id: int) -> Command:
	var offer: Deal = view.diplomacy.offer_between(player_id, other_id)
	var items: Array[DealItem] = offer.gives + offer.asks
	var plain_peace: bool = items.all(func(item: DealItem) -> bool: return item is PeaceItem)
	return AnswerDealCommand.create(player_id, other_id, offer.id, plain_peace)


## Every item the city could start, buildings first, each kind cheapest first.
func _production(view: GameState, rules: Ruleset, player_id: int, city: City) -> Array[Command]:
	var result: Array[Command] = []
	for definitions: Dictionary in [rules.buildings, rules.units]:
		var ids: Array = definitions.keys()
		ids.sort_custom(func(a: String, b: String) -> bool:
			return definitions[a].cost < definitions[b].cost \
					if definitions[a].cost != definitions[b].cost else a < b
		)
		for id: String in ids:
			var command: SetProductionCommand = SetProductionCommand.create(
				player_id, city.id, [id] as Array[String]
			)
			if command.validate(view, rules).is_empty():
				result.append(command)
	return result


## Every technology still unknown, cheapest first.
func _research(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var ids: Array = rules.technologies.keys().filter(
		func(id: String) -> bool: return not view.players[player_id].researched.has(id)
	)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var first: int = rules.technologies[a].cost
		var second: int = rules.technologies[b].cost
		return first < second if first != second else a < b
	)
	var result: Array[Command] = []
	for id: String in ids:
		result.append(ResearchCommand.create(player_id, id))
	return result
