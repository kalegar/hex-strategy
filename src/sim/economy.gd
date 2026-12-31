class_name Economy
## What a player earns and spends in gold each turn, and what buildings cost to buy.

## Further than any two tiles are apart.
const UNLIMITED_DISTANCE: int = 1 << 30


## Gold a turn from all the player's cities.
static func income(state: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	for city: City in state.cities():
		if city.owner_id == player_id:
			total += CityRules.yields(state, rules, city).gold
	return total + Connections.whole(Connections.total(state, rules, player_id))


## Pays what the player's connected cities earn, which their own yields leave out.
static func pay_connections(state: GameState, rules: Ruleset, player_id: int) -> void:
	TradeRoutes.pay(state, player_id, Connections.total(state, rules, player_id))


## Gold a turn for the player's military units beyond the free ones, for their
## roads, and for cities far from their capital. Civilians cost nothing.
static func upkeep(state: GameState, rules: Ruleset, player_id: int) -> int:
	var extra: int = military_units(state, rules, player_id).size() - rules.economy.free_military_units
	return maxi(0, extra) * rules.economy.military_upkeep + road_upkeep(state, rules, player_id) \
			+ distance_upkeep(state, rules, player_id)


## Gold a turn for all the player's cities that are far from their capital, or
## would be if `capital` were it.
static func distance_upkeep(
	state: GameState, rules: Ruleset, player_id: int, capital: City = null
) -> int:
	if capital == null:
		capital = Capitals.of(state, player_id)
	if capital == null:
		return 0
	var total: int = 0
	for city: City in state.cities():
		if city.owner_id == player_id:
			total += cost_at_distance(rules, state.map.distance(capital.position, city.position))
	return total


## Gold a turn this city costs for its distance from the capital.
static func city_distance_upkeep(state: GameState, rules: Ruleset, city: City) -> int:
	var capital: City = Capitals.of(state, city.owner_id)
	if capital == null:
		return 0
	return cost_at_distance(rules, state.map.distance(capital.position, city.position))


static func cost_at_distance(rules: Ruleset, distance: int) -> int:
	var per: int = rules.economy.distance_per_gold
	var beyond: int = distance - rules.economy.capital_free_distance
	if per <= 0 or beyond <= 0:
		return 0
	@warning_ignore("integer_division")
	return (beyond + per - 1) / per


## Gold a turn for the roads the player pays for.
static func road_upkeep(state: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	# Gathered once, as asking for the city on each road would look through every
	# unit each time.
	var towns: Dictionary[Vector2i, bool] = {}
	for city: City in state.cities():
		towns[city.position] = true
	for hex: Vector2i in state.map.tiles:
		var tile: Tile = state.map.tiles[hex]
		if not tile.road_id.is_empty() and not towns.has(hex) \
				and _holder_or_builder(state, hex) == player_id:
			total += rules.terrain.improvements[tile.road_id].upkeep
	return total


## Who pays for the road on a hex: whoever holds the land, or on unowned land
## whoever built it. 0 for nobody, as under a city or with no road.
static func road_payer(state: GameState, hex: Vector2i) -> int:
	var tile: Tile = state.map.get_tile(hex)
	if tile.road_id.is_empty() or state.city_at(hex) != null:
		return 0
	return _holder_or_builder(state, hex)


static func _holder_or_builder(state: GameState, hex: Vector2i) -> int:
	var owner: int = state.owner_of(hex)
	return owner if owner != 0 else state.map.get_tile(hex).road_builder


## The whole gold a turn the player is better off by, after upkeep and what they
## already pay and are paid. Nothing if they are losing gold.
static func gain(state: GameState, rules: Ruleset, player_id: int) -> int:
	var whole: int = income(state, rules, player_id) + trade_balance(state, player_id) \
			- upkeep(state, rules, player_id)
	@warning_ignore("integer_division")
	return maxi(0, whole * 100 + TradeRoutes.income(state, player_id)) / 100


## What a building costs to buy outright.
static func price(rules: Ruleset, building_id: String) -> int:
	return rules.item_cost(building_id) * rules.economy.building_price_multiple


## The player's military units, oldest first.
static func military_units(state: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	var result: Array[Unit] = []
	var ids: Array[int] = state.entities.keys()
	ids.sort()
	for id: int in ids:
		var unit: Unit = state.entities[id] as Unit
		if unit != null and unit.owner_id == player_id \
				and rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY:
			result.append(unit)
	return result


## Pays the gold per turn that players owe each other, as far as each can, and
## takes a turn off every agreement.
static func pay_agreements(state: GameState) -> void:
	for agreement: Agreement in state.diplomacy.agreements():
		if agreement.kind != Agreement.GOLD_PER_TURN \
				or state.players[agreement.from].eliminated or state.players[agreement.to].eliminated:
			continue
		var paid: int = mini(agreement.amount, state.players[agreement.from].gold)
		state.players[agreement.from].gold -= paid
		state.players[agreement.to].gold += paid
	state.diplomacy.count_down()


## Gold a turn the player gets from agreements, less what they pay.
static func trade_balance(state: GameState, player_id: int) -> int:
	var total: int = 0
	for agreement: Agreement in state.diplomacy.agreements():
		if agreement.kind != Agreement.GOLD_PER_TURN:
			continue
		if agreement.to == player_id:
			total += agreement.amount
		elif agreement.from == player_id:
			total -= agreement.amount
	return total


## Takes the turn's upkeep. If the treasury cannot cover it, it is emptied and the
## turn counts against the player, which weakens their units and then their
## cities. Paying in full ends the penalties at once.
static func pay_upkeep(state: GameState, rules: Ruleset, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var cost: int = upkeep(state, rules, player_id)
	var player: PlayerState = state.players[player_id]
	if cost <= player.gold:
		player.gold -= cost
		player.unpaid_turns = 0
		return events
	player.gold = 0
	player.unpaid_turns += 1
	events.append(GameEvent.new("upkeep_unpaid", {"turns": player.unpaid_turns}, player_id))
	return events


## Percent less damage the player's military units deal, from unpaid upkeep.
static func damage_penalty(state: GameState, rules: Ruleset, player_id: int) -> int:
	var turns: int = _unpaid_turns(state, player_id)
	return mini(rules.economy.unpaid_damage_penalty_max, turns * rules.economy.unpaid_damage_penalty)


## Percent less production in the player's cities, from unpaid upkeep. It starts
## after a few turns.
static func production_penalty(state: GameState, rules: Ruleset, player_id: int) -> int:
	var turns: int = _unpaid_turns(state, player_id) - rules.economy.unpaid_production_grace
	return mini(
		rules.economy.unpaid_production_penalty_max,
		maxi(0, turns) * rules.economy.unpaid_production_penalty
	)


## 0 for a player the state does not hold, as in a view that has not met them.
static func _unpaid_turns(state: GameState, player_id: int) -> int:
	return state.players[player_id].unpaid_turns if state.players.has(player_id) else 0


## An amount of damage dealt by this player's military units, less what unpaid
## upkeep takes off it. Never less than 1.
static func weakened(state: GameState, rules: Ruleset, player_id: int, amount: int) -> int:
	var lost: int = damage_penalty(state, rules, player_id)
	return amount if lost == 0 else maxi(1, roundi(amount * (100 - lost) / 100.0))
