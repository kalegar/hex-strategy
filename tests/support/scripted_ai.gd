extends AiPlayer
## An AI that does what a test tells it to, before (or instead of) what the real
## one would.

## Called with the view and player ID. Returns the commands to try first.
var script_commands: Callable
## Leaves the real AI's choices out, so that only the scripted ones are tried.
var only_scripted: bool = false


func commands(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	if script_commands.is_valid():
		result.assign(script_commands.call(view, player_id))
	if not only_scripted:
		result.append_array(super.commands(view, rules, player_id))
	return result
