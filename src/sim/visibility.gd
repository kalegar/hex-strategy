class_name Visibility
## What each player can see and has seen, and the state they are allowed to know.
##
## A hex is visible while one of the player's units is within sight of it, or it is
## in or next to the player's territory, and explored once it has ever been
## visible. An explored hex out of sight is shown as the player last saw it.
##
## Sight runs in a straight line. A tile can be seen but not seen past if its cover
## reaches above the level the viewer stands at, so from a hill a unit sees over
## forest. Where the line runs between two hexes, one clear side is enough.

## Sight lines from (0, 0), by radius. See _sight_lines.
static var _lines: Dictionary[int, Array] = {}

## How often visible_hexes has run, so that tests can tell.
static var times_worked_out: int = 0
## How often the sight lines from a hex have been traced, for the same.
static var sights_traced: int = 0


## The hexes the player can see now. A state that keeps sight works it out once,
## and gives the same read-only answer from then on.
static func visible_hexes(
	state: GameState, rules: Ruleset, player_id: int
) -> Dictionary[Vector2i, bool]:
	if state.kept_sight.has(player_id):
		return state.kept_sight[player_id]
	var result: Dictionary[Vector2i, bool] = _work_out_sight(state, rules, player_id)
	if state.keeps_sight:
		result.make_read_only()
		state.kept_sight[player_id] = result
	return result


static func _work_out_sight(
	state: GameState, rules: Ruleset, player_id: int
) -> Dictionary[Vector2i, bool]:
	times_worked_out += 1
	var result: Dictionary[Vector2i, bool] = {}
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit == null or unit.owner_id != player_id:
			continue
		result.merge(unit_sight(state, rules, unit))
	# How much further each city's land is watched from.
	var watched: Dictionary[int, int] = {}
	for hex: Vector2i in state.territory:
		if state.owner_of(hex) != player_id:
			continue
		result[hex] = true
		for next: Vector2i in state.map.neighbors(hex):
			if state.map.get_tile(next) != null:
				result[next] = true
		var id: int = state.city_of(hex)
		if not watched.has(id):
			watched[id] = _city_sight(state, rules, id)
		if watched[id] <= 0:
			continue
		for far: Vector2i in state.map.hexes_in_range(hex, 1 + watched[id]):
			if state.map.get_tile(far) != null:
				result[far] = true
	return result


## What the city's buildings add to how far its land is seen from.
static func _city_sight(state: GameState, rules: Ruleset, city_id: int) -> int:
	var city: City = state.get_entity(city_id) as City
	var total: int = 0
	if city != null:
		for id: String in city.buildings:
			total += rules.buildings[id].city_sight
	return total


## What one unit can see from where it stands. Read-only if the map keeps it.
static func unit_sight(
	state: GameState, rules: Ruleset, unit: Unit
) -> Dictionary[Vector2i, bool]:
	return sight_from(state.map, rules, unit.position, rules.units[unit.type_id].sight)


## The hexes within `reach` that have a clear line from this one. Read-only if the
## map keeps it.
static func sight_from(
	map: GameMap, rules: Ruleset, from: Vector2i, reach: int
) -> Dictionary[Vector2i, bool]:
	if not map.keeps_sights:
		return _trace(map, rules, from, reach)
	var key: Vector3i = Vector3i(from.x, from.y, reach)
	if not map.sights.has(key):
		var traced: Dictionary[Vector2i, bool] = _trace(map, rules, from, reach)
		traced.make_read_only()
		map.sights[key] = traced
	return map.sights[key]


static func _trace(
	map: GameMap, rules: Ruleset, from: Vector2i, reach: int
) -> Dictionary[Vector2i, bool]:
	sights_traced += 1
	var result: Dictionary[Vector2i, bool] = {}
	var level: int = rules.terrain.elevation(map.get_tile(from))
	for lines: Array in _sight_lines(reach):
		var target: Vector2i = map.wrapped(from + lines[0])
		if map.get_tile(target) == null:
			continue
		for i: int in range(1, lines.size()):
			_look(map, rules, from, lines[i], level, result)
	return result


## For each hex within `radius` of (0, 0), its offset followed by the one or two
## straight lines to it. They are the same from anywhere, so are worked out once.
static func _sight_lines(radius: int) -> Array:
	if not _lines.has(radius):
		var all: Array = []
		for offset: Vector2i in Hex.hexes_in_range(Vector2i.ZERO, radius):
			var lines: Array = [offset, Hex.line(Vector2i.ZERO, offset, 1.0)]
			var other: Array[Vector2i] = Hex.line(Vector2i.ZERO, offset, -1.0)
			if other != lines[1]:
				lines.append(other)
			all.append(lines)
		_lines[radius] = all
	return _lines[radius]


