class_name AiCitizens
## Which tiles an AI's citizens work. Judged from the AI's own view.
##
## A city works for gold while the player is losing it, and for production while
## it builds a settler, or a soldier at war. Otherwise, and where that would
## leave it short of food, it takes the tiles the rules would give it, or those
## with the most food. The choice does not rest on what is being worked now, so
## it is the same when asked again.


## The next lock to release or put on in the first city that is not working what
## it should. Empty if every city is.
static func commands(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var losing: bool = AiCities.is_losing_gold(view, rules, player_id)
	var at_war: bool = AiWar.is_at_war(view, player_id)
	for city: City in view.cities():
		if city.owner_id != player_id:
			continue
		var wanted: Array[Vector2i] = _wanted(view, rules, city, losing, at_war)
		# The rules see to the usual tiles themselves, so those need no locks.
		var locks: Array[Vector2i] = wanted
		if _same(wanted, usual_tiles(view, rules, city)):
			locks = []
		for hex: Vector2i in city.locked:
			if not locks.has(hex):
				return [ToggleWorkedTileCommand.create(player_id, city.id, hex)]
		if _same(city.worked, wanted):
			continue
		for hex: Vector2i in locks:
			if not city.locked.has(hex):
				return [ToggleWorkedTileCommand.create(player_id, city.id, hex)]
	return []


## The tiles the rules would have the city work with none locked. A view asks for
## them several times over, and works them out once.
static func usual_tiles(view: GameState, rules: Ruleset, city: City) -> Array[Vector2i]:
	if view.kept_tiles.has(city.id):
		return view.kept_tiles[city.id]
	var result: Array[Vector2i] = CityRules.best_tiles(view, rules, city, CityRules.WORK_WEIGHTS)
	if view.keeps_sight:
		result.make_read_only()
		view.kept_tiles[city.id] = result
	return result


static func _wanted(
	view: GameState, rules: Ruleset, city: City, losing: bool, at_war: bool
) -> Array[Vector2i]:
	# By food, production and gold.
	var need: Vector3i = Vector3i(100, 100, 100)
	if losing:
		need.z = rules.ai.work_need_percent
	elif _wants_production(rules, city, at_war):
		need.y = rules.ai.work_need_percent
	var result: Array[Vector2i] = CityRules.best_tiles(
		view, rules, city, CityRules.WORK_WEIGHTS * need
	)
	var food: int = CityRules.yields(view, rules, city, result).food
	if food < rules.city.food_per_citizen * city.population:
		need = Vector3i(rules.ai.work_need_percent, 100, 100)
		result = CityRules.best_tiles(view, rules, city, CityRules.WORK_WEIGHTS * need)
	return result


static func _wants_production(rules: Ruleset, city: City, at_war: bool) -> bool:
	if city.queue.is_empty() or not rules.units.has(city.queue[0]):
		return false
	var type: UnitType = rules.units[city.queue[0]]
	return type.founds_cities or (at_war and type.unit_class == UnitType.UnitClass.MILITARY)


## Whether two lists hold the same tiles, in any order.
static func _same(tiles: Array[Vector2i], others: Array[Vector2i]) -> bool:
	return tiles.size() == others.size() and tiles.all(
		func(hex: Vector2i) -> bool: return others.has(hex)
	)
