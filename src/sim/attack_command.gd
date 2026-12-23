class_name AttackCommand
extends Command
## A unit attacks a unit or city on a hex.

var unit_id: int
var target: Vector2i


static func create(player: int, unit: int, hex: Vector2i) -> AttackCommand:
	var command: AttackCommand = AttackCommand.new()
	command.player_id = player
	command.unit_id = unit
	command.target = hex
	return command


func type_name() -> String:
	return "attack"


func validate(state: GameState, rules: Ruleset) -> String:
	var unit: Unit = state.get_entity(unit_id) as Unit
	if unit == null or unit.owner_id != player_id:
		return "No such unit"
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, player_id)
	return Combat.check(state, rules, unit, target, visible)


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var unit: Unit = state.get_entity(unit_id) as Unit
	var origin: Vector2i = unit.position
	var hit: SimEntity = Combat.target_at(state, rules, target)
	var defender: int = hit.owner_id
	# Any settler here may be taken, even when something else is hit.
	var settlers: Array[Unit] = state.units_at(target).filter(
		func(other: Unit) -> bool:
			return other.owner_id == defender and rules.units[other.type_id].founds_cities
	)
	# Who saw the attack, before it changes what anyone can see.
	var sight: Dictionary[int, Dictionary] = {}
	for player: int in state.living_player_ids():
		sight[player] = Visibility.visible_hexes(state, rules, player)

	# Fighting takes back any offer to stop.
	state.diplomacy.withdraw_offers(player_id, defender)
	var outcome: Dictionary = Combat.resolve(state, rules, unit, target)

	var events: Array[GameEvent] = report(state, sight, player_id, defender, origin, target, outcome)
	if hit is City and outcome["captured"]:
		events.append_array(TradeRoutes.city_captured(state, rules, hit as City, player_id))
	# Losing a city or a settler can end a player, or the game.
	var took_city: bool = hit is City and outcome["captured"]
	if took_city or settlers.any(func(other: Unit) -> bool: return other.owner_id != defender):
		events.append_array(Victory.update(state, rules, defender))
	return events


## The combat events for each player who should hear of an attack: both sides, and
## anyone who saw the target hex, given what each could see before it happened.
static func report(
	state: GameState, sight: Dictionary[int, Dictionary], attacker: int, defender: int,
	origin: Vector2i, target: Vector2i, outcome: Dictionary
) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: int in sight:
		var involved: bool = player == attacker or player == defender
		if not involved and not sight[player].has(target):
			continue
		var data: Dictionary = outcome.duplicate()
		# An attacker the player has not met stays unnamed.
		var knows: bool = involved or state.diplomacy.has_met(player, attacker)
		data["attacker"] = attacker if knows else 0
		data["to"] = PlainData.hex_to_data(target)
		# A ranged attacker out of sight stays unknown.
		if sight[player].has(origin):
			data["from"] = PlainData.hex_to_data(origin)
		events.append(GameEvent.new("combat", data, player))
	return events


func write_data(data: Dictionary) -> void:
	data["unit_id"] = unit_id
	data["target"] = PlainData.hex_to_data(target)


func read_data(data: Dictionary) -> bool:
	var unit: Variant = PlainData.read_int(data, "unit_id")
	var hex: Variant = PlainData.read_hex(data, "target")
	if unit == null or hex == null:
		return false
	unit_id = unit
	target = hex
	return true
