class_name CityWorth
## What a city is worth in gold, going by what the state given holds. The numbers
## are in data/rules/ai.tres.


## A settler to found it, its citizens, the resources in its land, and part of the
## price of its buildings. With a `viewer`, only the resources they can recognise
## count; a view has already left out the rest.
static func of(state: GameState, rules: Ruleset, city: City, viewer: int = 0) -> int:
	var total: int = _settler_price(rules) + city.population * rules.ai.city_value_per_citizen
	for hex: Vector2i in state.territory:
		if state.territory[hex].y != city.id:
			continue
		var tile: Tile = state.map.get_tile(hex)
		if tile != null and viewer != 0:
			tile = Resources.known_tile(state, rules, tile, viewer)
		if tile == null or tile.resource_id.is_empty():
			continue
		match rules.terrain.resources[tile.resource_id].kind:
			ResourceType.Kind.STRATEGIC:
				total += rules.ai.city_value_strategic
			ResourceType.Kind.LUXURY:
				total += rules.ai.city_value_luxury
	var built: int = 0
	# In a view, one of these lists is empty: its owner's cities show what they
	# hold, and others what was seen there.
	for id: String in city.buildings + city.seen_buildings:
		if rules.buildings.has(id):
			built += Economy.price(rules, id)
	@warning_ignore("integer_division")
	return total + built * rules.ai.city_value_building_percent / 100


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
