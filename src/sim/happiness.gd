class_name Happiness
## How content a player's people are, which speeds or slows their cities. It is
## worked out from how things stand each time, and not kept.


## A view is asked many times over, and works it out once.
static func of(state: GameState, rules: Ruleset, player_id: int) -> int:
	if state.kept_happiness.has(player_id):
		return state.kept_happiness[player_id]
	var result: int = _total(sources(state, rules, player_id))
	if state.keeps_sight:
		state.kept_happiness[player_id] = result
	return result


## What adds to it and what takes from it, by name.
static func sources(state: GameState, rules: Ruleset, player_id: int) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = _without_luxuries(state, rules, player_id)
	result["Luxuries"] = rules.city.happiness_per_luxury * _luxuries(state, rules, player_id)
	return result


## Whether the city was captured, and nothing in it has settled its people.
static func is_unsettled(rules: Ruleset, city: City) -> bool:
	return city.occupied and not city.buildings.any(
		func(id: String) -> bool: return rules.buildings[id].ends_occupation
	)


## Percent of the usual food that growth takes.
static func growth_percent(rules: Ruleset, happiness: int) -> int:
	if happiness >= rules.city.very_happy:
		return rules.city.happy_growth_percent
	return rules.city.unhappy_growth_percent if happiness < 0 else 100


static func culture_bonus(rules: Ruleset, happiness: int) -> int:
	return rules.city.happy_culture if happiness >= rules.city.very_happy else 0


## Percent of production lost.
static func production_penalty(state: GameState, rules: Ruleset, player_id: int) -> int:
	if of(state, rules, player_id) > rules.city.very_unhappy:
		return 0
	return rules.city.very_unhappy_production_penalty


## The number, and what it means if it means anything.
static func describe(rules: Ruleset, happiness: int) -> String:
	var mood: String = ""
	if happiness >= rules.city.very_happy:
		mood = " (very happy)"
	elif happiness <= rules.city.very_unhappy:
		mood = " (very unhappy)"
	elif happiness < 0:
		mood = " (unhappy)"
	return "%+d%s" % [happiness, mood]


static func _total(parts: Dictionary[String, int]) -> int:
	var total: int = 0
	for source: String in parts:
		total += parts[source]
	return total


static func _without_luxuries(
	state: GameState, rules: Ruleset, player_id: int
) -> Dictionary[String, int]:
	var cities: int = 0
	var citizens: int = 0
	var buildings: int = 0
	var unsettled: int = 0
	# Not cities(), which sorts them, as this is asked for often.
	for entity: SimEntity in state.entities.values():
		var city: City = entity as City
		if city == null or city.owner_id != player_id:
			continue
		cities += 1
		citizens += city.population
		if is_unsettled(rules, city):
			unsettled += 1
		for id: String in city.buildings:
			buildings += rules.buildings[id].happiness
	# A view may not hold the owner of a city it knows of.
	var unpaid: bool = state.players.has(player_id) and state.players[player_id].unpaid_turns > 0
	return {
		"Base": rules.city.happiness_base,
		"Buildings": buildings,
		"Citizens": -rules.city.happiness_per_citizen * citizens,
		"Cities": -rules.city.happiness_per_city * maxi(0, cities - 1),
		"Captured cities": -rules.city.happiness_per_captured * unsettled,
		"Unpaid upkeep": -rules.city.happiness_unpaid if unpaid else 0,
		"War weariness": -WarScore.weariness(state, rules, player_id),
	}


## How many different luxuries the player has.
static func _luxuries(state: GameState, rules: Ruleset, player_id: int) -> int:
	if not state.players.has(player_id):
		return 0
	# One look at the land for them all, not one for each.
	var connected: Dictionary[String, int] = {}
	for hex: Vector2i in state.territory:
		if state.owner_of(hex) != player_id:
			continue
		var id: String = state.map.get_tile(hex).resource_id
		if not id.is_empty() and Resources.connected(state, rules, hex):
			connected[id] = connected.get(id, 0) + 1
	var count: int = 0
	for id: String in rules.terrain.resources:
		if rules.terrain.resources[id].kind == ResourceType.Kind.LUXURY \
				and connected.get(id, 0) + Resources.traded(state, player_id, id, false) \
				- Resources.traded(state, player_id, id, true) > 0:
			count += 1
	return count
