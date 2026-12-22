extends GutTest
## Luxury resources (issue #102).

## Each luxury's food, gold and connecting improvement.
const LUXURIES: Dictionary = {
	"gold": [0, 2, "mine"], "copper": [0, 2, "mine"], "silver": [0, 2, "mine"],
	"salt": [1, 1, "mine"],
	"wine": [0, 2, "plantation"], "cotton": [0, 2, "plantation"],
	"spices": [0, 2, "plantation"], "sugar": [0, 2, "plantation"], "silk": [0, 2, "plantation"],
	"furs": [0, 2, "camp"], "ivory": [0, 2, "camp"], "truffles": [0, 2, "camp"],
}

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _home: City


func before_each() -> void:
	_rules = TestRules.load()
	_add_technology("calendar")
	var plantation: ImprovementType = ImprovementType.new()
	plantation.id = "plantation"
	plantation.name = "Plantation"
	plantation.symbol = "Pl"
	plantation.turns = 4
	plantation.gold = 1
	plantation.requires_technology = "calendar"
	_rules.terrain.improvements["plantation"] = plantation
	for id: String in ["wine", "silk"]:
		var type: ResourceType = ResourceType.new()
		type.id = id
		type.name = id.capitalize()
		type.symbol = id.left(2).capitalize()
		type.kind = ResourceType.Kind.LUXURY
		type.gold = 2
		type.improvement = "plantation"
		_rules.terrain.resources[id] = type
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
	CityRules.found(_state, _rules, _b, _at(14, 5))
	_state.diplomacy.meet(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


# The data


func test_the_games_luxuries_are_as_agreed() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	var meshes: ViewMeshes = ViewMeshes.load_default()
	var symbols: Dictionary[String, bool] = {}
	for id: String in LUXURIES:
		var type: ResourceType = rules.terrain.resources[id]
		assert_eq(type.kind, ResourceType.Kind.LUXURY, id)
		assert_eq([type.food, type.gold, type.improvement], LUXURIES[id], id)
		assert_eq(type.production, 0, id)
		assert_eq(type.revealed_by, "", "%s is always visible" % id)
		assert_ne(meshes.path_of("resource/" + id), "", id)
	for id: String in rules.terrain.resources:
		symbols[rules.terrain.resources[id].symbol] = true
	assert_eq(symbols.size(), rules.terrain.resources.size(), "each has its own symbol")


func test_the_games_improvements_and_technologies_are_as_agreed() -> void:
	var rules: Ruleset = Ruleset.load_default()
	for case: Array in [["plantation", 4, "calendar"], ["camp", 3, "trapping"]]:
		var built: ImprovementType = rules.terrain.improvements[case[0]]
		assert_eq([built.turns, built.food, built.production, built.gold], [case[1], 0, 0, 1])
		assert_eq(built.requires_technology, case[2])
		assert_eq([built.anywhere, built.terrains, built.features], [false, [], []])
		assert_ne(ViewMeshes.load_default().path_of("improvement/" + case[0]), "")
	assert_eq(rules.technologies["calendar"].cost, 60)
	assert_eq(rules.technologies["calendar"].requires, ["agriculture"] as Array[String])
	assert_eq(rules.technologies["trapping"].cost, 30)
	assert_eq(rules.technologies["trapping"].requires, [] as Array[String])
	assert_eq(rules.units["scout"].requires_technology, "trapping")


func test_the_games_maps_give_each_start_luxuries_the_other_lacks() -> void:
	var rules: Ruleset = Ruleset.load_default()
	for path: String in ["res://maps/twin_shores.json", "res://maps/wide_seas.json"]:
		var map: GameMap = MapLoader.load_file(path, rules.terrain).map
		var near: Array[Array] = []
		for start: Vector2i in map.starts:
			var found: Array[String] = []
			for hex: Vector2i in map.hexes_in_range(start, 5):
				var tile: Tile = map.get_tile(hex)
				if tile != null and LUXURIES.has(tile.resource_id):
					found.append(tile.resource_id)
			near.append(found)
			assert_gte(found.size(), 4, "%s %s" % [path, start])
		assert_eq(near[0].size(), near[1].size(), path)
		for id: String in near[0]:
			assert_false(near[1].has(id), "%s: both have %s" % [path, id])
		var placed: Dictionary[String, bool] = {}
		for hex: Vector2i in map.tiles:
			placed[map.tiles[hex].resource_id] = true
		assert_true(placed.has_all(LUXURIES.keys()), "%s has every luxury" % path)


# On the map


func test_a_luxury_can_be_seen_and_pays_before_any_research() -> void:
	_place(_at(4, 3), "wine")
	_home.worked.assign([_at(4, 3)])
	var view: GameState = _view(_a)
	assert_eq(view.map.get_tile(_at(4, 3)).resource_id, "wine")
	var with_it: int = CityRules.yields(_state, _rules, _home).gold
	_tile(_at(4, 3)).resource_id = ""
	assert_eq(with_it - CityRules.yields(_state, _rules, _home).gold, 2)


func test_it_allows_its_improvement_on_any_ground() -> void:
	_learn(_a, "calendar")
	assert_ne(BuildCommand.site_problem(_state, _rules, _a, _at(4, 3), "plantation"), "")
	_place(_at(4, 3), "wine")
	assert_eq(BuildCommand.site_problem(_state, _rules, _a, _at(4, 3), "plantation"), "")


func test_connecting_needs_the_improvements_technology() -> void:
	_place(_at(4, 3), "wine")
	_tile(_at(4, 3)).improvement_id = "plantation"
	_place(_at(3, 3), "silk")
	assert_eq(_count(_a, "wine"), 0)
	assert_eq(_count(_a, "silk"), 0, "not even by a city")
	_learn(_a, "calendar")
	assert_eq(_count(_a, "wine"), 1)
	assert_eq(_count(_a, "silk"), 1, "the city connects it with no improvement")


# Trading


func test_a_luxury_is_traded_for_thirty_turns() -> void:
	_connect(_a, "wine", 1)
	assert_eq(_offer([LuxuryItem.new("wine")], []), "")
	_accept()
	assert_eq([_count(_a, "wine"), _count(_b, "wine")], [0, 1], "even the only one")
	var agreement: Agreement = _state.diplomacy.agreements()[0]
	assert_eq([agreement.turns_left, agreement.amount], [30, 1])
	assert_string_contains(DiplomacyScreen.describe(_state, _a, agreement), "Wine")
	for turn: int in 30:
		Economy.pay_agreements(_state)
	assert_eq([_count(_a, "wine"), _count(_b, "wine")], [1, 0])


func test_only_a_spare_copy_of_their_own_can_be_given() -> void:
	assert_ne(_offer([LuxuryItem.new("wine")], []), "", "none connected")
	assert_ne(_offer([LuxuryItem.new("dragons")], []), "")
	assert_eq(_offer([], [LuxuryItem.new("wine")]), "", "asking tells nothing")
	_connect(_a, "wine", 1)
	assert_eq(_offer([LuxuryItem.new("wine")], []), "")
	_accept()
	assert_eq(Resources.spare(_state, _rules, _a, "wine"), 0)
	assert_eq(Resources.spare(_state, _rules, _b, "wine"), 0, "what was received stays")


func test_only_one_of_a_kind_at_a_time() -> void:
	_connect(_a, "wine", 2)
	assert_ne(_offer([LuxuryItem.new("wine"), LuxuryItem.new("wine")], []), "")
	assert_eq(_offer([LuxuryItem.new("wine")], []), "")
	_accept()
	assert_ne(_offer([LuxuryItem.new("wine")], []), "", "they already have it from you")


func test_the_trade_screen_lists_luxuries() -> void:
	_connect(_a, "wine", 1)
	var screen: TradeScreen = add_child_autofree(TradeScreen.new())
	screen.open_for(_view(_a), _rules, _a, _b)
	assert_not_null(_button(screen.side(true), "Wine"))
	assert_null(_button(screen.side(true), "Silk"))
	assert_not_null(_button(screen.side(false), "Silk"), "theirs is not known")


func test_an_offer_survives_saving() -> void:
	_connect(_a, "wine", 1)
	_offer([LuxuryItem.new("wine")], [])
	var restored: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)
	assert_eq(restored.to_dict(), _state.to_dict())


