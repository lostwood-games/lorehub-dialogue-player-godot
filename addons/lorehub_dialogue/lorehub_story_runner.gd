class_name LoreHubStoryRunner
extends RefCounted
## Plays a [LoreHubStory] along its route map, from dialogue to dialogue, as planned in LoreHub's Route Planner.
##
## [codeblock]
## var story_runner := LoreHubStoryRunner.new(LoreHubStory.load_folder("res://story"))
## story_runner.runner.line_started.connect(_show_line)            # lines and choices as with LoreHubRunner
## story_runner.runner.choices_presented.connect(_show_choices)
## story_runner.route_choices_presented.connect(_show_route_choices)  # a hub, or a fork between dialogues
## story_runner.story_finished.connect(_roll_credits)
## story_runner.start()
## [/codeblock]
##
## The rules:
## [br]- [method start] begins at the story's game start: a dialogue's START, a start of a scope or the top level's
## START.
## [br]- When a dialogue ends, the route goes on along the links that leave it on its scope's map and whose
## [code]requires[/code] are met (all of them, or any one with [code]"requiresMatch": "any"[/code]). One open link
## is followed at once; two or more fire [signal route_choices_presented] and the game calls [method choose_route].
## [br]- A link to a scope enters it from its starts whose [code]requires[/code] are met. A scope with two or more
## starts is a hub: when more than one of them is open, the player picks one.
## [br]- A link to [code]"end"[/code] leaves the scope and goes on along the links that leave the scope on its
## parent's map; the top level's END ends the story.
## [br]- The game end set in LoreHub (Export Schema 2.3, [method LoreHubStory.get_game_end]) ends the story too: when
## it is a scope's END, reaching that END finishes the game instead of leaving the scope.
## [br]- A dialogue or scope with no open link out goes back to the hub when its scope is a hub, so the player
## picks a start again, and otherwise leaves the scope as if it were linked to END.
## [br]- Variables, played nodes and selected options carry over from dialogue to dialogue in one [LoreHubRunner].

## A dialogue of the route starts. Its lines come from [member runner].
signal dialogue_started(dialogue_id: String, dialogue_name: String)
## The route map leads to more than one place; call [method choose_route] with one of [param choices].
signal route_choices_presented(choices: Array)
## The route reached the game end (the top level's END unless LoreHub sets another), or a place with nowhere to go.
signal story_finished

const _Story := preload("lorehub_story.gd")
const _Runner := preload("lorehub_runner.gd")
const _RouteChoice := preload("lorehub_route_choice.gd")
const _Dialogue := preload("lorehub_dialogue.gd")
const _SkipRoute := preload("lorehub_skip_route.gd")
const _SkipRoutes := preload("lorehub_skip_routes.gd")

## How many route steps one call may take without reaching a dialogue or a choice, so a map that loops from END
## back to END can't hang the game.
const MAX_STEPS := 1000

## The story being played.
var story: _Story
## Plays the dialogues. Connect to its line_started, choices_presented, options_returned and variable_changed, and
## call its choose() and advance() as for a single dialogue. Its dialogue_finished fires after every dialogue.
var runner: _Runner

var _scope := ""  # the scope whose map the route is on, "" for the top level
var _dialogue_id := ""  # the dialogue being played, "" between dialogues
var _last_dialogue_id := ""
var _choices: Array = []  # route choices waiting for choose_route()
var _visited := {}  # typed id -> true
var _running := false
var _steps := 0


func _init(source: _Story = null) -> void:
	story = source
	runner = _Runner.new()
	runner.dialogue_finished.connect(_on_dialogue_finished)


