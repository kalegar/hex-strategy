class_name EndTurnCommand
extends Command
## A player is done for this turn. The turn advances once everyone is.


static func create(player: int) -> EndTurnCommand:
	var command: EndTurnCommand = EndTurnCommand.new()
	command.player_id = player
	return command


func type_name() -> String:
	return "end_turn"


## Whether the player may act at all is checked for every command by Simulation.
func validate(state: GameState, rules: Ruleset) -> String:
	# An AI answers at once, so has none waiting.
	if not state.players[player_id].ai:
		var offers: Array[Deal] = Orders.waiting_offers(state, player_id)
		if not offers.is_empty():
			return "Answer the offer from %s" % state.players[offers[0].from].called()
	var city: City = Orders.waiting_city(state, player_id)
	# An AI with nothing worth building may leave a city idle until it has a
	# project to give it. To go once there is enough to build early on (#183).
	if city != null and (not state.players[player_id].ai or _has_project(state, rules)):
		return "%s has nothing to build" % city.name
	if Research.needs_choice(state, rules, player_id):
		return "Choose something to research"
	if Orders.waiting_unit(state, player_id) != null:
		return "A unit is waiting for orders"
	return ""


## Whether the player can put a city on something never finished.
func _has_project(state: GameState, rules: Ruleset) -> bool:
	return rules.projects.keys().any(
		func(id: String) -> bool:
			return Research.item_lock_problem(state, rules, player_id, id).is_empty()
	)


## Queued moves go first. If one leaves a unit needing orders, the turn goes on.
func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var events: Array[GameEvent] = QueuedMoves.run(state, rules, player_id)
	if events.any(func(event: GameEvent) -> bool: return event.type == "turn_held"):
		return events
	state.turns.finish(player_id)
	events.append_array(GameEvent.for_each(
		state.players_knowing([player_id]), "turn_ended", {"player_id": player_id}
	))
	var everyone_done: bool = state.living_player_ids().all(state.turns.has_finished)
	if everyone_done:
		state.turn += 1
		state.turns.start(state.diplomacy.groups(state.living_player_ids()))
		# Before movement refreshes, which is how acting is told apart from resting.
		Combat.heal(state, rules)
		for city: City in state.cities():
			city.has_fired = false
		for entity: SimEntity in state.entities.values():
			var unit: Unit = entity as Unit
			if unit != null:
				unit.moves_left = Embarking.movement(state, rules, unit)
				if unit.order == Unit.Order.SKIP:
					unit.order = Unit.Order.NONE
		# Before the cities, so that they can use what is finished.
		BuildCommand.advance(state, rules)
		# Everyone's mood as the turn begins, so that the order of cities does not
		# change it.
		var moods: Dictionary[int, int] = {}
		for player_id: int in state.living_player_ids():
			moods[player_id] = Happiness.of(state, rules, player_id)
		# In founding order, which also settles who claims a contested tile.
		for city: City in state.cities():
			events.append_array(
				CityRules.process_turn(state, rules, city, moods.get(city.owner_id))
			)
		# After the cities, whose gold the next routes will be judged on.
		events.append_array(TradeRoutes.advance(state, rules))
		for player_id: int in state.living_player_ids():
			Economy.pay_connections(state, rules, player_id)
		# Before the agreements count down, so that this turn's payments count.
		WarScore.count_losses(state, rules)
		WarScore.wear_down(state, rules)
		# Before upkeep, so that a payment that empties the treasury is felt.
		Economy.pay_agreements(state)
		# After the cities, so that this turn's income can pay for it.
		for player_id: int in state.living_player_ids():
			events.append_array(Economy.pay_upkeep(state, rules, player_id))
		# Also after the cities, so that a Library finished this turn counts.
		for player_id: int in state.living_player_ids():
			events.append_array(Research.advance(state, rules, player_id))
		events.append(GameEvent.new("turn_started", {"turn": state.turn}))
	return events
