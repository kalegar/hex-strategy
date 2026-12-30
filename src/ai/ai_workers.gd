class_name AiWorkers
## What an AI does with the units that build improvements. Judged from the AI's
## own view.
##
## Each takes the job worth most for the steps it takes to get there: connecting
## a resource, improving a tile of a city, laying road between its cities, or
## building a Fort by a city near another player's. While losing gold, also
## removing a road that joins nothing.
## They fall back to a city from an enemy, and leave alone work near one. A
## worker with nothing to do is left awake.
##
## Nothing is remembered between calls. The workers choose in the same order each
## time, so each finds the same job as before, or a better one.


## The job of removing a road, in place of an improvement to build.
const REMOVE_ROAD: String = "remove_road"


## Something a worker could do.
class Job:
	var hex: Vector2i
	var improvement: String
	var value: int

	func _init(at: Vector2i, built: String, worth: int) -> void:
		hex = at
		improvement = built
		value = worth


## What to tell the first builder that has something to do. Empty if none has.
static func commands(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var builders: Array[Unit] = units(view, rules, player_id)
	var result: Array[Command] = []
	if builders.is_empty():
		return result
	var danger: Dictionary[Vector2i, bool] = _danger(view, rules, player_id)
	# Those at work keep their tiles.
	var taken: Dictionary[Vector2i, bool] = {}
	for unit: Unit in builders:
		if unit.order in [Unit.Order.BUILD, Unit.Order.REMOVE_ROAD] \
				and not danger.has(unit.position):
			taken[unit.position] = true
	var open: Array[Job] = []
	var looked: bool = false
	for unit: Unit in builders:
		if unit.moves_left <= 0:
			continue
		if danger.has(unit.position):
			result = _retreat(view, rules, player_id, unit, danger)
		elif unit.order not in [Unit.Order.BUILD, Unit.Order.REMOVE_ROAD, Unit.Order.SKIP]:
			# Looking for work is dear, so only once somebody is free for it.
			if not looked:
				open = jobs(view, rules, player_id)
				looked = true
			result = _work(view, rules, player_id, unit, open, taken, danger)
		if not result.is_empty():
			return result
	return result


## A civilian that builds improvements. A unit that also fights or founds cities
## is used for that instead.
static func is_worker(type: UnitType) -> bool:
	return type.builds_improvements and not type.founds_cities and not AiCities.is_soldier(type)


## The player's workers.
static func units(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id and is_worker(rules.units[unit.type_id]):
			result.append(unit)
	return result


## Every job there is, at most one a tile, the most valuable first.
static func jobs(view: GameState, rules: Ruleset, player_id: int) -> Array[Job]:
	var best: Dictionary[Vector2i, Job] = {}
	for city: City in view.cities():
		if city.owner_id != player_id:
			continue
		var hungry: bool = CityRules.food_surplus(view, rules, city) < rules.ai.worker_food_surplus
		for hex: Vector2i in view.tiles_of_city(city.id):
			for id: String in rules.terrain.improvements:
				if rules.terrain.improvements[id].road:
					continue
				var value: int = _value(view, rules, player_id, city, hex, id, hungry)
				if value > 0 and (not best.has(hex) or value > best[hex].value):
					best[hex] = Job.new(hex, id, value)
	var others: Array[Job] = _roads(view, rules, player_id)
	others.append_array(_forts(view, rules, player_id))
	others.append_array(_unused_roads(view, rules, player_id))
	for job: Job in others:
		if not best.has(job.hex) or job.value > best[job.hex].value:
			best[job.hex] = job
	var result: Array[Job] = []
	result.assign(best.values())
	result.sort_custom(func(a: Job, b: Job) -> bool:
		return a.value > b.value if a.value != b.value else a.hex < b.hex
	)
	return result


## What building this on a tile of the city is worth. 0 if it cannot be done, or
## would gain nothing.
static func _value(
	view: GameState, rules: Ruleset, player_id: int, city: City, hex: Vector2i, id: String,
	hungry: bool
) -> int:
	if not BuildCommand.site_problem(view, rules, player_id, hex, id).is_empty():
		return 0
	var tile: Tile = Resources.known_tile(view, rules, view.map.get_tile(hex), player_id)
	var resource: ResourceType = rules.terrain.resources.get(tile.resource_id)
	if resource != null:
		# One already connected keeps what connects it.
		if tile.improvement_id == resource.improvement:
			return 0
		if resource.improvement == id and Resources.is_usable(view, rules, player_id, resource.id):
			return rules.ai.worker_strategic_value if resource.kind == ResourceType.Kind.STRATEGIC \
					else rules.ai.worker_luxury_value
	# What is built is not replaced otherwise, or a city's changing needs would have
	# its workers building over their own work.
	if not tile.improvement_id.is_empty():
		return 0
	var after: Tile = tile.copy()
	after.improvement_id = id
	var old: Yields = rules.terrain.yields(tile)
	var new: Yields = rules.terrain.yields(after)
	var gain: int = rules.ai.site_food_weight * (2 if hungry else 1) * (new.food - old.food) \
			+ rules.ai.site_production_weight * (1 if hungry else 2) \
					* (new.production - old.production) \
			+ rules.ai.site_gold_weight * (new.gold - old.gold)
	if gain <= 0:
		return 0
	return rules.ai.worker_yield_value * gain \
			+ (rules.ai.worker_worked_bonus if city.worked.has(hex) else 0)


## A Fort for each city near another player's that is short of them, on the side
## facing theirs: on a tile nobody works, with no resource and nothing built.
static func _forts(view: GameState, rules: Ruleset, player_id: int) -> Array[Job]:
	var result: Array[Job] = []
	var forts: Array = rules.terrain.improvements.keys().filter(
		func(id: String) -> bool:
			var type: ImprovementType = rules.terrain.improvements[id]
			return not type.road and type.defence > 0
	)
	if forts.is_empty():
		return result
	var fort: String = forts[0]
	for city: City in view.cities():
		if city.owner_id != player_id:
			continue
		var other: City = null
		for theirs: City in view.cities():
			if theirs.owner_id != player_id and (other == null \
					or view.map.distance(city.position, theirs.position) \
							< view.map.distance(city.position, other.position)):
				other = theirs
		if other == null \
				or view.map.distance(city.position, other.position) > rules.ai.fort_enemy_range:
			continue
		var built: Array = view.tiles_of_city(city.id).filter(
			func(hex: Vector2i) -> bool: return rules.terrain.improvement_defence(view.map.get_tile(hex)) > 0
		)
		if built.size() >= rules.ai.forts_per_city:
			continue
		var sites: Array[Array] = []
		for hex: Vector2i in view.tiles_of_city(city.id):
			var tile: Tile = view.map.get_tile(hex)
			var begun: bool = tile.work.has(fort)
			if view.map.distance(hex, city.position) > 2 or not tile.improvement_id.is_empty() \
					or not tile.resource_id.is_empty() or (city.worked.has(hex) and not begun) \
					or view.map.distance(hex, other.position) \
							>= view.map.distance(city.position, other.position) \
					or not BuildCommand.site_problem(view, rules, player_id, hex, fort).is_empty():
				continue
			sites.append([0 if begun else 1, -rules.terrain.defence(tile), hex])
		if not sites.is_empty():
			sites.sort()
			result.append(Job.new(sites[0][2], fort, rules.ai.worker_fort_value))
	return result


## The road still missing between each city and the nearest of those before it,
## if it can be kept, or would pay for itself by connecting the city.
static func _roads(view: GameState, rules: Ruleset, player_id: int) -> Array[Job]:
	var seen: Dictionary = view.explored.get(player_id, {})
	var result: Array[Job] = []
	var roads: Array = rules.terrain.improvements.keys().filter(
		func(id: String) -> bool: return rules.terrain.improvements[id].road
	)
	if roads.is_empty():
		return result
	var road: String = roads[0]
	var affordable: bool = AiCities.can_keep_road(view, rules, player_id, road)
	var paying: Dictionary[Vector2i, bool] = _paying_ways(view, rules, player_id, road)
	var joined: Array[City] = []
	for city: City in view.cities():
		if city.owner_id != player_id:
			continue
		var nearest: City = null
		for other: City in joined:
			if nearest == null or view.map.distance(city.position, other.position) \
					< view.map.distance(city.position, nearest.position):
				nearest = other
		joined.append(city)
		if nearest == null:
			continue
		for hex: Vector2i in _way(view, rules, player_id, city.position, nearest.position):
			# A stretch not seen yet waits until it has been.
			if seen.has(hex) and (affordable or paying.has(hex)) \
					and BuildCommand.site_problem(view, rules, player_id, hex, road).is_empty():
				result.append(Job.new(hex, road, rules.ai.worker_road_value))
	return result


## The hexes of the ways to cities not yet connected, where the connection would
## pay for the road.
static func _paying_ways(
	view: GameState, rules: Ruleset, player_id: int, road: String
) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	var linked: Dictionary[int, bool] = Connections.connected(view, rules, player_id)
	var capital: City = null
	for city: City in view.cities():
		if city.owner_id == player_id and city.capital:
			capital = city
	if capital == null:
		return result
	var joined: Array[City] = [capital]
	for city: City in view.cities():
		if city.owner_id != player_id or city == capital:
			continue
		var nearest: City = null
		for other: City in joined:
			if nearest == null or view.map.distance(city.position, other.position) \
					< view.map.distance(city.position, nearest.position):
				nearest = other
		joined.append(city)
		if linked.has(city.id):
			continue
		var way: Array[Vector2i] = _way(view, rules, player_id, city.position, nearest.position)
		var missing: int = way.filter(
			func(hex: Vector2i) -> bool: return view.map.get_tile(hex).road_id.is_empty()
		).size()
		if way.is_empty() or not AiCities.is_worth_connecting(
			view, rules, player_id, city, capital,
			missing * rules.terrain.improvements[road].upkeep
		):
			continue
		for hex: Vector2i in way:
			result[hex] = true
	return result


## While losing gold, the roads the player pays for that are on no way by road
## between two of its cities.
static func _unused_roads(view: GameState, rules: Ruleset, player_id: int) -> Array[Job]:
	var result: Array[Job] = []
	if not AiCities.is_losing_gold(view, rules, player_id):
		return result
	var used: Dictionary[Vector2i, bool] = _used_roads(view, player_id)
	# One half built will be of use.
	if rules.terrain.improvements.has(rules.city.road):
		used.merge(_paying_ways(view, rules, player_id, rules.city.road))
	for hex: Vector2i in view.map.tiles:
		if Economy.road_payer(view, hex) == player_id and not used.has(hex) \
				and RemoveRoadCommand.site_problem(view, player_id, hex).is_empty():
			result.append(Job.new(hex, REMOVE_ROAD, rules.ai.worker_road_value))
	return result


## The road tiles on a shortest way by road between any two of the player's cities.
static func _used_roads(view: GameState, player_id: int) -> Dictionary[Vector2i, bool]:
	var cities: Array[City] = []
	for city: City in view.cities():
		if city.owner_id == player_id:
			cities.append(city)
	var used: Dictionary[Vector2i, bool] = {}
	for i: int in cities.size():
		var start: Vector2i = cities[i].position
		var previous: Dictionary[Vector2i, Vector2i] = {start: start}
		var frontier: Array[Vector2i] = [start]
		var next_index: int = 0
		while next_index < frontier.size():
			var at: Vector2i = frontier[next_index]
			next_index += 1
			for hex: Vector2i in view.map.neighbors(at):
				var tile: Tile = view.map.get_tile(hex)
				if tile != null and not tile.road_id.is_empty() and not previous.has(hex):
					previous[hex] = at
					frontier.append(hex)
		for j: int in range(i + 1, cities.size()):
			var hex: Vector2i = cities[j].position
			while previous.has(hex) and hex != start:
				used[hex] = true
				hex = previous[hex]
	return used


## The shortest way for a road, over land that is nobody else's. Unseen hexes
## count as open, as in AiUnits.path.
static func _way(
	view: GameState, rules: Ruleset, player_id: int, from: Vector2i, to: Vector2i
) -> Array[Vector2i]:
	var seen: Dictionary = view.explored.get(player_id, {})
	var previous: Dictionary[Vector2i, Vector2i] = {from: from}
	var frontier: Array[Vector2i] = [from]
	var next_index: int = 0
	while next_index < frontier.size():
		var at: Vector2i = frontier[next_index]
		next_index += 1
		for hex: Vector2i in view.map.neighbors(at):
			var tile: Tile = view.map.get_tile(hex)
			if tile == null or previous.has(hex) \
					or (seen.has(hex) and (rules.terrain.is_water(tile) \
							or not rules.terrain.is_passable(tile)
							or view.owner_of(hex) not in [0, player_id])):
				continue
			previous[hex] = at
			if hex == to:
				var result: Array[Vector2i] = []
				while hex != from:
					result.append(hex)
					hex = previous[hex]
				return result
			frontier.append(hex)
	return []


## The hexes too close to an enemy: one in sight, or one seen lately, or a worker
## would walk back as soon as it had fled out of sight of it.
static func _danger(
	view: GameState, rules: Ruleset, player_id: int
) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = AiWar.danger(view, rules, player_id)
	for seen: Sighting in view.sightings_of(player_id).values():
		if view.turn - seen.turn > rules.ai.worker_caution_turns \
				or not view.diplomacy.at_war(player_id, seen.owner_id):
			continue
		for hex: Vector2i in view.map.hexes_in_range(seen.position, rules.ai.settler_danger):
			result[hex] = true
	return result


## Toward the job worth most to this unit that no other has taken, or starting on
## it. The job is added to the taken ones.
static func _work(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, open: Array[Job],
	taken: Dictionary[Vector2i, bool], danger: Dictionary[Vector2i, bool]
) -> Array[Command]:
	var choices: Array[Array] = []
	for job: Job in open:
		if taken.has(job.hex) or danger.has(job.hex):
			continue
		var score: int = job.value \
				- rules.ai.worker_distance_penalty * view.map.distance(unit.position, job.hex)
		choices.append([score, choices.size(), job])
	choices.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1] < b[1]
	)
	for choice: Array in choices:
		var job: Job = choice[2]
		if job.hex == unit.position:
			taken[job.hex] = true
			if job.improvement == REMOVE_ROAD:
				return [RemoveRoadCommand.create(player_id, unit.id)]
			return [BuildCommand.create(player_id, unit.id, job.improvement)]
		var way: Array[Vector2i] = AiUnits.path(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool: return hex == job.hex
		)
		if way.is_empty():
			continue
		taken[job.hex] = true
		# It may be on its way, with no step to take until next turn.
		return AiUnits.go(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool: return hex == job.hex, danger
		)
	return []


## To a city, or failing that anywhere out of the enemy's reach. A unit already in
## a city stays.
static func _retreat(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit,
	danger: Dictionary[Vector2i, bool]
) -> Array[Command]:
	var is_home: Callable = func(hex: Vector2i) -> bool:
		var city: City = view.city_at(hex)
		return city != null and city.owner_id == player_id
	if is_home.call(unit.position):
		return []
	var way: Array[Command] = AiUnits.go(view, rules, player_id, unit, is_home)
	if way.is_empty():
		way = AiUnits.go(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool: return not danger.has(hex), danger
		)
	return way
