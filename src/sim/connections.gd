class_name Connections
## Which cities are connected to their owner's capital, and the gold that earns.
## A road connects through any land but that of a player at war with the owner.
## A sea link joins the owner's cities with a Lighthouse, and a coastal capital
## without one, over water they have explored. The two chain. Units cut neither.
##
## Gold is in hundredths.


## The IDs of the player's cities connected to their capital, which is not one.
## With `capital`, as things would be if it were the capital.
static func connected(
	state: GameState, rules: Ruleset, player_id: int, capital: City = null
) -> Dictionary[int, bool]:
	var result: Dictionary[int, bool] = {}
	var cities: Array[City] = _cities_of(state, player_id)
	if capital == null:
		capital = _capital(cities)
	if capital == null:
		return result
	var reached: Dictionary[Vector2i, bool] = {capital.position: true}
	var open: Array[Vector2i] = [capital.position]
	# Gathered once, as this is asked very often and an AI has many units.
	var towns: Dictionary[Vector2i, City] = {}
	var unreached: Array[City] = []
	for city: City in cities:
		towns[city.position] = city
		if city != capital and _is_port(state, rules, city, capital):
			unreached.append(city)
	while not open.is_empty():
		var hex: Vector2i = open.pop_back()
		var here: City = towns.get(hex)
		if here != null and not unreached.is_empty() and _is_port(state, rules, here, capital):
			var waters: Array[int] = _waters(state, rules, here)
			for city: City in unreached.duplicate():
				if reached.has(city.position):
					unreached.erase(city)
				elif _waters(state, rules, city).any(waters.has):
					unreached.erase(city)
					reached[city.position] = true
					open.append(city.position)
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


## What the connections of all the player's cities earn a turn, or would if
## `capital` were their capital.
static func total(
	state: GameState, rules: Ruleset, player_id: int, capital: City = null
) -> int:
	var cities: Array[City] = _cities_of(state, player_id)
	if capital == null:
		capital = _capital(cities)
	var linked: Dictionary[int, bool] = connected(state, rules, player_id, capital)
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
	var waters: Array[int] = _waters(state, rules, city)
	var others: Array = cities.filter(func(other: City) -> bool:
		return other != city and _waters(state, rules, other).any(waters.has)
	)
	var joined: Callable = func(other: City) -> bool: return other == capital or linked.has(other.id)
	if not linked.has(city.id):
		return others.any(joined)
	# One way onto this water is enough.
	if others.any(func(other: City) -> bool:
		return joined.call(other) and _is_port(state, rules, other, capital)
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


static func _is_port(state: GameState, rules: Ruleset, city: City, capital: City) -> bool:
	if city.buildings.any(func(id: String) -> bool: return rules.buildings[id].sea_link):
		return true
	return city == capital and CityRules.is_coastal(state, rules, city.position)


## The bodies of explored water the city is on.
static func _waters(state: GameState, rules: Ruleset, city: City) -> Array[int]:
	var bodies: Dictionary[Vector2i, int] = _water_bodies(state, rules, city.owner_id)
	var result: Array[int] = []
	for hex: Vector2i in state.map.neighbors(city.position):
		if bodies.has(hex) and not result.has(bodies[hex]):
			result.append(bodies[hex])
	return result


## Which body of water each water tile the player has explored is part of, going
## by explored tiles alone. Terrain never changes and explored tiles stay so, so
## it is worked out again only once there are more of them.
static func _water_bodies(
	state: GameState, rules: Ruleset, player_id: int
) -> Dictionary[Vector2i, int]:
	var explored: Dictionary = state.explored.get(player_id, {})
	var kept: Array = state.water_bodies.get(player_id, [])
	if not kept.is_empty() and kept[0] == explored.size():
		return kept[1]
	var result: Dictionary[Vector2i, int] = {}
	var count: int = 0
	for start: Vector2i in explored:
		if result.has(start) or not _is_water(state, rules, start):
			continue
		count += 1
		result[start] = count
		var open: Array[Vector2i] = [start]
		while not open.is_empty():
			for next: Vector2i in state.map.neighbors(open.pop_back()):
				if not result.has(next) and explored.has(next) and _is_water(state, rules, next):
					result[next] = count
					open.append(next)
	state.water_bodies[player_id] = [explored.size(), result]
	return result


static func _is_water(state: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	var tile: Tile = state.map.get_tile(hex)
	return tile != null and rules.terrain.is_water(tile)
