class_name TradeRoutes
## Routes run by trade units, what they earn and how they are plundered.
##
## A route goes back and forth between two cities for a number of turns, over land
## or, for a naval trade unit, water its owner had explored when it was assigned. Borders, units and zones of
## control do not stop it. Gold is counted in hundredths, so that fractions add up.
##
## A route to another player's city earns gold. A domestic one, between the owner's
## own cities, earns none, and instead brings the target food or production by what
## the home city's buildings supply.


static func is_trade(rules: Ruleset, unit: Unit) -> bool:
	return rules.units[unit.type_id].unit_class == UnitType.UnitClass.TRADE


## Why the unit cannot be given a route or moved to another city, or an empty
## string if it can.
static func idle_problem(state: GameState, rules: Ruleset, unit: Unit) -> String:
	if not is_trade(rules, unit):
		return "This unit cannot trade"
	if unit.route != null:
		return "It is already on a route"
	if unit.moves_left <= 0:
		return "The unit has no movement left"
	if home_of(state, unit) == null:
		return "It must be in one of your cities"
	return ""


## Whether a military unit can plunder or protect this trade unit: warships deal
## with naval ones, and land units with the others. An embarked unit is neither.
static func can_plunder(rules: Ruleset, military: Unit, trader: Unit) -> bool:
	return _is_military(rules, military) \
			and rules.units[military.type_id].naval == rules.units[trader.type_id].naval


## The owner's city the unit is in, or null.
static func home_of(state: GameState, unit: Unit) -> City:
	var city: City = state.city_at(unit.position)
	return city if city != null and city.owner_id == unit.owner_id else null


## The farthest, along the path, a route of this unit can reach: there and back
## once within its turns.
static func reach(rules: Ruleset, unit: Unit) -> int:
	return rules.trade.route_turns * rules.units[unit.type_id].movement / 2


## The routes the player can run at once.
static func limit(state: GameState, rules: Ruleset, player_id: int) -> int:
	return rules.trade.base_route_limit \
			+ Research.bonus(state, rules, player_id, Research.TRADE_ROUTES)


## The routes the player is running.
static func used(state: GameState, player_id: int) -> int:
	return _on_routes(state).filter(
		func(unit: Unit) -> bool: return unit.owner_id == player_id
	).size()


## The routes used of those allowed, as a player reads it.
static func describe_limit(state: GameState, rules: Ruleset, player_id: int) -> String:
	return "Trade routes %d/%d" % [used(state, player_id), limit(state, rules, player_id)]


## The cities this unit can be given a route to, in the order founded. None while
## its owner is at their limit.
static func targets(state: GameState, rules: Ruleset, unit: Unit) -> Array[City]:
	var result: Array[City] = []
	if not idle_problem(state, rules, unit).is_empty() \
			or used(state, unit.owner_id) >= limit(state, rules, unit.owner_id):
		return result
	var paths: Dictionary[Vector2i, Vector2i] = _search(state, rules, unit)
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	for city: City in state.cities():
		if paths.has(city.position) and _allows(state, rules, unit, city, visible):
			result.append(city)
	return result


## The gold a turn, in hundredths, of a route between these cities. None between
## cities of one owner.
static func rate(
	state: GameState, rules: Ruleset, home: City, target: City, by_sea: bool = false
) -> int:
	if home.owner_id == target.owner_id:
		return 0
	var gold: int = _city_gold(state, rules, home) + _city_gold(state, rules, target)
	@warning_ignore("integer_division")
	var land: int = rules.trade.route_base_gold * 100 + rules.trade.route_yield_percent * gold / 100
	@warning_ignore("integer_division")
	return land * rules.trade.sea_route_percent / 100 if by_sea else land


## Whether any building of the city gives a domestic route something to carry.
static func supplies(rules: Ruleset, city: City) -> bool:
	return city.buildings.any(
		func(id: String) -> bool: return not rules.buildings[id].supplies.is_empty()
	)


