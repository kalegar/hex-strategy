extends Command
## Test command: creates a token holding a random roll.

const Token = preload("res://tests/support/token_entity.gd")

var sides: int = 6


func type_name() -> String:
	return "test_roll"


func validate(_state: GameState, _rules: Ruleset) -> String:
	return "" if sides >= 2 else "Too few sides"


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var token: Token = Token.new()
	token.owner_id = player_id
	token.value = state.rng.randi_range(1, sides)
	state.add_entity(token)
	return [GameEvent.new("rolled", {"token_id": token.id, "value": token.value})]


func write_data(data: Dictionary) -> void:
	data["sides"] = sides


func read_data(data: Dictionary) -> bool:
	var value: Variant = PlainData.read_int(data, "sides")
	if value == null:
		return false
	sides = value
	return true
