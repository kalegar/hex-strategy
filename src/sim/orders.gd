class_name Orders
## Waking units on alert, and what still needs a decision before a turn can end.


## Wakes every unit on alert that has an enemy newly in sight.
static func wake_alerted(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for unit: Unit in _on_alert(state):
		var seen: Array[int] = enemies_in_sight(state, rules, unit)
		if seen.any(func(id: int) -> bool: return not unit.watched.has(id)):
			events.append(_wake(unit))
		else:
			# One that leaves and comes back counts as new.
			unit.watched = seen
	return events


## Wakes units on alert that saw this enemy go by, even if it is now out of sight.
static func wake_passed(
	state: GameState, rules: Ruleset, mover: Unit, walked: Array[Vector2i]
) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for unit: Unit in _on_alert(state):
		if unit.watched.has(mover.id) \
				or not state.diplomacy.at_war(unit.owner_id, mover.owner_id):
			continue
		var sight: Dictionary[Vector2i, bool] = Visibility.unit_sight(state, rules, unit)
		if walked.any(func(hex: Vector2i) -> bool: return sight.has(hex)):
			events.append(_wake(unit))
	return events


static func enemies_in_sight(state: GameState, rules: Ruleset, unit: Unit) -> Array[int]:
	var sight: Dictionary[Vector2i, bool] = Visibility.unit_sight(state, rules, unit)
	var result: Array[int] = []
	for entity: SimEntity in state.entities.values():
		var other: Unit = entity as Unit
		if other != null and sight.has(other.position) \
				and state.diplomacy.at_war(unit.owner_id, other.owner_id):
			result.append(other.id)
	return result


## The player's first unit that still needs orders, or null.
static func waiting_unit(state: GameState, player_id: int) -> Unit:
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id and unit.moves_left > 0 \
				and unit.order == Unit.Order.NONE and unit.goal == null and unit.route == null:
			return unit
	return null


## The player's first city with nothing to build, or null.
static func waiting_city(state: GameState, player_id: int) -> City:
	for city: City in state.cities():
		if city.owner_id == player_id and city.queue.is_empty():
			return city
	return null


## The offers other players have standing with this one, in player order.
static func waiting_offers(state: GameState, player_id: int) -> Array[Deal]:
	var result: Array[Deal] = []
	for other: int in state.living_player_ids():
		if other != player_id and state.diplomacy.has_offered(other, player_id):
			result.append(state.diplomacy.offer_between(other, player_id))
	return result


static func _on_alert(state: GameState) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.order == Unit.Order.ALERT:
			result.append(unit)
	return result


## A woken unit stays dug in until it does something else.
static func _wake(unit: Unit) -> GameEvent:
	unit.order = Unit.Order.NONE
	unit.watched.clear()
	return GameEvent.new("unit_woken", {"unit_id": unit.id}, unit.owner_id)
