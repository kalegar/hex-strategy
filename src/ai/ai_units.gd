class_name AiUnits
## What an AI does with a unit that is waiting for orders. Judged from the AI's
## own view.
##
## Settlers go to the best site for a city, keeping away from enemies. Some
## military units explore, one guards each city, and any others explore too,
## unless a city is under threat. A unit with nothing left to do
## is put to rest, so that it is not asked about again.

## How far around a site its land is counted, and how many of the best tiles.
const SITE_RADIUS: int = 2
const SITE_TILES: int = 6


## What to tell the unit, best first. Resting and then skipping it are the last
## resorts.
static func commands(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit
) -> Array[Command]:
	var type: UnitType = rules.units[unit.type_id]
	var result: Array[Command] = []
	# A soldier with no city to guard, while one is under threat.
	var waiting: bool = false
	if type.founds_cities:
		result = _settle(view, rules, player_id, unit)
	elif AiCities.is_soldier(type):
		var guarded: City = post(view, rules, player_id, unit)
		if guarded == null:
			# With a city under threat or one to take, AiWar moves it, and it waits.
			waiting = not AiWar.threatened(view, rules, player_id).is_empty() \
					or AiWar.target_city(view, player_id) != null
			if not waiting:
				result = explore(view, rules, player_id, unit)
		elif guarded.position == unit.position:
			result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.FORTIFY))
		else:
			result = go(view, rules, player_id, unit, func(hex: Vector2i) -> bool:
				return hex == guarded.position
			)
	if result.is_empty():
		var rest: Unit.Order = Unit.Order.SLEEP
		if AiCities.is_soldier(type):
			rest = Unit.Order.FORTIFY
		# A settler stays awake, as a place for it may yet be found, and so does a
		# soldier waiting out a threat, to be asked again once it is over. So does a
		# worker, which AiWorkers moves once there is work.
		if not type.founds_cities and not waiting and not AiWorkers.is_worker(type):
			result.append(SetOrderCommand.create(player_id, unit.id, rest))
	result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.SKIP))
	return result


## The city this military unit is to guard, or null if it is to explore. The
## oldest units explore; each city then takes the nearest of the others.
static func post(view: GameState, rules: Ruleset, player_id: int, unit: Unit) -> City:
	var free: Array[Unit] = Economy.military_units(view, rules, player_id).filter(
		func(other: Unit) -> bool: return AiCities.is_soldier(rules.units[other.type_id])
	)
	free = free.slice(rules.ai.explorers)
	for i: int in rules.ai.defenders_per_city:
		for city: City in view.cities():
			if city.owner_id != player_id or free.is_empty():
				continue
			var nearest: Unit = free[0]
			for other: Unit in free:
				if view.map.distance(other.position, city.position) \
						< view.map.distance(nearest.position, city.position):
					nearest = other
			if nearest == unit:
				return city
			free.erase(nearest)
	return null


## Toward the closest hex never seen, not stopping on a hex to avoid.
static func explore(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, avoid: Dictionary = {}
) -> Array[Command]:
	var seen: Dictionary = view.explored.get(player_id, {})
	return go(view, rules, player_id, unit, func(hex: Vector2i) -> bool: return not seen.has(hex),
			avoid)


## Founds a city here if this is as good a place as any, and otherwise heads for
## a better one. With nowhere known to go, looks around.
static func _settle(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit
) -> Array[Command]:
	var has_city: bool = Research.has_city(view, player_id)
	var radius: int = rules.ai.settle_radius if has_city else rules.ai.first_city_radius
	# The first city is not to be put off by an enemy, as there is nowhere to go.
	var danger: Dictionary[Vector2i, bool] = {}
	if has_city:
		danger = AiWar.danger(view, rules, player_id)
	if danger.has(unit.position):
		var home: Array[Command] = go(view, rules, player_id, unit, func(at: Vector2i) -> bool:
			var city: City = view.city_at(at)
			return city != null and city.owner_id == player_id
		)
		if not home.is_empty():
			return home
	var sites: Array[Array] = _sites(view, rules, player_id, unit, radius, danger)
	if sites.is_empty():
		# Anywhere at all that is known.
		sites = _sites(
			view, rules, player_id, unit, view.map.width + view.map.height, danger
		)
	if sites.is_empty():
		return explore(view, rules, player_id, unit, danger)
	var found: FoundCityCommand = FoundCityCommand.create(player_id, unit.id)
	if not danger.has(unit.position) and found.validate(view, rules).is_empty():
		var here: int = _site_value(view, rules, player_id, unit.position)
		if here * 100 >= sites[0][0] * rules.ai.site_good_enough_percent:
			return [found]
	for site: Array in sites:
		var hex: Vector2i = site[1]
		if hex == unit.position:
			return [found]
		var way: Array[Command] = go(view, rules, player_id, unit, func(at: Vector2i) -> bool:
			return at == hex
		, danger)
		if not way.is_empty():
			return way
	return explore(view, rules, player_id, unit, danger)


