class_name CityScreen
extends PanelContainer
## Everything about the selected city, over one side of the map so that worked
## tiles can still be chosen. Reads only the view it is given.

signal closed
## The player wants this production queue instead.
signal queue_changed(city_id: int, queue: Array[String])
## The player wants to buy this building outright.
signal buy_requested(city_id: int, building_id: String)

var _title: Label = Label.new()
var _body: VBoxContainer = VBoxContainer.new()


func _ready() -> void:
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	var column: VBoxContainer = VBoxContainer.new()
	var header: HBoxContainer = HBoxContainer.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 20)
	header.add_child(_title)
	header.add_child(_button("Close (Esc)", closed.emit))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)
	column.add_child(header)
	column.add_child(scroll)
	margin.add_child(column)
	add_child(margin)


## Hides the screen if there is no city.## The rules of the city last shown.
var _rules: Ruleset

func show_city(state: GameState, city: City, rules: Ruleset) -> void:
	_rules = rules
	visible = city != null
	if city == null:
		return
	_title.text = city.name
	for child: Node in _body.get_children():
		child.queue_free()
	_add_heading("City")
	if city.capital:
		_add_text("Capital")
	if city.capital_of != 0:
		_add_text("Original capital of " + state.players[city.capital_of].name)
	_add_text(describe_stats(state, city, rules))
	_add_heading("Production queue")
	_add_queue(state, city, rules)
	_add_heading("Build")
	_add_choices(state, city, rules)
	_add_heading("Buildings")
	if city.buildings.is_empty():
		_add_text("None yet")
	for id: String in city.buildings:
		_add_text("%s: %s" % [rules.item_name(id), describe_effects(rules.buildings[id])])


static func describe_stats(state: GameState, city: City, rules: Ruleset) -> String:
	var yields: Yields = CityRules.yields(state, rules, city)
	var link: int = Connections.gold(state, rules, city)
	var surplus: int = CityRules.food_surplus(state, rules, city)
	var growth: String = "Not growing"
	var happiness: int = Happiness.of(state, rules, city.owner_id)
	if surplus > 0 and happiness <= rules.city.very_unhappy:
		pass
	elif surplus > 0:
		var needed: int = CityRules.growth_needed(state, rules, city) - city.food_stored
		growth = "Grows in " + _turns(_turns_for(needed, surplus))
	elif city.food_stored + surplus < 0 and city.population > 1:
		growth = "Starving"
	var lines: PackedStringArray = PackedStringArray([
		"Population %d" % city.population,
		"Health %d/%d, defence %d" % [
			city.health, Combat.max_health(rules, city), roundi(Combat.city_strength(state, rules, city))
		],
		"Food %d/%d (%+d a turn)" % [
			city.food_stored, CityRules.growth_needed(state, rules, city), surplus
		],
		growth,
		"Happiness " + Happiness.describe(rules, happiness),
		"Production %d a turn" % yields.production,
		"Gold %d a turn" % (yields.gold + Connections.whole(link)),
		"Science %d a turn" % Research.city_science_made(state, rules, city),
		"Culture %+d a turn" % CityRules.culture_made(state, rules, city),
		_describe_borders(state, city, rules),
		"Faith %+d a turn" % CityRules.faith(rules, city),
	])
	if not city.capital:
		lines.insert(
			lines.find("Gold %d a turn" % (yields.gold + Connections.whole(link))) + 1,
			"Connected to the capital: +%d gold" % Connections.whole(link)
			if Connections.connected(state, rules, city.owner_id).has(city.id)
			else "Not connected to the capital"
		)
	var distant: int = Economy.city_distance_upkeep(state, rules, city)
	if distant > 0:
		lines.insert(
			lines.find("Gold %d a turn" % (yields.gold + Connections.whole(link))) + 1,
			"Distance from the capital: -%d gold" % distant
		)
	var delivered: Yields = TradeRoutes.delivered(state, city)
	if delivered.food > 0 or delivered.production > 0:
		# Under the production, where it is part of the figure above.
		lines.insert(
			lines.find("Production %d a turn" % yields.production) + 1,
			"From trade routes: " + TradeRoutes.cargo_text(delivered.food, delivered.production)
		)
	if city.resistance > 0:
		lines.append("In resistance for %s: nothing can be built" % _turns(city.resistance))
	if Happiness.is_unsettled(rules, city):
		lines.append(_describe_unrest(rules))
	return "\n".join(lines)


static func _describe_unrest(rules: Ruleset) -> String:
	var text: String = "Captured: -%d Happiness" % rules.city.happiness_per_captured
	for id: String in rules.buildings:
		if rules.buildings[id].ends_occupation:
			return text + " until it has a " + rules.buildings[id].name
	return text


