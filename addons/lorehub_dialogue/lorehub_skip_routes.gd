extends RefCounted
## Finds the paths through a dialogue or a route scope for the debug skip. Internal: call
## [method LoreHubRunner.get_skip_routes] or [method LoreHubStoryRunner.get_skip_routes].
##
## It plays a copy of the runner, tries every available option and route choice, and keeps each different state the
## paths end in. A state reached twice is explored once, so loops and hubs that come back to the same place end, and
## paths that lead to the same result are listed once, by the shortest path found first.

const _SkipRoute := preload("lorehub_skip_route.gd")

## How many steps (a line, an option or a route choice) a search may take before it stops.
const DEFAULT_MAX_STEPS := 5000
## How often one path may play the same dialogue. Hubs come back after each dialogue, so without a limit a path
## could replay them forever.
const MAX_PLAYS := 2


## Paths from the runner's current node to the end of its dialogue.
static func for_dialogue(runner: RefCounted, max_steps: int = DEFAULT_MAX_STEPS) -> Array:
	var probe: RefCounted = runner.get_script().new()
	probe.hide_unavailable_choices = true
	var start: Dictionary = runner._snapshot()
	probe._restore(start)
	var search := _new_search(max_steps)
	_add_names(search, probe.dialogue)
	_walk_dialogue(probe, search)
	return _routes(search, start.values, runner._state_key(), func(_state): return "The dialogue ends")


## Paths from where the story runner is until the route leaves [param scope_id] or the story ends.
static func for_scope(story_runner: RefCounted, scope_id: String, max_steps: int = DEFAULT_MAX_STEPS) -> Array:
	var story: RefCounted = story_runner.story
	var probe: RefCounted = story_runner.get_script().new(story)
	probe.runner.hide_unavailable_choices = true
	var start: Dictionary = story_runner._snapshot()
	probe._restore(start)
	var search := _new_search(max_steps)
	search.started = []
	var started: Array = search.started
	_add_names(search, probe.runner.dialogue)
	probe.dialogue_started.connect(
		func(dialogue_id, dialogue_name):
			started.append({"id": dialogue_id, "name": dialogue_name})
			_add_names(search, story.get_dialogue(dialogue_id))
	)
	_walk_scope(probe, scope_id, search)
	var describe := func(state: Dictionary) -> String:
		if not state.running:
			return "The story ends"
		if state.dialogue_id != "":
			return "Next: " + story.get_dialogue_name(state.dialogue_id)
		return "Next: pick a route (%s)" % ", ".join(state.choices.map(func(c): return c.name))
	var routes := _routes(search, start.runner.values, story_runner._state_key(), describe)
	for route in routes:
		route.target_id = scope_id
		# The dialogue the route goes on to is outside what was skipped: it is "Next", not a step.
		var next_id: String = route.state.dialogue_id
		if next_id != "" and not route.steps.is_empty() and route.steps[-1] == "Play: " + story.get_dialogue_name(next_id):
			route.steps.remove_at(route.steps.size() - 1)
	return routes


## True when [param scope_id] is [param target] or inside it.
static func is_within(story: RefCounted, scope_id: String, target: String) -> bool:
	var scope := scope_id
	var guard := 0
	while scope != "" and guard < 256:
		if scope == target:
			return true
		scope = story.get_parent_of(scope)
		guard += 1
	return false


static func _new_search(max_steps: int) -> Dictionary:
	return {"budget": max_steps, "truncated": false, "seen": {}, "ends": {}, "order": [], "names": {}}


static func _add_names(search: Dictionary, dialogue: Resource) -> void:
	if dialogue == null:
		return
	var variables: Dictionary = dialogue.get_variables()
	for id in variables:
		search.names[id] = str(variables[id].get("name", id))


static func _spend(search: Dictionary) -> bool:
	if search.budget <= 0:
		search.truncated = true
		return false
	search.budget -= 1
	return true


static func _record(search: Dictionary, key: String, state: Dictionary, steps: Array) -> void:
	if search.ends.has(key):
		if steps.size() < search.ends[key].steps.size():
			search.ends[key].steps = steps
		return
	search.ends[key] = {"state": state, "steps": steps}
	search.order.append(key)


