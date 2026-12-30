extends GutTest
## An AI wins by domination against an opponent who does nothing, on each of the
## game's maps (#111).

const TURN_LIMIT: int = 300


func test_on_twin_shores() -> void:
	_assert_the_ai_wins("res://maps/twin_shores.json")


func test_an_aggressive_ai_on_twin_shores() -> void:
	_assert_the_ai_wins("res://maps/twin_shores.json", -1, "aggressive")


func test_a_wary_ai_on_twin_shores() -> void:
	_assert_the_ai_wins("res://maps/twin_shores.json", -1, "wary")


func test_on_wide_seas_with_the_usual_research() -> void:
	_assert_the_ai_wins("res://maps/wide_seas.json")


## The order in which the siege used to stall (#179).
func test_on_wide_seas_with_roads_researched_sooner() -> void:
	_assert_the_ai_wins("res://maps/wide_seas.json", 3)


## With `roads_at`, the AI researches Roads in that place of its order.
func _assert_the_ai_wins(map_path: String, roads_at: int = -1, personality: String = "neutral") -> void:
	# Against a player who never attacks, a defensive AI would do nothing.
	# The game as shipped, with its technologies.
	var rules: Ruleset = Ruleset.load_from("res://data/")
	if roads_at >= 0:
		# A copy, as loaded resources are shared.
		rules.ai = rules.ai.duplicate(true)
		rules.ai.research_order.erase("roads")
		rules.ai.research_order.insert(roads_at, "roads")
	var game: GameSetup.Result = GameSetup.new_local_game(
		map_path, ["Passive", "Computer"] as Array[String], 3, rules, [2] as Array[int]
	)
	assert_not_null(game.session, game.error)
	var simulation: Simulation = game.session.get("_simulation")
	var state: GameState = simulation.state
	state.players[2].personality = personality
	# The passive player founds a capital, and then only ends turns.
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == 1 and rules.units[unit.type_id].founds_cities:
			simulation.submit(FoundCityCommand.create(1, unit.id))
			break
	assert_eq(state.cities().size(), 1)
	# With nothing left to research, it has no choice to make each turn.
	for id: String in rules.technologies:
		state.players[1].researched.append(id)
	while state.winner == 0 and state.turn <= TURN_LIMIT:
		var turn: int = state.turn
		if state.turns.can_act(1):
			# A turn cannot end on an offer left unanswered.
			for offer: Deal in Orders.waiting_offers(state, 1):
				simulation.submit(AnswerDealCommand.create(1, offer.from, offer.id, false))
			assert_eq(TestTurns.end(simulation, 1).error, "")
		game.session.play_ai_turn()
		if state.turn == turn and state.winner == 0:
			break
	assert_eq(state.winner, 2, "stopped at turn %d" % state.turn)
	gut.p("Won at turn %d" % state.turn)
