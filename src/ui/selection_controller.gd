class_name SelectionController
extends RefCounted
## Turns clicks on the map into selections of units and cities, and into commands.

## The selected unit or city, or 0.
var selected_id: int = 0
## The player at the screen. Only their units and cities can be selected.
var player_id: int = 0

var _session: GameSession
var _rules: Ruleset
var _map_view: MapView
var _state: GameState
var _search: Movement.Search
## The ways from the selected unit over several turns, once a preview needs them.
var _routes: Movement.Routes
## The hexes the selected unit can attack.
var _targets: Array[Vector2i] = []
## The hexes of the units it can swap places with.
var _swaps: Array[Vector2i] = []

## Sent when the selection, or what is selected, changes.
signal selection_updated
## What attacking the hovered hex would do, or an empty string.
signal forecast_changed(text: String)
## The city of another player was clicked.
signal city_contacted(owner_id: int)
## An order into this player's closed territory could be carried out at war.
signal war_wanted(owner_id: int, hex: Vector2i)
## The same, while peace still holds. Says why war cannot be declared.
signal war_held(reason: String)


func _init(session: GameSession, rules: Ruleset, map_view: MapView) -> void:
	_session = session
	_rules = rules
	_map_view = map_view
	_map_view.hex_clicked.connect(click)
	_map_view.hex_ordered.connect(order)
	_map_view.city_label_clicked.connect(open_city)
	_map_view.hover_changed.connect(_preview.unbind(1))
	_map_view.aiming_changed.connect(_preview)


## Takes a new view of the game, after something has changed.
## A change of player clears the selection.
func show_state(state: GameState, viewer_id: int) -> void:
	if viewer_id != player_id:
		_map_view.stop_aiming()
		player_id = viewer_id
		selected_id = 0
	_state = state
	_map_view.units.show_units(state, _rules, _map_view.layout)
	_map_view.cities.show_cities(
		state, _rules, _map_view.layout, Visibility.visible_hexes(state, _rules, viewer_id),
		viewer_id
	)
	_select(selected_id)
	_map_view.announce_world()


## Selects a unit on the clicked hex; clicking again moves on to the next one.
## While a city is open, clicking its land locks or releases a tile instead.
func click(hex: Variant) -> void:
	var here: Array[Unit] = []
	if hex != null:
		var coordinates: Vector2i = hex
		var open: City = selected_city()
		if open != null and coordinates != open.position \
				and _state.city_of(coordinates) == open.id:
			_session.submit(ToggleWorkedTileCommand.create(player_id, open.id, coordinates))
			return
		for unit: Unit in _state.units_at(coordinates):
			if unit.owner_id == player_id:
				here.append(unit)
	if here.is_empty():
		_select(0)
		return
	# Ships, then military, then civilians; then whichever follows the one selected.
	here.sort_custom(func(a: Unit, b: Unit) -> bool:
		return UnitLayer.before(_rules, a, b)
	)
	var current: int = -1
	for i: int in here.size():
		if here[i].id == selected_id:
			current = i
	_select(here[(current + 1) % here.size()].id)
	_wake(selected_id)


## Opens one of the player's cities. Another player's city leads to dealing with them.
func open_city(city_id: int) -> void:
	var city: City = _state.get_entity(city_id) as City
	if city == null:
		return
	if city.owner_id != player_id:
		city_contacted.emit(city.owner_id)
		return
	_map_view.select(city.position)
	_select(city_id)


func close_city() -> void:
	if selected_city() != null:
		_select(0)


func set_queue(city_id: int, queue: Array[String]) -> void:
	_session.submit(SetProductionCommand.create(player_id, city_id, queue))


func buy(city_id: int, building_id: String) -> void:
	_session.submit(BuyBuildingCommand.create(player_id, city_id, building_id))


func selected_city() -> City:
	return _state.get_entity(selected_id) as City


## Why the selected unit cannot found a city, or an empty string if it can.
## Null if it is not a unit that founds cities.
func founding_problem() -> Variant:
	var unit: Unit = _state.get_entity(selected_id) as Unit
	if unit == null or not _rules.units[unit.type_id].founds_cities:
		return null
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, player_id)
	return FoundCityCommand.check(_state, _rules, unit, visible)


func found_city() -> void:
	if founding_problem() == "":
		_session.submit(FoundCityCommand.create(player_id, selected_id))