## The food and production a turn that a domestic route from the city would bring:
## a share of what it makes itself, for each thing its buildings supply.
static func supply(
	state: GameState, rules: Ruleset, home: City, by_sea: bool = false
) -> Yields:
	var result: Yields = Yields.new(0, 0, 0)
	var own: Yields = CityRules.yields(state, rules, home, null, false)
	var percent: int = rules.trade.domestic_percent \
			* (rules.trade.sea_route_percent if by_sea else 100)
	for id: String in home.buildings:
		@warning_ignore("integer_division")
		match rules.buildings[id].supplies:
			"food":
				result.food = maxi(1, own.food * percent / 10000)
			"production":
				result.production = maxi(1, own.production * percent / 10000)
	return result


## What domestic routes bring the city a turn.
static func delivered(state: GameState, city: City) -> Yields:
	var result: Yields = Yields.new(0, 0, 0)
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.route != null and unit.owner_id == city.owner_id \
				and unit.route.target_id == city.id:
			result.food += unit.route.food
			result.production += unit.route.production
	return result


## Food and production as a player reads them.
static func cargo_text(food: int, production: int) -> String:
	var parts: PackedStringArray = []
	if food > 0:
		parts.append("+%d food" % food)
	if production > 0:
		parts.append("+%d production" % production)
	return ", ".join(parts)


## The hexes a route of this unit to the city would take, from the city it is in
## to the other, both included. Only for a city it has a way to.
static func path(
	state: GameState, rules: Ruleset, unit: Unit, target: City
) -> Array[Vector2i]:
	var previous: Dictionary[Vector2i, Vector2i] = _search(state, rules, unit)
	var result: Array[Vector2i] = []
	var hex: Vector2i = target.position
	while hex != unit.position:
		result.push_front(hex)
		hex = previous[hex]
	result.push_front(unit.position)
	return result


## Puts a unit on a route to one of its targets.
static func assign(state: GameState, rules: Ruleset, unit: Unit, target: City) -> void:
	var home: City = home_of(state, unit)
	var route: TradeRoute = TradeRoute.new()
	route.home_id = home.id
	route.target_id = target.id
	route.path = path(state, rules, unit, target)
	route.turns = rules.trade.route_turns
	route.turns_left = route.turns
	var by_sea: bool = rules.units[unit.type_id].naval
	route.rate = rate(state, rules, home, target, by_sea)
	if target.owner_id == unit.owner_id:
		var cargo: Yields = supply(state, rules, home, by_sea)
		route.food = cargo.food
		route.production = cargo.production
	unit.stir()
	unit.route = route
	unit.moves_left = 0


## Gold a turn, in hundredths, from all the player's routes.
static func income(state: GameState, player_id: int) -> int:
	var total: int = 0
	for unit: Unit in _on_routes(state):
		if unit.owner_id == player_id:
			total += unit.route.rate
	return total


