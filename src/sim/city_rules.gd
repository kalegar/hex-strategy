class_name CityRules
## How cities claim land, work it and grow.



## How much food, production and gold count for when citizens are placed. Food
## matters most, so that automatic assignment does not starve a city.
const WORK_WEIGHTS: Vector3i = Vector3i(3, 2, 1)


## Stored food needed to add a citizen.
static func growth_cost(rules: Ruleset, population: int) -> int:
	return rules.city.growth_cost_base + rules.city.growth_cost_per_citizen * (population - 1)


## Turns a city of this size resists whoever has just taken it.
static func resistance_turns(rules: Ruleset, population: int) -> int:
	@warning_ignore("integer_division")
	var by_size: int = population / rules.city.resistance_citizens_per_turn
	return rules.city.resistance_base_turns + by_size


## Food the city needs to grow, given how happy its owner is.
static func growth_needed(state: GameState, rules: Ruleset, city: City) -> int:
	@warning_ignore("integer_division")
	return growth_cost(rules, city.population) \
			* Happiness.growth_percent(rules, Happiness.of(state, rules, city.owner_id)) / 100


## Border progress, in Culture, needed to claim the next tile. Rises with the city's holdings.
static func border_cost(state: GameState, rules: Ruleset, city: City) -> int:
	var extra: int = maxi(0, state.tiles_of_city(city.id).size() - rules.city.border_free_tiles)
	return rules.city.border_cost_base + rules.city.border_cost_per_tile * extra


## The Culture a city makes each turn of itself, before its owner's Happiness.
static func culture(rules: Ruleset, city: City) -> int:
	var total: int = rules.city.culture_base + rules.city.culture_per_citizen * city.population
	for id: String in city.buildings:
		total += rules.buildings[id].culture
	return total


## The Culture the city makes, with what a very happy owner adds.
static func culture_made(state: GameState, rules: Ruleset, city: City) -> int:
	return culture(rules, city) \
			+ Happiness.culture_bonus(rules, Happiness.of(state, rules, city.owner_id))