## For each improvement the player has unlocked, why the selected unit cannot build it here, or an empty
## string. Nothing for a unit that does not build.
func build_choices() -> Dictionary[String, String]:
	var choices: Dictionary[String, String] = {}
	var unit: Unit = selected_unit()
	if unit == null or not _rules.units[unit.type_id].builds_improvements:
		return choices
	for id: String in _rules.terrain.improvements:
		var type: ImprovementType = _rules.terrain.improvements[id]
		if not Research.lock_problem(
			_state, _rules, player_id, type.name, type.requires_technology
		).is_empty():
			continue
		choices[id] = BuildCommand.check(_state, _rules, unit, id)
	return choices


func build(improvement_id: String) -> void:
	if build_choices().get(improvement_id) == "":
		_session.submit(BuildCommand.create(player_id, selected_id, improvement_id))


## Why the selected unit cannot remove the road where it is, or an empty string if
## it can. Null if it does not build or there is no road.
func road_removal_problem() -> Variant:
	var unit: Unit = selected_unit()
	if unit == null or not _rules.units[unit.type_id].builds_improvements \
			or _state.map.get_tile(unit.position).road_id.is_empty():
		return null
	return RemoveRoadCommand.check(_state, _rules, unit)


func remove_road() -> void:
	if road_removal_problem() == "":
		_session.submit(RemoveRoadCommand.create(player_id, selected_id))


## What the selected trade unit can be told: the routes it can be given and the
## cities it can move to, each as [city ID, label], and how its route stands.
## Empty for any other unit.
func trade_choices() -> Dictionary:
	var unit: Unit = selected_unit()
	if unit == null or not TradeRoutes.is_trade(_rules, unit):
		return {}
	var routes: Array[Array] = []
	var moves: Array[Array] = []
	var status: String = ""
	if unit.route != null:
		var target: City = _state.get_entity(unit.route.target_id) as City
		var gives: String = "+%s gold" % TradeRoutes.amount_text(unit.route.rate)
		if unit.route.is_domestic():
			gives = TradeRoutes.cargo_text(unit.route.food, unit.route.production)
		status = "%s %s: %s a turn, %d %s left" % [
			"Supplying" if unit.route.is_domestic() else "Trading with",
			target.name if target != null else "a distant city",
			gives, unit.route.turns_left,
			"turn" if unit.route.turns_left == 1 else "turns",
		]
	elif TradeRoutes.idle_problem(_state, _rules, unit).is_empty():
		status = TradeRoutes.describe_limit(_state, _rules, player_id)
		var home: City = TradeRoutes.home_of(_state, unit)
		var by_sea: bool = _rules.units[unit.type_id].naval
		for city: City in TradeRoutes.targets(_state, _rules, unit):
			var gives: String
			if city.owner_id == player_id:
				var cargo: Yields = TradeRoutes.supply(_state, _rules, home, by_sea)
				gives = TradeRoutes.cargo_text(cargo.food, cargo.production)
			else:
				var rate: int = TradeRoutes.rate(_state, _rules, home, city, by_sea)
				gives = "+%s gold" % TradeRoutes.amount_text(rate)
			routes.append([city.id, "%s: %s a turn" % [city.name, gives]])
		for city: City in _state.cities():
			if city.owner_id == player_id and city.id != home.id \
					and CityRules.coast_problem(_state, _rules, city, unit.type_id).is_empty():
				moves.append([city.id, city.name])
	return {"routes": routes, "moves": moves, "status": status}


func assign_route(city_id: int) -> void:
	_session.submit(AssignRouteCommand.create(player_id, selected_id, city_id))


func relocate(city_id: int) -> void:
	_session.submit(RelocateTradeUnitCommand.create(player_id, selected_id, city_id))


## Orders the selected city to fire on the hex, or the selected unit to attack it
## or else to move there, queuing the
## move if it is too far for this turn. An order into closed territory asks about
## war instead.
func order(hex: Vector2i) -> void:
	var city: City = selected_city()
	if city != null:
		if _targets.has(hex):
			_session.submit(CityAttackCommand.create(player_id, city.id, hex))
	elif _targets.has(hex):
		_session.submit(AttackCommand.create(player_id, selected_id, hex))
	elif _search != null and (_search.destinations.has(hex) or _swaps.has(hex) or _stops_short(hex)):
		_session.submit(MoveUnitCommand.create(player_id, selected_id, hex))
	elif _turns_to(hex) > 1:
		_session.submit(QueueMoveCommand.create(player_id, selected_id, hex))
	else:
		_offer_war(hex)