## Pays every route and moves its unit along. Call once a turn, after movement
## has been refreshed.
static func advance(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for unit: Unit in _on_routes(state):
		var route: TradeRoute = unit.route
		pay(state, unit.owner_id, route.rate)
		var walked: Array[Vector2i] = []
		var raided: Array[GameEvent] = []
		for i: int in rules.units[unit.type_id].movement:
			if route.step == route.path.size() - 1:
				route.heading = -1
			elif route.step == 0:
				route.heading = 1
			route.step += route.heading
			unit.position = route.path[route.step]
			walked.append(unit.position)
			# Only on the first way out, so that a road removed since stays removed.
			if not rules.units[unit.type_id].naval and not route.been_out:
				_lay_road(state, rules, unit)
			if route.step == route.path.size() - 1:
				route.been_out = true
			Visibility.reveal(state, rules, unit.owner_id)
			raided = _ambush(state, rules, unit)
			if not raided.is_empty():
				break
		unit.moves_left = 0
		events.append_array(MoveUnitCommand.movement_events(state, rules, unit, walked))
		events.append_array(raided)
		if not raided.is_empty():
			continue
		route.turns_left -= 1
		if route.turns_left <= 0:
			unit.position = (state.get_entity(route.home_id) as City).position
			unit.route = null
			unit.moves_left = rules.units[unit.type_id].movement
			Visibility.reveal(state, rules, unit.owner_id)
	return events


## Plunders what a military unit passed over on its way.
static func raid(
	state: GameState, rules: Ruleset, raider: Unit, walked: Array[Vector2i]
) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not _is_military(rules, raider):
		return events
	for unit: Unit in _on_routes(state):
		if walked.has(unit.position) and can_plunder(rules, raider, unit) \
				and state.diplomacy.at_war(unit.owner_id, raider.owner_id) \
				and not _is_protected(state, rules, unit):
			events.append_array(_plunder(state, rules, unit, raider.owner_id))
	return events


## Plunders every route that shares its tile with an enemy, as when war is
## declared or a guard is defeated.
static func sweep(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for unit: Unit in _on_routes(state):
		var raider: Unit = _raider(state, rules, unit)
		if raider != null:
			events.append_array(_plunder(state, rules, unit, raider.owner_id))
	return events


## Call after a city has been captured. Its routes are plundered, and the old
## owner's idle trade units there flee.
static func city_captured(
	state: GameState, rules: Ruleset, city: City, captor: int
) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for unit: Unit in _trade_units(state, rules):
		if unit.route != null and _serves(unit.route, city):
			events.append_array(_plunder(state, rules, unit, captor))
		elif unit.route == null and unit.position == city.position and unit.owner_id != captor:
			_retreat(state, rules, unit)
	return events


## Call after a city has changed hands in a deal. Its routes end without any gold.
static func city_traded(state: GameState, rules: Ruleset, city: City) -> void:
	for unit: Unit in _trade_units(state, rules):
		var here: bool = unit.route == null and unit.position == city.position \
				and unit.owner_id != city.owner_id
		if here or (unit.route != null and _serves(unit.route, city)):
			_retreat(state, rules, unit)


## Hundredths of gold as a player reads them.
static func amount_text(hundredths: int) -> String:
	if hundredths % 100 == 0:
		return str(hundredths / 100)
	return String.num(hundredths / 100.0, 2)


static func _serves(route: TradeRoute, city: City) -> bool:
	return route.home_id == city.id or route.target_id == city.id


## Moves a trade unit to its owner's nearest city that it can be in, idle. It is
## lost if there is none.
static func _retreat(state: GameState, rules: Ruleset, unit: Unit) -> void:
	var nearest: City = null
	for city: City in state.cities():
		if city.owner_id == unit.owner_id \
				and CityRules.coast_problem(state, rules, city, unit.type_id).is_empty() \
				and (nearest == null or state.map.distance(unit.position, city.position) \
						< state.map.distance(unit.position, nearest.position)):
			nearest = city
	if nearest == null:
		state.remove_entity(unit.id)
		return
	unit.stir()
	unit.route = null
	unit.position = nearest.position
	unit.moves_left = 0


## Gives the player gold, keeping what does not make a whole one.
static func pay(state: GameState, player_id: int, hundredths: int) -> void:
	var player: PlayerState = state.players[player_id]
	var total: int = player.trade_fraction + hundredths
	player.gold += total / 100
	player.trade_fraction = total % 100


## The raider gets everything the route earns in its whole life, or a set sum for a
## domestic one, unless it was their own. The unit is lost.
static func _plunder(
	state: GameState, rules: Ruleset, unit: Unit, raider: int
) -> Array[GameEvent]:
	var value: int = 0
	if raider != unit.owner_id:
		value = rules.trade.domestic_plunder_gold * 100 if unit.route.is_domestic() \
				else unit.route.rate * unit.route.turns
		pay(state, raider, value)
		WarScore.unit_lost(state, rules, unit.type_id, unit.owner_id, raider)
	state.remove_entity(unit.id)
	var audience: Array[int] = [unit.owner_id]
	if raider != unit.owner_id:
		audience.append(raider)
	return GameEvent.for_each(audience, "route_plundered", {
		"player_id": unit.owner_id, "raider_id": raider, "gold": value / 100,
		"at": PlainData.hex_to_data(unit.position),
	})


## The unit is plundered by an enemy it has moved onto, which wakes.
static func _ambush(state: GameState, rules: Ruleset, unit: Unit) -> Array[GameEvent]:
	var raider: Unit = _raider(state, rules, unit)
	if raider == null:
		return []
	var events: Array[GameEvent] = _plunder(state, rules, unit, raider.owner_id)
	if raider.order in [Unit.Order.FORTIFY, Unit.Order.ALERT]:
		# It stays dug in.
		raider.order = Unit.Order.NONE
		raider.watched.clear()
		events.append(GameEvent.new("unit_woken", {"unit_id": raider.id}, raider.owner_id))
	return events


## The enemy military unit sharing an unprotected unit's tile, or null.
static func _raider(state: GameState, rules: Ruleset, unit: Unit) -> Unit:
	if _is_protected(state, rules, unit):
		return null
	for other: Unit in state.units_at(unit.position):
		if can_plunder(rules, other, unit) and state.diplomacy.at_war(unit.owner_id, other.owner_id):
			return other
	return null


## A city protects, and so does a military unit of the same owner that could
## plunder it.
static func _is_protected(state: GameState, rules: Ruleset, unit: Unit) -> bool:
	if state.city_at(unit.position) != null:
		return true
	return state.units_at(unit.position).any(func(other: Unit) -> bool:
		return other.owner_id == unit.owner_id and can_plunder(rules, other, unit)
	)


static func _is_military(rules: Ruleset, unit: Unit) -> bool:
	return rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY


## Every trade unit, oldest first.
static func _trade_units(state: GameState, rules: Ruleset) -> Array[Unit]:
	var result: Array[Unit] = []
	var ids: Array[int] = state.entities.keys()
	ids.sort()
	for id: int in ids:
		var unit: Unit = state.entities[id] as Unit
		if unit != null and is_trade(rules, unit):
			result.append(unit)
	return result


static func _on_routes(state: GameState) -> Array[Unit]:
	var result: Array[Unit] = []
	var ids: Array[int] = state.entities.keys()
	ids.sort()
	for id: int in ids:
		var unit: Unit = state.entities[id] as Unit
		if unit != null and unit.route != null:
			result.append(unit)
	return result


## Whether a route may go to this city, leaving aside how far it is.
static func _allows(
	state: GameState, rules: Ruleset, unit: Unit, city: City,
	visible: Dictionary[Vector2i, bool]
) -> bool:
	var owner: int = city.owner_id
	var from: City = home_of(state, unit)
	if owner == unit.owner_id:
		if city == from or not supplies(rules, from):
			return false
	elif not state.diplomacy.has_met(unit.owner_id, owner) \
			or state.diplomacy.at_war(unit.owner_id, owner):
		return false
	# A player's view holds no memory: it only has the cities they know of.
	elif state.memory.has(unit.owner_id) and not visible.has(city.position) \
			and not state.memory[unit.owner_id].cities.has(city.id):
		return false
	var home: int = from.id
	return not _on_routes(state).any(func(other: Unit) -> bool:
		return other.owner_id == unit.owner_id and other.route.home_id == home \
				and other.route.target_id == city.id
	)


## Another player's view does not show what their city makes, only what it gives
## a route.
## In hundredths, its connection to the capital included.
static func _city_gold(state: GameState, rules: Ruleset, city: City) -> int:
	if city.trade_gold >= 0:
		return city.trade_gold * 100 + city.link_gold
	return CityRules.yields(state, rules, city).gold * 100 + Connections.gold(state, rules, city)


## For every hex within reach over explored ground the unit can cross, the hex
## before it on a shortest way there.
static func _search(
	state: GameState, rules: Ruleset, unit: Unit
) -> Dictionary[Vector2i, Vector2i]:
	var naval: bool = rules.units[unit.type_id].naval
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
	var previous: Dictionary[Vector2i, Vector2i] = {}
	var ring: Array[Vector2i] = [unit.position]
	for distance: int in reach(rules, unit):
		var next_ring: Array[Vector2i] = []
		for hex: Vector2i in ring:
			for next: Vector2i in state.map.neighbors(hex):
				var tile: Tile = state.map.get_tile(next)
				if tile == null or previous.has(next) or next == unit.position \
						or not explored.has(next):
					continue
				var open: bool = rules.terrain.is_water(tile) if naval \
						else rules.terrain.is_passable(tile) and not rules.terrain.is_water(tile)
				if not open and state.city_at(next) == null:
					continue
				previous[next] = hex
				next_ring.append(next)
		ring = next_ring
	return previous


static func _lay_road(state: GameState, rules: Ruleset, unit: Unit) -> void:
	var tile: Tile = state.map.get_tile(unit.position)
	if tile.road_id.is_empty():
		tile.road_id = rules.city.road
		tile.road_builder = unit.owner_id
		tile.work.erase(rules.city.road)
