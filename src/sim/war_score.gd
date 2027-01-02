class_name WarScore
## What moves the score each side has in a war, in points that each stand for so
## much gold. Diplomacy keeps it, and only between players at war.


## A unit destroyed or captured by the winner: its price to them, and from its
## owner.
static func unit_lost(
	state: GameState, rules: Ruleset, type_id: String, loser: int, winner: int
) -> void:
	_move(state, rules, winner, loser, Economy.price(rules, type_id))


## A city about to be taken by force. Called while it is as it was.
static func city_lost(state: GameState, rules: Ruleset, city: City, winner: int) -> void:
	_move(state, rules, winner, city.owner_id, CityWorth.of(state, rules, city, winner))


## Attrition: a long war pushes each score further from nothing, a turn at a time.
static func wear_down(state: GameState, rules: Ruleset) -> void:
	state.diplomacy.wear_down(
		rules.combat.war_score_attrition_after, rules.combat.war_score_attrition,
		rules.combat.war_score_max
	)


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
				state.diplomacy.add_war_score(
					player_id, other, -rules.combat.war_score_losing_gold, rules.combat.war_score_max
				)


## What long wars take from a player's Happiness: a share of the attrition of all
## of them together.
static func weariness(state: GameState, rules: Ruleset, player_id: int) -> int:
	var worn: int = state.diplomacy.worn_turns(player_id, rules.combat.war_score_attrition_after)
	@warning_ignore("integer_division")
	return worn * rules.combat.war_score_attrition * rules.combat.war_weariness_percent / 100


static func _move(
	state: GameState, rules: Ruleset, winner: int, loser: int, gold: int
) -> void:
	var points: int = roundi(float(gold) / rules.combat.war_score_gold_per_point)
	var limit: int = rules.combat.war_score_max
	state.diplomacy.add_war_score(winner, loser, points, limit)
	state.diplomacy.add_war_score(loser, winner, -points, limit)
