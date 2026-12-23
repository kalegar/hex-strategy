class_name CityAttackCommand
extends Command
## A city fires on an enemy unit in range, once a turn, without return fire.

var city_id: int
var target: Vector2i


static func create(player: int, city: int, hex: Vector2i) -> CityAttackCommand:
	var command: CityAttackCommand = CityAttackCommand.new()
	command.player_id = player
	command.city_id = city
	command.target = hex
	return command


func type_name() -> String:
	return "city_attack"


func validate(state: GameState, rules: Ruleset) -> String:
	var city: City = state.get_entity(city_id) as City
	if city == null or city.owner_id != player_id:
		return "No such city"
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, player_id)
	return Combat.city_check(state, rules, city, target, visible)


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var city: City = state.get_entity(city_id) as City
	var defender: int = Combat.target_at(state, rules, target).owner_id
	# Who saw the shot, before it changes what anyone can see.
	var sight: Dictionary[int, Dictionary] = {}
	for player: int in state.living_player_ids():
		sight[player] = Visibility.visible_hexes(state, rules, player)
	# Fighting takes back any offer to stop.
	state.diplomacy.withdraw_offers(player_id, defender)
	var named: Dictionary = AttackCommand.describe_hit(Combat.target_at(state, rules, target))
	var stood: Array[Unit] = AttackCommand.defenders(state, target, defender)
	var outcome: Dictionary = Combat.city_resolve(state, rules, city, target)
	return AttackCommand.report(
		state, sight, player_id, defender, city.position, target, outcome,
		AttackCommand.harm(state, named, stood, defender)
	)


func write_data(data: Dictionary) -> void:
	data["city_id"] = city_id
	data["target"] = PlainData.hex_to_data(target)


func read_data(data: Dictionary) -> bool:
	var city: Variant = PlainData.read_int(data, "city_id")
	var hex: Variant = PlainData.read_hex(data, "target")
	if city == null or hex == null:
		return false
	city_id = city
	target = hex
	return true
