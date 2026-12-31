class_name AiUnits
## What an AI does with a unit that is waiting for orders. Judged from the AI's
## own view.
##
## Settlers go to the best site for a city, keeping away from enemies. Some
## military units explore, one guards each city, and any others explore too,
## unless a city is under threat or one is to be taken. A soldier waiting then, or
## resting from its wounds, goes on alert, so that it digs in. A unit with nothing
## left to do is put to rest, so that it is not asked about again.

## How far around a site its land is counted, and how many of the best tiles.
const SITE_RADIUS: int = 2
const SITE_TILES: int = 6
## How many of the best sites a settler tries to set out for.
const SITE_TRIES: int = 3

## How often a way has been searched for, so that tests can tell.
static var paths_searched: int = 0


## What to tell the unit, best first. Resting and then skipping it are the last
## resorts.
static func commands(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit
) -> Array[Command]:
	var type: UnitType = rules.units[unit.type_id]
	var result: Array[Command] = []
	# A soldier with no city to guard, while there is a war for it to wait on.
	var waiting: bool = false
	if type.founds_cities:
		result = _settle(view, rules, player_id, unit)
	elif AiCities.is_soldier(type):
		var guarded: City = post(view, rules, player_id, unit)
		if guarded == null:
			# AiWar moves it, and it waits.
			waiting = _has_to_wait(view, rules, player_id, unit)
			if not waiting:
				result = explore(view, rules, player_id, unit)
		elif guarded.position == unit.position:
			result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.FORTIFY))
		else:
			result = go(view, rules, player_id, unit, func(hex: Vector2i) -> bool:
				return hex == guarded.position
			, {}, true)
	if result.is_empty():
		var rest: Unit.Order = Unit.Order.SLEEP
		if AiCities.is_soldier(type):
			rest = Unit.Order.FORTIFY
		# A settler stays awake, as a place for it may yet be found, and so does a
		# soldier waiting out a threat, to be asked again once it is over. So does a
		# worker, which AiWorkers moves once there is work.
		if not type.founds_cities and not waiting and not AiWorkers.is_worker(type):
			result.append(SetOrderCommand.create(player_id, unit.id, rest))
	if waiting and not Embarking.is_embarked(view, rules, unit):
		result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.ALERT))
	result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.SKIP))
	return result


