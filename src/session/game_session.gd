@abstract
class_name GameSession
extends RefCounted
## The only way the UI and map view reach a game.
##
## A session may be local or a connection to a remote host, so submitting a
## command returns nothing: the outcome arrives by signal, possibly much later.
## Several players may act at once; a session has no "current player".

## Sent to each local player after a command is applied, with only the events
## that player may know about, which can be none. A session may leave it out for
## another player's command that has no events for them and changes nothing they
## know.
@warning_ignore("unused_signal")
signal events_received(player_id: int, events: Array[GameEvent])

## A local player's command was refused, and nothing changed.
@warning_ignore("unused_signal")
signal command_rejected(player_id: int, reason: String)


## Set by a screen that wants to keep drawing while the AI plays. Turns of AI
## players then wait for advance(), in place of being played at once.
var paced: bool = false


## Whether an AI's turn is under way, or waiting for advance().
@abstract func is_ai_playing() -> bool


## Plays some of the AI's turn: at least one step, then more for up to this long.
@abstract func advance(budget_msec: int) -> void


## What an AI player would take in place of a draft put to it, as a deal from
## this player, or null if nothing would do. Nothing changes. `original` is an
## offer of the AI's that the draft was a counter to.
@abstract func suggest_deal(
	player_id: int, other_id: int, gives: Array[DealItem], asks: Array[DealItem],
	original: Deal = null
) -> Deal


## The players controlled from this machine.
@abstract func local_player_ids() -> Array[int]


## The local players who may act now, in ID order.
@abstract func acting_player_ids() -> Array[int]


## Sends a command for the player named in command.player_id.
@abstract func submit(command: Command) -> void


## A copy of the game as this player is allowed to know it, or null if the player
## is not local. Changing the copy has no effect on the game.
@abstract func get_view(player_id: int) -> GameState


## Saves the whole game. Returns why it failed, or an empty string. Only a session
## that holds the authoritative state can do this.
@abstract func save_game(path: String) -> String