## Whether the hex holds a unit that cannot swap now, though the selected one
## could get there this turn: the order takes it as far as it can.
func _stops_short(hex: Vector2i) -> bool:
	var unit: Unit = selected_unit()
	if unit == null:
		return false
	var partner: Unit = Swap.partner_at(_state, _rules, unit, hex)
	return partner != null \
			and not Movement.search(_state, _rules, unit, partner).path_to(hex).is_empty()


## Declares war, then orders the selected unit to the hex. Onto their unit or
## city it does not: attacking is left to the player, who can now see what it
## would do.
func declare_war_and_order(owner_id: int, hex: Vector2i) -> void:
	_session.submit(DeclareWarCommand.create(player_id, owner_id))
	if _state.diplomacy.at_war(player_id, owner_id) and not _is_held(_state, owner_id, hex):
		order(hex)


## Asks about war if that is all that keeps the selected unit from the hex.
func _offer_war(hex: Vector2i) -> void:
	var unit: Unit = selected_unit()
	if unit == null or TradeRoutes.is_trade(_rules, unit) or not _state.turns.can_act(player_id):
		return
	# The view has borders only as far as the player knows them.
	var owner_id: int = _state.owner_of(hex)
	if not Borders.is_closed(_state, player_id, owner_id) \
			or not _state.diplomacy.has_met(player_id, owner_id) \
			or not _could_at_war(unit, owner_id, hex):
		return
	var truce: int = _state.diplomacy.truce_turns(player_id, owner_id)
	if truce > 0:
		war_held.emit(DeclareWarCommand.held_by_peace(truce))
	else:
		war_wanted.emit(owner_id, hex)


## Whether, at war with the owner, the unit could move to the hex, or attack what
## is there from somewhere it can get to.
func _could_at_war(unit: Unit, owner_id: int, hex: Vector2i) -> bool:
	var pretend: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	pretend.diplomacy.declare_war(player_id, owner_id)
	var mover: Unit = pretend.get_entity(unit.id) as Unit
	# A unit of theirs is attacked, even one that would only be captured.
	if not _is_held(pretend, owner_id, hex):
		return Movement.route(pretend, _rules, mover, hex) != null
	# Put on each hex in range it can get to, to ask the rules whether it could
	# attack from there.
	var type: UnitType = _rules.units[unit.type_id]
	var start: Vector2i = mover.position
	var moves: float = mover.moves_left
	var seen: Dictionary[Vector2i, bool] = {hex: true}
	return pretend.map.hexes_in_range(hex, maxi(1, type.attack_range)).any(
		func(from: Vector2i) -> bool:
			mover.position = start
			mover.moves_left = moves
			if from != start and (from == hex or Movement.route(pretend, _rules, mover, from) == null):
				return false
			mover.position = from
			mover.moves_left = 1.0
			return Combat.check(pretend, _rules, mover, hex, seen).is_empty()
	)


## Whether the player has a city or a unit there, other than a trade unit.
func _is_held(state: GameState, owner_id: int, hex: Vector2i) -> bool:
	var city: City = state.city_at(hex)
	return (city != null and city.owner_id == owner_id) or state.units_at(hex).any(
		func(other: Unit) -> bool:
			return other.owner_id == owner_id and not TradeRoutes.is_trade(_rules, other)
	)


func cancel_move() -> void:
	var unit: Unit = selected_unit()
	if unit != null and unit.goal != null:
		_session.submit(CancelMoveCommand.create(player_id, selected_id))


## Turns the selected unit needs to reach the hex, or 0 if it cannot.
func _turns_to(hex: Vector2i) -> int:
	var unit: Unit = selected_unit()
	return Movement.turns_to(_state, _rules, unit, hex) if unit != null else 0


func give_order(unit_order: Unit.Order) -> void:
	var unit: Unit = selected_unit()
	if unit != null and SetOrderCommand.check(_state, _rules, unit, unit_order).is_empty():
		_session.submit(SetOrderCommand.create(player_id, selected_id, unit_order))


func selected_unit() -> Unit:
	return _state.get_entity(selected_id) as Unit


## Selects the player's unit or city, without waking it.
func select_entity(id: int) -> void:
	var unit: Unit = _state.get_entity(id) as Unit
	if unit == null:
		open_city(id)
	elif unit.owner_id == player_id:
		_select(id)


## Picking a resting unit by hand wakes it.
func _wake(id: int) -> void:
	var unit: Unit = _state.get_entity(id) as Unit
	if unit != null and unit.is_resting() and _state.turns.can_act(player_id):
		_session.submit(SetOrderCommand.create(player_id, id, Unit.Order.NONE))