## Every known place a city could be founded within `radius` of the unit, as
## [value, hex], best first. None in a hex to avoid.
static func _sites(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, radius: int,
	avoid: Dictionary
) -> Array[Array]:
	var seen: Dictionary = view.explored.get(player_id, {})
	var cities: Array[City] = view.cities()
	var result: Array[Array] = []
	for hex: Vector2i in view.map.hexes_in_range(unit.position, radius):
		var tile: Tile = view.map.get_tile(hex)
		if tile == null or not seen.has(hex) or avoid.has(hex) or rules.terrain.is_water(tile) \
				or not rules.terrain.is_passable(tile) \
				or view.owner_of(hex) not in [0, player_id]:
			continue
		if cities.any(func(city: City) -> bool:
			return view.map.distance(city.position, hex) < rules.city.min_distance
		):
			continue
		var value: int = _site_value(view, rules, player_id, hex) \
				- rules.ai.site_distance_penalty * view.map.distance(unit.position, hex)
		result.append([value, hex])
	result.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1] < b[1]
	)
	return result


## What a city on this hex would have to work with.
static func _site_value(view: GameState, rules: Ruleset, player_id: int, site: Vector2i) -> int:
	var seen: Dictionary = view.explored.get(player_id, {})
	var tiles: Array[int] = []
	var coastal: bool = false
	for hex: Vector2i in view.map.hexes_in_range(site, SITE_RADIUS):
		var tile: Tile = view.map.get_tile(hex)
		if hex == site or tile == null:
			continue
		if not seen.has(hex):
			tiles.append(rules.ai.site_unseen_value)
			continue
		if rules.terrain.is_water(tile) and view.map.distance(site, hex) == 1:
			coastal = true
		if view.owner_of(hex) not in [0, player_id]:
			continue
		tiles.append(_tile_value(rules, tile))
	tiles.sort()
	tiles.reverse()
	var total: int = rules.ai.site_coast_bonus if coastal else 0
	# A new city holds only the tiles next to it, so those count twice.
	for hex: Vector2i in view.map.neighbors(site):
		if view.map.get_tile(hex) != null and seen.has(hex) and view.owner_of(hex) in [0, player_id]:
			total += _tile_value(rules, view.map.get_tile(hex))
	for value: int in tiles.slice(0, SITE_TILES):
		total += value
	return total


static func _tile_value(rules: Ruleset, tile: Tile) -> int:
	var yields: Yields = rules.terrain.yields(tile)
	return rules.ai.site_food_weight * yields.food \
			+ rules.ai.site_production_weight * yields.production \
			+ rules.ai.site_gold_weight * yields.gold


## A move as far as this turn allows along the shortest way to a hex that is a
## goal, not stopping on a hex to avoid. Empty if there is no way, or no step can
## be taken.
static func go(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, is_goal: Callable,
	avoid: Dictionary = {}
) -> Array[Command]:
	var way: Array[Vector2i] = path(view, rules, player_id, unit, is_goal)
	var result: Array[Command] = []
	if way.is_empty():
		return result
	var seen: Dictionary = view.explored.get(player_id, {})
	var reachable: Array[Vector2i] = Movement.search(view, rules, unit).destinations
	for i: int in range(way.size() - 1, -1, -1):
		# Not onto unseen ground, where water would stop the unit short for nothing.
		if seen.has(way[i]) and reachable.has(way[i]) and not avoid.has(way[i]):
			result.append(MoveUnitCommand.create(player_id, unit.id, way[i]))
			break
	return result


## The hexes from the unit to the closest goal, as far as the AI knows the ground.
## Unseen hexes count as open, and so does the land of `open_to`.
static func path(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, is_goal: Callable,
	open_to: int = 0
) -> Array[Vector2i]:
	var seen: Dictionary = view.explored.get(player_id, {})
	var type: UnitType = rules.units[unit.type_id]
	var previous: Dictionary[Vector2i, Vector2i] = {unit.position: unit.position}
	var frontier: Array[Vector2i] = [unit.position]
	var next_index: int = 0
	while next_index < frontier.size():
		var from: Vector2i = frontier[next_index]
		next_index += 1
		for hex: Vector2i in view.map.neighbors(from):
			var tile: Tile = view.map.get_tile(hex)
			if tile == null or previous.has(hex):
				continue
			if seen.has(hex) and (
				not Movement.can_enter(view, rules, type, player_id, hex, tile)
				or (view.owner_of(hex) != open_to
						and Borders.is_closed(view, player_id, view.owner_of(hex)))
			):
				continue
			previous[hex] = from
			if is_goal.call(hex):
				var result: Array[Vector2i] = []
				while hex != unit.position:
					result.append(hex)
					hex = previous[hex]
				result.reverse()
				return result
			frontier.append(hex)
	return []
