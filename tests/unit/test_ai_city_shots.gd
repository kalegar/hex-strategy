extends GutTest
## Choosing what the AI's cities fire on should not work out what it can see more
## than it has to (issue #164).

var _rules: Ruleset
var _state: GameState
var _human: int
var _ai: int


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
	_state.diplomacy.meet(_human, _ai)
	_state.diplomacy.declare_war(_human, _ai)


func test_no_sight_is_worked_out_with_no_enemy_in_range_of_a_city() -> void:
	_city(Vector2i(4, 5))
	_city(Vector2i(10, 5))
	# Seen, but too far from either city to be fired on.
	_enemy(Vector2i(25, 5))
	var before: int = Visibility.times_worked_out
	assert_eq(AiWar.city_shots(_state, _rules, _ai).size(), 0)
	assert_eq(Visibility.times_worked_out - before, 0)


func test_sight_is_worked_out_once_for_all_the_cities() -> void:
	for column: int in [4, 12, 20]:
		_city(Vector2i(column, 5))
		_enemy(Vector2i(column + 2, 5))
	var before: int = Visibility.times_worked_out
	assert_eq(AiWar.city_shots(_state, _rules, _ai).size(), 3)
	assert_eq(Visibility.times_worked_out - before, 1)


func test_only_the_city_with_an_enemy_in_range_fires() -> void:
	_city(Vector2i(4, 5))
	var near: City = _city(Vector2i(14, 5))
	var foe: Unit = _enemy(Vector2i(16, 5))
	var shots: Array[Command] = AiWar.city_shots(_state, _rules, _ai)
	assert_eq(shots.size(), 1)
	if shots.size() == 1:
		var shot: CityAttackCommand = shots[0] as CityAttackCommand
		assert_eq(shot.city_id, near.id)
		assert_eq(shot.target, foe.position)


func _city(offset: Vector2i) -> City:
	return CityRules.found(_state, _rules, _ai, Hex.from_offset(offset))


func _enemy(offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units["warrior"], _human, Hex.from_offset(offset))
	_state.add_entity(unit)
	return unit
