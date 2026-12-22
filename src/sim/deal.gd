class_name Deal
extends RefCounted
## An offer standing between two players.

## Tells one offer from another, so that nobody accepts what they have not seen.
var id: int = 0
var from: int
var to: int
## What the offering player gives, and what they ask for.
var gives: Array[DealItem] = []
var asks: Array[DealItem] = []


func _init(offerer: int = 0, other: int = 0) -> void:
	from = offerer
	to = other


func to_dict() -> Dictionary:
	return {
		"id": id, "from": from, "to": to,
		"gives": DealItem.list_to_data(gives), "asks": DealItem.list_to_data(asks),
	}


## The decoded deal, or null if the input is malformed.
static func from_dict(input: Variant) -> Deal:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var data: Dictionary = input
	var number: Variant = PlainData.read_int(data, "id")
	var offerer: Variant = PlainData.read_int(data, "from")
	var other: Variant = PlainData.read_int(data, "to")
	var given: Variant = DealItem.list_from_data(data.get("gives"))
	var asked: Variant = DealItem.list_from_data(data.get("asks"))
	if number == null or offerer == null or other == null or given == null or asked == null:
		return null
	var deal: Deal = Deal.new(offerer, other)
	deal.id = number
	deal.gives = given
	deal.asks = asked
	return deal
