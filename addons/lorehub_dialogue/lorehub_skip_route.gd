class_name LoreHubSkipRoute
extends RefCounted
## Debug: one way through a dialogue, scope or hub, found by [method LoreHubRunner.get_skip_routes] or
## [method LoreHubStoryRunner.get_skip_routes]. Skipping with it sets the variables, played nodes and selected
## options that this path would leave, so you pick a path, not variable values.

## What is skipped: [code]"dialogue/<guid>"[/code], [code]"scope/<guid>"[/code], or empty for a lone
## [LoreHubRunner].
var target_id := ""
## The path in order: the options picked ([code]"Ask about the ghost"[/code]), the dialogues played
## ([code]Play: Bard[/code]) and the route choices taken ([code]Hub: The ghost[/code]). Empty when the dialogue goes
## straight to its end.
var steps := PackedStringArray()
## Variables this path changes, by name, with the values they end with.
var changes := {}
## Where the game is after the skip, such as [code]"The dialogue ends"[/code] or [code]"Next: Epilogue"[/code].
var ends_at := ""
## Position in the list, counted from 0.
var index := 0
## True on every route of a list that stopped exploring at its step limit: other paths may exist.
var truncated := false

## Internal: the state the path ends in, the state it starts from, and variable names by id.
var state := {}
var from_state := ""
var variable_names := {}


## The path in one line: its steps, or "Straight to the end" when it has none.
func get_label() -> String:
	return "Straight to the end" if steps.is_empty() else "  >  ".join(steps)


func _to_string() -> String:
	return get_label()
