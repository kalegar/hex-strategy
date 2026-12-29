extends GutTest
## A move is previewed only while the right button is held, and ordered when it is
## let go (issue #137).

var _rules: Ruleset
var _state: GameState
var _session: LocalSession
var _map_view: MapView
var _controller: SelectionController
var _a: int
var _b: int
var _unit: Unit


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append(" ".join(Array(range(20)).map(func(_i: int) -> String: return "G")))
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water", "M": "mountain"},
		"features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_unit = _add("warrior", _a, _at(2, 4))


# What shows when

func test_hovering_alone_previews_no_move() -> void:
	_open()
	for hex: Vector2i in [_at(3, 4), _at(12, 4)]:
		_hover(hex)
		assert_eq(_map_view.path_shown().size(), 0)
		assert_eq(_map_view.turns_shown, 0)


func test_holding_previews_the_way_to_the_hex_under_the_mouse() -> void:
	_open()
	_hover(_at(3, 4))
	_press()
	assert_eq(_map_view.path_shown().back(), _at(3, 4), "shown as soon as it is held")
	assert_eq(_map_view.turns_shown, 0, "within reach")
	_hover(_at(12, 4))
	assert_eq(_map_view.path_shown().front(), _unit.position)
	assert_eq(_map_view.path_shown().back(), _at(12, 4))
	assert_eq(_map_view.turns_shown, Movement.turns_to(_state, _rules, _unit, _at(12, 4)))


func test_letting_go_moves_there_and_ends_the_preview() -> void:
	_open()
	_press()
	_hover(_at(3, 4))
	_release(_at(3, 4))
	assert_eq(_unit.position, _at(3, 4))
	_hover(_at(4, 4))
	assert_eq(_map_view.path_shown().size(), 0)
	assert_false(_map_view.aiming)


func test_letting_go_beyond_reach_queues_the_move_and_its_route_stays() -> void:
	_open()
	_press()
	_hover(_at(12, 4))
	_release(_at(12, 4))
	assert_eq(_unit.goal, _at(12, 4))
	_hover(_at(1, 1))
	assert_eq(_map_view.path_shown().size(), 0)
	assert_eq(_map_view.turns_shown, 0)
	assert_eq(_map_view.queued_path.back(), _at(12, 4), "shown without holding")


func test_a_drag_to_the_hex_still_orders() -> void:
	_open()
	_map_view.press_order(Vector2.ZERO)
	_map_view.release_order(Vector2(300.0, 0.0), _at(3, 4))
	assert_eq(_unit.position, _at(3, 4))


# Giving it up

func test_letting_go_off_the_map_orders_nothing() -> void:
	_open()
	_press()
	_hover(_at(3, 4))
	_map_view.release_order(Vector2.ZERO, null)
	assert_eq(_unit.position, _at(2, 4))
	assert_eq(_map_view.path_shown().size(), 0)


func test_escape_gives_up_the_aim_and_keeps_the_unit_selected() -> void:
	_open()
	_press()
	_hover(_at(3, 4))
	var escape: InputEventAction = InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	get_viewport().push_input(escape)
	assert_eq(_map_view.path_shown().size(), 0)
	assert_eq(_controller.selected_id, _unit.id)
	_release(_at(3, 4))
	assert_eq(_unit.position, _at(2, 4))


func test_a_release_that_was_missed_is_noticed_as_the_mouse_moves() -> void:
	_open()
	_press()
	_hover(_at(3, 4))
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.button_mask = 0
	get_viewport().push_input(motion)
	assert_false(_map_view.aiming)
	assert_eq(_map_view.path_shown().size(), 0)


func test_another_unit_being_selected_gives_up_the_aim() -> void:
	var other: Unit = _add("warrior", _a, _at(5, 6))
	_open()
	_press()
	_hover(_at(3, 4))
	_controller.select_entity(other.id)
	assert_false(_map_view.aiming)
	_release(_at(5, 7))
	assert_eq(other.position, _at(5, 6))
	assert_eq(_unit.position, _at(2, 4))


