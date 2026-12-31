class_name TurnBar
extends VBoxContainer
## Turn number, the player now at the screen, their gold, Happiness, Culture,
## Faith and research, the turn button and a list of the players they have met.

signal end_turn_pressed
signal diplomacy_pressed(player_id: int)
signal research_pressed

var _title: Label = Label.new()
var _gold: Label = Label.new()
var _science: Label = Label.new()
var _happiness: Label = Label.new()
var _culture: Label = Label.new()
var _faith: Label = Label.new()
var _research: Button = Button.new()
var _diplomacy: Button = Button.new()
var _met: VBoxContainer = VBoxContainer.new()
var _end_turn: Button = Button.new()


func _ready() -> void:
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Labels ignore the mouse, and this one has details to show on hover.
	_gold.mouse_filter = Control.MOUSE_FILTER_PASS
	_end_turn.text = "End turn (Enter)"
	# Without focus, the arrow keys keep panning the map.
	_end_turn.focus_mode = Control.FOCUS_NONE
	_end_turn.pressed.connect(end_turn_pressed.emit)
	add_child(_title)
	add_child(_gold)
	_happiness.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_happiness.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_happiness)
	_culture.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_culture)
	_faith.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_faith)
	_science.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_research.text = "Research"
	_research.focus_mode = Control.FOCUS_NONE
	_research.pressed.connect(research_pressed.emit)
	add_child(_science)
	add_child(_research)
	_diplomacy.focus_mode = Control.FOCUS_NONE
	_diplomacy.toggle_mode = true
	_diplomacy.toggled.connect(func(open: bool) -> void: _met.visible = open)
	_met.visible = false
	add_child(_diplomacy)
	add_child(_met)
	add_child(_end_turn)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		end_turn_pressed.emit()


## Names what the end turn button will do while something is still waiting. While
## the computer plays it can do nothing.
func show_waiting(
	city: City, unit: Unit, research: bool = false, computer: bool = false, offer: bool = false
) -> void:
	_end_turn.disabled = computer
	if computer:
		_end_turn.text = "Waiting for the computer…"
	elif offer:
		_end_turn.text = "Answer offer (Enter)"
	elif city != null:
		_end_turn.text = "Choose production (Enter)"
	elif research:
		_end_turn.text = "Choose research (Enter)"
	elif unit != null:
		_end_turn.text = "Next unit (Enter)"
	else:
		_end_turn.text = "End turn (Enter)"


func show_state(state: GameState, rules: Ruleset, viewer_id: int) -> void:
	_title.text = "Turn %d: %s" % [state.turn, state.players[viewer_id].name]
	_title.add_theme_color_override("font_color", player_color(state, rules, viewer_id).lightened(0.35))
	_gold.text = describe_gold(state, rules, viewer_id)
	_gold.tooltip_text = describe_resources(state, rules, viewer_id)
	# Nothing to say of Faith until the player has some, or something making it.
	_faith.visible = state.players[viewer_id].faith > 0 \
			or CityRules.faith_income(state, rules, viewer_id) > 0
	_faith.text = describe_faith(state, rules, viewer_id) if _faith.visible else ""
	# Nothing to say until there is a city to make Culture or science.
	_happiness.visible = Research.has_city(state, viewer_id)
	if _happiness.visible:
		_happiness.text = "Happiness " \
				+ Happiness.describe(rules, Happiness.of(state, rules, viewer_id))
		_happiness.tooltip_text = describe_happiness(state, rules, viewer_id)
	_culture.visible = Research.has_city(state, viewer_id)
	_culture.text = describe_culture(state, rules, viewer_id) if _culture.visible else ""
	var researching: bool = not rules.technologies.is_empty() and Research.has_city(state, viewer_id)
	_science.visible = researching
	_research.visible = researching
	_science.text = describe_research(state, rules, viewer_id) if researching else ""
	_show_met(state, viewer_id)


## One button for each living player the viewer has met.
func _show_met(state: GameState, viewer_id: int) -> void:
	for child: Node in _met.get_children():
		child.queue_free()
	var others: int = 0
	for other: int in state.living_player_ids():
		if other == viewer_id or not state.diplomacy.has_met(viewer_id, other):
			continue
		others += 1
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = state.players[other].name
		if state.diplomacy.has_offered(other, viewer_id):
			button.text += " (offers a deal)"
		elif state.diplomacy.at_war(viewer_id, other):
			button.text += " (at war)"
		button.pressed.connect(diplomacy_pressed.emit.bind(other))
		_met.add_child(button)
	_diplomacy.visible = others > 0
	_diplomacy.text = "Diplomacy"
	if others == 0:
		_diplomacy.button_pressed = false


## The color a player's units are drawn in.
static func player_color(state: GameState, rules: Ruleset, player_id: int) -> Color:
	return UnitLayer.owner_color(state, rules, player_id)


## Where the player's Happiness comes from, and goes.
static func describe_happiness(state: GameState, rules: Ruleset, player_id: int) -> String:
	var lines: PackedStringArray = []
	var sources: Dictionary[String, int] = Happiness.sources(state, rules, player_id)
	for source: String in sources:
		if sources[source] != 0:
			lines.append("%s %+d" % [source, sources[source]])
	return "\n".join(lines)


