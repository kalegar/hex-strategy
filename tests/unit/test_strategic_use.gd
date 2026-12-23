extends GutTest
## Using and trading strategic resources (issue #101, second part).

const SAVE_PATH: String = "user://test_strategic_save.json"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _home: City
var _other: City


func before_each() -> void:
	_rules = TestRules.load()
	var iron: ResourceType = _rules.terrain.resources["iron"].duplicate()
	_rules.terrain.resources["iron"] = iron
	_rules.units["swordsman"] = _soldier("swordsman", "Swordsman", {"iron": 1})
	_rules.units["knight"] = _soldier("knight", "Knight", {"iron": 2, "horses": 1})
	var forge: BuildingType = BuildingType.new()
	forge.id = "forge"
	forge.name = "Forge"
	forge.cost = 20
	forge.requires_resources = {"iron": 1}
	_rules.buildings["forge"] = forge
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_home = CityRules.found(_state, _rules, _a, _at(3, 3))
	_other = CityRules.found(_state, _rules, _a, _at(9, 3))
	CityRules.found(_state, _rules, _b, _at(15, 5))
	_state.diplomacy.meet(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)


# The data


func test_the_games_units_and_technology_are_as_agreed() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	for case: Array in [
		["horseman", 24, 4, 25, {"horses": 1}, "animal_husbandry"],
		["swordsman", 28, 2, 30, {"iron": 1}, "iron_working"],
	]:
		var unit: UnitType = rules.units[case[0]]
		assert_eq([unit.strength, unit.movement, unit.cost], [case[1], case[2], case[3]], case[0])
		assert_eq(unit.requires_resources, case[4], case[0])
		assert_eq(unit.requires_technology, case[5])
		assert_eq(unit.unit_class, UnitType.UnitClass.MILITARY)
	assert_eq(rules.technologies["iron_working"].cost, 60)
	assert_eq(rules.technologies["iron_working"].requires, ["mining"] as Array[String])
	var meshes: ViewMeshes = ViewMeshes.load_default()
	assert_ne(meshes.path_of("unit/horseman"), "")
	assert_ne(meshes.path_of("unit/swordsman"), "")


func test_bad_requirements_are_reported() -> void:
	for bad: Dictionary in [{"dragons": 1}, {"iron": 0}, {"iron": 1.5}, {"iron": "one"}]:
		_rules.units["swordsman"].requires_resources = bad
		var found: Array = _rules.check().filter(
			func(problem: String) -> bool: return problem.begins_with("swordsman:")
		)
		assert_eq(found.size(), 1, str(bad))


# Using them up


func test_the_current_item_takes_up_the_resource() -> void:
	_supply(_a, "iron", 2)
	assert_eq(_amounts(_a, "iron"), [2, 0, 2], "total, used, remaining")
	assert_eq(_queue(_home, ["swordsman"]), "")
	assert_eq(_amounts(_a, "iron"), [2, 1, 1])


func test_moving_it_down_or_clearing_it_releases_the_resource() -> void:
	_supply(_a, "iron", 1)
	_queue(_home, ["swordsman"])
	_queue(_home, ["warrior", "swordsman"])
	assert_eq(_amounts(_a, "iron"), [1, 0, 1], "moved down")
	_queue(_home, ["swordsman"])
	_queue(_home, [])
	assert_eq(_amounts(_a, "iron"), [1, 0, 1], "cleared")


func test_without_enough_it_cannot_be_made_current() -> void:
	_supply(_a, "iron", 1)
	assert_eq(_queue(_home, ["swordsman"]), "")
	assert_ne(_queue(_other, ["swordsman"]), "")
	assert_eq(_queue(_other, ["warrior", "swordsman"]), "", "may wait lower down")
	assert_ne(_queue(_other, ["swordsman", "warrior"]), "", "nor be moved up")
	assert_eq(_other.queue, ["warrior", "swordsman"] as Array[String])


func test_every_resource_an_item_needs_is_checked() -> void:
	_supply(_a, "iron", 2)
	assert_ne(_queue(_home, ["knight"]), "")
	_supply(_a, "horses", 1, 2)
	assert_eq(_queue(_home, ["knight"]), "")
	assert_eq(_amounts(_a, "iron"), [2, 2, 0])


func test_a_finished_unit_keeps_it_until_it_dies() -> void:
	_supply(_a, "iron", 1)
	_queue(_home, ["swordsman"])
	_home.production_stored = 99
	_run_turn(_home)
	assert_eq(_amounts(_a, "iron"), [1, 1, 0])
	var built: Array = _state.entities.values().filter(
		func(entity: SimEntity) -> bool:
			return entity is Unit and (entity as Unit).type_id == "swordsman"
	)
	_state.remove_entity(built[0].id)
	assert_eq(_amounts(_a, "iron"), [1, 0, 1])


func test_a_building_holds_it_and_buying_one_needs_it() -> void:
	_state.players[_a].gold = 500
	assert_ne(_submit(BuyBuildingCommand.create(_a, _home.id, "forge")), "")
	_supply(_a, "iron", 1)
	assert_eq(_submit(BuyBuildingCommand.create(_a, _home.id, "forge")), "")
	assert_eq(_amounts(_a, "iron"), [1, 1, 0])
	assert_ne(_queue(_other, ["swordsman"]), "")


