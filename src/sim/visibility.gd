class_name Visibility
## What each player can see and has seen, and the state they are allowed to know.
##
## A hex is visible while one of the player's units is within sight of it, or it is
## in or next to the player's territory, and
## explored once it has ever been visible.
##
## Sight runs in a straight line. Mountains, hills and forests can be seen but not
## seen past. Where the line runs between two hexes, one clear side is enough.


static func visible_hexes(
	state: GameState, rules: Ruleset, player_id: int
) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit == null or unit.owner_id != player_id:
			continue
		result.merge(unit_sight(state, rules, unit))
	for hex: Vector2i in state.territory:
		if state.owner_of(hex) != player_id:
			continue
		result[hex] = true
		for next: Vector2i in Hex.neighbors(hex):
			if state.map.get_tile(next) != null:
				result[next] = true
	return result


## What one unit can see from where it stands.
static func unit_sight(
	state: GameState, rules: Ruleset, unit: Unit
) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in Hex.hexes_in_range(unit.position, rules.units[unit.type_id].sight):
		if state.map.get_tile(hex) != null:
			_look(state, rules, unit.position, hex, result)
	return result


## Marks the target, and the hexes leading to it, if there is a clear line to it.
static func _look(
	state: GameState, rules: Ruleset, from: Vector2i, target: Vector2i,
	visible: Dictionary[Vector2i, bool]
) -> void:
	for side: float in [1.0, -1.0]:
		var line: Array[Vector2i] = Hex.line(from, target, side)
		var clear: bool = true
		for i: int in range(1, line.size() - 1):
			var tile: Tile = state.map.get_tile(line[i])
			if tile == null or rules.terrain.blocks_sight(tile):
				clear = false
				break
		if clear:
			for hex: Vector2i in line:
				visible[hex] = true


## Records everything the player can see now as explored.
static func reveal(state: GameState, rules: Ruleset, player_id: int) -> void:
	if not state.explored.has(player_id):
		var empty: Dictionary[Vector2i, bool] = {}
		state.explored[player_id] = empty
	state.explored[player_id].merge(visible_hexes(state, rules, player_id))


## The state as plain data, holding only what this player may know. Anything not
## explicitly allowed through is left out.
static func view_data(state: GameState, rules: Ruleset, player_id: int) -> Dictionary:
	var visible: Dictionary[Vector2i, bool] = visible_hexes(state, rules, player_id)
	var explored: Dictionary[Vector2i, bool] = visible.duplicate()
	if state.explored.has(player_id):
		explored.merge(state.explored[player_id])

	var view: GameState = GameState.new()
	view.turn = state.turn
	view.winner = state.winner
	view.turns = state.turns
	view.diplomacy = state.diplomacy
	# Other players' treasuries stay private.
	for id: int in state.players:
		var player: PlayerState = PlayerState.new(id, state.players[id].name)
		player.eliminated = state.players[id].eliminated
		if id == player_id:
			player.gold = state.players[id].gold
		view.players[id] = player
	view.map.width = state.map.width
	view.map.height = state.map.height
	# Start positions are left out, because they show where opponents began.
	for hex: Vector2i in state.map.tiles:
		view.map.tiles[hex] = state.map.tiles[hex] if explored.has(hex) else Tile.new()
	var highest_id: int = 0
	for id: int in state.players:
		highest_id = maxi(highest_id, id)
	for id: int in state.entities:
		var entity: SimEntity = state.entities[id]
		var unit: Unit = entity as Unit
		var city: City = entity as City
		if entity.owner_id == player_id:
			view.entities[id] = entity
		elif unit != null and visible.has(unit.position):
			view.entities[id] = unit.public_copy()
		elif city != null and visible.has(city.position):
			view.entities[id] = city.public_copy()
		else:
			continue
		highest_id = maxi(highest_id, id)
	# Borders are known only where the player can see them now.
	for hex: Vector2i in state.territory:
		if visible.has(hex):
			var city_id: int = state.city_of(hex)
			view.claim(hex, state.owner_of(hex), city_id if view.entities.has(city_id) else 0)
	# The real counter would hint at how much others have built.
	view._next_id = highest_id + 1
	view.explored[player_id] = explored
	# Copied so that nothing in the result is shared with the real state. The new
	# generator's seed and state say nothing about the real one.
	return view.to_dict().duplicate(true)
