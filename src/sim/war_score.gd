class_name WarScore
## What moves the score each side has in a war, in gold. Diplomacy keeps it, and
## only between players at war.


## A unit destroyed or captured by the winner: its price to them, and from its
## owner.
static func unit_lost(
	state: GameState, rules: Ruleset, type_id: String, loser: int, winner: int
) -> void:
	_move(state, winner, loser, Economy.price(rules, type_id))


## A city about to be taken by force. Called while it is as it was.
static func city_lost(state: GameState, rules: Ruleset, city: City, winner: int) -> void:
	_move(state, winner, city.owner_id, CityWorth.of(state, rules, city, winner))


## Takes from the score of each player who is spending more gold than they earn,
## in every war they are in.
static func count_losses(state: GameState, rules: Ruleset) -> void:
	for player_id: int in state.living_player_ids():
		var net: int = (Economy.income(state, rules, player_id)
				+ Economy.trade_balance(state, player_id)
				- Economy.upkeep(state, rules, player_id)) * 100 \
				+ TradeRoutes.income(state, player_id)
		if net >= 0:
			continue
		for other: int in state.living_player_ids():
			if other != player_id:
				state.diplomacy.add_war_score(player_id, other, -rules.combat.war_score_losing_gold)


static func _move(state: GameState, winner: int, loser: int, amount: int) -> void:
	state.diplomacy.add_war_score(winner, loser, amount)
	state.diplomacy.add_war_score(loser, winner, -amount)
