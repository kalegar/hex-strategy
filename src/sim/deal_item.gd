@abstract
class_name DealItem
extends RefCounted
## One thing that changes hands in a deal. A new kind is a new script registered
## in GameTypes; the deal rules and the trade dialog work from these methods.

## Whether the other side of the deal gives something for this. Set as a deal is
## carried out, and not saved.
var paid_for: bool = false


## Stable name used in saved and transmitted data.
@abstract func type_name() -> String


## A short description, for a player looking at this state.
@abstract func label(state: GameState) -> String


## Why the item cannot be offered or asked for, judged only on what both sides may
## know, so that asking gives nothing away. Empty if it can.
@abstract func public_problem(
	state: GameState, rules: Ruleset, giver: int, receiver: int
) -> String


## Why the giver cannot hand it over, including what only they know.
func problem(state: GameState, rules: Ruleset, giver: int, receiver: int) -> String:
	return public_problem(state, rules, giver, receiver)


## Why it cannot go along with the rest of what its giver hands over in the same
## deal, which `side` lists, itself included. Empty if it can.
func side_problem(_state: GameState, _giver: int, _side: Array[DealItem]) -> String:
	return ""


## Why the giver cannot hand over everything on their side of a deal, or empty.
static func problem_with_side(
	state: GameState, rules: Ruleset, giver: int, receiver: int, side: Array[DealItem]
) -> String:
	for item: DealItem in side:
		var error: String = item.problem(state, rules, giver, receiver)
		if error.is_empty():
			error = item.side_problem(state, giver, side)
		if not error.is_empty():
			return error
	return ""


## Hands it over. Only called once each side has passed `problem_with_side`.
@abstract func apply(state: GameState, rules: Ruleset, giver: int, receiver: int) -> void


## The items of this kind the dialog can list for a giver.
@abstract func options(state: GameState, rules: Ruleset, giver: int) -> Array[DealItem]


## Whether what it names exists and its amount makes sense, so that a saved
## offer holding it can be played.
func fits(_state: GameState, _rules: Ruleset) -> bool:
	return true


## Items with the same key cannot both be on one side of a deal.
func key() -> String:
	return type_name()


## Whether it must be on both sides of a deal or neither.
func is_mutual() -> bool:
	return false


## Whether the player chooses an amount.
func has_amount() -> bool:
	return false


## Fills in what the item needs to be described to someone who cannot see it.
func describe_from(_state: GameState) -> void:
	pass


func write_data(_data: Dictionary) -> void:
	pass


func read_data(_data: Dictionary) -> bool:
	return true


func to_dict() -> Dictionary:
	var data: Dictionary = {"type": type_name()}
	write_data(data)
	return data


static func list_to_data(items: Array[DealItem]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: DealItem in items:
		result.append(item.to_dict())
	return result


## The decoded items, or null if the input is malformed.
static func list_from_data(input: Variant) -> Variant:
	if typeof(input) != TYPE_ARRAY:
		return null
	var types: TypeRegistry = GameTypes.deal_items()
	var result: Array[DealItem] = []
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_DICTIONARY:
			return null
		var entry: Dictionary = entry_input
		var kind: Variant = PlainData.read_string(entry, "type")
		if kind == null:
			return null
		var type_string: String = kind
		var item: DealItem = types.create(type_string) as DealItem
		if item == null or not item.read_data(entry):
			return null
		result.append(item)
	return result
