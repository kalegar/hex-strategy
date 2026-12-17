class_name MakePeaceCommand
extends Command
## Offers peace to a player at war with this one, or accepts the offer they have
## made. A war ends only when both sides have asked for it.

var target_id: int


static func create(player: int, target: int) -> MakePeaceCommand:
	var command: MakePeaceCommand = MakePeaceCommand.new()
	command.player_id = player
	command.target_id = target
	return command


func type_name() -> String:
	return "make_peace"


func validate(state: GameState, _rules: Ruleset) -> String:
	if not state.players.has(target_id) or state.players[target_id].eliminated:
		return "No such player"
	if not state.diplomacy.at_war(player_id, target_id):
		return "You are not at war"
	if state.diplomacy.has_offered(player_id, target_id):
		return "You have already offered peace"
	return ""


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var data: Dictionary = {"player_id": player_id, "target_id": target_id}
	if state.diplomacy.has_offered(target_id, player_id):
		state.diplomacy.make_peace(player_id, target_id)
		return GameEvent.for_each(
			state.players_knowing([player_id, target_id]), "peace_made", data
		)
	state.diplomacy.offer_peace(player_id, target_id)
	return GameEvent.for_each([player_id, target_id], "peace_offered", data)


func write_data(data: Dictionary) -> void:
	data["target_id"] = target_id


func read_data(data: Dictionary) -> bool:
	var target: Variant = PlainData.read_int(data, "target_id")
	if target == null:
		return false
	target_id = target
	return true