## Wakes the soldiers on alert that have nothing left to wait for, or now have a
## city to guard.
static func wake(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit == null or unit.owner_id != player_id or unit.order != Unit.Order.ALERT \
				or not AiCities.is_soldier(rules.units[unit.type_id]):
			continue
		if post(view, rules, player_id, unit) != null \
				or not _has_to_wait(view, rules, player_id, unit):
			result.append(SetOrderCommand.create(player_id, unit.id, Unit.Order.NONE))
	return result


## Whether a soldier with no city to guard is to stay where AiWar puts it: a city
## is under threat or there is one to take, or it is resting from its wounds.
static func _has_to_wait(view: GameState, rules: Ruleset, player_id: int, unit: Unit) -> bool:
	return AiWar.is_at_war(view, player_id) and AiWar._needs_rest(view, rules, unit) \
			or not AiWar.threatened(view, rules, player_id).is_empty() \
			or AiWar.target_city(view, player_id) != null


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
## a better one. With no site known, looks around, and with nothing left to look
## at either, stays put until something changes.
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
	var reached: Array[Vector2i] = _reach(view, rules, player_id, unit)
	var sites: Array[Array] = _sites(view, rules, player_id, unit, reached, danger)
	# Those close by, and only with none of them one further off.
	var near: Array[Array] = sites.filter(func(site: Array) -> bool:
		return view.map.distance(unit.position, site[1]) <= radius
	)
	if not near.is_empty():
		sites = near
	if sites.is_empty():
		var seen: Dictionary = view.explored.get(player_id, {})
		if reached.all(func(hex: Vector2i) -> bool: return seen.has(hex)):
			return []
		return explore(view, rules, player_id, unit, danger)
	var found: FoundCityCommand = FoundCityCommand.create(player_id, unit.id)
	if not danger.has(unit.position) and found.validate(view, rules).is_empty() \
			and _affordable(view, rules, player_id).call(unit.position):
		var here: int = _site_value(view, rules, player_id, unit.position)
		if here * 100 >= sites[0][0] * rules.ai.site_good_enough_percent:
			return [found]
	# A site may have no step to take toward it this turn, but not many will.
	for site: Array in sites.slice(0, SITE_TRIES):
		var hex: Vector2i = site[1]
		if hex == unit.position:
			return [found]
		var way: Array[Command] = go(view, rules, player_id, unit, func(at: Vector2i) -> bool:
			return at == hex
		, danger)
		if not way.is_empty():
			return way
	return explore(view, rules, player_id, unit, danger)


## Whether a settler of this type from this city would have anywhere to go: a site
## to settle, or ground still to look at. With `payable`, only where the AI can
## pay for a city's distance from its capital.
static func has_room(
	view: GameState, rules: Ruleset, player_id: int, type_id: String, city: City,
	payable: bool = true
) -> bool:
	var seen: Dictionary = view.explored.get(player_id, {})
	var cities: Array[City] = view.cities()
	var affordable: Callable = _affordable(view, rules, player_id)
	var wanted: Callable = func(hex: Vector2i) -> bool:
		if payable and not affordable.call(hex):
			return false
		return not seen.has(hex) or _can_settle(view, rules, player_id, hex, cities)
	var settler: Unit = Unit.create(rules.units[type_id], player_id, city.position)
	return not path(view, rules, player_id, settler, wanted).is_empty()


## The unit's hex and every one it can get to, as far as the AI knows the ground.
static func _reach(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit
) -> Array[Vector2i]:
	var result: Array[Vector2i] = [unit.position]
	# A search with no goal goes everywhere there is to go.
	path(view, rules, player_id, unit, func(hex: Vector2i) -> bool:
		result.append(hex)
		return false
	)
	return result


## Whether a city could be founded on this hex, going by what has been seen.
static func _can_settle(
	view: GameState, rules: Ruleset, player_id: int, hex: Vector2i, cities: Array[City]
) -> bool:
	var tile: Tile = view.map.get_tile(hex)
	if tile == null or not view.explored.get(player_id, {}).has(hex) \
			or rules.terrain.is_water(tile) or not rules.terrain.is_passable(tile) \
			or view.owner_of(hex) not in [0, player_id]:
		return false
	return not cities.any(func(city: City) -> bool:
		return view.map.distance(city.position, hex) < rules.city.min_distance
	)


## Tells whether the AI can pay for a city on a hex, going by its distance from
## the capital. Anywhere will do for a first city.
static func _affordable(view: GameState, rules: Ruleset, player_id: int) -> Callable:
	var capital: City = Capitals.of(view, player_id)
	if capital == null:
		return func(_hex: Vector2i) -> bool: return true
	var reach: int = AiCities.settle_range(view, rules, player_id)
	return func(hex: Vector2i) -> bool: return view.map.distance(capital.position, hex) <= reach


## The places among these hexes where a city could be founded, as [value, hex],
## best first. None in a hex to avoid.
static func _sites(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, hexes: Array[Vector2i],
	avoid: Dictionary
) -> Array[Array]:
	var cities: Array[City] = view.cities()
	var affordable: Callable = _affordable(view, rules, player_id)
	var result: Array[Array] = []
	for hex: Vector2i in hexes:
		if avoid.has(hex) or not _can_settle(view, rules, player_id, hex, cities) \
				or not affordable.call(hex):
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
## goal, not stopping on a hex to avoid. If units in the way leave no step to take
## on it, it swaps places with a resting unit on the way, and failing that the
## shortest way round them is tried. Empty if there is no way, or no
## step can be taken. With `cover`, a move that ends near an enemy ends on the
## best defended ground that loses no time.
static func go(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, is_goal: Callable,
	avoid: Dictionary = {}, cover: bool = false
) -> Array[Command]:
	var way: Array[Vector2i] = path(view, rules, player_id, unit, is_goal)
	var result: Array[Command] = []
	if way.is_empty():
		return result
	var seen: Dictionary = view.explored.get(player_id, {})
	var reachable: Array[Vector2i] = Movement.search(view, rules, unit).destinations
	# Not onto unseen ground, where water would stop the unit short for nothing.
	var can_stop: Callable = func(hex: Vector2i) -> bool:
		return seen.has(hex) and reachable.has(hex) and not avoid.has(hex)
	var step: int = _last(way, can_stop)
	if step < 0:
		var swap: int = _last(way, _can_swap.bind(view, rules, unit, avoid))
		if swap >= 0:
			result.append(MoveUnitCommand.create(player_id, unit.id, way[swap]))
			return result
		way = path(view, rules, player_id, unit, is_goal, 0, true)
		step = _last(way, can_stop)
	if step >= 0:
		var stop: Vector2i = way[step]
		if cover:
			stop = _best_ground(view, rules, player_id, way, step, reachable.filter(can_stop), is_goal)
		result.append(MoveUnitCommand.create(player_id, unit.id, stop))
	return result


## Whether to change places with the unit on a hex ahead. Only one at rest, which
## is going nowhere and so is not set back, and which holds no city or Fort. The
## swap ends its rest, so the two do not change back.
static func _can_swap(
	hex: Vector2i, view: GameState, rules: Ruleset, unit: Unit, avoid: Dictionary
) -> bool:
	var other: Unit = Swap.partner_at(view, rules, unit, hex)
	return other != null and other.is_resting() and not avoid.has(hex) \
			and view.city_at(hex) == null \
			and rules.terrain.improvement_defence(view.map.get_tile(hex)) <= 0 \
			and not Swap.path(view, rules, unit, other).is_empty()


## The hex to stop on in place of way[step], if there is an enemy near it: the
## best defended of those that leave no further to go. That is, next to the hex
## after it on the way, or with no more way to go, any goal.
static func _best_ground(
	view: GameState, rules: Ruleset, player_id: int, way: Array[Vector2i], step: int,
	reachable: Array, is_goal: Callable
) -> Vector2i:
	var best: Vector2i = way[step]
	if not AiWar.enemies(view, rules, player_id).any(func(foe: Unit) -> bool:
		return view.map.distance(foe.position, way[step]) <= rules.ai.threat_radius
	):
		return best
	var afloat: bool = rules.terrain.is_water(view.map.get_tile(best))
	for hex: Vector2i in reachable:
		if rules.terrain.is_water(view.map.get_tile(hex)) != afloat:
			continue
		var as_near: bool = view.map.distance(hex, way[step + 1]) == 1 \
				if step + 1 < way.size() else is_goal.call(hex)
		if as_near and AiWar._cover(view, rules, hex) > AiWar._cover(view, rules, best):
			best = hex
	return best


## The index of the last hex that passes the test, or -1.
static func _last(hexes: Array[Vector2i], passes: Callable) -> int:
	for i: int in range(hexes.size() - 1, -1, -1):
		if passes.call(hexes[i]):
			return i
	return -1


static func _is_enemy_city(view: GameState, player_id: int, hex: Vector2i, open_to: int) -> bool:
	var city: City = view.city_at(hex)
	return city != null and city.owner_id != player_id \
			and (city.owner_id == open_to or view.diplomacy.at_war(player_id, city.owner_id))


## Whether a unit stands there that another may have to stop short of.
static func _is_occupied(view: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	return view.units_at(hex).any(
		func(unit: Unit) -> bool: return not TradeRoutes.is_trade(rules, unit)
	)


## The hexes from the unit to the closest goal, as far as the AI knows the ground.
## Unseen hexes count as open, and so does the land of `open_to`. No way leads
## through the city of an enemy, or of `open_to` as it will be one. With
## `round_units`, nor through any unit.
static func path(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, is_goal: Callable,
	open_to: int = 0, round_units: bool = false
) -> Array[Vector2i]:
	paths_searched += 1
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
			if tile == null or previous.has(hex) \
					or _is_enemy_city(view, player_id, hex, open_to) \
					or (round_units and _is_occupied(view, rules, hex)):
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
