extends GutTest
## Offering to declare war on an order into closed territory (issue #94).

const SETTINGS_PATH: String = "user://test_war_prompt.cfg"

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int
## B's city, with its land around it.
var _theirs: City
var _main: Node
var _map_view: MapView


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(20).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	var bo: PlayerState = _state.add_player("Bo")
	# So that no hand-over screen comes between.
	bo.ai = true
	_b = bo.id
	CityRules.found(_state, _rules, _a, _at(2, 7))
	_theirs = CityRules.found(_state, _rules, _b, _at(10, 4))
	_state.diplomacy.meet(_a, _b)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_ordering_into_closed_land_asks_in_both_views() -> void:
	for solid: bool in [false, true]:
		before_each()
		var unit: Unit = _add("warrior", _a, _at(7, 4))
		_open(solid)
		_order(unit, _at(9, 4))
		assert_true(_prompt().visible, "3D" if solid else "2D")
		assert_string_contains(_prompt_text(), "Bo")
		assert_false(_state.diplomacy.at_war(_a, _b), "nothing until it is answered")
		assert_eq(unit.position, _at(7, 4))


func test_declaring_war_carries_out_the_move() -> void:
	for solid: bool in [false, true]:
		before_each()
		var unit: Unit = _add("warrior", _a, _at(7, 4))
		_open(solid)
		_order(unit, _at(9, 4))
		_press("Declare war")
		assert_true(_state.diplomacy.at_war(_a, _b))
		assert_eq(unit.position, _at(9, 4), "3D" if solid else "2D")
		assert_false(_prompt().visible)


func test_a_far_order_is_queued_once_war_is_declared() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 4))
	_open()
	_order(unit, _at(9, 4))
	_press("Declare war")
	assert_eq(unit.goal, _at(9, 4))
	assert_eq(unit.position, _at(5, 4), "it has set off")


func test_declining_changes_nothing() -> void:
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(9, 4))
	var before: Dictionary = _state.to_dict()
	_press("Cancel (Esc)")
	assert_false(_prompt().visible)
	assert_eq(_state.to_dict(), before)


func test_escape_declines_and_keys_go_no_further() -> void:
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(9, 4))
	var camera: MapCamera = _main.get_node("MapCamera")
	assert_false(camera.is_processing(), "the keys do not pan behind it")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	get_viewport().push_input(key)
	assert_false(_prompt().visible)
	assert_false(_state.diplomacy.at_war(_a, _b))
	assert_true(camera.is_processing())


func test_their_unit_is_left_for_the_player_to_attack() -> void:
	for type_id: String in ["warrior", "worker"]:
		before_each()
		var unit: Unit = _add("warrior", _a, _at(8, 4))
		_add(type_id, _b, _at(9, 4))
		_open()
		_order(unit, _at(9, 4))
		assert_true(_prompt().visible, type_id)
		_press("Declare war")
		assert_true(_state.diplomacy.at_war(_a, _b))
		assert_eq(unit.position, _at(8, 4), type_id)
		assert_eq(unit.moves_left, 2.0)
		var selection: SelectionController = _main.get("_selection")
		assert_eq(selection.selected_id, unit.id)


func test_their_city_is_left_for_the_player_to_attack() -> void:
	var unit: Unit = _add("warrior", _a, _at(8, 4))
	_open()
	_order(unit, _theirs.position)
	assert_true(_prompt().visible)
	_press("Declare war")
	assert_true(_state.diplomacy.at_war(_a, _b))
	assert_eq(unit.position, _at(8, 4))
	assert_eq(_theirs.health, _rules.combat.city_health, "not attacked")


func test_a_civilian_is_asked_about_empty_land_only() -> void:
	var worker: Unit = _add("worker", _a, _at(7, 4))
	_add("warrior", _b, _at(9, 5))
	_open()
	_order(worker, _theirs.position)
	assert_false(_prompt().visible, "a civilian cannot take a city")
	_order(worker, _at(9, 5))
	assert_false(_prompt().visible, "nor attack")
	_order(worker, _at(9, 4))
	assert_true(_prompt().visible)


func test_no_prompt_where_the_unit_may_go() -> void:
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _b, _a, 0, 30))
	_open()
	_order(unit, _at(9, 4))
	assert_false(_prompt().visible)
	assert_eq(unit.position, _at(9, 4))


func test_no_prompt_for_land_not_known_to_be_owned() -> void:
	_theirs = CityRules.found(_state, _rules, _b, _at(17, 4))
	var unit: Unit = _add("warrior", _a, _at(3, 2))
	_open()
	_order(unit, _at(16, 4))
	assert_false(_prompt().visible)


func test_no_prompt_about_a_player_not_met() -> void:
	_state = _without_meeting()
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(9, 4))
	assert_false(_prompt().visible)


func test_no_prompt_for_ground_it_could_not_enter_at_war() -> void:
	_state.map.get_tile(_at(9, 4)).terrain_id = "mountain"
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(9, 4))
	assert_false(_prompt().visible)


func test_no_prompt_once_the_turn_is_over() -> void:
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_select(unit)
	var other: int = _state.add_player("Cy").id
	assert_gt(other, 0)
	_state.turns.finish(_a)
	_main.call("_refresh")
	_right_click(_at(9, 4))
	assert_false(_prompt().visible)


func test_crossing_closed_land_does_not_ask() -> void:
	# A wall of mountains, with the only gap inside their land.
	for row: int in 9:
		if row != 4:
			_state.map.get_tile(_at(11, row)).terrain_id = "mountain"
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(14, 4))
	assert_false(_prompt().visible)