static func _walk_dialogue(probe: RefCounted, search: Dictionary) -> void:
	# Breadth first, so the shortest path to each result is found first and a long loop can't starve the rest.
	var queue: Array = [{"state": probe._snapshot(), "steps": []}]
	var head := 0
	while head < queue.size():
		var item: Dictionary = queue[head]
		queue[head] = null
		head += 1
		probe._restore(item.state)
		var steps: Array = item.steps
		while true:
			if not _spend(search):
				return
			var key: String = probe._state_key()
			if not probe.is_running():
				_record(search, key, probe._snapshot(), steps)
				break
			if search.seen.has(key):
				break
			search.seen[key] = true
			var choices: Array = probe.get_choices()
			if choices.is_empty():
				probe.advance()
				continue
			var here: Dictionary = probe._snapshot()
			for choice in choices:
				probe._restore(here)
				probe.choose(choice)
				queue.append({"state": probe._snapshot(), "steps": steps + ['"%s"' % choice.text]})
			break


static func _walk_scope(probe: RefCounted, scope_id: String, search: Dictionary) -> void:
	var queue: Array = [{"state": probe._snapshot(), "steps": [], "plays": {}}]
	var head := 0
	while head < queue.size():
		var item: Dictionary = queue[head]
		queue[head] = null
		head += 1
		probe._restore(item.state)
		var steps: Array = item.steps
		var plays: Dictionary = item.plays
		while true:
			if not _spend(search):
				return
			var key: String = probe._state_key()
			if not probe.is_running() or not is_within(probe.story, probe.get_current_scope_id(), scope_id):
				_record(search, key, probe._snapshot(), steps)
				break
			if search.seen.has(key):
				break
			search.seen[key] = true
			var here: Dictionary = probe._snapshot()
			if probe.get_current_dialogue_id() != "" and probe.runner.is_running():
				var choices: Array = probe.runner.get_choices()
				if choices.is_empty():
					probe.runner.advance()
					if not _take_started(search, steps, plays):
						break
					continue
				var dialogue_name: String = probe.story.get_dialogue_name(probe.get_current_dialogue_id())
				for choice in choices:
					probe._restore(here)
					var next: Array = steps + ['%s: "%s"' % [dialogue_name, choice.text]]
					var next_plays := plays.duplicate()
					probe.runner.choose(choice)
					if _take_started(search, next, next_plays):
						queue.append({"state": probe._snapshot(), "steps": next, "plays": next_plays})
				break
			for choice in probe.get_route_choices():
				probe._restore(here)
				var next: Array = steps.duplicate()
				match choice.kind:
					"start":
						next.append("Hub: %s" % choice.name)
					"scope":
						next.append("Enter: %s" % choice.name)
					"end":
						next.append("End")
				var next_plays := plays.duplicate()
				probe.choose_route(choice)
				if _take_started(search, next, next_plays):
					queue.append({"state": probe._snapshot(), "steps": next, "plays": next_plays})
			break


# Dialogues that started during the last step become steps of the path. False when one of them was played more than
# MAX_PLAYS times on this path: a hub can be replayed forever, so such a path is dropped.
static func _take_started(search: Dictionary, steps: Array, plays: Dictionary) -> bool:
	var ok := true
	for started in search.started:
		plays[started.id] = plays.get(started.id, 0) + 1
		if plays[started.id] > MAX_PLAYS:
			ok = false
		steps.append("Play: %s" % started.name)
	search.started.clear()
	return ok


static func _routes(search: Dictionary, start_values: Dictionary, from_state: String, describe: Callable) -> Array:
	var routes: Array = []
	for key in search.order:
		var end: Dictionary = search.ends[key]
		var route := _SkipRoute.new()
		route.steps = PackedStringArray(end.steps)
		route.state = end.state
		route.from_state = from_state
		route.variable_names = search.names
		route.truncated = search.truncated
		route.ends_at = describe.call(end.state)
		var values: Dictionary = end.state.runner.values if end.state.has("runner") else end.state.values
		for id in values:
			if not start_values.has(id) or typeof(start_values[id]) != typeof(values[id]) or start_values[id] != values[id]:
				route.changes[str(search.names.get(id, id))] = values[id].duplicate() if values[id] is Array else values[id]
		route.index = routes.size()
		routes.append(route)
	return routes