## Starts the story at its game start, or at [param from]: a dialogue id, [code]"scope/<s>/start/<t>"[/code],
## [code]"scope/<s>"[/code] or [code]"start"[/code]. With [param keep_state] the variables and history of an earlier
## run or of [method set_state] are kept.
func start(from: String = "", keep_state: bool = false) -> void:
	if story == null:
		push_error("LoreHub: the story runner has no story.")
		return
	var target := from if from != "" else story.get_game_start()
	if target == "":
		push_error("LoreHub: the story has no game start. Sync again from LoreHub (Export Schema 2.2) or pass where to start.")
		return
	if not keep_state:
		_visited.clear()
		runner.reset_state()
	_running = true
	_steps = 0
	_choices.clear()
	if target.begins_with("dialogue/") or story.has_dialogue(target) and not target.begins_with("scope/"):
		_scope = story.get_scope_of(target)
		_play(target if target.begins_with("dialogue/") else "dialogue/" + target)
	elif target == _Dialogue.ROUTE_START:
		_scope = ""
		_from(_Dialogue.ROUTE_START)
	elif _Story.scope_of_start(target) != "":
		_scope = _Story.scope_of_start(target)
		_visited[_scope] = true
		_visited[target] = true
		_from(target)
	else:
		_enter_scope(target)


## Ends the story now.
func stop() -> void:
	if not _running:
		return
	_running = false
	_dialogue_id = ""
	_choices.clear()
	if runner.is_running():
		runner.stop()
	story_finished.emit()


func is_running() -> bool:
	return _running


## Typed id of the dialogue being played, empty between dialogues.
func get_current_dialogue_id() -> String:
	return _dialogue_id


## Typed id of the scope whose map the route is on, empty for the top level.
func get_current_scope_id() -> String:
	return _scope


## The route choices waiting for [method choose_route], empty when none are.
func get_route_choices() -> Array:
	return _choices.duplicate()


## True once the player has been there: a dialogue, a scope or a start, by typed id.
func is_visited(typed_id: String) -> bool:
	return _visited.has(typed_id)


## Takes one of the choices of [signal route_choices_presented].
func choose_route(choice: _RouteChoice) -> void:
	if choice == null:
		push_error("LoreHub: choose_route() needs a choice.")
		return
	choose_route_id(choice.id)


## Takes the route choice with this typed id.
func choose_route_id(typed_id: String) -> void:
	var picked: _RouteChoice = null
	for choice in _choices:
		if choice.id == typed_id:
			picked = choice
	if picked == null:
		push_error("LoreHub: %s is not one of the route choices." % typed_id)
		return
	_choices.clear()
	_steps = 0
	if picked.kind == "start":
		_visited[picked.id] = true
		_from(picked.id)
	else:
		_go(picked.id)


## Fires the signals of where the story is again without changing anything, such as after [method set_state]: the
## current line and choices, or the route choices.
func resume() -> void:
	if not _running:
		return
	if _dialogue_id != "" and runner.is_running():
		dialogue_started.emit(_dialogue_id, story.get_dialogue_name(_dialogue_id))
		runner.resume()
	elif not _choices.is_empty():
		route_choices_presented.emit(get_route_choices())


## Everything needed to continue later, as plain data for a save file: the dialogue state of [member runner], where
## the route is, the route choices waiting and the places visited.
func get_state() -> Dictionary:
	return {
		"dialogue": runner.get_state() if runner.dialogue != null else {},
		"dialogue_id": _dialogue_id,
		"last_dialogue_id": _last_dialogue_id,
		"scope_id": _scope,
		"route_choices": _choices.map(func(c): return c.id),
		"visited": _visited.keys(),
		"running": _running,
	}


## Restores what [method get_state] returned. Call [method resume] to show where the story is.
func set_state(state: Dictionary) -> void:
	_visited.clear()
	for id in state.get("visited", []):
		_visited[str(id)] = true
	_scope = str(state.get("scope_id", ""))
	_dialogue_id = str(state.get("dialogue_id", ""))
	_last_dialogue_id = str(state.get("last_dialogue_id", ""))
	var dialogue_for_state := _dialogue_id if _dialogue_id != "" else _last_dialogue_id
	if dialogue_for_state != "" and story.has_dialogue(dialogue_for_state):
		runner.set_dialogue(story.get_dialogue(dialogue_for_state))
		runner.set_state(state.get("dialogue", {}))
	_choices.clear()
	var index := 0
	for id in state.get("route_choices", []):
		var kind := "start" if _Story.scope_of_start(str(id)) != "" else _kind_of(str(id))
		_choices.append(_choice(str(id), kind, index))
		index += 1
	_running = bool(state.get("running", false))


