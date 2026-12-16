class_name CityRules
## How cities claim land, work it and grow.

## The fewest steps between two cities.
const MIN_DISTANCE: int = 4
## How far from its center a city can claim and work tiles.
const MAX_RADIUS: int = 3
const FOOD_PER_CITIZEN: int = 2
## The center tile yields at least this much.
const CENTER_FOOD: int = 2
const CENTER_PRODUCTION: int = 1


## Stored food needed to add a citizen.
static func growth_cost(population: int) -> int:
	return 10 + 5 * (population - 1)


## Border progress needed to claim the next tile. Rises with the city's holdings.
static func border_cost(state: GameState, city: City) -> int:
	return 10 + 3 * maxi(0, state.tiles_of_city(city.id).size() - 7)


## Border progress a city makes each turn.
static func border_rate(city: City) -> int:
	return 1 + city.population


## What the city gets each turn from its center and worked tiles.
static func yields(state: GameState, rules: Ruleset, city: City) -> Yields:
	var center: Yields = rules.terrain.yields(state.map.get_tile(city.position))
	var total: Yields = Yields.new(
		maxi(center.food, CENTER_FOOD), maxi(center.production, CENTER_PRODUCTION), center.gold
	)
	for hex: Vector2i in city.worked:
		var tile: Yields = rules.terrain.yields(state.map.get_tile(hex))
		total.food += tile.food
		total.production += tile.production
		total.gold += tile.gold
	return total


static func food_surplus(state: GameState, rules: Ruleset, city: City) -> int:
	return yields(state, rules, city).food - FOOD_PER_CITIZEN * city.population


## Creates a city and claims its center and the unowned tiles around it.
static func found(state: GameState, rules: Ruleset, owner: int, hex: Vector2i) -> City:
	var city: City = City.new()
	city.owner_id = owner
	city.position = hex
	var count: int = state.cities().filter(func(c: City) -> bool: return c.owner_id == owner).size()
	city.name = "%s city %d" % [state.players[owner].name, count + 1]
	state.add_entity(city)
	state.claim(hex, owner, city.id)
	for next: Vector2i in Hex.neighbors(hex):
		if state.map.get_tile(next) != null and state.owner_of(next) == 0:
			state.claim(next, owner, city.id)
	assign_workers(state, rules, city)
	return city


## Whether a citizen of this city may work the tile.
static func can_work(state: GameState, rules: Ruleset, city: City, hex: Vector2i) -> bool:
	if hex == city.position or state.city_of(hex) != city.id:
		return false
	if Hex.distance(city.position, hex) > MAX_RADIUS:
		return false
	var tile: Yields = rules.terrain.yields(state.map.get_tile(hex))
	return tile.food + tile.production + tile.gold > 0


## Puts citizens on the locked tiles, then the rest on the best tiles left.
static func assign_workers(state: GameState, rules: Ruleset, city: City) -> void:
	var usable: Callable = func(hex: Vector2i) -> bool:
		return can_work(state, rules, city, hex)
	city.locked.assign(city.locked.filter(usable))
	while city.locked.size() > city.population:
		city.locked.pop_front()
	var candidates: Array[Vector2i] = []
	candidates.assign(state.tiles_of_city(city.id).filter(
		func(hex: Vector2i) -> bool: return usable.call(hex) and not city.locked.has(hex)
	))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var score_a: int = _work_score(state, rules, a)
		var score_b: int = _work_score(state, rules, b)
		return score_a > score_b if score_a != score_b else a < b
	)
	city.worked.assign(city.locked + candidates.slice(0, city.population - city.locked.size()))


## Runs one turn of growth and border expansion.
static func process_turn(state: GameState, rules: Ruleset, city: City) -> void:
	city.food_stored += food_surplus(state, rules, city)
	if city.food_stored >= growth_cost(city.population):
		city.food_stored -= growth_cost(city.population)
		city.population += 1
	elif city.food_stored < 0:
		# Starving.
		city.food_stored = 0
		city.population = maxi(1, city.population - 1)
	city.border_progress += border_rate(city)
	var cost: int = border_cost(state, city)
	if city.border_progress >= cost:
		var next: Variant = next_claim(state, rules, city)
		if next != null:
			var hex: Vector2i = next
			state.claim(hex, city.owner_id, city.id)
			city.border_progress -= cost
	assign_workers(state, rules, city)


## The unowned tile the city would claim next: the nearest, then the richest.
## Null if there is none left.
static func next_claim(state: GameState, rules: Ruleset, city: City) -> Variant:
	var best: Variant = null
	var best_score: int = 0
	for hex: Vector2i in Hex.hexes_in_range(city.position, MAX_RADIUS):
		if state.map.get_tile(hex) == null or state.owner_of(hex) != 0:
			continue
		var touches: bool = Hex.neighbors(hex).any(
			func(next: Vector2i) -> bool: return state.city_of(next) == city.id
		)
		if not touches:
			continue
		var score: int = _work_score(state, rules, hex) - 100 * Hex.distance(city.position, hex)
		if best == null or score > best_score:
			best = hex
			best_score = score
	return best


## Food matters most, so that automatic assignment does not starve a city.
static func _work_score(state: GameState, rules: Ruleset, hex: Vector2i) -> int:
	var tile: Yields = rules.terrain.yields(state.map.get_tile(hex))
	return 3 * tile.food + 2 * tile.production + tile.gold
