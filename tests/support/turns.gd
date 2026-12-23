class_name TestTurns
## Ends turns in tests that are about something else than what a turn needs
## before it can end.


## Ends the player's turn through the simulation. Whatever still needs orders is
## given some for just long enough, and then left as it was, so that the test's
## units and queues are not disturbed.
static func end(simulation: Simulation, player_id: int) -> CommandResult:
	var state: GameState = simulation.state
	var idle: Array[City] = []
	var saved: Array[Dictionary] = []
	while Orders.waiting_city(state, player_id) != null:
		var city: City = Orders.waiting_city(state, player_id)
		idle.append(city)
		var filler: String = simulation.rules.units.keys()[0]
		saved.append({"item": filler, "had": city.saved_production.get(filler), "over": city.overflow})
		city.queue.append(filler)
	var skipped: Array[Unit] = []
	while Orders.waiting_unit(state, player_id) != null:
		var unit: Unit = Orders.waiting_unit(state, player_id)
		unit.order = Unit.Order.SKIP
		skipped.append(unit)
	var result: CommandResult = simulation.submit(EndTurnCommand.create(player_id))
	for i: int in idle.size():
		idle[i].queue.clear()
		var item: String = saved[i]["item"]
		if saved[i]["had"] == null:
			idle[i].forget_production(item)
		else:
			idle[i].saved_production[item] = saved[i]["had"]
		idle[i].overflow = saved[i]["over"]
	for unit: Unit in skipped:
		unit.order = Unit.Order.NONE
	return result


## Skips every unit still waiting, without going through a command.
static func skip_units(state: GameState, player_id: int) -> void:
	while Orders.waiting_unit(state, player_id) != null:
		Orders.waiting_unit(state, player_id).order = Unit.Order.SKIP


## Skips, as a player would, each unit the end turn button leads to. Not for a
## player with a city that has nothing to build.
static func skip_all(main: Node) -> void:
	var bar: TurnBar = main.get_node("Hud/TurnBar")
	var panel: UnitPanel = main.get_node("Hud/UnitPanel")
	var viewer: int = main.get("_viewer_id")
	while Orders.waiting_unit(main.get("_view"), viewer) != null:
		bar.end_turn_pressed.emit()
		panel.order_pressed.emit(Unit.Order.SKIP)


## Ends the turn on the main screen, after skipping whatever is waiting.
static func press_end(main: Node) -> void:
	skip_all(main)
	(main.get_node("Hud/TurnBar") as TurnBar).end_turn_pressed.emit()