## Marks the hexes of a line from a viewer, if nothing on the way blocks it.
static func _look(
	map: GameMap, rules: Ruleset, from: Vector2i, line: Array[Vector2i], level: int,
	visible: Dictionary[Vector2i, bool]
) -> void:
	for i: int in range(1, line.size() - 1):
		var tile: Tile = map.get_tile(map.wrapped(from + line[i]))
		if tile == null or rules.terrain.cover_height(tile) > level:
			return
	for offset: Vector2i in line:
		visible[map.wrapped(from + offset)] = true


## Records everything the player can see now as explored, and remembers it.
## Returns what that was.
static func reveal(
	state: GameState, rules: Ruleset, player_id: int
) -> Dictionary[Vector2i, bool]:
	if not state.explored.has(player_id):
		var empty: Dictionary[Vector2i, bool] = {}
		state.explored[player_id] = empty
	var visible: Dictionary[Vector2i, bool] = visible_hexes(state, rules, player_id)
	state.explored[player_id].merge(visible)
	state.memory_of(player_id).record(state, visible)
	if state.players.has(player_id) and state.players[player_id].ai:
		_note_units(state, rules, player_id, visible)
	_meet(state, player_id, visible)
	return visible


## Notes where the other players' soldiers in sight are. Those not seen for a
## while are forgotten, and so is one that is gone while being watched.
static func _note_units(
	state: GameState, rules: Ruleset, player_id: int, visible: Dictionary[Vector2i, bool]
) -> void:
	var noted: Dictionary = state.sightings_of(player_id)
	for id: int in noted.keys():
		var seen: Sighting = noted[id]
		# One lost from view may be anywhere, so only one in sight is known to be gone.
		if (seen.in_sight and not state.entities.has(id)) \
				or state.turn - seen.turn > rules.ai.memory_turns:
			noted.erase(id)
		else:
			seen.in_sight = false
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id != player_id and visible.has(unit.position) \
				and rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY:
			noted[unit.id] = Sighting.new(
				unit.id, unit.owner_id, unit.type_id, unit.health, unit.position, state.turn
			)


## Players meet when one has another's unit or city in sight.
static func _meet(state: GameState, player_id: int, visible: Dictionary[Vector2i, bool]) -> void:
	for entity: SimEntity in state.entities.values():
		if entity.owner_id == 0 or entity.owner_id == player_id:
			continue
		var unit: Unit = entity as Unit
		var city: City = entity as City
		if (unit != null and visible.has(unit.position)) \
				or (city != null and visible.has(city.position)):
			state.diplomacy.meet(player_id, entity.owner_id)


## The state as plain data, holding only what this player may know. Anything not
## explicitly allowed through is left out.
## `sight` is what they can see now, if that has just been worked out.
static func view_data(
	state: GameState, rules: Ruleset, player_id: int, sight: Dictionary[Vector2i, bool] = {}
) -> Dictionary:
	var visible: Dictionary[Vector2i, bool] = sight
	if visible.is_empty():
		visible = visible_hexes(state, rules, player_id)
	var explored: Dictionary[Vector2i, bool] = visible.duplicate()
	if state.explored.has(player_id):
		explored.merge(state.explored[player_id])

	var view: GameState = GameState.new()
	view.turn = state.turn
	view.winner = state.winner
	var memory: PlayerMemory = state.memory.get(player_id, PlayerMemory.new())
	view.map.width = state.map.width
	view.map.height = state.map.height
	view.map.wraps = state.map.wraps
	# What has never been seen. One for them all, as this becomes plain data below.
	var unseen: Tile = Tile.new()
	# Start positions are left out, because they show where opponents began.
	for hex: Vector2i in state.map.tiles:
		if visible.has(hex):
			view.map.tiles[hex] = Resources.known_tile(state, rules, state.map.tiles[hex], player_id)
		elif explored.has(hex):
			# Nothing is remembered in a game saved before memories were kept.
			var last: Tile = memory.tiles.get(hex, state.map.tiles[hex])
			view.map.tiles[hex] = Resources.known_tile(state, rules, last, player_id)
		else:
			view.map.tiles[hex] = unseen
	var highest_id: int = 0
	for id: int in state.entities:
		var entity: SimEntity = state.entities[id]
		var unit: Unit = entity as Unit
		var city: City = entity as City
		if entity.owner_id == player_id:
			view.entities[id] = entity
		elif unit != null and visible.has(unit.position):
			var seen: Unit = unit.public_copy()
			# Research is private, so no more movement shows than anyone would have.
			if Embarking.is_embarked(state, rules, unit):
				seen.moves_left = minf(seen.moves_left, rules.embark.movement)
			view.entities[id] = seen
		elif city != null and visible.has(city.position):
			view.entities[id] = city.public_copy()
		else:
			continue
		highest_id = maxi(highest_id, id)
	# Cities last seen on tiles now out of sight. The player's own are always
	# current, so a memory never stands in for one.
	for id: int in memory.cities:
		var remembered: City = memory.cities[id]
		if remembered.owner_id != player_id and not view.entities.has(id) \
				and not visible.has(remembered.position):
			view.entities[id] = remembered
			highest_id = maxi(highest_id, id)
	_add_trade_gold(state, rules, view, player_id)
	_add_players(state, view, player_id)
	# Borders are as they are in sight, and as last seen elsewhere.
	for hex: Vector2i in state.territory:
		if visible.has(hex):
			_claim_in_view(state, view, hex, state.territory[hex])
	for hex: Vector2i in memory.territory:
		if not visible.has(hex) and memory.territory[hex].x != player_id:
			_claim_in_view(state, view, hex, memory.territory[hex])
	# The real counter would hint at how much others have built.
	view._next_id = highest_id + 1
	view.explored[player_id] = explored
	if state.sightings.has(player_id):
		view.sightings[player_id] = state.sightings[player_id]
	# Copied so that nothing in the result is shared with the real state. The new
	# generator's seed and state say nothing about the real one.
	return view.to_dict().duplicate(true)


