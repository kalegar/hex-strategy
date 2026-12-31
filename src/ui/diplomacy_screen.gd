class_name DiplomacyScreen
extends OverlayScreen
## Dealings with one met player: whether there is war, what has been agreed, and
## the way to declare war or to trade. Reads only the view it is given. Keys do
## nothing behind it.

signal declare_war_pressed(target_id: int)
signal trade_pressed(target_id: int)
signal cancel_agreement_pressed(target_id: int, kind: String, giver_id: int)

## The player being dealt with.
var other_id: int = 0
## Set before the screen is used, to name civilizations.
var rules: Ruleset

var _title: Label
var _leader: Label = Label.new()
var _status: Label = Label.new()
var _agreements: VBoxContainer = VBoxContainer.new()
var _war: Button
var _trade: Button


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.92)
	var column: VBoxContainer = add_column(12, 420.0)
	_title = make_heading(32)
	_leader.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_war = make_button("Declare war", func() -> void: declare_war_pressed.emit(other_id))
	_trade = make_button("Trade", func() -> void: trade_pressed.emit(other_id))
	var close: Button = make_button("Close (Esc)", hide)
	for child: Control in [_title, _leader, _status, _agreements, _war, _trade, close]:
		column.add_child(child)


func open_for(state: GameState, viewer_id: int, player_id: int) -> void:
	other_id = player_id
	show()
	show_state(state, viewer_id)


## Brings an open screen up to date, closing it if there is nothing left to deal
## with.
func show_state(state: GameState, viewer_id: int) -> void:
	if not visible:
		return
	if state.winner != 0 or not state.players.has(other_id) or state.players[other_id].eliminated:
		hide()
		return
	var other: PlayerState = state.players[other_id]
	var at_war: bool = state.diplomacy.at_war(viewer_id, other_id)
	_title.text = other.name
	var civilization: CivilizationType = null if rules == null \
			else rules.civilizations.get(other.civilization)
	# In games from before players went by it, the name does not say.
	if civilization != null and not other.name.begins_with(civilization.name):
		_title.text += " (%s)" % civilization.name
	var leader: LeaderType = null if rules == null else rules.leaders.get(other.leader)
	_leader.visible = leader != null and not other.name.contains("(%s)" % leader.name)
	_leader.text = "Led by " + leader.name if _leader.visible else ""
	_status.text = "At war" if at_war else "At peace"
	if at_war:
		_status.text += "\nWar score: you %+d, %s %+d" % [
			state.diplomacy.war_score(viewer_id, other_id), other.called(),
			state.diplomacy.war_score(other_id, viewer_id),
		]
	var truce: int = state.diplomacy.truce_turns(viewer_id, other_id)
	if truce > 0:
		_status.text += "\n" + DeclareWarCommand.held_by_peace(truce)
	if state.diplomacy.has_offered(other_id, viewer_id):
		_status.text += "\n%s has made you an offer" % other.called()
	var waiting: bool = not state.turns.can_act(viewer_id)
	_war.visible = not at_war
	_war.disabled = waiting or truce > 0
	for child: Node in _agreements.get_children():
		_agreements.remove_child(child)
		child.queue_free()
	for agreement: Agreement in state.diplomacy.agreements_between(viewer_id, other_id):
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = describe(state, viewer_id, agreement)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var end: Button = make_button("End", func() -> void:
			cancel_agreement_pressed.emit(other_id, agreement.kind, agreement.from)
		)
		end.disabled = waiting
		if agreement.paid and agreement.from == viewer_id:
			end.disabled = true
			label.text += "\n" + CancelAgreementCommand.PAID
		row.add_child(label)
		row.add_child(end)
		_agreements.add_child(row)


## One agreement, as told to one of the two in it.
static func describe(state: GameState, viewer_id: int, agreement: Agreement) -> String:
	var mine: bool = agreement.from == viewer_id
	var other: String = state.players[agreement.to if mine else agreement.from].called()
	var text: String
	if agreement.kind == Agreement.OPEN_BORDERS:
		text = "Your borders are open to %s" % other if mine \
				else "%s's borders are open to you" % other
	elif agreement.kind.begins_with(Agreement.RESOURCE_PREFIX):
		var what: String = "%d %s" % [
			agreement.amount, agreement.kind.trim_prefix(Agreement.RESOURCE_PREFIX).capitalize()
		]
		text = "You give %s %s" % [other, what] if mine else "%s gives you %s" % [other, what]
	else:
		text = "You pay %s %d gold a turn" % [other, agreement.amount] if mine \
				else "%s pays you %d gold a turn" % [other, agreement.amount]
	var turns: String = "1 turn" if agreement.turns_left == 1 else "%d turns" % agreement.turns_left
	return "%s (%s left)" % [text, turns]


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()
