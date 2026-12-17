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
	var hit_unit: Unit = hit as Unit
	# Taking either of these can end a player, or the game.
	var decisive: bool = hit is City or (hit_unit != null and rules.units[hit_unit.type_id].founds_cities)
	# Who saw the attack, before it changes what anyone can see.
	var sight: Dictionary[int, Dictionary] = {}
	for player: int in state.living_player_ids():
		sight[player] = Visibility.visible_hexes(state, rules, player)

	# Fighting takes back any offer to stop.
	state.diplomacy.withdraw_offers(player_id, defender)
	var outcome: Dictionary = Combat.resolve(state, rules, unit, target)

	var events: Array[GameEvent] = []
	for player: int in sight:
		var involved: bool = player == player_id or player == defender
		if not involved and not sight[player].has(target):
			continue
		var data: Dictionary = outcome.duplicate()
		# An attacker the player has not met stays unnamed.
		var knows: bool = involved or state.diplomacy.has_met(player, player_id)
		data["attacker"] = player_id if knows else 0
		data["to"] = PlainData.hex_to_data(target)
		# A ranged attacker out of sight stays unknown.
		if sight[player].has(origin):
			data["from"] = PlainData.hex_to_data(origin)
		events.append(GameEvent.new("combat", data, player))
	if decisive and outcome["captured"]:
		events.append_array(Victory.update(state, rules, defender))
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