## The Culture all the player's cities make each turn.
static func culture_income(state: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	for city: City in state.cities():
		if city.owner_id == player_id:
			total += culture_made(state, rules, city)
	return total


## The Faith a city makes each turn, all of it from its buildings.
static func faith(rules: Ruleset, city: City) -> int:
	var total: int = 0
	for id: String in city.buildings:
		total += rules.buildings[id].faith
	return total


## The Faith all the player's cities make each turn.
static func faith_income(state: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	for city: City in state.cities():
		if city.owner_id == player_id:
			total += faith(rules, city)
	return total


## What the city gets each turn from its center, worked tiles and buildings. An
## array of `tiles` asks what it would get working those instead.
static func yields(
	state: GameState, rules: Ruleset, city: City, tiles: Variant = null,
	with_deliveries: bool = true
) -> Yields:
	var worked: Array[Vector2i] = city.worked if tiles == null else tiles
	var center: Yields = _tile_yields(state, rules, city.position, city.owner_id)
	var total: Yields = Yields.new(
		maxi(center.food, rules.city.center_food), maxi(center.production, rules.city.center_production),
		maxi(center.gold, rules.city.center_gold)
	)
	for hex: Vector2i in worked:
		var tile: Yields = _tile_yields(state, rules, hex, city.owner_id)
		total.food += tile.food
		total.production += tile.production
		total.gold += tile.gold
	for id: String in city.buildings:
		var building: BuildingType = rules.buildings[id]
		total.food += building.food
		total.production += building.production
		total.gold += building.gold
	var lost: int = Economy.production_penalty(state, rules, city.owner_id)
	if lost > 0 and total.production > 0:
		total.production = maxi(1, roundi(total.production * (100 - lost) / 100.0))
	var unrest: int = Happiness.production_penalty(state, rules, city.owner_id)
	if unrest > 0 and total.production > 0:
		total.production = maxi(1, roundi(total.production * (100 - unrest) / 100.0))
	# Added last, so that they arrive in full.
	if with_deliveries:
		var delivered: Yields = TradeRoutes.delivered(state, city)
		total.food += delivered.food
		total.production += delivered.production
	total.gold += _project_share(rules, city, total.production, "gold_percent")
	return total


## What the city's project alone gives it this turn, or would if it worked `tiles`.
static func project_yields(
	state: GameState, rules: Ruleset, city: City, tiles: Variant = null
) -> Yields:
	var result: Yields = Yields.new(0, 0, 0)
	if not is_on_project(rules, city):
		return result
	var production: int = yields(state, rules, city, tiles).production
	result.gold = _project_share(rules, city, production, "gold_percent")
	result.science = _project_share(rules, city, production, "science_percent")
	return result


## Whether what the city works on now is something never finished.
static func is_on_project(rules: Ruleset, city: City) -> bool:
	return not city.queue.is_empty() and rules.projects.has(city.queue[0])


## A share of the production, rounded down, but never nothing for a city making
## any.
static func _project_share(
	rules: Ruleset, city: City, production: int, field: String
) -> int:
	if not is_on_project(rules, city) or city.resistance > 0 or production <= 0:
		return 0
	var percent: int = rules.projects[city.queue[0]].get(field)
	@warning_ignore("integer_division")
	var share: int = production * percent / 100
	return 0 if percent <= 0 else maxi(1, share)


static func food_surplus(state: GameState, rules: Ruleset, city: City) -> int:
	return yields(state, rules, city).food - rules.city.food_per_citizen * city.population


## Creates a city and claims its center and the unowned tiles around it.
static func found(state: GameState, rules: Ruleset, owner: int, hex: Vector2i) -> City:
	var city: City = City.new()
	city.owner_id = owner
	city.founder = owner
	city.position = hex
	city.health = rules.combat.city_health
	city.name = _new_name(state, rules, owner)
	# Cities are never destroyed, so an existing capital means this is not the first.
	if not state.cities().any(func(c: City) -> bool: return c.capital_of == owner):
		city.capital_of = owner
	state.add_entity(city)
	# A city's tile holds no improvement, but always a road.
	var ground: Tile = state.map.get_tile(hex)
	ground.improvement_id = ""
	ground.work.clear()
	ground.road_id = rules.city.road
	ground.road_builder = owner
	state.claim(hex, owner, city.id)
	Capitals.settle(state, rules, owner)
	for next: Vector2i in state.map.neighbors(hex):
		if state.map.get_tile(next) != null and state.owner_of(next) == 0:
			state.claim(next, owner, city.id)
	assign_workers(state, rules, city)
	return city


## The player's first numbered name that no city has. Cities are never
## destroyed, so every name used is still on one of them.
static func _new_name(state: GameState, rules: Ruleset, owner: int) -> String:
	var used: Array = state.cities().map(func(c: City) -> String: return c.name)
	var civilization: CivilizationType = rules.civilizations.get(state.players[owner].civilization)
	if civilization != null:
		for name: String in civilization.city_names:
			if not used.has(name):
				return name
	var number: int = 1
	while used.has("%s city %d" % [state.players[owner].called(), number]):
		number += 1
	return "%s city %d" % [state.players[owner].called(), number]


## Whether a citizen of this city may work the tile.
static func can_work(state: GameState, rules: Ruleset, city: City, hex: Vector2i) -> bool:
	if hex == city.position or state.city_of(hex) != city.id:
		return false
	if state.map.distance(city.position, hex) > rules.city.max_radius:
		return false
	var tile: Yields = _tile_yields(state, rules, hex, city.owner_id)
	return tile.food + tile.production + tile.gold > 0


## Puts citizens on the locked tiles, then the rest on the best tiles left.
static func assign_workers(state: GameState, rules: Ruleset, city: City) -> void:
	var usable: Callable = func(hex: Vector2i) -> bool:
		return can_work(state, rules, city, hex)
	city.locked.assign(city.locked.filter(usable))
	while city.locked.size() > city.population:
		city.locked.pop_front()
	city.worked.assign(best_tiles(state, rules, city, WORK_WEIGHTS, city.locked))


## The tiles the city would work: those `kept`, then the best by these weights of
## the rest, one for each citizen.
static func best_tiles(
	state: GameState, rules: Ruleset, city: City, weights: Vector3i, kept: Array[Vector2i] = []
) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	candidates.assign(state.tiles_of_city(city.id).filter(
		func(hex: Vector2i) -> bool:
			return can_work(state, rules, city, hex) and not kept.has(hex)
	))
	# Worked out once each, as a sort asks many times over.
	var scores: Dictionary[Vector2i, int] = {}
	for hex: Vector2i in candidates:
		scores[hex] = _work_score(state, rules, hex, city.owner_id, weights)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return scores[a] > scores[b] if scores[a] != scores[b] else a < b
	)
	return kept + candidates.slice(0, city.population - kept.size())


## Runs one turn of income, production, growth and border expansion.
## `mood` is its owner's Happiness as the turn began, if the caller has it.
static func process_turn(
	state: GameState, rules: Ruleset, city: City, mood: Variant = null
) -> Array[GameEvent]:
	var happiness: int = Happiness.of(state, rules, city.owner_id) if mood == null else mood
	var income: Yields = yields(state, rules, city)
	state.players[city.owner_id].gold += income.gold
	var events: Array[GameEvent] = []
	# A city in resistance builds nothing, and what it would have made is lost.
	if city.resistance > 0:
		city.resistance -= 1
	else:
		events = _produce(state, rules, city, income.production)
	var surplus: int = income.food - rules.city.food_per_citizen * city.population
	@warning_ignore("integer_division")
	var needed: int = growth_cost(rules, city.population) \
			* Happiness.growth_percent(rules, happiness) / 100
	var growing: bool = happiness > rules.city.very_unhappy
	if growing or surplus < 0:
		city.food_stored += surplus
	if growing and city.food_stored >= needed:
		city.food_stored -= needed
		city.population += 1
	elif city.food_stored < 0:
		# Starving.
		city.food_stored = 0
		if city.population > 1:
			city.population -= 1
			events.append(GameEvent.new(
				"city_starved", {"city_id": city.id, "city": city.name}, city.owner_id
			))
	var made: int = culture(rules, city) + Happiness.culture_bonus(rules, happiness)
	state.players[city.owner_id].culture += made
	state.players[city.owner_id].faith += faith(rules, city)
	city.border_progress += made
	var cost: int = border_cost(state, rules, city)
	if city.border_progress >= cost:
		var next: Variant = next_claim(state, rules, city)
		if next != null:
			var hex: Vector2i = next
			state.claim(hex, city.owner_id, city.id)
			city.border_progress -= cost
	assign_workers(state, rules, city)
	return events


## Saves production toward the first item in the queue and finishes it once there
## is enough; the excess carries over to the next. Nothing is saved while the queue
## is empty. A unit with no room waits, paid for, until a tile is free, and an item
## without its resources gains nothing.
static func _produce(
	state: GameState, rules: Ruleset, city: City, production: int
) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	_age_production(rules, city)
	# A project takes nothing toward itself. What was left over waits.
	if city.queue.is_empty() or is_on_project(rules, city):
		return events
	Resources.claim(state, rules, city)
	if not Resources.waiting_for(state, rules, city).is_empty():
		events.append(_resource_missing(state, rules, city))
		return events
	var item: String = city.queue[0]
	var cost: int = rules.item_cost(item)
	var percent: int = production_percent(rules, city, item)
	var hundredths: int = production * percent + city.production_fraction
	@warning_ignore("integer_division")
	var made: int = hundredths / 100
	city.production_fraction = hundredths % 100
	city.production_stored += made + city.overflow
	city.overflow = 0
	if city.production_stored < cost:
		return events
	if rules.units.has(item):
		var unit_type: UnitType = rules.units[item]
		var hex: Variant = Placement.free_hex(
			state, rules, unit_type, city.owner_id, city.position
		)
		if hex == null:
			city.production_stored = cost
			return events
		var coordinates: Vector2i = hex
		state.add_entity(Unit.create(unit_type, city.owner_id, coordinates))
	else:
		city.buildings.append(item)
	var excess: int = city.production_stored - cost
	city.forget_production(item)
	city.queue.pop_front()
	city.holding = ""
	# Only once it is off the queue, as moving a capital clears queued Palaces.
	if rules.buildings.has(item) and rules.buildings[item].moves_capital:
		Capitals.move_to(state, rules, city)
	Resources.claim(state, rules, city)
	var waits: bool = not Resources.waiting_for(state, rules, city).is_empty()
	if city.queue.is_empty() or waits or is_on_project(rules, city):
		city.overflow = excess
	else:
		city.production_stored += excess
	events.append(GameEvent.new(
		"production_finished", {"city_id": city.id, "item": item}, city.owner_id
	))
	if waits:
		events.append(_resource_missing(state, rules, city))
	return events


static func _resource_missing(state: GameState, rules: Ruleset, city: City) -> GameEvent:
	return GameEvent.new("resource_missing", {
		"city_id": city.id, "city": city.name, "item": rules.item_name(city.queue[0]),
		"resource": Resources.waiting_for(state, rules, city),
	}, city.owner_id)


## Items that are not first in the queue go stale, and in time lose what was
## saved toward them.
static func _age_production(rules: Ruleset, city: City) -> void:
	var first: String = "" if city.queue.is_empty() else city.queue[0]
	city.idle_turns.erase(first)
	for item: String in city.saved_production.keys():
		if item == first:
			continue
		var idle: int = city.idle_turns.get(item, 0) + 1
		city.idle_turns[item] = idle
		if idle <= rules.city.stale_after_turns:
			continue
		var left: int = city.saved_production[item] - rules.city.stale_loss
		if left > 0:
			city.saved_production[item] = left
		else:
			city.forget_production(item)


## Whether the item loses production as the next turn is processed, if it is not
## first in the queue then.
static func is_stale(rules: Ruleset, city: City, item: String) -> bool:
	return rules.city.stale_loss > 0 and city.saved_production.has(item) \
			and city.idle_turns.get(item, 0) >= rules.city.stale_after_turns \
			and (city.queue.is_empty() or city.queue[0] != item)


## The unowned tile the city would claim next: the nearest, then the richest.
## Null if there is none left.
static func next_claim(state: GameState, rules: Ruleset, city: City) -> Variant:
	var best: Variant = null
	var best_score: int = 0
	for hex: Vector2i in state.map.hexes_in_range(city.position, rules.city.max_radius):
		if state.map.get_tile(hex) == null or state.owner_of(hex) != 0:
			continue
		var touches: bool = state.map.neighbors(hex).any(
			func(next: Vector2i) -> bool: return state.city_of(next) == city.id
		)
		if not touches:
			continue
		var score: int = _work_score(state, rules, hex, city.owner_id) - 100 * state.map.distance(city.position, hex)
		if best == null or score > best_score:
			best = hex
			best_score = score
	return best


## What a tile yields to this player, who gets nothing from what they cannot see.
static func _tile_yields(state: GameState, rules: Ruleset, hex: Vector2i, player: int) -> Yields:
	return rules.terrain.yields(
		Resources.known_tile(state, rules, state.map.get_tile(hex), player)
	)


static func _work_score(
	state: GameState, rules: Ruleset, hex: Vector2i, player: int,
	weights: Vector3i = WORK_WEIGHTS
) -> int:
	var tile: Yields = _tile_yields(state, rules, hex, player)
	return weights.x * tile.food + weights.y * tile.production + weights.z * tile.gold


## Percent of the city's production that goes into this item: 100, and more for a
## land military unit where buildings speed them.
static func production_percent(rules: Ruleset, city: City, item: String) -> int:
	var total: int = 100
	if rules.units.has(item) and not rules.units[item].naval \
			and rules.units[item].unit_class == UnitType.UnitClass.MILITARY:
		for id: String in city.buildings:
			total += rules.buildings[id].military_production_percent
	return total


## Turns the city takes to put `needed` production into the item, making
## `production` a turn. At least 1.
static func turns_for(
	rules: Ruleset, city: City, item: String, needed: int, production: int
) -> int:
	var percent: int = production_percent(rules, city, item)
	var owed: int = needed * 100 - (city.production_fraction if percent > 100 else 0)
	return maxi(1, ceili(float(owed) / (maxi(1, production) * percent)))


## Turns until the first queued item is done, counting what is saved. At least 1
## while something is queued, and 0 for an empty queue.
static func turns_to_finish(state: GameState, rules: Ruleset, city: City) -> int:
	if city.queue.is_empty() or is_on_project(rules, city):
		return 0
	var needed: int = rules.item_cost(city.queue[0]) - city.production_stored - city.overflow
	var per_turn: int = maxi(1, yields(state, rules, city).production)
	return city.resistance + turns_for(rules, city, city.queue[0], needed, per_turn)


## Whether the first queued item is a unit that is paid for but has no free tile.
static func is_waiting_for_room(state: GameState, rules: Ruleset, city: City) -> bool:
	if city.queue.is_empty() or not rules.units.has(city.queue[0]):
		return false
	if city.production_stored < rules.item_cost(city.queue[0]):
		return false
	var unit_type: UnitType = rules.units[city.queue[0]]
	return Placement.free_hex(state, rules, unit_type, city.owner_id, city.position) == null


## Why the city cannot build or buy this item yet, or an empty string. A building
## needs the one it requires to be finished, not just queued.
static func requirement_problem(rules: Ruleset, city: City, item: String) -> String:
	if not rules.buildings.has(item):
		return ""
	if rules.buildings[item].moves_capital and city.capital:
		return "%s is the capital already" % city.name
	if rules.buildings[item].only_captured and not city.occupied:
		return "%s was not captured" % city.name
	var needed: String = rules.buildings[item].requires
	if needed.is_empty() or city.buildings.has(needed):
		return ""
	return "%s needs %s first" % [rules.item_name(item), rules.item_name(needed)]


## Whether a water tile is next to this one.
static func is_coastal(state: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	return state.map.neighbors(hex).any(func(next: Vector2i) -> bool:
		var tile: Tile = state.map.get_tile(next)
		return tile != null and rules.terrain.is_water(tile)
	)


## Why the city cannot build this item where it is, or an empty string.
static func coast_problem(state: GameState, rules: Ruleset, city: City, item: String) -> String:
	var wet: bool = (rules.units.has(item) and rules.units[item].naval) \
			or (rules.buildings.has(item) and rules.buildings[item].sea_link)
	if not wet or is_coastal(state, rules, city.position):
		return ""
	return "%s needs a city on the coast" % rules.item_name(item)
