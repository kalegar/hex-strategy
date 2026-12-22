class_name ResearchCommand
extends Command
## Chooses what to research. Any prerequisites still missing are queued first, and
## the new queue replaces the old one.

var technology_id: String


static func create(player: int, technology: String) -> ResearchCommand:
	var command: ResearchCommand = ResearchCommand.new()
	command.player_id = player
	command.technology_id = technology
	return command


func type_name() -> String:
	return "research"


func validate(state: GameState, rules: Ruleset) -> String:
	if not rules.technologies.has(technology_id):
		return "No such technology"
	if not Research.has_city(state, player_id):
		return "Found a city before researching"
	if state.players[player_id].researched.has(technology_id):
		return "%s is already researched" % rules.technologies[technology_id].name
	return ""


func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	player.research_queue = Research.path_to(rules, player, technology_id)
	return [GameEvent.new("research_changed", {"technology_id": technology_id}, player_id)]


func write_data(data: Dictionary) -> void:
	data["technology_id"] = technology_id


func read_data(data: Dictionary) -> bool:
	var technology: Variant = PlainData.read_string(data, "technology_id")
	if technology == null:
		return false
	technology_id = technology
	return true
