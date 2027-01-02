extends GutTest
## AI players make war and peace with each other (issue #156).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(24).strip_edges())
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("One").ai = true
	_state.add_player("Two").ai = true
	# Somebody has to be a person, or no AI is played.
	_state.add_player("Human")
	_city(1, 2, 4)
	_city(2, 20, 4)
	_city(3, 11, 0)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())


func test_an_ai_declares_war_on_another_by_the_same_rule() -> void:
	_rules.ai.starts_wars = true
	_rules.ai.war_turn = 1
	_rules.ai.war_min_soldiers = 1
	_rules.ai.war_strength_percent = 100
	_state.diplomacy.meet(1, 2)
	for row: int in 6:
		_unit(1, "warrior", 1, row)
	_see_all()
	var against_ai: Array = _declarations()
	_state.players[2].ai = false
	assert_eq(_declarations(), against_ai)
	assert_eq(against_ai, [2])


func test_an_outmatched_ai_offers_another_ai_peace() -> void:
	_outmatch_one()
	_state.turn = 5
	var offers: Array[Command] = AiPeace.offers(_view(1), _rules, 1)
	assert_eq(offers.size(), 1)


func test_two_ais_can_agree() -> void:
	_state.diplomacy.declare_war(1, 2)
	# Both have had enough.
	_state.diplomacy.add_war_score(1, 2, -1000, 100)
	_state.diplomacy.add_war_score(2, 1, -1000, 100)
	_state.turn = 5
	_play_to_the_human()
	assert_false(_state.diplomacy.at_war(1, 2))


func test_a_refused_offer_waits_for_the_next_turn_for_offers() -> void:
	_outmatch_one()
	_state.turn = 5
	_play_to_the_human()
	assert_true(_state.diplomacy.at_war(1, 2), "the stronger one wants paying")
	assert_eq(_offers_made(), 1)
	# As it was when the offer was made.
	_state.turn = 5
	assert_eq(AiPeace.offers(_view(1), _rules, 1).size(), 0, "not again this turn")
	_state.turn = 10
	assert_eq(AiPeace.offers(_view(1), _rules, 1).size(), 1)


func test_when_an_offer_was_made_is_saved_and_only_its_maker_is_told() -> void:
	_outmatch_one()
	_state.turn = 5
	_play_to_the_human()
	var loaded: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	assert_eq(loaded.diplomacy.call("offered_on", 1, 2), 5)
	assert_eq(loaded.diplomacy.call("offered_on", 2, 1), 0)
	assert_eq(_view(1).diplomacy.call("offered_on", 1, 2), 5)
	assert_eq(_view(2).diplomacy.call("offered_on", 1, 2), 0)


func test_the_same_game_gives_the_same_actions_after_saving_and_loading() -> void:
	_outmatch_one()
	_state.turn = 4
	var saved: Dictionary = _state.to_dict()
	var first: Array = _actions(GameState.from_dict(saved, GameTypes.entities()))
	var again: Array = _actions(GameState.from_dict(saved, GameTypes.entities()))
	assert_eq(again, first)
	assert_true(first.any(
		func(command: Dictionary) -> bool: return command["type"] == "offer_deal"
	))


# Helpers


func _city(owner: int, column: int, row: int) -> City:
	var city: City = CityRules.found(_state, _rules, owner, _at(column, row))
	city.queue.append("warrior")
	return city


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, _at(column, row))) as Unit


## At war, with the second far the stronger, and each knowing it.
func _outmatch_one() -> void:
	_state.diplomacy.declare_war(1, 2)
	for row: int in 8:
		_unit(2, "warrior", 22, row)
	_see_all()
	for i: int in 8:
		var seen: Sighting = Sighting.new(100 + i, 2, "warrior", 100, _at(22, i), _state.turn)
		seen.in_sight = false
		_state.sightings_of(1)[100 + i] = seen


func _see_all() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	for player: int in [1, 2]:
		_state.explored.get_or_add(player, {}).merge(all)
		_state.memory_of(player).record(_state, all)


func _view(player: int) -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, player), GameTypes.entities())


## Whom the first AI would declare war on.
func _declarations() -> Array:
	return AiWar.declaration(_view(1), _rules, 1).map(
		func(command: DeclareWarCommand) -> int: return command.target_id
	)


## Ends the human's turn, and lets both AIs take theirs, which follows it.
func _play_to_the_human() -> void:
	assert_eq(TestTurns.end(_simulation, 3).error, "")
	_session.play_ai_turn()


func _offers_made() -> int:
	return _simulation.command_log.filter(
		func(command: Dictionary) -> bool: return command["type"] == "offer_deal"
	).size()


## What the AIs do from this state over a few turns.
func _actions(state: GameState) -> Array:
	var simulation: Simulation = Simulation.new(state, GameTypes.commands(), _rules)
	var session: LocalSession = LocalSession.new(simulation, GameTypes.entities())
	for i: int in 3:
		session.play_ai_turn()
		if state.turns.can_act(3):
			TestTurns.end(simulation, 3)
	return simulation.command_log


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