func test_buying_what_is_being_built_needs_no_second_share() -> void:
	_state.players[_a].gold = 500
	_supply(_a, "iron", 1)
	_queue(_home, ["forge"])
	assert_eq(_submit(BuyBuildingCommand.create(_a, _home.id, "forge")), "")
	assert_eq(_amounts(_a, "iron"), [1, 1, 0])


func test_an_item_reaching_the_front_without_it_waits_and_says_so() -> void:
	_queue(_home, ["warrior"])
	_home.queue.append("swordsman")
	_home.production_stored = 16
	var events: Array[GameEvent] = _run_turn(_home)
	assert_eq(_home.queue, ["swordsman"] as Array[String])
	assert_eq(_home.production_stored, 0, "no production, not even the excess")
	assert_eq(_amounts(_a, "iron"), [0, 0, 0], "it holds nothing")
	var told: Array = events.filter(
		func(event: GameEvent) -> bool: return event.type == "resource_missing"
	)
	assert_eq(told.size(), 1)
	assert_eq(told[0].audience, _a)
	_run_turn(_home)
	assert_eq(_home.production_stored, 0)
	_supply(_a, "iron", 1)
	_run_turn(_home)
	assert_gt(_home.production_stored, 0)
	assert_eq(_amounts(_a, "iron"), [1, 1, 0])


func test_the_one_already_building_keeps_it() -> void:
	_supply(_a, "iron", 1)
	_queue(_other, ["swordsman"])
	_queue(_home, ["warrior"])
	_home.queue.append("swordsman")
	_home.production_stored = 16
	_run_turn(_home)
	_run_turn(_home)
	_run_turn(_other)
	assert_eq(_home.production_stored, 0)
	assert_gt(_other.production_stored, 0)


func test_removing_the_current_item_is_allowed_when_the_next_must_wait() -> void:
	_queue(_home, ["warrior"])
	_home.queue.append("swordsman")
	assert_eq(_queue(_home, ["swordsman"]), "")
	_run_turn(_home)
	assert_eq(_home.production_stored, 0)


func test_lost_supply_goes_negative_and_stops_building() -> void:
	var tile: Tile = _supply(_a, "iron", 2)
	_add("swordsman", _a, _at(5, 6))
	_queue(_home, ["swordsman"])
	tile.resource_id = ""
	assert_eq(_amounts(_a, "iron"), [0, 2, -2])
	_run_turn(_home)
	assert_eq(_home.production_stored, 0)
	assert_eq(_state.units_at(_at(5, 6)).size(), 1, "units are unaffected")
	assert_eq(_queue(_home, ["swordsman", "warrior"]), "", "the queue can still be edited")
	assert_ne(_queue(_other, ["swordsman"]), "")


# Trading


func test_a_resource_is_traded_for_thirty_turns() -> void:
	_supply(_a, "iron", 3)
	_agree([_item("iron", 2)], [])
	assert_eq(_amounts(_a, "iron"), [1, 0, 1])
	assert_eq(_amounts(_b, "iron"), [2, 0, 2])
	var agreement: Agreement = _state.diplomacy.agreements()[0]
	assert_eq(agreement.turns_left, 30)
	assert_string_contains(DiplomacyScreen.describe(_state, _a, agreement), "2 Iron")
	for turn: int in 30:
		Economy.pay_agreements(_state)
	assert_eq(_amounts(_a, "iron"), [3, 0, 3])
	assert_eq(_amounts(_b, "iron"), [0, 0, 0])


func test_only_what_is_spare_can_be_given() -> void:
	_supply(_a, "iron", 2)
	_queue(_home, ["swordsman"])
	assert_ne(_offer([_item("iron", 2)], []), "")
	assert_ne(_offer([_item("iron", 0)], []), "")
	assert_ne(_offer([_item("dragons", 1)], []), "")
	assert_eq(_offer([_item("iron", 1)], []), "")
	assert_eq(_offer([], [_item("iron", 9)]), "", "asking tells nothing of what they have")


func test_what_was_received_cannot_be_passed_on() -> void:
	_supply(_a, "iron", 2)
	_agree([_item("iron", 2)], [])
	assert_eq(Resources.spare(_state, _rules, _b, "iron"), 0)
	assert_eq(Resources.spare(_state, _rules, _a, "iron"), 0, "nor given twice")


func test_a_resource_that_was_paid_for_is_ended_only_by_the_receiver() -> void:
	_supply(_a, "iron", 2)
	_state.players[_b].gold = 10
	_agree([_item("iron", 1)], [GoldItem.new(10)])
	assert_eq(
		_submit(CancelAgreementCommand.create(_a, _b, "resource:iron", _a)),
		"They paid for this, so only they can end it"
	)


