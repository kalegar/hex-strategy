extends GutTest
## The wheel zooms the map only while the mouse is not over the interface (#193).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_wheel_over_ui.cfg"

var _main: Node
var _camera: MapCamera
var _window_size: Vector2i


func before_all() -> void:
	_window_size = get_tree().root.size
	get_tree().root.size = Vector2i(1152, 648)


func after_all() -> void:
	get_tree().root.size = _window_size


func before_each() -> void:
	_main = MAIN_SCENE.instantiate()
	# Never the real preferences of whoever runs the tests.
	DirAccess.remove_absolute(SETTINGS_PATH)
	_main.set("settings_path", SETTINGS_PATH)
	_main.set("data_dir", TestRules.DIR)
	_main.set("mods_dir", "")
	add_child_autofree(_main)
	# The test runner draws its own window, which would otherwise be what the mouse
	# is over.
	(_main.get_node("Hud") as CanvasLayer).layer = 1000
	_camera = _main.get_node("MapCamera")
	_main.start_game()
	(_main.get_node("Hud/Handover") as HandoverScreen).dismiss()


func test_the_wheel_zooms_over_the_map() -> void:
	var before: float = _camera.zoom.x
	await _wheel(Vector2(300.0, 300.0), MOUSE_BUTTON_WHEEL_DOWN)
	assert_lt(_camera.zoom.x, before)


func test_the_wheel_does_not_zoom_over_the_city_screen() -> void:
	var city_screen: CityScreen = await _open_city_screen()
	var before: float = _camera.zoom.x
	var at: Vector2 = city_screen.get_global_rect().get_center()
	# Far past either end of the list.
	for i: int in 40:
		await _wheel(at, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_camera.zoom.x, before, "scrolling down")
	for i: int in 40:
		await _wheel(at, MOUSE_BUTTON_WHEEL_UP)
	assert_eq(_camera.zoom.x, before, "scrolling up")


func test_the_map_beside_the_city_screen_still_zooms() -> void:
	await _open_city_screen()
	var before: float = _camera.zoom.x
	await _wheel(Vector2(300.0, 300.0), MOUSE_BUTTON_WHEEL_DOWN)
	assert_lt(_camera.zoom.x, before)


func test_the_wheel_does_not_zoom_over_a_button() -> void:
	var button: Button = _main.get_node("Hud/SettingsButton")
	var before: float = _camera.zoom.x
	await _wheel(button.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_camera.zoom.x, before)


func test_the_wheel_does_not_zoom_over_the_turn_text() -> void:
	await wait_process_frames(2)
	var title: Label = _main.get_node("Hud/TurnBar").get_child(0)
	var before: float = _camera.zoom.x
	await _wheel(title.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_camera.zoom.x, before)


func test_the_wheel_does_not_zoom_behind_a_menu() -> void:
	(_main.get_node("Hud/SettingsButton") as Button).pressed.emit()
	await wait_process_frames(2)
	var before: float = _camera.zoom.x
	await _wheel(Vector2(40.0, 300.0), MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(_camera.zoom.x, before)


func _open_city_screen() -> CityScreen:
	var view: GameState = _main.get("_view")
	var id: int = _main.get("_viewer_id")
	var settler: Unit = Orders.waiting_unit(view, id)
	_main.get("_session").submit(FoundCityCommand.create(id, settler.id))
	var city: City = (_main.get("_view") as GameState).cities()[0]
	(_main.get("_selection") as SelectionController).open_city(city.id)
	await wait_process_frames(2)
	var city_screen: CityScreen = _main.get_node("Hud/CityScreen")
	assert_true(city_screen.visible)
	return city_screen


func _wheel(at: Vector2, button: MouseButton) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = true
	get_viewport().push_input(event, true)