# What is shown


func test_the_turn_bar_shows_the_luxuries_and_details_on_hover() -> void:
	assert_false(TurnBar.describe_gold(_state, _rules, _a).contains("Luxuries"))
	_connect(_a, "wine", 2)
	_connect(_a, "silk", 1)
	var shown: String = TurnBar.describe_gold(_state, _rules, _a)
	assert_string_contains(shown, "Luxuries: ")
	assert_string_contains(shown, "Wine x2")
	assert_string_contains(shown, "Silk")
	assert_string_contains(
		TurnBar.describe_resources(_state, _rules, _a), "Wine: 2 connected, 0 given, 0 received"
	)


# Helpers


func _add_technology(id: String) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = 30
	_rules.technologies[id] = technology


## Connects copies of a luxury in the land around the player's city.
func _connect(player: int, id: String, copies: int) -> void:
	if not _state.players[player].researched.has("calendar"):
		_learn(player, "calendar")
	var city: City = _state.cities().filter(func(c: City) -> bool: return c.owner_id == player)[0]
	for hex: Vector2i in _state.map.neighbors(city.position):
		if copies > 0 and _tile(hex).resource_id.is_empty():
			_place(hex, id)
			_tile(hex).improvement_id = "plantation"
			copies -= 1


func _count(player: int, id: String) -> int:
	return Resources.supply(_state, _rules, player, id)


func _place(hex: Vector2i, id: String) -> void:
	_tile(hex).resource_id = id


func _tile(hex: Vector2i) -> Tile:
	return _state.map.get_tile(hex)


func _learn(player: int, technology: String) -> void:
	_state.players[player].researched.append(technology)


func _offer(gives: Array, asks: Array) -> String:
	var given: Array[DealItem] = []
	given.assign(gives)
	var asked: Array[DealItem] = []
	asked.assign(asks)
	return _simulation.submit(OfferDealCommand.create(_a, _b, given, asked)).error


func _accept() -> void:
	var offer: int = _state.diplomacy.offer_between(_a, _b).id
	assert_eq(_simulation.submit(AnswerDealCommand.create(_b, _a, offer, true)).error, "")


func _view(player: int) -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, player), GameTypes.entities())


func _button(node: Node, prefix: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion() and (child as Button).text.begins_with(prefix):
			return child as Button
	return null


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
