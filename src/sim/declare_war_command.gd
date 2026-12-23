class_name DeclareWarCommand
extends Command
## Starts a war at once. The sequential turn order applies from the next turn.

var target_id: int


static func create(player: int, target: int) -> DeclareWarCommand:
	var command: DeclareWarCommand = DeclareWarCommand.new()
	command.player_id = player
	command.target_id = target
	return command


func type_name() -> String:
	return "declare_war"


func validate(state: GameState, _rules: Ruleset) -> String:
	if not state.players.has(target_id) or state.players[target_id].eliminated:
		return "No such player"
	if target_id == player_id:
		return "You cannot declare war on yourself"
	if not state.diplomacy.has_met(player_id, target_id):
		return "You have not met that player"
	if state.diplomacy.at_war(player_id, target_id):
		return "You are already at war"
	var truce: int = state.diplomacy.truce_turns(player_id, target_id)
	if truce > 0:
		return held_by_peace(truce)
	return ""


## Why war cannot be declared while peace still holds for this many turns.
static func held_by_peace(turns: int) -> String:
	return "War cannot be declared for %d more %s" % [turns, "turn" if turns == 1 else "turns"]


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	state.diplomacy.declare_war(player_id, target_id)
	return GameEvent.for_each(
		state.players_knowing([player_id, target_id]), "war_declared",
		{"player_id": player_id, "target_id": target_id}
	)


func write_data(data: Dictionary) -> void:
	data["target_id"] = target_id


func read_data(data: Dictionary) -> bool:
	var target: Variant = PlainData.read_int(data, "target_id")
	if target == null:
		return false
	target_id = target
	return true
