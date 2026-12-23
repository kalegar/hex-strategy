class_name Agreement
extends RefCounted
## Something one player gives another for a number of turns.

const OPEN_BORDERS: String = "open_borders"
const GOLD_PER_TURN: String = "gold_per_turn"
## Followed by the resource ID, so that each resource is ended on its own.
const RESOURCE_PREFIX: String = "resource:"

var kind: String
## The player giving: whose borders are open, or who pays.
var from: int
var to: int
## Gold a turn, or how much of the resource, or 0.
var amount: int
var turns_left: int
## Whether the receiver gave something for it.
var paid: bool = false


func _init(
	agreement_kind: String = OPEN_BORDERS, giver: int = 0, receiver: int = 0, gold: int = 0,
	turns: int = 0, was_paid: bool = false
) -> void:
	kind = agreement_kind
	from = giver
	to = receiver
	amount = gold
	turns_left = turns
	paid = was_paid


func to_dict() -> Dictionary:
	return {
		"kind": kind, "from": from, "to": to, "amount": amount, "turns_left": turns_left,
		"paid": paid,
	}


## The decoded agreement, or null if the input is malformed.
static func from_dict(input: Variant) -> Agreement:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var data: Dictionary = input
	var agreement_kind: Variant = PlainData.read_string(data, "kind")
	var giver: Variant = PlainData.read_int(data, "from")
	var receiver: Variant = PlainData.read_int(data, "to")
	var gold: Variant = PlainData.read_int(data, "amount")
	var turns: Variant = PlainData.read_int(data, "turns_left")
	# Older saves do not say.
	var was_paid: Variant = data.get("paid", false)
	if typeof(was_paid) != TYPE_BOOL or agreement_kind == null or giver == null or receiver == null or gold == null \
			or turns == null:
		return null
	var kind_name: String = agreement_kind
	if kind_name not in [OPEN_BORDERS, GOLD_PER_TURN] and not kind_name.begins_with(RESOURCE_PREFIX):
		return null
	return Agreement.new(agreement_kind, giver, receiver, gold, turns, was_paid)
