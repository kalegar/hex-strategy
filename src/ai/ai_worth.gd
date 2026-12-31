class_name AiWorth
## What an AI reckons a city is worth in gold, its own or another's, from what it
## has seen of it. The numbers are in data/rules/ai.tres.


## The city's worth: a settler to found it, its citizens, the resources seen in
## its land, and part of the price of its buildings. One never seen, given as
## null, counts as the smallest there could be.
static func city(view: GameState, rules: Ruleset, known: City) -> int:
	if known == null:
		return smallest(rules)
	var total: int = _settler_price(rules) + known.population * rules.ai.city_value_per_citizen
	for hex: Vector2i in view.territory:
		if view.territory[hex].y != known.id:
			continue
		var tile: Tile = view.map.get_tile(hex)
		if tile == null or tile.resource_id.is_empty():
			continue
		match rules.terrain.resources[tile.resource_id].kind:
			ResourceType.Kind.STRATEGIC:
				total += rules.ai.city_value_strategic
			ResourceType.Kind.LUXURY:
				total += rules.ai.city_value_luxury
	var built: int = 0
	# One of these lists is empty: its own cities show what they hold, and others
	# what was seen there.
	for id: String in known.buildings + known.seen_buildings:
		if rules.buildings.has(id):
			built += Economy.price(rules, id)
	@warning_ignore("integer_division")
	return total + built * rules.ai.city_value_building_percent / 100


## The city's worth to this player, as theirs to have or to give up: less the
## gold its distance from their capital would cost over some turns. Never less
## than nothing.
static func to(view: GameState, rules: Ruleset, player_id: int, known: City) -> int:
	var total: int = city(view, rules, known)
	var capital: City = Capitals.of(view, player_id)
	if known == null or capital == null:
		return total
	var upkeep: int = Economy.cost_at_distance(
		rules, view.map.distance(capital.position, known.position)
	)
	return maxi(0, total - upkeep * rules.ai.city_value_upkeep_turns)


## All the cities the AI knows the player to have. They have one somewhere, even
## with none known.
static func cities(view: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	for known: City in view.cities():
		if known.owner_id == player_id:
			total += city(view, rules, known)
	return maxi(total, smallest(rules))


## A city of one citizen with nothing to it.
static func smallest(rules: Ruleset) -> int:
	return _settler_price(rules) + rules.ai.city_value_per_citizen


## What a settler would cost to buy, at the price of the cheapest unit that founds
## cities.
static func _settler_price(rules: Ruleset) -> int:
	var cheapest: int = 0
	for id: String in rules.units:
		if rules.units[id].founds_cities:
			var price: int = Economy.price(rules, id)
			cheapest = price if cheapest == 0 else mini(cheapest, price)
	return cheapest
