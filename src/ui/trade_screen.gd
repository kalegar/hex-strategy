class_name TradeScreen
extends OverlayScreen
## Puts a deal together with one player: theirs on the left, the viewer's on the
## right. What can be listed comes from the deal items themselves. It stays open
## after an offer to an AI player, to show the answer. Reads only the
## view it is given. Keys do nothing behind it.

signal offer_pressed(target_id: int, gives: Array[DealItem], asks: Array[DealItem])
signal answer_pressed(target_id: int, offer_id: int, accept: bool)
signal terms_asked(target_id: int, gives: Array[DealItem], asks: Array[DealItem], original: Deal)

## Asking for more than they have only comes to light when they answer.
const MAX_AMOUNT: int = 9999
## The room for the two sides, which leaves the buttons on screen in a small window.
const SIDES_HEIGHT: float = 300.0

## The player being dealt with.
var other_id: int = 0

var _state: GameState
var _rules: Ruleset
var _viewer: int
## What each side gives in the deal being put together, the viewer's first.
var _mine: Array[DealItem] = []
var _theirs: Array[DealItem] = []
## The standing offer the draft was started from, or 0.
var _offer_id: int = 0
## Whether the draft has been changed since.
var _changed: bool = false
## Whether an offer to an AI player has yet to be answered.
var _awaiting: bool = false
## Whether the AI took the deal, which is then shown as it was made.
var _accepted: bool = false
## Whether the AI did not take the draft, which cannot be sent again unchanged.
var _refused: bool = false
## The offer the AI player made, for as long as the screen is open.
var _first: Deal
## Whether the draft shows terms the AI has said it would take, and what the
## draft was before, as [mine, theirs].
var _suggested: bool = false
var _own: Array = []
var _ask: Button
var _answer: Label = Label.new()
var _title: Label
var _status: Label = Label.new()
var _their_column: VBoxContainer = VBoxContainer.new()
var _my_column: VBoxContainer = VBoxContainer.new()
var _send: Button
var _accept: Button
var _reject: Button


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.96)
	var column: VBoxContainer = add_column(12, 640.0)
	_title = make_heading(28)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_answer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_answer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_answer.add_theme_font_size_override("font_size", 20)
	var sides: HBoxContainer = HBoxContainer.new()
	sides.add_theme_constant_override("separation", 24)
	sides.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A player with many cities has more to list than fits.
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, SIDES_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(sides)
	for side_column: VBoxContainer in [_their_column, _my_column]:
		side_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.add_child(side_column)
	_accept = make_button("Accept", _press_accept)
	_send = make_button("Offer", _send_offer)
	_reject = make_button("Reject", _press_reject)
	_ask = make_button("What would make this deal work?", _ask_terms)
	var close: Button = make_button("Close (Esc)", hide)
	for child: Control in [_title, _status, scroll, _answer, _accept, _send, _ask, _reject, close]:
		column.add_child(child)


func open_for(state: GameState, rules: Ruleset, viewer_id: int, player_id: int) -> void:
	other_id = player_id
	_viewer = viewer_id
	_rules = rules
	show()
	_offer_id = -1
	_awaiting = false
	_accepted = false
	_first = null
	_suggested = false
	show_state(state)


## Brings an open screen up to date, starting the draft again if the standing
## offer has changed, and closing it if there is nobody to deal with.
func show_state(state: GameState) -> void:
	if not visible:
		return
	if state.winner != 0 or not state.players.has(other_id) or state.players[other_id].eliminated:
		hide()
		return
	_state = state
	var offer: Deal = state.diplomacy.offer_between(_viewer, other_id)
	var standing: int = offer.id if offer != null else 0
	# A draft that has been sent, or agreed to, is left as it is.
	if standing != _offer_id and not _awaiting and not _accepted:
		_offer_id = standing
		_changed = false
		_refused = false
		_suggested = false
		_first = null
		# Copied, as amounts are edited in place.
		if offer != null and offer.from == other_id:
			_first = Deal.new(offer.from, offer.to)
			_first.gives = _copy(offer.gives)
			_first.asks = _copy(offer.asks)
		_answer.text = ""
		_mine.clear()
		_theirs.clear()
		if offer != null:
			_mine.assign(offer.gives if offer.from == _viewer else offer.asks)
			_theirs.assign(offer.asks if offer.from == _viewer else offer.gives)
	_fill()


