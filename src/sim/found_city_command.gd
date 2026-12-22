class_name FoundCityCommand
extends Command
## A settler founds a city where it stands, and is used up.

var unit_id: int


static func create(player: int, unit: int) -> FoundCityCommand:
	var command: FoundCityCommand = FoundCityCommand.new()
	command.player_id = player
	command.unit_id = unit
	return command


func type_name() -> String:
	return "found_city"


## Judged on what the player can see, like a move order.
func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	return check(state, rules, unit, Visibility.visible_hexes(state, rules, player_id))


## Why this unit cannot found a city, considering the cities on the hexes
## given and those the player remembers seeing. Empty if it can.
static func check(
	state: GameState, rules: Ruleset, unit: Unit, visible: Dictionary[Vector2i, bool]
) -> String:
	if not rules.units[unit.type_id].founds_cities:
		return "This unit cannot found cities"
	if unit.moves_left <= 0:
		return "The unit has no movement left"
	if Embarking.is_embarked(state, rules, unit):
		return "Embarked units cannot found cities"
	var owner: int = state.owner_of(unit.position)
	if owner != 0 and owner != unit.owner_id:
		return "This land belongs to another player"
	for city: City in state.cities():
		var known: bool = city.owner_id == unit.owner_id or visible.has(city.position)
		if known and state.map.distance(city.position, unit.position) < rules.city.min_distance:
			return "Too close to another city"
	var memory: PlayerMemory = state.memory.get(unit.owner_id, PlayerMemory.new())
	for remembered: City in memory.cities.values():
		if state.map.distance(remembered.position, unit.position) < rules.city.min_distance:
			return "Too close to another city"
	return ""


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	# A city the player could not see still counts. Trying costs the turn.
	for city: City in state.cities():
		if state.map.distance(city.position, unit.position) < rules.city.min_distance:
			unit.moves_left = 0
			unit.goal = null
			return [GameEvent.new("city_blocked", {"unit_id": unit_id}, player_id)]
	state.remove_entity(unit_id)
	var founded: City = CityRules.found(state, rules, player_id, unit.position)
	return [GameEvent.new("city_founded", {"city_id": founded.id}, player_id)]


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	if unit == null:
		return false
	unit_id = unit
	return true