func test_two_resources_are_traded_and_ended_separately() -> void:
	_supply(_a, "iron", 2)
	_supply(_a, "horses", 2, 2)
	_agree([_item("iron", 1), _item("horses", 1)], [])
	assert_eq(_submit(CancelAgreementCommand.create(_a, _b, "resource:iron", _a)), "")
	assert_eq(_amounts(_b, "iron"), [0, 0, 0])
	assert_eq(_amounts(_b, "horses"), [1, 0, 1])


func test_war_ends_the_trade() -> void:
	_supply(_a, "iron", 2)
	_agree([_item("iron", 2)], [])
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(_amounts(_b, "iron"), [0, 0, 0])


func test_the_trade_screen_lists_what_can_be_given() -> void:
	_supply(_a, "iron", 2)
	var screen: TradeScreen = add_child_autofree(TradeScreen.new())
	screen.open_for(_view(_a), _rules, _a, _b)
	assert_not_null(_button(screen.side(true), "Iron"))
	assert_null(_button(screen.side(true), "Horses"), "none to give")
	assert_not_null(_button(screen.side(false), "Horses"), "theirs is not known")


# Saving and views


func test_it_is_all_saved_and_loaded() -> void:
	_supply(_a, "iron", 3)
	_queue(_home, ["swordsman"])
	_agree([_item("iron", 1)], [])
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())
	assert_eq(Resources.used(loaded.state, _rules, _a, "iron"), 1)


func test_a_players_view_counts_their_own_and_not_others() -> void:
	_supply(_a, "iron", 3)
	_queue(_home, ["swordsman"])
	var mine: GameState = _view(_a)
	assert_eq(Resources.remaining(mine, _rules, _a, "iron"), 2)
	var theirs: GameState = _view(_b)
	assert_eq(Resources.used(theirs, _rules, _a, "iron"), 0)
	assert_eq(_home.public_copy().holding, "")


# What is shown


func test_the_turn_bar_shows_what_remains_and_details_on_hover() -> void:
	_supply(_a, "iron", 3)
	_queue(_home, ["swordsman"])
	assert_string_contains(TurnBar.describe_gold(_state, _rules, _a), "Iron 2")
	assert_string_contains(
		TurnBar.describe_resources(_state, _rules, _a), "Iron: 3 total, 1 used, 2 remaining"
	)
	var bar: TurnBar = add_child_autofree(TurnBar.new())
	bar.show_state(_state, _rules, _a)
	var hovered: Array = bar.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.tooltip_text.contains("3 total")
	)
	assert_eq(hovered.size(), 1)
	assert_ne(hovered[0].mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_the_city_screen_says_what_an_item_needs_and_waits_for() -> void:
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, _home, _rules)
	assert_string_contains(_button(screen, "Swordsman").text, "1 Iron")
	assert_true(_button(screen, "Swordsman").disabled, "it would be the current item")
	_home.queue.assign(["swordsman"])
	screen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, _home, _rules)
	var texts: PackedStringArray = []
	for node: Node in screen.find_children("*", "Label", true, false):
		texts.append((node as Label).text)
	assert_string_contains("\n".join(texts), "waiting for Iron")


# Helpers


func _soldier(id: String, title: String, needs: Dictionary) -> UnitType:
	var type: UnitType = _rules.units["warrior"].duplicate()
	type.id = id
	type.name = title
	type.requires_resources = needs
	return type


## Puts a connected resource in a player's land, and returns its tile.
func _supply(player: int, id: String, amount: int, which: int = 1) -> Tile:
	var city: City = _state.cities().filter(
		func(c: City) -> bool: return c.owner_id == player
	)[0]
	var hex: Vector2i = _state.map.neighbors(city.position)[which]
	var tile: Tile = _state.map.get_tile(hex)
	tile.resource_id = id
	tile.amount = amount
	tile.improvement_id = _rules.terrain.resources[id].improvement
	return tile


func _amounts(player: int, id: String) -> Array:
	return [
		Resources.supply(_state, _rules, player, id),
		Resources.used(_state, _rules, player, id),
		Resources.remaining(_state, _rules, player, id),
	]


func _queue(city: City, items: Array) -> String:
	var queue: Array[String] = []
	queue.assign(items)
	return _submit(SetProductionCommand.create(city.owner_id, city.id, queue))


func _submit(command: Command) -> String:
	return _simulation.submit(command).error


func _run_turn(city: City) -> Array[GameEvent]:
	city.food_stored = 0
	return CityRules.process_turn(_state, _rules, city)


func _item(id: String, amount: int) -> ResourceItem:
	return ResourceItem.new(id, amount)


func _offer(gives: Array, asks: Array) -> String:
	var given: Array[DealItem] = []
	given.assign(gives)
	var asked: Array[DealItem] = []
	asked.assign(asks)
	return _submit(OfferDealCommand.create(_a, _b, given, asked))


func _agree(gives: Array, asks: Array) -> void:
	assert_eq(_offer(gives, asks), "")
	var offer: int = _state.diplomacy.offer_between(_a, _b).id
	assert_eq(_submit(AnswerDealCommand.create(_b, _a, offer, true)), "")


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _view(player: int) -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, player), GameTypes.entities())


func _button(node: Node, prefix: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion() and (child as Button).text.begins_with(prefix):
			return child as Button
	return null


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
