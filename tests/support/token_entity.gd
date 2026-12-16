extends SimEntity
## Test entity holding one number.

var value: int = 0


func type_name() -> String:
	return "test_token"


func write_data(data: Dictionary) -> void:
	data["value"] = value


func read_data(data: Dictionary) -> bool:
	var number: Variant = PlainData.read_int(data, "value")
	if number == null:
		return false
	value = number
	return true
