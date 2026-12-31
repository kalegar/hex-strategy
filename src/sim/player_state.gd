class_name PlayerState
extends RefCounted
## One player's part of the game state.

var id: int
var name: String
## What a sentence calls them, where that is shorter than the name. See called().
var short_name: String = ""
## Shared by all of the player's cities.
var gold: int = 0
## Hundredths of a gold earned by trade routes, not yet enough to make one.
var trade_fraction: int = 0
## Turns in a row that upkeep could not be paid. 0 once it is paid again.
var unpaid_turns: int = 0
## All the Culture the player's cities have made. Nothing spends it yet.
var culture: int = 0
## Saved up from the player's buildings. Nothing spends it yet.
var faith: int = 0
## Technologies researched, in the order finished.
var researched: Array[String] = []
## Technologies to research, the current one first. Empty while none is chosen.
var research_queue: Array[String] = []
## Science put into each technology not yet finished.
var research_points: Dictionary[String, int] = {}
## Science not yet put into any technology: left over, or earned with none chosen.
var science_stored: int = 0
## Out of the game.
var eliminated: bool = false
## Played by the computer.
var ai: bool = false
## The ID of the personality an AI player has, or none. Private to it.
var personality: String = ""
## The ID of the civilization the player leads, or none.
var civilization: String = ""
## The ID of that civilization's leader the player is, or none.
var leader: String = ""


func _init(player_id: int = 0, player_name: String = "") -> void:
	id = player_id
	name = player_name


## The name to use in a sentence: "Galand", where `name` is "Elves (Galand)".
func called() -> String:
	return name if short_name.is_empty() else short_name


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "short_name": short_name,
		"gold": gold, "trade_fraction": trade_fraction, "unpaid_turns": unpaid_turns,
		"culture": culture, "faith": faith,
		"eliminated": eliminated, "ai": ai, "personality": personality,
		"civilization": civilization, "leader": leader,
		"researched": researched.duplicate(),
		"research_queue": research_queue.duplicate(),
		"research_points": research_points.duplicate(), "science_stored": science_stored,
	}


## The decoded player, or null if the input is malformed.
static func from_dict(input: Variant) -> PlayerState:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var player_id: Variant = PlainData.read_int(dictionary, "id")
	var player_name: Variant = PlainData.read_string(dictionary, "name")
	var treasury: Variant = PlainData.read_int(dictionary, "gold")
	var unpaid: Variant = PlainData.read_int(dictionary, "unpaid_turns")
	var out: Variant = dictionary.get("eliminated")
	if player_id == null or player_name == null or treasury == null or unpaid == null \
			or typeof(out) != TYPE_BOOL:
		return null
	var id_number: int = player_id
	var name_string: String = player_name
	var player: PlayerState = PlayerState.new(id_number, name_string)
	player.gold = treasury
	# Missing from saves made before names had a short form.
	var short: Variant = dictionary.get("short_name", "")
	if typeof(short) != TYPE_STRING:
		return null
	player.short_name = short
	var fraction: Variant = PlainData.read_int(dictionary, "trade_fraction")
	if fraction == null:
		return null
	player.trade_fraction = fraction
	player.unpaid_turns = unpaid
	player.eliminated = out
	# Missing from saves made before there were AI players.
	var computer: Variant = dictionary.get("ai", false)
	if typeof(computer) != TYPE_BOOL:
		return null
	player.ai = computer
	# Missing from saves made before AI players had personalities.
	var character: Variant = dictionary.get("personality", "")
	if typeof(character) != TYPE_STRING:
		return null
	player.personality = character
	# Missing from saves made before there were civilizations.
	var people: Variant = dictionary.get("civilization", "")
	if typeof(people) != TYPE_STRING:
		return null
	player.civilization = people
	# Missing from saves made before there were leaders.
	var head: Variant = dictionary.get("leader", "")
	if typeof(head) != TYPE_STRING:
		return null
	player.leader = head
	# Missing from saves made before there was Culture.
	var made: Variant = PlainData.to_int_or_null(dictionary.get("culture", 0))
	if made == null:
		return null
	player.culture = made
	# Likewise from before there was Faith.
	var saved: Variant = PlainData.to_int_or_null(dictionary.get("faith", 0))
	if saved == null:
		return null
	player.faith = saved
	return player if player._read_research(dictionary) else null


func _read_research(dictionary: Dictionary) -> bool:
	var stored: Variant = PlainData.read_int(dictionary, "science_stored")
	var done: Variant = PlainData.read_array(dictionary, "researched")
	var queued: Variant = PlainData.read_array(dictionary, "research_queue")
	var points: Variant = PlainData.read_dictionary(dictionary, "research_points")
	if stored == null or done == null or queued == null or points == null:
		return false
	science_stored = stored
	for entry: Array in [[done, researched], [queued, research_queue]]:
		var inputs: Array = entry[0]
		var list: Array = entry[1]
		for input: Variant in inputs:
			if typeof(input) != TYPE_STRING:
				return false
			list.append(input)
	var saved: Dictionary = points
	for key: Variant in saved:
		var amount: Variant = PlainData.to_int_or_null(saved[key])
		if typeof(key) != TYPE_STRING or amount == null:
			return false
		var technology: String = key
		research_points[technology] = amount
	return true
