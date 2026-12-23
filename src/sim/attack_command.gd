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
	var named: Dictionary = describe_hit(hit)
	# Anything of theirs here may be lost, not only what is hit.
	var stood: Array[Unit] = defenders(state, target, defender)
	# Who saw the attack, before it changes what anyone can see.
	var sight: Dictionary[int, Dictionary] = {}
	for player: int in state.living_player_ids():
		sight[player] = Visibility.visible_hexes(state, rules, player)

	# Fighting takes back any offer to stop.
	state.diplomacy.withdraw_offers(player_id, defender)
	var outcome: Dictionary = Combat.resolve(state, rules, unit, target)

	var events: Array[GameEvent] = report(
		state, sight, player_id, defender, origin, target, outcome, harm(state, named, stood, defender)
	)
	if hit is City and outcome["captured"]:
		events.append_array(TradeRoutes.city_captured(state, rules, hit as City, player_id))
	# Losing a city or a settler can end a player, or the game.
	var took_city: bool = hit is City and outcome["captured"]
	var took_settler: bool = stood.any(func(other: Unit) -> bool:
		return other.owner_id != defender and rules.units[other.type_id].founds_cities
	)
	if took_city or took_settler:
		events.append_array(Victory.update(state, rules, defender))
	return events


## What was hit, as told to its owner. Taken before the fight.
static func describe_hit(hit: SimEntity) -> Dictionary:
	if hit is City:
		return {"id": hit.id, "city": (hit as City).name}
	return {"id": hit.id, "unit": (hit as Unit).type_id}


## The defender's units on a hex, to see after the fight what became of them.
static func defenders(state: GameState, hex: Vector2i, defender: int) -> Array[Unit]:
	return state.units_at(hex).filter(
		func(unit: Unit) -> bool: return unit.owner_id == defender
	)


## What the fight did to the defender: what was hit, and the units destroyed or
## captured. Only the defender is told.
static func harm(
	state: GameState, hit: Dictionary, stood: Array[Unit], defender: int
) -> Dictionary:
	var destroyed: Array[Dictionary] = []
	var captured: Array[Dictionary] = []
	for unit: Unit in stood:
		var entry: Dictionary = {"id": unit.id, "unit": unit.type_id}
		if state.get_entity(unit.id) == null:
			destroyed.append(entry)
		elif unit.owner_id != defender:
			captured.append(entry)
	return {"hit": hit, "destroyed_units": destroyed, "captured_units": captured}


## The combat events for each player who should hear of an attack: both sides, and
## anyone who saw the target hex, given what each could see before it happened.
static func report(
	state: GameState, sight: Dictionary[int, Dictionary], attacker: int, defender: int,
	origin: Vector2i, target: Vector2i, outcome: Dictionary, harmed: Dictionary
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
		if player == defender:
			data.merge(harmed.duplicate(true))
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
