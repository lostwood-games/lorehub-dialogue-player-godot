class_name LoreHubRouteChoice
extends RefCounted
## A place the story can go next, when the route map gives the player more than one: the starts of a hub, or the
## links that leave a start or a dialogue.

## Typed id of where it leads: [code]"dialogue/<guid>"[/code], [code]"scope/<guid>"[/code],
## [code]"scope/<guid>/start/<guid>"[/code] or [code]"end"[/code].
var id := ""
## [code]"dialogue"[/code], [code]"scope"[/code], [code]"start"[/code] (a start of a hub) or [code]"end"[/code].
var kind := ""
## The dialogue's, scope's or start's name in LoreHub; "End" for the END.
var name := ""
## Position in the list, counted from 0, in the order of the route map.
var index := 0
## True once the player has been there in this playthrough: a dialogue played, a scope or a start entered.
var visited := false


func _to_string() -> String:
	return name