## Shows what an AI player made of the offer just sent to it. A deal not taken
## keeps its terms, to be changed.
func show_answer(accepted: bool, text: String) -> void:
	if not visible or not _awaiting:
		return
	_awaiting = false
	_accepted = accepted
	_refused = not accepted
	_changed = false
	# No offer stands now, and the draft is kept.
	_offer_id = 0
	_answer.text = text
	_fill()


## Shows the terms an AI player would take, or that there are none.
func show_terms(deal: Deal) -> void:
	if not visible:
		return
	var who: String = _state.players[other_id].called()
	if deal == null:
		_answer.text = "No terms would satisfy %s" % who
	else:
		_own = [_mine.duplicate(), _theirs.duplicate()]
		_mine.assign(deal.gives)
		_theirs.assign(deal.asks)
		_suggested = true
		_answer.text = "%s would accept these terms" % who
	_fill()


## Says why the offer just sent could not be made.
func show_rejection(reason: String) -> void:
	if not visible or not _awaiting:
		return
	_awaiting = false
	_answer.text = reason
	_fill()


## The column for one side of the deal.
func side(mine: bool) -> VBoxContainer:
	return _my_column if mine else _their_column


func draft_of(mine: bool) -> Array[DealItem]:
	return _mine if mine else _theirs


func _fill() -> void:
	var other: PlayerState = _state.players[other_id]
	_title.text = "Trade with %s" % other.name
	var offer: Deal = _state.diplomacy.offer_between(_viewer, other_id)
	var theirs: bool = offer != null and offer.from == other_id
	var status: PackedStringArray = []
	if theirs:
		status.append("%s has made you an offer" % other.called())
	elif offer != null:
		status.append("Your offer is waiting for an answer")
	if _state.diplomacy.at_war(_viewer, other_id):
		status.append("At war: a deal must include a peace treaty")
	_status.text = "\n".join(status)
	_answer.visible = not _answer.text.is_empty()
	_fill_side(false, other.called(), other_id, _viewer)
	_fill_side(true, "You", _viewer, other_id)
	_show_buttons()


func _show_buttons() -> void:
	var offer: Deal = _state.diplomacy.offer_between(_viewer, other_id)
	var theirs: bool = offer != null and offer.from == other_id
	var waiting: bool = not _state.turns.can_act(_viewer)
	var empty: bool = _mine.is_empty() and _theirs.is_empty()
	_accept.visible = theirs and not _changed and not _accepted
	_accept.disabled = waiting
	_send.visible = not _accept.visible and not _accepted
	_send.text = "Send counter-offer" if theirs else "Offer"
	_send.disabled = waiting or empty or _awaiting \
			or ((offer != null or _refused) and not _changed)
	_reject.visible = offer != null and not _accepted
	_reject.text = "Reject" if theirs else "Withdraw offer"
	_reject.disabled = waiting
	if _suggested:
		_accept.visible = true
		_send.visible = false
		_reject.visible = true
		_reject.text = "Reject"
	# There must be something to work from, though at war peace is enough.
	_ask.visible = _state.players[other_id].ai and not _accepted and not _suggested
	_ask.disabled = waiting or _awaiting or (theirs and not _changed and not _refused) \
			or (empty and _original() == null and not _state.diplomacy.at_war(_viewer, other_id))