## All the player's Culture so far, and what comes in.
static func describe_culture(state: GameState, rules: Ruleset, player_id: int) -> String:
	return "Culture %d (%+d a turn)" % [
		state.players[player_id].culture, CityRules.culture_income(state, rules, player_id)
	]


## The player's Faith, and what comes in.
static func describe_faith(state: GameState, rules: Ruleset, player_id: int) -> String:
	return "Faith %d (%+d a turn)" % [
		state.players[player_id].faith, CityRules.faith_income(state, rules, player_id)
	]


## The current technology and how far along it is, and the science coming in.
static func describe_research(state: GameState, rules: Ruleset, player_id: int) -> String:
	var income: int = Research.income(state, rules, player_id)
	var id: String = Research.current(state, player_id)
	if id.is_empty():
		return "Science %+d a turn\nNothing being researched" % income
	var turns: int = Research.turns_left(state, rules, player_id, id)
	return "%s %d/%d\n%+d a turn, %s" % [
		rules.technologies[id].name, Research.progress(state, player_id, id),
		rules.technologies[id].cost, income, "1 turn" if turns == 1 else "%d turns" % turns
	]


## Each resource the player has, uses or gives, in full.
static func describe_resources(state: GameState, rules: Ruleset, player_id: int) -> String:
	var lines: PackedStringArray = []
	for id: String in _strategic_in_play(state, rules, player_id):
		lines.append("%s: %d total, %d used, %d remaining" % [
			rules.terrain.resources[id].name, Resources.supply(state, rules, player_id, id),
			Resources.used(state, rules, player_id, id),
			Resources.remaining(state, rules, player_id, id),
		])
	for id: String in rules.terrain.resources:
		if rules.terrain.resources[id].kind != ResourceType.Kind.LUXURY:
			continue
		var own: int = Resources.total(state, rules, player_id, id)
		var given: int = Resources.traded(state, player_id, id, true)
		var received: int = Resources.traded(state, player_id, id, false)
		if own + given + received > 0:
			lines.append("%s: %d connected, %d given, %d received" % [
				rules.terrain.resources[id].name, own, given, received
			])
	return "\n".join(lines)


static func _strategic_in_play(state: GameState, rules: Ruleset, player_id: int) -> Array[String]:
	var result: Array[String] = []
	for id: String in rules.terrain.resources:
		if rules.terrain.resources[id].kind == ResourceType.Kind.STRATEGIC \
				and (Resources.supply(state, rules, player_id, id) != 0
				or Resources.used(state, rules, player_id, id) != 0):
			result.append(id)
	return result


## The treasury, and what it gains and loses each turn.
static func describe_gold(state: GameState, rules: Ruleset, player_id: int) -> String:
	var income: int = Economy.income(state, rules, player_id)
	var upkeep: int = Economy.upkeep(state, rules, player_id)
	var traded: int = Economy.trade_balance(state, player_id)
	var routes: int = TradeRoutes.income(state, player_id)
	var net: int = (income + traded - upkeep) * 100 + routes
	var text: String = "Gold %d (%s%s a turn)\nIncome %d, upkeep %d" % [
		state.players[player_id].gold, "-" if net < 0 else "+",
		TradeRoutes.amount_text(absi(net)), income, upkeep
	]
	var distant: int = Economy.distance_upkeep(state, rules, player_id)
	if distant > 0:
		text += " (%d for distance from the capital)" % distant
	if traded != 0:
		text += ", trade %+d" % traded
	if routes > 0:
		text += ", routes +%s" % TradeRoutes.amount_text(routes)
	if TradeRoutes.limit(state, rules, player_id) > 0 or routes > 0:
		text += "\n" + TradeRoutes.describe_limit(state, rules, player_id)
	var held: PackedStringArray = []
	for id: String in _strategic_in_play(state, rules, player_id):
		held.append("%s %d" % [
			rules.terrain.resources[id].name, Resources.remaining(state, rules, player_id, id)
		])
	if not held.is_empty():
		text += "\n" + ", ".join(held)
	var luxuries: PackedStringArray = []
	for id: String in rules.terrain.resources:
		if rules.terrain.resources[id].kind != ResourceType.Kind.LUXURY:
			continue
		var copies: int = Resources.supply(state, rules, player_id, id)
		if copies > 0:
			var title: String = rules.terrain.resources[id].name
			luxuries.append(title if copies == 1 else "%s x%d" % [title, copies])
	# A few to a line, so that a rich player's list does not cross the screen.
	for i: int in range(0, luxuries.size(), 3):
		text += "\n" + ("Luxuries: " if i == 0 else "") + ", ".join(luxuries.slice(i, i + 3))
	var unpaid: int = state.players[player_id].unpaid_turns
	if unpaid > 0:
		text += "\nUpkeep unpaid for %d %s: -%d%% damage" % [
			unpaid, "turn" if unpaid == 1 else "turns", Economy.damage_penalty(state, rules, player_id)
		]
		var production: int = Economy.production_penalty(state, rules, player_id)
		if production > 0:
			text += ", -%d%% production" % production
	return text
