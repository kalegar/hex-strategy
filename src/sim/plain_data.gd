class_name PlainData
## Checks and reads for data that crosses a save file or the network.
##
## Plain data is null, bool, int, finite float, String, Array, and Dictionary with
## String keys. It survives a JSON round trip, apart from two limits: JSON returns
## every number as a float, and only whole numbers up to 2^53 are exact.
##
## Decoded data is untrusted. The read functions return null for a missing or
## wrongly typed value, so a decoder can reject the whole message.

## Largest whole number a JSON float holds exactly.
const MAX_SAFE_INT: int = 9007199254740991


static func is_plain(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return true
		TYPE_INT:
			var number: int = value
			return number >= -MAX_SAFE_INT and number <= MAX_SAFE_INT
		TYPE_FLOAT:
			var number: float = value
			return is_finite(number)
		TYPE_ARRAY:
			var array: Array = value
			return array.all(is_plain)
		TYPE_DICTIONARY:
			var dictionary: Dictionary = value
			for key: Variant in dictionary:
				if typeof(key) != TYPE_STRING or not is_plain(dictionary[key]):
					return false
			return true
	return false


## An int, or null. Accepts a whole float, as produced by JSON.
static func read_int(data: Dictionary, key: String) -> Variant:
	return to_int_or_null(data.get(key))


static func to_int_or_null(value: Variant) -> Variant:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return null
	var number: float = value
	if not is_finite(number) or number != floorf(number) or absf(number) > MAX_SAFE_INT:
		return null
	return int(value)


## A finite float, or null.
static func read_number(data: Dictionary, key: String) -> Variant:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return null
	var number: float = value
	if is_finite(number):
		return number
	return null


static func read_string(data: Dictionary, key: String) -> Variant:
	var value: Variant = data.get(key)
	return value if typeof(value) == TYPE_STRING else null


static func read_array(data: Dictionary, key: String) -> Variant:
	var value: Variant = data.get(key)
	return value if typeof(value) == TYPE_ARRAY else null


static func read_dictionary(data: Dictionary, key: String) -> Variant:
	var value: Variant = data.get(key)
	return value if typeof(value) == TYPE_DICTIONARY else null


static func hex_to_data(hex: Vector2i) -> Array[int]:
	return [hex.x, hex.y]


## A Vector2i, or null.
static func read_hex(data: Dictionary, key: String) -> Variant:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_ARRAY:
		return null
	var pair: Array = value
	if pair.size() != 2:
		return null
	var q: Variant = to_int_or_null(pair[0])
	var r: Variant = to_int_or_null(pair[1])
	if q == null or r == null:
		return null
	var hex_q: int = q
	var hex_r: int = r
	return Vector2i(hex_q, hex_r)
