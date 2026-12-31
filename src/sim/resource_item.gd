class_name ResourceItem
extends DealItem
## An amount of a strategic resource, for as long as the agreement lasts.

var resource_id: String
var amount: int


func _init(id: String = "", count: int = 1) -> void:
	resource_id = id
	amount = count


func type_name() -> String:
	return "resource"


func key() -> String:
	return "resource:" + resource_id


func label(_state: GameState) -> String:
	return "%s: %d" % [resource_id.capitalize(), amount]


func has_amount() -> bool:
	return true


func fits(_state: GameState, rules: Ruleset) -> bool:
	var type: ResourceType = rules.terrain.resources.get(resource_id)
	return type != null and type.kind == ResourceType.Kind.STRATEGIC and amount > 0


## What the giver has is private, so it is not judged here.
func public_problem(_state: GameState, rules: Ruleset, _giver: int, _receiver: int) -> String:
	var type: ResourceType = rules.terrain.resources.get(resource_id)
	if type == null or type.kind != ResourceType.Kind.STRATEGIC:
		return "No such resource"
	return "" if amount > 0 else "The amount must be more than 0"


func problem(state: GameState, rules: Ruleset, giver: int, receiver: int) -> String:
	var shared: String = public_problem(state, rules, giver, receiver)
	if not shared.is_empty():
		return shared
	if amount > Resources.spare(state, rules, giver, resource_id):
		return "Not enough spare %s" % resource_id.capitalize()
	return ""


func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void:
	state.diplomacy.add_agreement(Agreement.new(
		Agreement.RESOURCE_PREFIX + resource_id, giver, receiver, amount, rules.trade.duration, paid_for
	))


func options(_state: GameState, rules: Ruleset, _giver: int) -> Array[DealItem]:
	var result: Array[DealItem] = []
	for id: String in rules.terrain.resources:
		if rules.terrain.resources[id].kind == ResourceType.Kind.STRATEGIC:
			result.append(ResourceItem.new(id))
	return result


func write_data(data: Dictionary) -> void:
	data["resource_id"] = resource_id
	data["amount"] = amount


func read_data(data: Dictionary) -> bool:
	var id: Variant = PlainData.read_string(data, "resource_id")
	var count: Variant = PlainData.read_int(data, "amount")
	if id == null or count == null:
		return false
	resource_id = id
	amount = count
	return true
