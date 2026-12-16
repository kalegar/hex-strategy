class_name ToggleWorkedTileCommand
extends Command
## Locks a citizen onto a tile, or releases a locked one. Citizens that are not
## locked are placed automatically.

var city_id: int
var hex: Vector2i


static func create(player: int, city: int, tile: Vector2i) -> ToggleWorkedTileCommand:
	var command: ToggleWorkedTileCommand = ToggleWorkedTileCommand.new()
	command.player_id = player
	command.city_id = city
	command.hex = tile
	return command


func type_name() -> String:
	return "toggle_worked_tile"


func validate(state: GameState, rules: Ruleset) -> String:
	var city: City = state.get_entity(city_id) as City
	if city == null or city.owner_id != player_id:
		return "No such city"
	if not CityRules.can_work(state, rules, city, hex):
		return "That tile cannot be worked"
	return ""


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var city: City = state.get_entity(city_id) as City
	if city.locked.has(hex):
		city.locked.erase(hex)
	else:
		# If every citizen is already locked, the oldest lock gives way.
		city.locked.append(hex)
	CityRules.assign_workers(state, rules, city)
	return [GameEvent.new("city_changed", {"city_id": city_id}, player_id)]


func write_data(data: Dictionary) -> void:
	data["city_id"] = city_id
	data["hex"] = PlainData.hex_to_data(hex)


func read_data(data: Dictionary) -> bool:
	var city: Variant = PlainData.read_int(data, "city_id")
	var tile: Variant = PlainData.read_hex(data, "hex")
	if city == null or tile == null:
		return false
	city_id = city
	hex = tile
	return true