## How far the city is toward its next tile, and when it gets there.
static func _describe_borders(state: GameState, city: City, rules: Ruleset) -> String:
	if CityRules.next_claim(state, rules, city) == null:
		return "Borders: no land left to claim"
	var cost: int = CityRules.border_cost(state, rules, city)
	var turns: int = _turns_for(
		cost - city.border_progress, CityRules.culture_made(state, rules, city)
	)
	return "Borders %d/%d, grows in %s" % [city.border_progress, cost, _turns(turns)]


## What the city's project gives it each turn.
static func describe_project(state: GameState, rules: Ruleset, city: City) -> String:
	var made: Yields = CityRules.project_yields(state, rules, city)
	var parts: PackedStringArray = []
	if rules.projects[city.queue[0]].gold_percent > 0:
		parts.append("+%d gold" % made.gold)
	if rules.projects[city.queue[0]].science_percent > 0:
		parts.append("+%d science" % made.science)
	return ", ".join(parts)


static func describe_effects(building: BuildingType) -> String:
	var effects: PackedStringArray = []
	var amounts: Dictionary[String, int] = {
		"food": building.food, "production": building.production,
		"gold": building.gold, "science": building.science,
		"Culture": building.culture, "Faith": building.faith,
		"Happiness": building.happiness,
	}
	for label: String in amounts:
		if amounts[label] != 0:
			effects.append("%+d %s" % [amounts[label], label])
	if building.military_production_percent != 0:
		effects.append(
			"%+d%% land military production" % building.military_production_percent
		)
	if building.city_sight != 0:
		effects.append("%+d sight around the city" % building.city_sight)
	if building.moves_capital:
		effects.append("moves your capital here")
	if building.ends_occupation:
		effects.append("ends a captured city's unrest")
	if building.city_health_percent != 0:
		effects.append("%+d%% city health" % building.city_health_percent)
	if building.city_attack_percent != 0:
		effects.append("%+d%% city ranged damage" % building.city_attack_percent)
	return ", ".join(effects)


func _add_queue(state: GameState, city: City, rules: Ruleset) -> void:
	if city.queue.is_empty():
		_add_text("Nothing. Production is wasted until you choose.")
		return
	var production: int = CityRules.yields(state, rules, city).production
	for i: int in city.queue.size():
		var item: String = city.queue[i]
		var text: String = "%d. %s" % [i + 1, rules.item_name(item)]
		var cost: int = rules.item_cost(item)
		if rules.projects.has(item):
			# Its yield is only known once it is what the city works on.
			text += ": %s a turn" % describe_project(state, rules, city) if i == 0 \
					else ", once the rest is done"
		elif i == 0:
			text += " %d/%d, %s" % [
				city.production_stored, cost,
				"waiting for " + Resources.waiting_for(state, rules, city)
				if not Resources.waiting_for(state, rules, city).is_empty()
				else "waiting for room" if CityRules.is_waiting_for_room(state, rules, city)
				else _turns(CityRules.turns_to_finish(state, rules, city))
			]
		else:
			# What was saved goes to the first of its kind in the queue.
			var saved: int = 0 if city.queue.find(item) < i else city.saved_production.get(item, 0)
			text += " %d/%d, %s" % [saved, cost, _turns(
				CityRules.turns_for(rules, city, item, cost - saved, production)
			)]
			if saved > 0 and CityRules.is_stale(rules, city, item):
				text += ", losing %d a turn" % rules.city.stale_loss
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = text
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if rules.buildings.has(item) and not rules.buildings[item].cannot_be_bought:
			row.add_child(_buy_button(state, city, item, rules))
		var up: Button = _button("Up", _move.bind(city, i, i - 1))
		up.disabled = i == 0 or not _can_reorder(state, city, rules, i, i - 1)
		row.add_child(up)
		var down: Button = _button("Down", _move.bind(city, i, i + 1))
		down.disabled = i == city.queue.size() - 1 or not _can_reorder(state, city, rules, i, i + 1)
		row.add_child(down)
		row.add_child(_button("Remove", _remove.bind(city, i)))
		_body.add_child(row)