func test_a_truce_is_explained_instead() -> void:
	_state.diplomacy.make_peace(_a, _b, 7)
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(9, 4))
	assert_false(_prompt().visible)
	var message: Label = _main.get_node("Hud/Error")
	assert_eq(message.text, DeclareWarCommand.held_by_peace(7))


func test_a_queued_move_that_finds_borders_closed_stops_without_asking() -> void:
	for row: int in 9:
		if row != 4:
			_state.map.get_tile(_at(5, row)).terrain_id = "mountain"
	var unit: Unit = _add("warrior", _a, _at(1, 4))
	# So that the turn can be ended.
	_state.cities()[0].queue.append("monument")
	# Knowing the whole wall, so that there is no looking for a way round it.
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored.get_or_add(_a, {}).merge(all)
	_state.memory_of(_a).record(_state, all)
	_open()
	_order(unit, _at(7, 4))
	assert_eq(unit.goal, _at(7, 4))
	_state.claim(_at(5, 4), _b, _theirs.id)
	var selection: SelectionController = _main.get("_selection")
	for turn: int in 3:
		var session: GameSession = _main.get("_session")
		session.submit(EndTurnCommand.create(_a))
		session.play_ai_turn()
	assert_not_null(selection)
	assert_null(unit.goal)
	assert_false(_prompt().visible)


func test_no_prompt_for_melee_across_the_shore() -> void:
	var ship: Unit = _add_ship("trireme", _a, _at(7, 5), 0)
	_add("warrior", _b, _at(9, 4))
	_open()
	_order(ship, _at(9, 4))
	assert_false(_prompt().visible, "a trireme on a soldier ashore")

	before_each()
	var soldier: Unit = _add("warrior", _a, _at(7, 4))
	_add_ship("trireme", _b, _at(9, 5), 0)
	_open()
	_order(soldier, _at(9, 5))
	assert_false(_prompt().visible, "a soldier on a trireme")


func test_a_ranged_ship_is_asked_about_a_soldier_ashore() -> void:
	var ship: Unit = _add_ship("galley", _a, _at(7, 5), 16)
	_add("warrior", _b, _at(9, 4))
	_open()
	_order(ship, _at(9, 4))
	assert_true(_prompt().visible)


func test_the_prompt_is_a_panel_above_the_middle_of_the_screen() -> void:
	var unit: Unit = _add("warrior", _a, _at(7, 4))
	_open()
	_order(unit, _at(9, 4))
	await wait_process_frames(2)
	var panels: Array[Node] = _prompt().find_children("*", "PanelContainer", true, false)
	assert_eq(panels.size(), 1)
	if panels.size() != 1:
		return
	var panel: Rect2 = (panels[0] as Control).get_global_rect()
	var screen: Rect2 = (_prompt() as Control).get_global_rect()
	assert_lt(panel.end.y, screen.get_center().y)
	assert_lt(panel.size.x, screen.size.x / 2.0)
	assert_almost_eq(panel.get_center().x, screen.get_center().x, 1.0)


# Helpers


## The game screen on this state, in 2D or 3D.
func _open(solid: bool = false) -> void:
	for player: int in [_a, _b]:
		Visibility.reveal(_state, _rules, player)
	_main = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	_main.set("settings_path", SETTINGS_PATH)
	add_child_autofree(_main)
	_main.set("_rules", _rules)
	var settings: UserSettings = _main.get("_settings")
	settings.set_on(UserSettings.VIEW_3D, solid)
	var simulation: Simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_main.call("_begin", LocalSession.new(simulation, GameTypes.entities()))
	_map_view = _main.get_node("MapView")


## The same game, between two who have not met.
func _without_meeting() -> GameState:
	var map: GameMap = _state.map
	var fresh: GameState = GameState.new(1)
	fresh.map = map
	_a = fresh.add_player("Ada").id
	var bo: PlayerState = fresh.add_player("Bo")
	bo.ai = true
	_b = bo.id
	CityRules.found(fresh, _rules, _a, _at(2, 7))
	_theirs = CityRules.found(fresh, _rules, _b, _at(10, 4))
	return fresh


func _select(unit: Unit) -> void:
	var selection: SelectionController = _main.get("_selection")
	selection.select_entity(unit.id)


func _order(unit: Unit, hex: Vector2i) -> void:
	_select(unit)
	_right_click(hex)


func _right_click(hex: Vector2i) -> void:
	_map_view.press_order(Vector2.ZERO)
	_map_view.release_order(Vector2.ZERO, hex)


func _prompt() -> Control:
	return _main.get_node("Hud/WarPrompt")


func _prompt_text() -> String:
	var words: PackedStringArray = []
	for label: Node in _prompt().find_children("*", "Label", true, false):
		words.append((label as Label).text)
	return " ".join(words)


func _press(text: String) -> void:
	for button: Node in _prompt().find_children("*", "Button", true, false):
		if (button as Button).text == text:
			(button as Button).pressed.emit()
			return
	fail_test("no button says " + text)


## A ship, on water from (7, 5) to (9, 5).
func _add_ship(id: String, owner: int, hex: Vector2i, ranged: int) -> Unit:
	for column: int in range(7, 10):
		_state.map.get_tile(_at(column, 5)).terrain_id = "water"
	var type: UnitType = _rules.units["warrior"].duplicate(true)
	type.id = id
	type.naval = true
	type.movement = 4
	type.ranged_strength = ranged
	type.attack_range = 2 if ranged > 0 else 0
	type.requires_technology = ""
	_rules.units[id] = type
	return _add(id, owner, hex)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