func _select(id: int) -> void:
	var unit: Unit = _state.get_entity(id) as Unit
	var city: City = _state.get_entity(id) as City
	if id != selected_id:
		# The button was aiming for what was selected before.
		_map_view.stop_aiming()
	selected_id = id if unit != null or city != null else 0
	_search = Movement.search(_state, _rules, unit) if unit != null else null
	_routes = null
	_map_view.can_aim = unit != null and not TradeRoutes.is_trade(_rules, unit)
	_targets.clear()
	if unit != null:
		_targets = Combat.targets(_state, _rules, unit)
	elif city != null and city.owner_id == player_id:
		_targets = Combat.city_targets(_state, _rules, city)
	_swaps.clear()
	if unit != null and _map_view.can_aim:
		_swaps = Swap.hexes(_state, _rules, unit)
	_map_view.units.select(selected_id)
	_map_view.cities.select(selected_id)
	_map_view.markings_changed.emit()
	var reachable: Array[Vector2i] = []
	if _search != null:
		reachable = _search.destinations
		_map_view.select(unit.position)
	_map_view.show_reachable(reachable)
	_map_view.show_targets(_targets)
	_map_view.show_swaps(_swaps)
	var firing: Array[Vector2i] = []
	if unit != null and unit.owner_id == player_id:
		firing = Combat.firing_area(_state, _rules, unit)
	elif city != null and city.owner_id == player_id:
		firing = Combat.city_firing_area(_state, _rules, city)
	_map_view.show_firing(firing)
	_map_view.show_queued(_queued_path(unit))
	_preview()
	selection_updated.emit()


## The selected unit's queued route, starting where it stands. Empty if it has
## none.
func _queued_path(unit: Unit) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	# A trade route is shown whole, from home to its target.
	if unit != null and unit.route != null:
		return unit.route.path.duplicate()
	if unit == null or unit.goal == null:
		return path
	var way: Movement.Route = Movement.route(_state, _rules, unit, unit.goal)
	if way != null:
		path = way.path.duplicate()
		path.push_front(unit.position)
	return path


func _preview() -> void:
	var path: Array[Vector2i] = []
	var turns: int = 0
	if _search != null and _map_view.aiming and _map_view.hovered != null:
		var hovered: Vector2i = _map_view.hovered
		var unit: Unit = selected_unit()
		path = _search.path_to(hovered)
		if _swaps.has(hovered):
			path = Swap.path(_state, _rules, unit, Swap.partner_at(_state, _rules, unit, hovered))
		# Beyond this turn's reach, show the way and how long it takes.
		if path.is_empty() and not _targets.has(hovered):
			# One search, on first need, answers every hex until something changes.
			if _routes == null:
				_routes = Movement.routes(_state, _rules, unit)
			var way: Movement.Route = _routes.to(hovered)
			if way != null and way.turns() > 1:
				path = way.path.duplicate()
				turns = way.turns()
		if not path.is_empty():
			path.push_front(unit.position)
	_map_view.show_path(path)
	_map_view.show_turns(turns)
	_preview_attack()


func _preview_attack() -> void:
	var text: String = ""
	if _map_view.hovered != null:
		var hovered: Vector2i = _map_view.hovered
		var city: City = selected_city()
		if city != null and _targets.has(hovered):
			text = describe_forecast(Combat.city_forecast(_state, _rules, city, hovered))
		elif city == null and _targets.has(hovered):
			var unit: Unit = _state.get_entity(selected_id) as Unit
			text = describe_forecast(Combat.forecast(_state, _rules, unit, hovered))
		elif _swaps.has(hovered):
			var partner: Unit = Swap.partner_at(_state, _rules, selected_unit(), hovered)
			text = "Right-click to swap places with " + _rules.units[partner.type_id].name
	forecast_changed.emit(text)


static func describe_forecast(forecast: Combat.Forecast) -> String:
	if forecast.dealt_max == 0:
		return "Right-click to capture"
	var taken: String = "no return fire"
	if forecast.taken_max > 0:
		taken = "take %d-%d" % [forecast.taken_min, forecast.taken_max]
	var landing: String = ""
	if forecast.landing_penalty > 0:
		landing = " (%d%% less, landing)" % forecast.landing_penalty
	return "Right-click to attack: deal %d-%d%s, %s" % [
		forecast.dealt_min, forecast.dealt_max, landing, taken
	]


## Moves on to another game, with nothing selected.
func use_session(session: GameSession) -> void:
	_session = session
	selected_id = 0
	player_id = 0
