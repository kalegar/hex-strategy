class_name Victory
## Elimination and domination victory.
##
## A player's original capital is the first city they found. A player wins by
## holding every original capital, once every other remaining player has founded
## one, or by being the only player left. A player with no city and no unit that
## can found one is eliminated.
##
## Only losing a city or a settler can change the outcome, so only commands that
## take one away need to call this.


## Call after `loser` has lost a city or a settler.
static func update(state: GameState, rules: Ruleset, loser: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.players[loser].eliminated and _has_nothing_left(state, rules, loser):
		_eliminate(state, loser)
		events.append_array(GameEvent.for_each(
			state.players_knowing([loser]), "player_eliminated", {"player_id": loser}
		))
	var winner: int = _find_winner(state)
	if winner != 0:
		state.winner = winner
		events.append(GameEvent.new("game_won", {"player_id": winner}))
	return events


static func _has_nothing_left(state: GameState, rules: Ruleset, player_id: int) -> bool:
	for entity: SimEntity in state.entities.values():
		if entity.owner_id != player_id:
			continue
		var unit: Unit = entity as Unit
		if entity is City or (unit != null and rules.units[unit.type_id].founds_cities):
			return false
	return true


## The player's remaining units leave the game, and nobody waits for their turn.
static func _eliminate(state: GameState, player_id: int) -> void:
	state.players[player_id].eliminated = true
	for entity: SimEntity in state.entities.values():
		if entity.owner_id == player_id:
			state.remove_entity(entity.id)
	state.turns.finish(player_id)


static func _find_winner(state: GameState) -> int:
	var living: Array[int] = state.living_player_ids()
	if living.size() == 1:
		return living[0]
	var capitals: Array = state.cities().filter(
		func(city: City) -> bool: return city.capital_of != 0
	)
	for candidate: int in living:
		var holds_all: bool = capitals.all(
			func(city: City) -> bool: return city.owner_id == candidate
		)
		var all_founded: bool = living.all(
			func(player: int) -> bool: return player == candidate or capitals.any(
				func(city: City) -> bool: return city.capital_of == player
			)
		)
		if holds_all and all_founded and not capitals.is_empty():
			return candidate
	return 0
