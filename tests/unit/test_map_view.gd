extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const MAP_PATH: String = "res://maps/twin_shores.json"

var _rules: Ruleset
var _catalog: TerrainCatalog


func before_all() -> void:
	_rules = TestRules.load()
	_catalog = _rules.terrain


func test_setup_creates_a_game_on_the_test_map() -> void:
	var names: Array[String] = ["A", "B"]
	var game: GameSetup.Result = GameSetup.new_local_game(MAP_PATH, names, 1, _rules)
	assert_eq(game.error, "")
	var view: GameState = game.session.get_view(game.session.local_player_ids()[0])
	assert_eq(view.map.tiles.size(), 240)
	assert_eq(view.players.size(), 1, "nobody has met yet")


func test_setup_reports_problems() -> void:
	var too_many: Array[String] = ["A", "B", "C"]
	assert_null(GameSetup.new_local_game(MAP_PATH, too_many, 1, _rules).session)
	var names: Array[String] = ["A"]
	var missing: GameSetup.Result = GameSetup.new_local_game("res://no.json", names, 1, _rules)
	assert_null(missing.session)
	assert_ne(missing.error, "")


func test_every_tile_can_be_picked() -> void:
	var view: MapView = _map_view()
	var area: Rect2 = view.bounds()
	for hex: Vector2i in MapLoader.load_file(MAP_PATH, _catalog).map.tiles:
		var center: Vector2 = view.layout.hex_to_pixel(hex)
		assert_eq(view.hex_at(center), hex)
		assert_true(area.has_point(center))
	assert_null(view.hex_at(area.position - Vector2(100.0, 100.0)))


func test_selection_is_announced_once_and_can_be_cleared() -> void:
	var view: MapView = _map_view()
	watch_signals(view)
	view.select(Vector2i(3, 3))
	view.select(Vector2i(3, 3))
	assert_signal_emit_count(view, "selection_changed", 1)
	view.select(null)
	assert_null(view.selected)


func test_every_terrain_has_a_color() -> void:
	for id: String in _catalog.terrains:
		assert_ne(MapView.terrain_color(_catalog, id), MapView.UNKNOWN_COLOR, id)


func test_zoom_keeps_the_point_under_the_mouse_still() -> void:
	var camera: MapCamera = autofree(MapCamera.new())
	camera.position = Vector2(100.0, 200.0)
	var from_center: Vector2 = Vector2(300.0, -100.0)
	var before: Vector2 = camera.position + from_center / camera.zoom.x
	camera.zoom_at(2.0, from_center)
	assert_eq(camera.zoom, Vector2(2.0, 2.0))
	assert_eq(camera.position + from_center / camera.zoom.x, before)


func test_camera_zoom_and_position_are_limited() -> void:
	var camera: MapCamera = autofree(MapCamera.new())
	camera.area = Rect2(0.0, 0.0, 100.0, 100.0)
	camera.zoom_at(1000.0, Vector2(5000.0, 5000.0))
	assert_eq(camera.zoom.x, MapCamera.MAX_ZOOM)
	assert_true(camera.position.x <= 100.0 and camera.position.y <= 100.0)
	camera.zoom_at(0.00001, Vector2.ZERO)
	assert_eq(camera.zoom.x, MapCamera.MIN_ZOOM)


func test_tile_description() -> void:
	assert_eq(
		TilePanel.describe(Tile.new("grassland", "forest"), _catalog),
		"Grassland, Forest\nFood 1\nProduction 1\nGold 0\nMovement cost 2\nDefence +25%"
	)
	assert_string_ends_with(TilePanel.describe(Tile.new("water"), _catalog), "Impassable")


func test_main_scene_shows_the_map_and_selected_tile() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	var view: MapView = main.get_node("MapView")
	var panel: TilePanel = main.get_node("Hud/TilePanel")
	assert_true(view.bounds().has_area())
	view.select(Hex.from_offset(Vector2i(3, 3)))
	assert_true(panel.visible)


func test_every_turn_starts_with_the_first_player() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	var bar: TurnBar = main.get_node("Hud/TurnBar")
	var title: Label = bar.get_child(0)
	var seen: Array[String] = [title.text]
	var session: LocalSession = main.get("_session")
	(session.get("_simulation") as Simulation).state.diplomacy.meet(1, 2)
	# Two turns at peace, then war is declared and two more follow.
	for i: int in 7:
		if i == 4:
			session.submit(DeclareWarCommand.create(1, 2))
		TestTurns.press_end(main)
		seen.append(title.text)
	assert_eq(seen, [
		"Turn 1: Player 1", "Turn 1: Player 2",
		"Turn 2: Player 1", "Turn 2: Player 2",
		"Turn 3: Player 1", "Turn 3: Player 2",
		"Turn 4: Player 1", "Turn 4: Player 2",
	] as Array[String])


func _map_view() -> MapView:
	var view: MapView = add_child_autofree(MapView.new())
	view.show_map(MapLoader.load_file(MAP_PATH, _catalog).map)
	return view