# Panning

func test_right_drag_pans_only_with_no_unit_selected() -> void:
	_open()
	assert_true(_map_view.can_aim, "a unit is selected")
	_controller.click(null)
	assert_false(_map_view.can_aim, "nothing is")
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	camera.right_drag_pans = false
	assert_eq(_dragged(camera, MOUSE_BUTTON_RIGHT), Vector2.ZERO)
	assert_ne(_dragged(camera, MOUSE_BUTTON_MIDDLE), Vector2.ZERO)
	camera.right_drag_pans = true
	assert_ne(_dragged(camera, MOUSE_BUTTON_RIGHT), Vector2.ZERO)


func test_the_game_tells_the_camera_whether_a_unit_is_selected() -> void:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	main.set("settings_path", "user://test_hold_to_preview.cfg")
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.call("start_game", ["Ada", "Computer"] as Array[String], [2] as Array[int])
	var selection: SelectionController = main.get("_selection")
	var camera: MapCamera = main.get_node("MapCamera")
	assert_not_null(selection.selected_unit())
	assert_false(camera.right_drag_pans)
	selection.click(null)
	assert_true(camera.right_drag_pans)
	DirAccess.remove_absolute("user://test_hold_to_preview.cfg")


# Planning past the edge of the screen

func test_the_edges_of_the_screen_point_the_way_to_pan() -> void:
	var size: Vector2 = Vector2(1000.0, 600.0)
	assert_eq(MapCamera.edge_direction(Vector2(500.0, 300.0), size), Vector2.ZERO)
	assert_eq(MapCamera.edge_direction(Vector2(5.0, 300.0), size), Vector2.LEFT)
	assert_eq(MapCamera.edge_direction(Vector2(995.0, 300.0), size), Vector2.RIGHT)
	assert_eq(MapCamera.edge_direction(Vector2(500.0, 5.0), size), Vector2.UP)
	assert_eq(MapCamera.edge_direction(Vector2(500.0, 595.0), size), Vector2.DOWN)
	assert_eq(MapCamera.edge_direction(Vector2(2.0, 2.0), size), Vector2(-1.0, -1.0))


func test_the_camera_pans_at_an_edge_only_while_a_move_is_aimed() -> void:
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	camera.set_process(false)
	var from: Vector2 = camera.position
	camera.edge_pan(Vector2(0.0, 300.0), 0.1)
	assert_eq(camera.position, from, "not aiming")
	camera.edge_pans = true
	camera.edge_pan(Vector2(0.0, 300.0), 0.1)
	assert_lt(camera.position.x, from.x)
	assert_eq(camera.position.y, from.y)
	from = camera.position
	camera.edge_pan(camera.get_viewport_rect().size / 2.0, 0.1)
	assert_eq(camera.position, from, "away from the edges")


func test_the_game_pans_at_the_edges_only_while_the_button_is_held() -> void:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	main.set("settings_path", "user://test_hold_to_preview.cfg")
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.call("start_game", ["Ada", "Computer"] as Array[String], [2] as Array[int])
	var map_view: MapView = main.get_node("MapView")
	var camera: MapCamera = main.get_node("MapCamera")
	assert_false(camera.edge_pans)
	map_view.press_order(Vector2.ZERO)
	assert_true(camera.edge_pans)
	map_view.release_order(Vector2.ZERO, null)
	assert_false(camera.edge_pans)
	DirAccess.remove_absolute("user://test_hold_to_preview.cfg")


# The 3D view

