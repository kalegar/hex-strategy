extends GutTest
## The screen is told of an AI's command only if the player can tell the
## difference (issue #139).

const ScriptedAi = preload("res://tests/support/scripted_ai.gd")

var _rules: Ruleset
var _state: GameState
var _session: LocalSession
var _ai_player: ScriptedAi
var _human: int
var _ai: int
## What the AI does before it ends its turn, one at a time.
var _script: Array[Command] = []
## For each time the human was told something: the view then, as data.
var _told: Array[Dictionary] = []


func before_each() -> void:
	_rules = TestRules.load()
	_script.clear()
	_told.clear()
	var rows: Array[String] = []
	for row: int in 10:
		rows.append(" ".join(Array(range(30)).map(func(_i: int) -> String: return "G")))
	_state = GameState.new(5)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_human = _state.add_player("Human").id
	var computer: PlayerState = _state.add_player("Computer")
	computer.ai = true
	_ai = computer.id
	_session = LocalSession.new(
		Simulation.new(_state, GameTypes.commands(), _rules), GameTypes.entities()
	)
	_ai_player = ScriptedAi.new()
	_ai_player.only_scripted = true
	_ai_player.script_commands = func(view: GameState, player_id: int) -> Array:
		if not _script.is_empty():
			return [_script.pop_front()]
		var idle: Unit = Orders.waiting_unit(view, player_id)
		if idle != null:
			return [SetOrderCommand.create(player_id, idle.id, Unit.Order.SKIP)]
		return [EndTurnCommand.create(player_id)]
	_session.ai = _ai_player
	_session.events_received.connect(func(player_id: int, _events: Array[GameEvent]) -> void:
		_told.append(_session.get_view(player_id).to_dict())
	)


func test_a_command_out_of_sight_is_not_passed_on() -> void:
	_unit(_human, Vector2i(3, 5))
	var far: Unit = _unit(_ai, Vector2i(25, 5))
	_script = [MoveUnitCommand.create(_ai, far.id, Hex.from_offset(Vector2i(26, 5)))]
	_end_turn()
	assert_eq(_state.turn, 2)
	assert_eq(far.position, Hex.from_offset(Vector2i(26, 5)), "it did move")
	# The human's own end of turn, and the start of the next.
	assert_eq(_told.size(), 2)


func test_a_change_in_sight_is_passed_on() -> void:
	_unit(_human, Vector2i(3, 5))
	var near: Unit = _unit(_ai, Vector2i(5, 5))
	# Fortifying can be seen, but sends the other player no event.
	_script = [SetOrderCommand.create(_ai, near.id, Unit.Order.FORTIFY)]
	_end_turn()
	assert_eq(_told.size(), 3)


func test_an_enemy_leaving_sight_is_passed_on() -> void:
	_unit(_human, Vector2i(3, 5))
	var leaving: Unit = _unit(_ai, Vector2i(5, 5))
	var away: Vector2i = Hex.from_offset(Vector2i(7, 5))
	_script = [MoveUnitCommand.create(_ai, leaving.id, away)]
	_end_turn()
	assert_eq(leaving.position, away)
	assert_eq(_told.size(), 3)
	if _told.size() == 3:
		var seen: Array = _told[1]["entities"].map(func(entity: Dictionary) -> int:
			return int(entity["id"])
		)
		assert_does_not_have(seen, leaving.id)


func test_the_players_own_command_is_always_passed_on() -> void:
	var unit: Unit = _unit(_human, Vector2i(3, 5))
	_unit(_ai, Vector2i(25, 5))
	_session.submit(SetOrderCommand.create(_human, unit.id, Unit.Order.SKIP))
	_session.submit(SetOrderCommand.create(_human, unit.id, Unit.Order.NONE))
	_session.submit(SetOrderCommand.create(_human, unit.id, Unit.Order.SKIP))
	assert_eq(_told.size(), 3)


func test_what_was_last_passed_on_is_never_out_of_date() -> void:
	# The AI plays for itself, close enough to be seen part of the time.
	_ai_player.only_scripted = false
	_ai_player.script_commands = Callable()
	_session.paced = true
	_unit(_human, Vector2i(3, 5))
	CityRules.found(_state, _rules, _human, Hex.from_offset(Vector2i(2, 5)))
	for type_id: String in ["settler", "warrior", "worker", "scout"]:
		var unit: Unit = Unit.create(_rules.units[type_id], _ai, Hex.from_offset(Vector2i(10, 5)))
		_state.add_entity(unit)
	var stale: int = 0
	var steps: int = 0
	for turn: int in 30:
		for city: City in _state.cities():
			if city.owner_id == _human and city.queue.is_empty():
				city.queue.append("granary")
		_end_turn()
		while _session.is_ai_playing():
			_session.advance(0)
			steps += 1
			if _told.back() != _session.get_view(_human).to_dict():
				stale += 1
	assert_eq(stale, 0)
	assert_lt(_told.size() - 30, steps, "some commands went unmentioned")


func _end_turn() -> void:
	TestTurns.skip_units(_state, _human)
	_session.submit(EndTurnCommand.create(_human))


func _unit(owner: int, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units["warrior"], owner, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit
