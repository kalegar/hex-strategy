extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const PATH: String = "user://test_settings.cfg"

var _main: Node
var _selection: SelectionController
var _panel: UnitPanel
var _screen: CityScreen
var _menu: SettingsMenu


func before_each() -> void:
	_main = null
	DirAccess.remove_absolute(PATH)


func after_all() -> void:
	DirAccess.remove_absolute(PATH)


func test_auto_focus_is_on_by_default_and_remembered() -> void:
	var settings: UserSettings = UserSettings.new(PATH)
	assert_true(settings.is_on(UserSettings.AUTO_FOCUS))
	settings.set_on(UserSettings.AUTO_FOCUS, false)
	assert_false(UserSettings.new(PATH).is_on(UserSettings.AUTO_FOCUS))


func test_a_damaged_file_means_defaults() -> void:
	FileAccess.open(PATH, FileAccess.WRITE).store_string("[settings]\nauto_focus_next=\"no\"\n")
	assert_true(UserSettings.new(PATH).is_on(UserSettings.AUTO_FOCUS))


func test_the_menu_opens_before_and_during_a_game() -> void:
	_open_main()
	var start: StartScreen = _main.get_node("Hud/Start")
	start.settings_pressed.emit()
	assert_true(_menu.visible)
	var toggle: CheckButton = _menu.find_children("*", "CheckButton", true, false)[0]
	assert_true(toggle.button_pressed)
	toggle.button_pressed = false
	assert_false(UserSettings.new(PATH).is_on(UserSettings.AUTO_FOCUS))
	_press(KEY_ESCAPE)
	assert_false(_menu.visible)

	_start()
	(_main.get_node("Hud/SettingsButton") as Button).pressed.emit()
	assert_true(_menu.visible)
	_press(KEY_ENTER)
	assert_true(_menu.visible)
	assert_eq((_main.get_node("Hud/TurnBar").get_child(0) as Label).text, "Turn 1: Player 1",
			"keys do nothing behind the menu")


func test_skipping_moves_on_to_the_next_unit() -> void:
	_start()
	var first: Unit = _waiting()
	_selection.select_entity(first.id)
	_panel.order_pressed.emit(Unit.Order.SKIP)
	assert_ne(_selection.selected_id, first.id)
	assert_eq(_selection.selected_id, _waiting().id)


func test_a_partly_moved_unit_keeps_the_focus() -> void:
	_start()
	var scout: Unit = _unit("scout")
	_selection.select_entity(scout.id)
	var view: GameState = _main.get("_view")
	var rules: Ruleset = _main.get("_rules")
	var search: Movement.Search = Movement.search(view, rules, scout)
	var near: Array = search.destinations.filter(
		func(hex: Vector2i) -> bool: return Hex.distance(hex, scout.position) == 1
	)
	_selection.order(near[0])
	assert_eq(_selection.selected_id, scout.id)


func test_founding_opens_the_new_city_and_building_moves_on() -> void:
	_start()
	_selection.select_entity(_unit("settler").id)
	_panel.found_city_pressed.emit()
	assert_true(_screen.visible)
	var city: City = _selection.selected_city()
	_screen.queue_changed.emit(city.id, ["warrior"] as Array[String])
	assert_false(_screen.visible)
	assert_eq(_selection.selected_id, _waiting().id)

	# Adding to a queue that already has something does not move on.
	_selection.open_city(city.id)
	_screen.queue_changed.emit(city.id, ["warrior", "scout"] as Array[String])
	assert_eq(_selection.selected_id, city.id)


func test_nothing_moves_when_it_is_off() -> void:
	UserSettings.new(PATH).set_on(UserSettings.AUTO_FOCUS, false)
	_start()
	var first: Unit = _waiting()
	_selection.select_entity(first.id)
	_panel.order_pressed.emit(Unit.Order.SKIP)
	assert_eq(_selection.selected_id, first.id)


func test_the_settler_is_selected_on_the_first_turn() -> void:
	_start()
	assert_eq(_selection.selected_id, _unit("settler").id)
	_end_turn_and_take_over()
	assert_eq(_selection.selected_id, _unit("settler").id, "for the second player too")


func test_later_turns_start_on_what_is_waiting() -> void:
	_start()
	var sleeper: Unit = _waiting()
	_selection.select_entity(sleeper.id)
	_panel.order_pressed.emit(
		Unit.Order.FORTIFY if sleeper.type_id == "warrior" else Unit.Order.ALERT
	)
	_end_turn_and_take_over()
	_end_turn_and_take_over()
	assert_eq(_selection.selected_id, _waiting().id)
	assert_ne(_selection.selected_id, sleeper.id)


func test_a_turn_starts_with_nothing_selected_when_it_is_off() -> void:
	UserSettings.new(PATH).set_on(UserSettings.AUTO_FOCUS, false)
	_start()
	assert_eq(_selection.selected_id, 0)


func test_using_up_a_units_movement_moves_on() -> void:
	_start()
	var scout: Unit = _unit("scout")
	_selection.select_entity(scout.id)
	scout.moves_left = 1
	_session_unit(scout.id).moves_left = 1
	var search: Movement.Search = Movement.search(_main.get("_view"), _main.get("_rules"), scout)
	_selection.order(search.destinations[0])
	assert_ne(_selection.selected_id, scout.id)


func test_resting_orders_move_on() -> void:
	_start()
	for order: Unit.Order in [Unit.Order.FORTIFY, Unit.Order.ALERT]:
		var unit: Unit = _unit("warrior" if order == Unit.Order.FORTIFY else "archer")
		_selection.select_entity(unit.id)
		_panel.order_pressed.emit(order)
		assert_ne(_selection.selected_id, unit.id, str(order))
	var settler: Unit = _unit("settler")
	_selection.select_entity(settler.id)
	_panel.order_pressed.emit(Unit.Order.SLEEP)
	assert_ne(_selection.selected_id, settler.id)


func test_changing_the_setting_during_a_game_takes_effect_at_once() -> void:
	_start()
	(_main.get_node("Hud/SettingsButton") as Button).pressed.emit()
	var toggle: CheckButton = _menu.find_children("*", "CheckButton", true, false)[0]
	toggle.button_pressed = false
	_menu.hide()
	var first: Unit = _waiting()
	_selection.select_entity(first.id)
	_panel.order_pressed.emit(Unit.Order.SKIP)
	assert_eq(_selection.selected_id, first.id)


func _session_unit(id: int) -> Unit:
	return _main.get("_session").get("_simulation").state.get_entity(id)


func _end_turn_and_take_over() -> void:
	TestTurns.press_end(_main)
	_main.get_node("Hud/Handover").dismiss()


func _open_main() -> void:
	_main = MAIN_SCENE.instantiate()
	_main.set("settings_path", PATH)
	_main.set("data_dir", TestRules.DIR)
	_main.set("mods_dir", "")
	add_child_autofree(_main)
	_panel = _main.get_node("Hud/UnitPanel")
	_screen = _main.get_node("Hud/CityScreen")
	_menu = _main.get_node("Hud/Settings")


func _start() -> void:
	if _main == null or not is_instance_valid(_main) or _main.is_queued_for_deletion():
		_open_main()
	_main.start_game()
	_main.get_node("Hud/Handover").dismiss()
	_selection = _main.get("_selection")


func _waiting() -> Unit:
	return Orders.waiting_unit(_main.get("_view"), _main.get("_viewer_id"))


func _unit(type_id: String) -> Unit:
	var view: GameState = _main.get("_view")
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.type_id == type_id and unit.owner_id == _main.get("_viewer_id"):
			return unit
	return null


func _press(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	get_viewport().push_input(event)