## Debug: what can be skipped from where the story is, innermost first: the dialogue being played, then the scope the
## route is in and each scope around it. Each entry is [code]{"id": typed id, "kind": "dialogue", "scope" or "hub",
## "name": its name in LoreHub}[/code]. Pass an id to [method get_skip_routes].
func get_skip_targets() -> Array:
	var targets: Array = []
	if not _running:
		return targets
	if _dialogue_id != "" and runner.is_running():
		targets.append({"id": _dialogue_id, "kind": "dialogue", "name": story.get_dialogue_name(_dialogue_id)})
	var scope := _scope
	while scope != "":
		targets.append({"id": scope, "kind": "hub" if story.is_hub(scope) else "scope", "name": story.get_name_of(scope)})
		scope = story.get_parent_of(scope)
	return targets


## Debug: the ways the route can go through [param target_id], one of [method get_skip_targets]: to the end of the
## dialogue being played, or until the route leaves the scope or hub (or the story ends inside it). Each
## [LoreHubSkipRoute] is a path of choices, with the variables it leaves behind. Pass one to [method skip].
func get_skip_routes(target_id: String, max_steps: int = _SkipRoutes.DEFAULT_MAX_STEPS) -> Array:
	if not _running:
		return []
	if target_id.begins_with("dialogue/"):
		if target_id != _dialogue_id or not runner.is_running():
			push_error("LoreHub: %s is not the dialogue being played." % target_id)
			return []
		var routes := _SkipRoutes.for_dialogue(runner, max_steps)
		for route in routes:
			route.target_id = target_id
		return routes
	if not _SkipRoutes.is_within(story, _scope, target_id):
		push_error("LoreHub: the route is not in %s." % target_id)
		return []
	return _SkipRoutes.for_scope(self, target_id, max_steps)


## Debug: skips as if the player had taken [param route] from [method get_skip_routes]. Skipping a dialogue ends it
## and the route goes on from it as usual. Skipping a scope or hub puts the story where that path leaves it: in the
## next dialogue ([signal dialogue_started] and its first line), at route choices, or finished
## ([signal story_finished]). [signal LoreHubRunner.variable_changed] fires for each variable that changed.
func skip(route: _SkipRoute) -> void:
	if route == null or not _running:
		push_error("LoreHub: skip() needs a route and a running story.")
		return
	if route.target_id.begins_with("dialogue/"):
		runner.skip(route)
		return
	if route.from_state != _state_key():
		push_error("LoreHub: the route was found for another point of the story; ask get_skip_routes() again.")
		return
	runner._apply_snapshot(route.state.runner, route.variable_names)
	_restore_own(route.state)
	if not _running:
		story_finished.emit()
	else:
		resume()


func _snapshot() -> Dictionary:
	return {
		"runner": runner._snapshot(),
		"scope": _scope,
		"dialogue_id": _dialogue_id,
		"last_dialogue_id": _last_dialogue_id,
		"choices": _choices.duplicate(),
		"visited": _visited.duplicate(),
		"running": _running,
	}


func _restore(snapshot: Dictionary) -> void:
	runner._restore(snapshot.runner)
	_restore_own(snapshot)


func _restore_own(snapshot: Dictionary) -> void:
	_scope = snapshot.scope
	_dialogue_id = snapshot.dialogue_id
	_last_dialogue_id = snapshot.last_dialogue_id
	_choices = snapshot.choices.duplicate()
	_visited = snapshot.visited.duplicate()
	_running = snapshot.running
	_steps = 0


func _state_key() -> String:
	var visited := _visited.keys()
	visited.sort()
	return var_to_str(
		[runner._state_key(), _scope, _dialogue_id, _choices.map(func(c): return c.id), visited, _running]
	)


func _play(dialogue_id: String) -> void:
	var dialogue := story.get_dialogue(dialogue_id)
	if dialogue == null:
		_end_here(dialogue_id)
		return
	runner.set_dialogue(dialogue)
	_dialogue_id = dialogue_id
	_last_dialogue_id = dialogue_id
	_visited[dialogue_id] = true
	dialogue_started.emit(dialogue_id, dialogue.get_dialogue_name())
	if _dialogue_id != dialogue_id or not _running:
		return
	runner.start("", true)


