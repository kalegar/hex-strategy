class_name CancelAgreementCommand
extends Command
## Ends open borders, gold per turn or a resource early. Either side may, except
## that what was paid for is ended only by the one receiving it.

## Why the giver cannot end what was paid for.
const PAID: String = "They paid for this, so only they can end it"

var target_id: int
var kind: String
## Which of the two is giving under the agreement.
var giver_id: int


static func create(
	player: int, target: int, agreement_kind: String, giver: int
) -> CancelAgreementCommand:
	var command: CancelAgreementCommand = CancelAgreementCommand.new()
	command.player_id = player
	command.target_id = target
	command.kind = agreement_kind
	command.giver_id = giver
	return command


func type_name() -> String:
	return "cancel_agreement"


func validate(state: GameState, _rules: Ruleset) -> String:
	if not state.players.has(target_id) or target_id == player_id:
		return "No such player"
	var problem: String = "There is no such agreement"
	for agreement: Agreement in state.diplomacy.agreements_between(player_id, target_id):
		if agreement.kind == kind and agreement.from == giver_id:
			if not agreement.paid or agreement.to == player_id:
				return ""
			problem = PAID
	return problem


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var other: int = target_id if giver_id == player_id else player_id
	# The giver ends only what was not paid for.
	state.diplomacy.end_agreements(kind, giver_id, other, player_id == giver_id)
	return GameEvent.for_each(
		[player_id, target_id], "agreement_cancelled",
		{"player_id": player_id, "target_id": target_id, "kind": kind}
	)


func write_data(data: Dictionary) -> void:
	data["target_id"] = target_id
	data["kind"] = kind
	data["giver_id"] = giver_id


func read_data(data: Dictionary) -> bool:
	var target: Variant = PlainData.read_int(data, "target_id")
	var agreement_kind: Variant = PlainData.read_string(data, "kind")
	var giver: Variant = PlainData.read_int(data, "giver_id")
	if target == null or agreement_kind == null or giver == null:
		return false
	target_id = target
	kind = agreement_kind
	giver_id = giver
	return true