func test_the_3d_view_previews_and_orders_the_same_way() -> void:
	_open()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = add_child_autofree(MapView3D.new())
	solid.follow(_map_view, camera)
	solid.set_active(true)
	camera.position = _map_view.layout.hex_to_pixel(_at(5, 4))
	camera.zoom = Vector2.ONE
	solid.refresh()
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_RIGHT
	button.pressed = true
	button.position = solid.screen_position(_unit.position)
	solid._unhandled_input(button)
	_hover(_at(3, 4))
	assert_eq(_map_view.path_shown().back(), _at(3, 4))
	button.pressed = false
	button.position = solid.screen_position(_at(3, 4))
	solid._unhandled_input(button)
	assert_eq(_unit.position, _at(3, 4))
	assert_eq(_map_view.path_shown().size(), 0)


# One search answers every hex (the stutter the issue began with)

func test_the_way_is_searched_once_however_far_the_mouse_goes() -> void:
	_open()
	_press()
	var before: int = Movement.routes_searched
	for column: int in range(8, 18):
		_hover(_at(column, 2))
		assert_gt(_map_view.turns_shown, 1)
	assert_eq(Movement.routes_searched - before, 1)


func test_one_search_gives_the_same_ways_as_searching_for_each() -> void:
	for column: int in [6, 7]:
		for row: int in range(1, 8):
			_state.map.get_tile(_at(column, row)).terrain_id = "water" if column == 6 else "mountain"
	_state.map.get_tile(_at(3, 3)).road_id = "road"
	_state.map.get_tile(_at(4, 3)).road_id = "road"
	_add("warrior", _b, _at(5, 2))
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.declare_war(_a, _b)
	Visibility.reveal(_state, _rules, _a)
	_unit.moves_left = 1
	var routes: Movement.Routes = Movement.routes(_state, _rules, _unit)
	var reached: int = 0
	for hex: Vector2i in _state.map.tiles:
		var alone: Movement.Route = Movement.route(_state, _rules, _unit, hex)
		var shared: Movement.Route = routes.to(hex)
		assert_eq(shared == null, alone == null, str(Hex.to_offset(hex)))
		if alone != null and shared != null:
			reached += 1
			assert_eq(shared.path, alone.path, str(Hex.to_offset(hex)))
			assert_eq(shared.turn_of, alone.turn_of, str(Hex.to_offset(hex)))
	assert_gt(reached, 100)


func test_a_new_view_is_searched_again() -> void:
	_open()
	_press()
	_hover(_at(12, 4))
	_add("warrior", _a, _at(3, 4))
	var before: int = Movement.routes_searched
	_controller.show_state(_session.get_view(_a), _a)
	assert_eq(Movement.routes_searched - before, 1)


# Helpers

func _open() -> void:
	_session = LocalSession.new(
		Simulation.new(_state, GameTypes.commands(), _rules), GameTypes.entities()
	)
	_map_view = add_child_autofree(MapView.new())
	_map_view.catalog = _rules.terrain
	_map_view.show_map(_state.map)
	_controller = SelectionController.new(_session, _rules, _map_view)
	_session.events_received.connect(
		func(player: int, _events: Array[GameEvent]) -> void:
			if player == _a:
				_controller.show_state(_session.get_view(_a), _a)
	)
	_controller.show_state(_session.get_view(_a), _a)
	_controller.select_entity(_unit.id)
	_map_view.set_process(false)


func _hover(hex: Vector2i) -> void:
	_map_view.set_hovered(hex)


func _press() -> void:
	_map_view.press_order(Vector2.ZERO)


func _release(hex: Vector2i) -> void:
	_map_view.release_order(Vector2.ZERO, hex)


## How far a drag with this button moves the camera.
func _dragged(camera: MapCamera, button_index: MouseButton) -> Vector2:
	var from: Vector2 = camera.position
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = button_index
	button.pressed = true
	camera._unhandled_input(button)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(50.0, 20.0)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT if button_index == MOUSE_BUTTON_RIGHT \
			else MOUSE_BUTTON_MASK_MIDDLE
	camera._unhandled_input(motion)
	button.pressed = false
	camera._unhandled_input(button)
	return camera.position - from


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