func _add_choices(state: GameState, city: City, rules: Ruleset) -> void:
	var production: int = CityRules.yields(state, rules, city).production
	var items: Array = rules.units.keys() + rules.buildings.keys()
	for item: String in items:
		if not Research.item_lock_problem(state, rules, city.owner_id, item).is_empty() \
				or not CityRules.coast_problem(state, rules, city, item).is_empty():
			continue
		if rules.buildings.has(item) and (city.buildings.has(item) or city.queue.has(item)
				or not CityRules.requirement_problem(rules, city, item).is_empty()):
			continue
		# Another of something queued starts from nothing.
		var saved: int = 0 if city.queue.has(item) else city.saved_production.get(item, 0)
		var text: String = "%s (%d, %s)" % [
			rules.item_name(item), rules.item_cost(item),
			_turns(CityRules.turns_for(
				rules, city, item, rules.item_cost(item) - saved, production
			))
		]
		if saved > 0 and CityRules.is_stale(rules, city, item):
			text += " losing %d a turn" % rules.city.stale_loss
		var needs: String = Resources.describe_needs(rules, item)
		if not needs.is_empty():
			text += " needs " + needs
		if rules.buildings.has(item):
			text += "  " + describe_effects(rules.buildings[item])
		var button: Button = _button(text, _append.bind(city, item))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# With nothing queued, it would be the current item at once.
		button.disabled = city.queue.size() >= rules.city.max_queue \
				or (city.queue.is_empty() and not Resources.lacking(state, rules, city, item).is_empty())
		if not rules.buildings.has(item):
			_body.add_child(button)
			continue
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row: HBoxContainer = HBoxContainer.new()
		row.add_child(button)
		if not rules.buildings[item].cannot_be_bought:
			row.add_child(_buy_button(state, city, item, rules))
		_body.add_child(row)
	_add_projects(state, city, rules)


func _add_projects(state: GameState, city: City, rules: Ruleset) -> void:
	for id: String in rules.projects:
		if city.queue.has(id) \
				or not Research.item_lock_problem(state, rules, city.owner_id, id).is_empty():
			continue
		var project: ProjectType = rules.projects[id]
		var shares: PackedStringArray = []
		if project.gold_percent > 0:
			shares.append("%d%% of production as gold" % project.gold_percent)
		if project.science_percent > 0:
			shares.append("%d%% of production as science" % project.science_percent)
		var button: Button = _button(
			"%s  %s" % [project.name, ", ".join(shares)], _append.bind(city, id)
		)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# Another project gives up its place, so even a full queue has room for it.
		button.disabled = city.queue.size() >= rules.city.max_queue \
				and not rules.projects.has(city.queue[-1])
		_body.add_child(button)


## A button to buy a building outright, showing the price. Disabled if the player
## cannot afford it or the city has it.
func _buy_button(state: GameState, city: City, item: String, rules: Ruleset) -> Button:
	var price: int = Economy.price(rules, item)
	var button: Button = _button("Buy (%d gold)" % price, buy_requested.emit.bind(city.id, item))
	button.disabled = city.buildings.has(item) or state.players[city.owner_id].gold < price \
			or not Resources.lacking(state, rules, city, item).is_empty()
	return button


## Whether moving one item leaves a current item that has its resources.
func _can_reorder(state: GameState, city: City, rules: Ruleset, from: int, to: int) -> bool:
	# A project stays last.
	if to < 0 or to >= city.queue.size() or rules.projects.has(city.queue[from]) \
			or rules.projects.has(city.queue[to]):
		return false
	var items: Array[String] = city.queue.duplicate()
	items.insert(to, items.pop_at(from))
	return SetProductionCommand.resource_problem(state, rules, city, items).is_empty()


## Adds an item, ahead of a project if there is one, which stays last. A project
## takes the place of another.
func _append(city: City, item: String) -> void:
	var queue: Array[String] = city.queue.duplicate()
	if not queue.is_empty() and _rules.projects.has(queue[-1]):
		if _rules.projects.has(item):
			queue.pop_back()
			queue.append(item)
		else:
			queue.insert(queue.size() - 1, item)
	else:
		queue.append(item)
	queue_changed.emit(city.id, queue)


func _remove(city: City, index: int) -> void:
	var queue: Array[String] = city.queue.duplicate()
	queue.remove_at(index)
	queue_changed.emit(city.id, queue)


func _move(city: City, from: int, to: int) -> void:
	var queue: Array[String] = city.queue.duplicate()
	var item: String = queue.pop_at(from)
	queue.insert(to, item)
	queue_changed.emit(city.id, queue)


func _add_heading(text: String) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", MapView.SELECTION_COLOR)
	_body.add_child(label)


func _add_text(text: String) -> void:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)


func _button(text: String, pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	# Without focus, the arrow keys keep panning the map.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	return button


static func _turns_for(needed: int, per_turn: int) -> int:
	return maxi(1, ceili(float(needed) / maxi(1, per_turn)))


static func _turns(count: int) -> String:
	return "1 turn" if count == 1 else "%d turns" % count