## A player with trade units may know what each city they know of would give a
## route, though not how the city makes it.
static func _add_trade_gold(
	state: GameState, rules: Ruleset, view: GameState, player_id: int
) -> void:
	var trades: bool = view.entities.values().any(func(entity: SimEntity) -> bool:
		return entity is Unit and entity.owner_id == player_id and TradeRoutes.is_trade(rules, entity)
	)
	if not trades:
		return
	for id: int in view.entities.keys():
		var city: City = view.entities[id] as City
		if city != null and city.owner_id != player_id and state.entities.has(id):
			# A copy, as this may be the memory of it.
			var known: City = city.public_copy()
			var real: City = state.get_entity(id) as City
			known.trade_gold = CityRules.yields(state, rules, real).gold
			known.link_gold = Connections.gold(state, rules, real)
			view.entities[id] = known


## Adds the players this one knows: themselves, those they have met and whoever
## they can see. Everyone is known once the game is over. What concerns the others
## is left out.
static func _add_players(state: GameState, view: GameState, player_id: int) -> void:
	var seen: Dictionary[int, bool] = {player_id: true}
	for entity: SimEntity in view.entities.values():
		seen[entity.owner_id] = true
	for id: int in state.players:
		if state.winner == 0 and not seen.has(id) and not state.diplomacy.has_met(player_id, id):
			continue
		var player: PlayerState = PlayerState.new(id, state.players[id].name)
		player.short_name = state.players[id].short_name
		player.eliminated = state.players[id].eliminated
		player.ai = state.players[id].ai
		player.civilization = state.players[id].civilization
		player.leader = state.players[id].leader
		# Other players' treasuries stay private.
		if id == player_id:
			player.personality = state.players[id].personality
			player.gold = state.players[id].gold
			player.culture = state.players[id].culture
			player.faith = state.players[id].faith
			player.trade_fraction = state.players[id].trade_fraction
			player.unpaid_turns = state.players[id].unpaid_turns
			# Shared with the real state until view_data copies the whole view.
			player.researched = state.players[id].researched
			player.research_queue = state.players[id].research_queue
			player.research_points = state.players[id].research_points
			player.science_stored = state.players[id].science_stored
		view.players[id] = player
	view.turns = state.turns.known_to(player_id, view.players)
	view.diplomacy = state.diplomacy.known_to(player_id, view.players)
	# Copied before changing, as these may be the real cities or the memory of them.
	for id: int in view.entities.keys():
		var city: City = view.entities[id] as City
		if city != null and city.owner_id != player_id and city.capital_of != 0 \
				and not view.players.has(city.capital_of):
			var unnamed: City = city.public_copy()
			unnamed.capital_of = 0
			view.entities[id] = unnamed


## A border in sight shows even if its owner has not been met, but not their
## name. Their civilization is told, as the border is in its color. The city is
## left out of a claim if the view does not include it.
static func _claim_in_view(
	state: GameState, view: GameState, hex: Vector2i, claim: Vector2i
) -> void:
	if not view.players.has(claim.x):
		var unnamed: PlayerState = PlayerState.new(claim.x, "")
		unnamed.civilization = state.players[claim.x].civilization
		view.players[claim.x] = unnamed
	view.claim(hex, claim.x, claim.y if view.entities.has(claim.y) else 0)
