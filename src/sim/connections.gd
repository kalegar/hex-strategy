class_name Connections
## Which cities are connected to their owner's capital, and the gold that earns.
## A road connects through any land but that of a player at war with the owner.
## A sea link joins the owner's cities with a Lighthouse, and a coastal capital
## without one, over water they have explored. The two chain. Units cut neither.
##
## Gold is in hundredths.


## The IDs of the player's cities connected to their capital, which is not one.
static func connected(state: GameState, rules: Ruleset, player_id: int) -> Dictionary[int, bool]:
	var result: Dictionary[int, bool] = {}
	var cities: Array[City] = _cities_of(state, player_id)
	var capital: City = _capital(cities)
	if capital == null:
		return result
	var reached: Dictionary[Vector2i, bool] = {capital.position: true}
	var open: Array[Vector2i] = [capital.position]
	var sailed: Dictionary[Vector2i, bool] = {}
	while not open.is_empty():
		var hex: Vector2i = open.pop_back()
		var here: City = state.city_at(hex)
		if here != null and here.owner_id == player_id and _is_port(state, rules, here):
			var waters: Dictionary[Vector2i, bool] = _waters(state, rules, here, sailed)
			for other: City in cities:
				if not reached.has(other.position) and _is_port(state, rules, other) \
						and _borders_on(state, other, waters):
					reached[other.position] = true
					open.append(other.position)
		for next: Vector2i in state.map.neighbors(hex):
			var tile: Tile = state.map.get_tile(next)
			if tile == null or tile.road_id.is_empty() or reached.has(next):
				continue
			var owner: int = state.owner_of(next)
			if owner != 0 and owner != player_id and state.diplomacy.at_war(player_id, owner):
				continue
			reached[next] = true
			open.append(next)
	for city: City in cities:
		if city != capital and reached.has(city.position):
			result[city.id] = true
	return result


## What the connection earns this city a turn. 0 if it has none.
static func gold(state: GameState, rules: Ruleset, city: City) -> int:
	if city.capital or not connected(state, rules, city.owner_id).has(city.id):
		return 0
	return amount(rules, city, _capital(_cities_of(state, city.owner_id)))


## What the connections of all the player's cities earn a turn.
static func total(state: GameState, rules: Ruleset, player_id: int) -> int:
	var cities: Array[City] = _cities_of(state, player_id)
	var capital: City = _capital(cities)
	var linked: Dictionary[int, bool] = connected(state, rules, player_id)
	var result: int = 0
	for city: City in cities:
		if linked.has(city.id):
			result += amount(rules, city, capital)
	return result


## What a connection between these two would earn, whether or not there is one.
static func amount(rules: Ruleset, city: City, capital: City) -> int:
	return maxi(0, roundi(100.0 * (
		rules.city.connection_gold_per_citizen * city.population
		+ rules.city.connection_gold_per_capital_citizen * capital.population
		+ rules.city.connection_gold_base
	)))


## Hundredths as the whole gold a player is shown.
static func whole(hundredths: int) -> int:
	return roundi(hundredths / 100.0)


## Whether a Lighthouse here would help connect some city by sea: this one, or
## another on its water that this one would be the way to.
static func would_link(state: GameState, rules: Ruleset, city: City) -> bool:
	if city.capital or not CityRules.is_coastal(state, rules, city.position):
		return false
	var cities: Array[City] = _cities_of(state, city.owner_id)
	var capital: City = _capital(cities)
	if capital == null:
		return false
	var linked: Dictionary[int, bool] = connected(state, rules, city.owner_id)
	var waters: Dictionary[Vector2i, bool] = _waters(state, rules, city, {})
	var others: Array = cities.filter(func(other: City) -> bool:
		return other != city and _borders_on(state, other, waters)
	)
	var joined: Callable = func(other: City) -> bool: return other == capital or linked.has(other.id)
	if not linked.has(city.id):
		return others.any(joined)
	# One way onto this water is enough.
	if others.any(func(other: City) -> bool:
		return joined.call(other) and _is_port(state, rules, other)
	):
		return false
	return others.any(func(other: City) -> bool: return not joined.call(other))


static func _cities_of(state: GameState, player_id: int) -> Array[City]:
	var result: Array[City] = []
	for city: City in state.cities():
		if city.owner_id == player_id:
			result.append(city)
	return result


static func _capital(cities: Array[City]) -> City:
	for city: City in cities:
		if city.capital:
			return city
	return null


static func _is_port(state: GameState, rules: Ruleset, city: City) -> bool:
	if city.buildings.any(func(id: String) -> bool: return rules.buildings[id].sea_link):
		return true
	return city.capital and CityRules.is_coastal(state, rules, city.position)


## The explored water the city is on, leaving out what `sailed` already holds,
## which it adds to.
static func _waters(
	state: GameState, rules: Ruleset, city: City, sailed: Dictionary[Vector2i, bool]
) -> Dictionary[Vector2i, bool]:
	var explored: Dictionary = state.explored.get(city.owner_id, {})
	var result: Dictionary[Vector2i, bool] = {}
	var open: Array[Vector2i] = [city.position]
	while not open.is_empty():
		for next: Vector2i in state.map.neighbors(open.pop_back()):
			var tile: Tile = state.map.get_tile(next)
			if tile != null and explored.has(next) and not sailed.has(next) \
					and rules.terrain.is_water(tile):
				sailed[next] = true
				result[next] = true
				open.append(next)
	return result


static func _borders_on(state: GameState, city: City, waters: Dictionary[Vector2i, bool]) -> bool:
	return state.map.neighbors(city.position).any(
		func(hex: Vector2i) -> bool: return waters.has(hex)
	)