func _fill_side(mine: bool, heading: String, giver: int, receiver: int) -> void:
	var column: VBoxContainer = side(mine)
	for child: Node in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var draft: Array[DealItem] = draft_of(mine)
	column.add_child(make_heading(20, heading))
	column.add_child(make_heading(14, "In the deal" if _accepted else "In the deal (click to remove)"))
	for item: DealItem in draft:
		var row: HBoxContainer = HBoxContainer.new()
		var remove: Button = make_button(item.label(_state), _remove.bind(mine, item))
		remove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		remove.disabled = _accepted
		row.add_child(remove)
		if item.has_amount():
			row.add_child(_amount_box(item, remove, giver))
		column.add_child(row)
	if _accepted:
		return
	column.add_child(make_heading(14, "Can give"))
	for script: GDScript in GameTypes.deal_item_types():
		var probe: DealItem = script.new()
		for item: DealItem in probe.options(_state, _rules, giver):
			if draft.any(func(held: DealItem) -> bool: return held.key() == item.key()) \
					or not item.public_problem(_state, _rules, giver, receiver).is_empty():
				continue
			# A treasury the viewer can see cannot be overdrawn.
			if mine and item is GoldItem and _state.players[giver].gold < 1:
				continue
			if mine and item is GoldPerTurnItem and Economy.gain(_state, _rules, _viewer) < 1:
				continue
			if mine and (item is ResourceItem or item is LuxuryItem) \
					and Resources.spare(_state, _rules, _viewer, item.get("resource_id")) < 1:
				continue
			var label: String = item.label(_state).get_slice(":", 0) if item.has_amount() \
					else item.label(_state)
			column.add_child(make_button(label, _add.bind(mine, item)))


func _amount_box(item: DealItem, shown: Button, giver: int) -> SpinBox:
	var box: SpinBox = SpinBox.new()
	box.min_value = 1
	var limit: int = MAX_AMOUNT
	# What has been paid is no longer to hand, so does not limit what is shown.
	if _accepted:
		box.editable = false
	elif item is GoldItem and giver == _viewer:
		limit = maxi(1, _state.players[giver].gold)
	elif item is GoldPerTurnItem and giver == _viewer:
		limit = maxi(1, Economy.gain(_state, _rules, _viewer))
	elif item is ResourceItem and giver == _viewer:
		limit = maxi(1, Resources.spare(_state, _rules, _viewer, item.get("resource_id")))
	box.max_value = limit
	box.value = item.get("amount")
	box.value_changed.connect(func(value: float) -> void:
		item.set("amount", int(value))
		shown.text = item.label(_state)
		_mark_changed()
	)
	return box


func _add(mine: bool, item: DealItem) -> void:
	draft_of(mine).append(item)
	if item.is_mutual():
		draft_of(not mine).append(item)
	_change()
	_fill()


func _remove(mine: bool, item: DealItem) -> void:
	draft_of(mine).erase(item)
	if item.is_mutual():
		var others: Array[DealItem] = draft_of(not mine)
		others.assign(others.filter(func(held: DealItem) -> bool: return held.key() != item.key()))
	_change()
	_fill()


## The draft is no longer what was last answered.
func _change() -> void:
	_suggested = false
	_changed = true
	_answer.text = ""


## Buttons are brought up to date without rebuilding the row being typed in.
func _mark_changed() -> void:
	_change()
	_answer.hide()
	_show_buttons()


## The AI offer that the draft is a refused counter to, or null.
func _original() -> Deal:
	return _first if _refused else null


func _ask_terms() -> void:
	terms_asked.emit(other_id, _copy(_mine), _copy(_theirs), _original())


## Suggested terms are sent as an offer, which the AI takes.
func _press_accept() -> void:
	if _suggested:
		_suggested = false
		_send_offer()
	else:
		answer_pressed.emit(other_id, _offer_id, true)


## Turning down suggested terms goes back to the player's own.
func _press_reject() -> void:
	if _suggested:
		_suggested = false
		_mine.assign(_own[0])
		_theirs.assign(_own[1])
		_answer.text = ""
		_fill()
	else:
		answer_pressed.emit(other_id, _offer_id, false)


static func _copy(items: Array[DealItem]) -> Array[DealItem]:
	var result: Array[DealItem] = []
	result.assign(DealItem.list_from_data(DealItem.list_to_data(items)))
	return result


## Copies, so that editing the draft afterwards does not change what was sent.
func _send_offer() -> void:
	var gives: Array[DealItem] = _copy(_mine)
	var asks: Array[DealItem] = _copy(_theirs)
	_answer.text = ""
	_awaiting = _state.players[other_id].ai
	offer_pressed.emit(other_id, gives, asks)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	# Typing an amount goes to its box.
	if get_viewport().gui_get_focus_owner() is LineEdit and key.keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()
