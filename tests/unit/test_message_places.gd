extends GutTest
## Clicking a message takes the camera to the place it is about (issue #147).

const SETTINGS_PATH: String = "user://test_messages.cfg"

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int
var _main: Node
var _label: Label
var _camera: MapCamera
var _map_view: MapView


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 40:
		rows.append("G ".repeat(60).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	var other: PlayerState = _state.add_player("Bo")
	other.ai = true
	_b = other.id
	_state.diplomacy.meet(_a, _b)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_each_attacker_has_a_line_leading_to_what_was_hit() -> void:
	var reports: Array[Dictionary] = [
		_attack(_b, _at(10, 10), _at(40, 30)), _attack(_b, _at(12, 10)), _attack(3, _at(30, 20)),
		_attack(_b, _at(10, 10)),
	]
	var lines: Array[MessageLine] = AttackReport.lines(reports, _rules, {_b: "Bo", 3: "Cy"})
	assert_eq(lines.size(), 2)
	# Not where it was fired from.
	assert_eq(lines[0].places, [_at(10, 10), _at(12, 10)] as Array[Vector2i])
	assert_eq(lines[1].places, [_at(30, 20)] as Array[Vector2i])


func test_clicking_a_line_goes_to_its_place_in_both_views() -> void:
	for solid: bool in [false, true]:
		before_each()
		var city: City = CityRules.found(_state, _rules, _a, _at(40, 25))
		_open(solid)
		await _hear([
			GameEvent.new("combat", _attack(_b, _at(15, 12), _at(50, 30)), _a),
			GameEvent.new("city_starved", {"city_id": city.id, "city": city.name}, _a),
		])
		_click(_line_of("lost a citizen"))
		assert_eq(_camera.position, _pixel(city.position), "3D" if solid else "2D")
		_click(_line_of("attacked"))
		assert_eq(_camera.position, _pixel(_at(15, 12)))


func test_repeated_clicks_reach_every_place_of_a_line() -> void:
	_open(false)
	await _hear([
		GameEvent.new("combat", _attack(_b, _at(15, 12)), _a),
		GameEvent.new("combat", _attack(_b, _at(45, 28)), _a),
	])
	var seen: Array[Vector2] = []
	for i: int in 3:
		_click(0)
		seen.append(_camera.position)
	assert_eq(seen, [_pixel(_at(15, 12)), _pixel(_at(45, 28)), _pixel(_at(15, 12))] as Array[Vector2])


func test_a_unit_that_stopped_short_can_be_found() -> void:
	var unit: Unit = _state.add_entity(Unit.create(_rules.units["warrior"], _a, _at(33, 22))) as Unit
	_open(false)
	await _hear([GameEvent.new("queue_blocked", {"unit_id": unit.id}, _a)])
	_camera.position = _pixel(_at(10, 10))
	_click(0)
	assert_eq(_camera.position, _pixel(unit.position))


func test_only_lines_with_a_place_take_clicks() -> void:
	_open(false)
	await _hear([GameEvent.new("upkeep_unpaid", {"turns": 1}, _a)])
	assert_ne(_label.text, "")
	assert_false(_label._has_point(_label.line_rect(0).get_center()), "no place")
	await _hear([GameEvent.new("combat", _attack(_b, _at(15, 12)), _a)])
	var line: int = _line_of("attacked")
	assert_true(_label._has_point(_label.line_rect(line).get_center()))
	assert_false(_label._has_point(Vector2(_label.size.x - 2.0, 4.0)), "beside the words")
	# Anything else put there leads nowhere.
	_label.text = "Saved 'x'"
	assert_false(_label._has_point(_label.line_rect(0).get_center()))


func test_the_events_say_where_they_happened() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(20, 20))
	city.population = 3
	city.food_stored = 0
	city.worked.clear()
	var events: Array[GameEvent] = []
	_rules.city.food_per_citizen = 50
	events.append_array(CityRules.process_turn(_state, _rules, city))
	var starved: Array = events.filter(func(e: GameEvent) -> bool: return e.type == "city_starved")
	assert_eq(starved.size(), 1)
	assert_eq(starved[0].data.get("city_id"), city.id)


# Helpers


func _attack(attacker: int, to: Vector2i, from: Vector2i = Vector2i.ZERO) -> Dictionary:
	var data: Dictionary = {
		"attacker": attacker, "to": PlainData.hex_to_data(to), "dealt": 5, "taken": 0,
		"destroyed": false, "lost": false, "captured": false,
		"hit": {"id": 900 + to.x, "unit": "warrior"}, "destroyed_units": [], "captured_units": [],
	}
	if from != Vector2i.ZERO:
		data["from"] = PlainData.hex_to_data(from)
	return data


func _open(solid: bool) -> void:
	Visibility.reveal(_state, _rules, _a)
	_main = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	_main.set("settings_path", SETTINGS_PATH)
	add_child_autofree(_main)
	_main.set("_rules", _rules)
	var settings: UserSettings = _main.get("_settings")
	settings.set_on(UserSettings.VIEW_3D, solid)
	settings.set_on(UserSettings.AUTO_FOCUS, false)
	var simulation: Simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_main.call("_begin", LocalSession.new(simulation, GameTypes.entities()))
	_label = _main.get_node("Hud/Error")
	_camera = _main.get_node("MapCamera")
	_map_view = _main.get_node("MapView")


func _hear(events: Array[GameEvent]) -> void:
	_main.call("_on_events_received", _a, events)
	# The label takes a frame to grow with its lines.
	await wait_process_frames(2)


func _line_of(words: String) -> int:
	var lines: PackedStringArray = _label.text.split("\n")
	for i: int in lines.size():
		if lines[i].contains(words):
			return i
	fail_test("No line says " + words)
	return 0


func _click(line: int) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = _label.line_rect(line).get_center()
	assert_true(_label._has_point(click.position))
	_label._gui_input(click)


func _pixel(hex: Vector2i) -> Vector2:
	return _map_view.to_global(_map_view.layout.hex_to_pixel(hex))


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