func _on_dialogue_finished() -> void:
	if not _running or _dialogue_id == "":
		return
	var finished := _dialogue_id
	_dialogue_id = ""
	_steps = 0
	_from(finished)


# Goes on along the links that leave [param from] on the current scope's map.
func _from(from: String) -> void:
	if not _step():
		return
	var targets: Array = []
	for link in story.get_links(_scope):
		if str(link.get("from", "")) != from or not _requires_met(link.get("requires", []), link.get("requiresMatch", "")):
			continue
		if not targets.has(str(link.get("to", ""))):
			targets.append(str(link.get("to", "")))
	if targets.is_empty():
		_end_here(from)
	elif targets.size() == 1:
		_go(targets[0])
	else:
		var choices: Array = []
		for target in targets:
			choices.append(_choice(target, _kind_of(target), choices.size()))
		_present(choices)


# A place with no link out: back to the hub when the scope is one, else out through the scope's END.
func _end_here(_from_id: String) -> void:
	if story.is_hub(_scope):
		_enter_hub(_scope)
	else:
		_leave()


func _go(target: String) -> void:
	if not _step():
		return
	if target == _Dialogue.ROUTE_END or target == _scope + "/end":
		_leave()
	elif target.begins_with("dialogue/"):
		_play(target)
	elif target.begins_with("scope/"):
		_enter_scope(target)
	else:
		push_warning("LoreHub: the route map links to %s, which this player doesn't know." % target)
		_end_here(target)


func _enter_scope(scope_id: String) -> void:
	if story.get_scope(scope_id).is_empty():
		push_warning("LoreHub: the story has no scope %s." % scope_id)
		_end_here(scope_id)
		return
	_scope = scope_id
	_visited[scope_id] = true
	_enter_hub(scope_id)


# Opens a scope from its starts that are open now.
func _enter_hub(scope_id: String) -> void:
	if not _step():
		return
	var open: Array = []
	for start in story.get_starts(scope_id):
		if _requires_met(start.get("requires", [])):
			open.append(str(start.get("id", "")))
	if open.is_empty():
		# No way in: the route passes the scope by.
		_leave()
	elif open.size() == 1:
		_visited[open[0]] = true
		_from(open[0])
	else:
		var choices: Array = []
		for start_id in open:
			choices.append(_choice(start_id, "start", choices.size()))
		_present(choices)


# Leaves the current scope through its END. The game end finishes the story instead.
func _leave() -> void:
	if _scope == "" or story.get_game_end() == _scope + "/end":
		_finish()
		return
	var left := _scope
	_scope = story.get_parent_of(left)
	_from(left)


func _present(choices: Array) -> void:
	_choices = choices
	route_choices_presented.emit(get_route_choices())


func _finish() -> void:
	_running = false
	_dialogue_id = ""
	_choices.clear()
	story_finished.emit()


func _step() -> bool:
	_steps += 1
	if _steps > MAX_STEPS:
		push_error("LoreHub: the route map loops without reaching a dialogue; the story stops.")
		_finish()
		return false
	return true


# Every variable listed has one of its values, or one of them does with match "any". Empty is always met.
func _requires_met(requires: Variant, match_mode: Variant = "") -> bool:
	if typeof(requires) != TYPE_ARRAY or requires.is_empty():
		return true
	var met := 0
	for requirement in requires:
		var values: Array = requirement.get("values", [])
		if values.has(runner.get_variable_text(str(requirement.get("variableId", "")))):
			met += 1
	return met > 0 if str(match_mode) == "any" else met == requires.size()


func _kind_of(typed_id: String) -> String:
	if typed_id == _Dialogue.ROUTE_END or typed_id.ends_with("/end"):
		return "end"
	if typed_id.begins_with("dialogue/"):
		return "dialogue"
	return "scope"


func _choice(typed_id: String, kind: String, index: int) -> _RouteChoice:
	var choice := _RouteChoice.new()
	choice.id = typed_id
	choice.kind = kind
	choice.name = story.get_name_of(typed_id)
	choice.index = index
	choice.visited = _visited.has(typed_id)
	return choice
