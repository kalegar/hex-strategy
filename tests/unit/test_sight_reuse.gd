extends GutTest
## What a player can see is worked out once where nothing can have changed it
## (issue #93).

var _rules: Ruleset
var _state: GameState
var _session: LocalSession
var _human: int
var _ai: int
var _unit: Unit


func before_each() -> void:
	_rules = TestRules.load()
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
	_unit = _stand(_human, Vector2i(5, 5))
	_stand(_ai, Vector2i(20, 5))
	_session = LocalSession.new(
		Simulation.new(_state, GameTypes.commands(), _rules), GameTypes.entities()
	)


func test_a_view_works_out_what_its_player_sees_once() -> void:
	var view: GameState = _session.get_view(_human)
	var before: int = Visibility.times_worked_out
	var first: Dictionary = Visibility.visible_hexes(view, _rules, _human)
	var second: Dictionary = Visibility.visible_hexes(view, _rules, _human)
	assert_eq(Visibility.times_worked_out - before, 1)
	assert_eq(second, first)
	assert_true(second.is_read_only(), "shared, so nobody may change it")


func test_what_is_kept_is_what_would_be_worked_out_afresh() -> void:
	var view: GameState = _session.get_view(_human)
	Visibility.visible_hexes(view, _rules, _human)
	assert_eq(
		Visibility.visible_hexes(view, _rules, _human),
		Visibility.visible_hexes(_state, _rules, _human)
	)


func test_each_player_has_their_own() -> void:
	var view: GameState = _session.get_view(_human)
	var mine: Dictionary = Visibility.visible_hexes(view, _rules, _human)
	assert_ne(Visibility.visible_hexes(view, _rules, _ai), mine)
	assert_eq(Visibility.visible_hexes(view, _rules, _human), mine)


func test_the_game_itself_keeps_nothing() -> void:
	var before: Dictionary = Visibility.visible_hexes(_state, _rules, _human)
	_unit.position = Hex.from_offset(Vector2i(12, 5))
	assert_ne(Visibility.visible_hexes(_state, _rules, _human), before)


func test_a_new_view_after_a_move_sees_from_the_new_place() -> void:
	var old: GameState = _session.get_view(_human)
	var before: Dictionary = Visibility.visible_hexes(old, _rules, _human)
	_session.submit(MoveUnitCommand.create(_human, _unit.id, Hex.from_offset(Vector2i(6, 5))))
	var view: GameState = _session.get_view(_human)
	assert_ne(Visibility.visible_hexes(view, _rules, _human), before)
	assert_eq(
		Visibility.visible_hexes(view, _rules, _human),
		Visibility.visible_hexes(_state, _rules, _human)
	)


func test_telling_the_screen_of_a_command_works_out_nothing_more() -> void:
	var told: Array[GameState] = []
	_session.events_received.connect(func(player_id: int, _events: Array[GameEvent]) -> void:
		told.append(_session.get_view(player_id))
	)
	var before: int = Visibility.times_worked_out
	_session.submit(SetOrderCommand.create(_human, _unit.id, Unit.Order.SKIP))
	# Once for each player, as the command is applied.
	assert_eq(Visibility.times_worked_out - before, 2)
	assert_eq(told.size(), 1)
	assert_eq(
		told[0].to_dict(),
		GameState.from_dict(
			Visibility.view_data(_state, _rules, _human), GameTypes.entities()
		).to_dict()
	)


func test_one_redraw_of_the_screen_works_it_out_once() -> void:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	main.set("settings_path", "user://test_sight_reuse.cfg")
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.call("start_game", ["Ada", "Computer"] as Array[String], [2] as Array[int])
	var selection: SelectionController = main.get("_selection")
	assert_not_null(selection.selected_unit())
	var before: int = Visibility.times_worked_out
	main.call("_refresh")
	# Once to make the view, and once from it.
	assert_eq(Visibility.times_worked_out - before, 2)
	DirAccess.remove_absolute("user://test_sight_reuse.cfg")


func _stand(owner: int, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units["warrior"], owner, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit
