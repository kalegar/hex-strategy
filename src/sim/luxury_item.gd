class_name LuxuryItem
extends DealItem
## One copy of a luxury resource, for as long as the agreement lasts.

var resource_id: String


func _init(id: String = "") -> void:
	resource_id = id


func type_name() -> String:
	return "luxury"


func key() -> String:
	return "luxury:" + resource_id


## Marked, because Gold the luxury is not gold the money.
func label(_state: GameState) -> String:
	return "%s (luxury)" % resource_id.capitalize()


func fits(_state: GameState, rules: Ruleset) -> bool:
	var type: ResourceType = rules.terrain.resources.get(resource_id)
	return type != null and type.kind == ResourceType.Kind.LUXURY


## What the giver has is private. What they already give the receiver is not.
func public_problem(state: GameState, rules: Ruleset, giver: int, receiver: int) -> String:
	var type: ResourceType = rules.terrain.resources.get(resource_id)
	if type == null or type.kind != ResourceType.Kind.LUXURY:
		return "No such luxury"
	for agreement: Agreement in state.diplomacy.agreements_between(giver, receiver):
		if agreement.from == giver and agreement.kind == Agreement.RESOURCE_PREFIX + resource_id:
			return "%s is already being given" % type.name
	return ""


func problem(state: GameState, rules: Ruleset, giver: int, receiver: int) -> String:
	var shared: String = public_problem(state, rules, giver, receiver)
	if not shared.is_empty():
		return shared
	if Resources.spare(state, rules, giver, resource_id) < 1:
		return "No spare %s" % resource_id.capitalize()
	return ""


func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void:
	state.diplomacy.add_agreement(Agreement.new(
		Agreement.RESOURCE_PREFIX + resource_id, giver, receiver, 1, rules.trade.duration, paid_for
	))


func options(_state: GameState, rules: Ruleset, _giver: int) -> Array[DealItem]:
	var result: Array[DealItem] = []
	for id: String in rules.terrain.resources:
		if rules.terrain.resources[id].kind == ResourceType.Kind.LUXURY:
			result.append(LuxuryItem.new(id))
	return result


func write_data(data: Dictionary) -> void:
	data["resource_id"] = resource_id


func read_data(data: Dictionary) -> bool:
	var id: Variant = PlainData.read_string(data, "resource_id")
	if id == null:
		return false
	resource_id = id
	return true
