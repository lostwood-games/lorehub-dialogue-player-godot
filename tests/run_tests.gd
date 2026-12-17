extends SceneTree
## Headless tests of the runner against the rules of LoreHub's player.
## Run from the godot/ folder: godot --headless --path . -s res://tests/run_tests.gd

const Dialogue := preload("res://addons/lorehub_dialogue/lorehub_dialogue.gd")
const Runner := preload("res://addons/lorehub_dialogue/lorehub_runner.gd")
const Story := preload("res://addons/lorehub_dialogue/lorehub_story.gd")
const StoryRunner := preload("res://addons/lorehub_dialogue/lorehub_story_runner.gd")

const N1 := "aaaaaaaa-0000-4000-8000-000000000001"
const N2 := "aaaaaaaa-0000-4000-8000-000000000002"
const N3 := "aaaaaaaa-0000-4000-8000-000000000003"
const N4 := "aaaaaaaa-0000-4000-8000-000000000004"
const N6 := "aaaaaaaa-0000-4000-8000-000000000006"
const O1 := "bbbbbbbb-0000-4000-8000-000000000001"
const O2 := "bbbbbbbb-0000-4000-8000-000000000002"
const O3 := "bbbbbbbb-0000-4000-8000-000000000003"

var _failures: Array[String] = []
var _checks := 0
var _test := ""


func _init() -> void:
	for method in get_method_list():
		var method_name: String = method["name"]
		if method_name.begins_with("test_"):
			_test = method_name
			call(method_name)
	if _failures.is_empty():
		print("LoreHub tests: %d checks passed." % _checks)
		quit(0)
	else:
		for failure in _failures:
			printerr(failure)
		printerr("LoreHub tests: %d of %d checks failed." % [_failures.size(), _checks])
		quit(1)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append("FAIL %s: %s" % [_test, message])


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	check(
		typeof(actual) == typeof(expected) and actual == expected,
		"%s: expected %s, got %s" % [message, var_to_str(expected), var_to_str(actual)]
	)


func load_tavern() -> Dialogue:
	return Dialogue.load_from_file("res://tests/tavern.json")


func ids(choices: Array) -> Array:
	return choices.map(func(c): return c.id)


func test_loads_the_export() -> void:
	var dialogue := load_tavern()
	check(dialogue != null, "the tavern export loads")
	check_eq(dialogue.get_dialogue_name(), "Tavern: Kael the barkeep", "dialogue name")
	check_eq(dialogue.get_start_node_id(), N1, "start node from the dialogue's link")
	check_eq(dialogue.get_node_ids().size(), 5, "node count")


func test_loads_every_source() -> void:
	var json_resource: JSON = load("res://tests/tavern.json")
	check(json_resource != null, "Godot loads the .json export as a JSON resource")
	check(Dialogue.from_source(json_resource) != null, "from a JSON resource")
	check(Dialogue.from_source("res://tests/tavern.json") != null, "from a path")
	check(Dialogue.from_source(json_resource.data) != null, "from a Dictionary")
	var runner := Runner.new(json_resource)
	runner.start()
	check_eq(runner.get_current_line().node_id, N1, "the runner takes the JSON resource directly")


func test_rejects_other_files() -> void:
	check(
		Dialogue.from_json_string('{"type":"@lorehub/export-schema","apiVersion":"3.0.0","resources":[]}') == null,
		"a newer major schema is refused"
	)
	check(Dialogue.from_json_string('{"type":"something-else"}') == null, "another JSON file is refused")
	check(Dialogue.from_json_string("not json") == null, "text that is not JSON is refused")
	check(
		Dialogue.from_json_string('{"type":"@lorehub/export-schema","apiVersion":"2.1.0","resources":[]}') != null,
		"a newer minor schema is read"
	)


func test_first_line_speaker_meta_and_variables() -> void:
	var runner := Runner.new(load_tavern())
	var lines: Array = []
	runner.line_started.connect(func(line): lines.append(line))
	runner.start()
	check_eq(lines.size(), 1, "one line on start")
	var line = lines[0]
	check_eq(line.node_id, N1, "starts on the first node")
	check_eq(line.speaker_name, "Kael", "speaker is the document name")
	check_eq(line.speaker_id, "ca2f5193-a3e0-41dd-830a-491132090d34", "speaker id")
	check_eq(line.text, "Back again, traveller?", "text")
	check_eq(line.meta.get("mood"), "grumpy", "text meta data")
	check_eq(line.meta.get("wait"), 2, "integer meta data is an int")
	check(line.has_options, "the first node has options")
	check_eq(runner.get_variable("met_kael"), true, "entering the node set met_kael")
	check_eq(runner.get_variable("gold"), 5, "gold starts at its default")
	check(runner.is_node_played(N1), "the node is played")


func test_custom_speaker_name_and_multi_part_text() -> void:
	var runner := Runner.new(load_tavern())
	runner.start(N2)
	check_eq(runner.get_current_line().speaker_name, "Barkeep", "custom name wins over the document name")
	runner.start(N3)
	check_eq(runner.get_current_line().text, "The road north is closed.\nHas been for a week.", "text parts joined")


func test_hidden_choices_and_state_conditions() -> void:
	var runner := Runner.new(load_tavern())
	var presented: Array = []
	runner.choices_presented.connect(func(choices): presented.append(choices))
	runner.start()
	check_eq(ids(presented[0]), [O2, O3], "the drink needs 10 gold and is hidden; short option ids work")
	runner.choose(presented[0][0])
	check(runner.is_option_selected(O2), "the picked option is selected")
	check_eq(runner.get_current_line().node_id, N3, "the option's link leads to Oliver")
	check_eq(runner.get_variable("trust"), 2, "trust added on entering")
	runner.advance()
	check_eq(runner.get_current_line().node_id, N1, "trust 2 fails the >= 3 link, the next link is followed")
	check_eq(ids(runner.get_choices()), [O3], "asking about the road is hidden once selected")
	var finished := [false]
	runner.dialogue_finished.connect(func(): finished[0] = true)
	runner.choose_id(O3)
	check(finished[0], "leaving without the secret has no passing link and ends the dialogue")
	check(not runner.is_running(), "not running after the end")


func test_full_route_with_gold() -> void:
	var runner := Runner.new(load_tavern())
	runner.set_variable("gold", 20)
	runner.start("", true)
	check_eq(ids(runner.get_choices()), [O1, O2, O3], "enough gold shows the drink")
	runner.choose_id(O1)
	check_eq(runner.get_variable("gold"), 10, "the drink subtracts 10 gold")
	check_eq(runner.get_variable("trust"), 1, "the drink adds trust")
	runner.advance()
	runner.choose_id(O2)
	check_eq(runner.get_variable("trust"), 3, "trust is 3 after the road")
	runner.advance()
	check_eq(runner.get_current_line().node_id, N4, "trust 3 passes the secret link")
	runner.advance()
	check_eq(ids(runner.get_choices()), [O1, O3], "10 gold still meets >= 10")
	runner.choose_id(O3)
	check_eq(runner.get_current_line().node_id, N6, "the secret was played, so leaving says goodbye")
	runner.advance()
	check(not runner.is_running(), "a node without links ends the dialogue")


func test_unavailable_choices_can_be_shown() -> void:
	var runner := Runner.new(load_tavern())
	runner.hide_unavailable_choices = false
	runner.start()
	var choices := runner.get_choices()
	check_eq(ids(choices), [O1, O2, O3], "all options when hidden ones are shown")
	check(not choices[0].available, "the drink is not available")
	check_eq(choices[0].failing_conditions.size(), 1, "one failing condition")
	runner.choose(choices[0])
	check_eq(runner.get_current_line().node_id, N1, "an unavailable choice can't be picked")


func test_unsigned_number_stays_at_zero() -> void:
	var runner := Runner.new(load_tavern())
	runner.set_variable("gold", 3)
	runner.start(N2, true)
	check_eq(runner.get_variable("gold"), 0, "subtracting 10 from 3 leaves 0")
	runner.set_variable("gold", -5)
	check_eq(runner.get_variable("gold"), 0, "set_variable can't make it negative either")


func test_variable_changed_signal() -> void:
	var runner := Runner.new(load_tavern())
	var changes := {}
	runner.variable_changed.connect(func(variable_name, value): changes[variable_name] = value)
	runner.start()
	check_eq(changes, {"met_kael": true}, "only changed variables are reported")


func test_state_round_trip() -> void:
	var runner := Runner.new(load_tavern())
	runner.start()
	runner.choose_id(O2)
	var state := runner.get_state()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(state))
	var restored := Runner.new(load_tavern())
	restored.set_state(saved)
	check(restored.is_running(), "a saved running dialogue runs again")
	check_eq(restored.get_current_line().node_id, N3, "on the saved node")
	check_eq(restored.get_variable("trust"), 2, "number survives JSON as an int")
	check_eq(restored.get_variable("met_kael"), true, "bool survives")
	check(restored.is_option_selected(O2), "selected options survive")
	var lines: Array = []
	restored.line_started.connect(func(line): lines.append(line))
	restored.resume()
	check_eq(lines.size(), 1, "resume shows the line again")
	check_eq(restored.get_variable("trust"), 2, "resume doesn't apply the node's variables again")
	restored.advance()
	check_eq(ids(restored.get_choices()), [O3], "state conditions still read the restored selection")


func test_stop_from_a_handler() -> void:
	var runner := Runner.new(load_tavern())
	var presented := [false]
	runner.choices_presented.connect(func(_c): presented[0] = true)
	runner.line_started.connect(func(_line): runner.stop())
	runner.start()
	check(not runner.is_running(), "stopped")
	check(not presented[0], "no choices after stop() in line_started")


func test_later_reference_is_part_of_the_line_and_dialogue_name() -> void:
	var dialogue := Dialogue.from_data({
		"type": "@lorehub/export-schema",
		"apiVersion": "2.0.0",
		"resources": [
			{"type": "@lorehub/dialogue", "apiVersion": "2.0.0", "id": "dialogue/d1", "name": "Scene 01"},
			{"type": "@lorehub/document", "apiVersion": "1.0.0", "id": "doc-kael", "name": "Kael"},
			{"type": "@lorehub/document", "apiVersion": "1.0.0", "id": "doc-oliver", "name": "Oliver"},
			{"type": "@lorehub/dialogue-node", "apiVersion": "2.0.0", "id": "dialogue/d1/dialogue-node/n1", "contentBlockId": "n1"},
			{"type": "@lorehub/content-block", "apiVersion": "1.0.0", "id": "n1", "content": [
				{"documentId": "doc-kael", "text": null},
				{"text": "Have you seen"},
				{"documentId": "doc-oliver", "text": null},
				{"text": "today?"},
			]},
			{"type": "@lorehub/dialogue-link", "apiVersion": "1.0.0", "id": "dialogue/d1/dialogue-link/l1", "from": "dialogue/d1", "to": "dialogue/d1/dialogue-node/n1"},
		],
	})
	check_eq(dialogue.get_dialogue_name(), "Scene 01", "the dialogue name is read")
	var runner := Runner.new(dialogue)
	runner.start()
	var line := runner.get_current_line()
	check_eq(line.speaker_name, "Kael", "the first reference is the speaker")
	check_eq(line.text, "Have you seen\nOliver\ntoday?", "a later reference keeps its text in the line")


# --- Export Schema 2.1 and 2.2: features.json and the story/ folder ---

const F := "dialogue/fea70000-0000-4000-8000-000000000001"
const DOC_TAVERN := "dddddddd-0000-4000-8000-000000000002"
const DOC_POTION := "dddddddd-0000-4000-8000-000000000003"
const DOC_SWORD := "dddddddd-0000-4000-8000-000000000004"
const DOC_KAEL := "dddddddd-0000-4000-8000-000000000001"
const S_ACT := "scope/5c0e0000-0000-4000-8000-000000000001"
const S_CH1 := "scope/5c0e0000-0000-4000-8000-000000000002"
const S_HUB := "scope/5c0e0000-0000-4000-8000-000000000003"
const D_INTRO := "dialogue/d1a10000-0000-4000-8000-000000000001"
const D_FORK_A := "dialogue/d1a10000-0000-4000-8000-000000000002"
const D_FORK_B := "dialogue/d1a10000-0000-4000-8000-000000000003"
const D_BARKEEP := "dialogue/d1a10000-0000-4000-8000-000000000004"
const D_BARD := "dialogue/d1a10000-0000-4000-8000-000000000005"
const D_EPILOGUE := "dialogue/d1a10000-0000-4000-8000-000000000007"


func fnode(n: int) -> String:
	return "a1a10000-0000-4000-8000-%012d" % n


func fopt(n: int) -> String:
	return "0b0b0000-0000-4000-8000-%012d" % n


func features_runner() -> Runner:
	return Runner.new("res://tests/features.json")


func test_reads_schema_2_2_resources() -> void:
	var dialogue := Dialogue.load_from_file("res://tests/features.json")
	check(dialogue != null, "a 2.2.0 export loads")
	check_eq(dialogue.get_schema_version(), "2.2.0", "schema version")
	check(dialogue.has_route_map(), "it has the route map")
	check_eq(dialogue.get_route_scopes().size(), 3, "every route scope of the story")
	check_eq(dialogue.get_game_start(), "start", "game start from the Game resource")
	check_eq(dialogue.get_game().get("id"), "game/6a3e0000-0000-4000-8000-000000000001", "game id")
	check_eq(dialogue.get_document(DOC_KAEL).get("template"), "Character", "document template (Document v1.1)")
	check_eq(dialogue.get_document_name(DOC_TAVERN), "The Drowned Rat", "document name")
	var intro := Dialogue.load_from_file("res://tests/story/act-i/chapter-1/intro.json")
	check_eq(intro.get_scope_id(), S_CH1, "the dialogue's scope (Dialogue v2.1)")
	check_eq(Dialogue.load_from_file("res://tests/story/epilogue.json").get_scope_id(), "", "a dialogue in no scope")
	var early := Dialogue.from_data({
		"type": "@lorehub/export-schema", "apiVersion": "2.2.0",
		"resources": [{"type": "@lorehub/route-map", "apiVersion": "1.1.0", "children": [], "links": [], "gameStart": "start"}],
	})
	check_eq(early.get_game_start(), "start", "an early 2.2 export with gameStart on the route map")


func test_new_variable_types_and_meta() -> void:
	var runner := features_runner()
	var lines: Array = []
	runner.line_started.connect(func(line): lines.append(line))
	check_eq(runner.get_variable("faction"), "guild", "a text list starts at its default")
	check_eq(runner.get_variable("location"), "", "a document starts empty")
	check_eq(runner.get_variable("inventory"), [], "a document list starts empty")
	runner.start()
	check_eq(runner.get_variable("faction"), "crown", "set a text list")
	check_eq(runner.get_variable("location"), DOC_TAVERN, "set a document")
	check_eq(runner.get_variable("inventory"), [DOC_POTION], "add to a document list")
	check_eq(runner.get_variable_text("eeeeeeee-0000-4000-8000-000000000005"), '["%s"]' % DOC_POTION, "list as LoreHub text")
	var line = lines[0]
	check_eq(line.meta.get("mood"), "tense", "text list meta")
	check_eq(line.meta.get("close_up"), true, "boolean meta is a bool")
	check_eq(line.meta.get("present"), [DOC_KAEL], "document list meta is an Array")
	check_eq(line.meta.get("angle"), 45, "integer list meta is an int")
	check_eq(line.meta.get("place"), DOC_TAVERN, "document meta is the id")
	check_eq(line.meta.get("prop"), "", "asset meta")
	check_eq(line.connected_document_ids, PackedStringArray([DOC_POTION, DOC_TAVERN]), "connected documents")
	runner.set_variable("inventory", [DOC_SWORD, DOC_SWORD])
	check_eq(runner.get_variable("inventory"), [DOC_SWORD], "set_variable keeps a document once")
	runner.set_variable("inventory", '["%s"]' % DOC_POTION)
	check_eq(runner.get_variable("inventory"), [DOC_POTION], "set_variable takes LoreHub's JSON text")
	var state := runner.get_state()
	var other := features_runner()
	other.set_state(JSON.parse_string(JSON.stringify(state)))
	check_eq(other.get_variable("inventory"), [DOC_POTION], "a document list survives a JSON save")
	check_eq(other.get_variable("faction"), "crown", "a text list survives a JSON save")


func test_any_condition_and_list_conditions() -> void:
	var runner := features_runner()
	runner.hide_unavailable_choices = false
	runner.start()
	var choices := runner.get_choices()
	check_eq(choices[0].available, false, "OR option: neither condition met")
	check_eq(choices[1].available, true, "text list ==, document list contains and document != all met")
	runner.set_variable("gold", 10)
	check_eq(runner.get_choices()[0].available, true, "OR option: one condition is enough")
	runner.set_variable("gold", 0)
	runner.set_variable("has_key", true)
	check_eq(runner.get_choices()[0].available, true, "OR option: the other condition is enough")
	runner.set_variable("faction", "rebels")
	check_eq(runner.get_choices()[1].available, false, "text list == fails")


func test_return_to_options() -> void:
	var runner := features_runner()
	var lines: Array = []
	var returns: Array = []
	var presented: Array = []
	runner.line_started.connect(func(line): lines.append(line.node_id))
	runner.options_returned.connect(func(line): returns.append(line.node_id))
	runner.choices_presented.connect(func(choices): presented.append(ids(choices)))
	runner.start()
	runner.set_variable("location", "")
	runner.set_variable("location", DOC_TAVERN)
	runner.choose_id(fopt(3))  # Where are we? -> answer, back to the options
	check_eq(lines, [fnode(1), fnode(3)], "the answer plays")
	runner.advance()
	check_eq(returns, [fnode(1)], "the link returns to the options")
	check_eq(lines.size(), 2, "the node's line is not shown again")
	check_eq(presented[-1], [fopt(2), fopt(4)], "the asked question is hidden on return")
	check_eq(runner.get_variable("inventory"), [DOC_POTION], "setVariableOnStart doesn't run again")
	runner.choose_id(fopt(2))  # royal answer swaps the potion for a sword
	check_eq(runner.get_variable("inventory"), [DOC_SWORD], "subtract and add on a document list")
	runner.advance()
	check_eq(presented[-1], [fopt(4)], "back to the options again, the list condition now fails")
	runner.choose_id(fopt(4))
	check_eq(runner.get_current_line().node_id, fnode(6), "bye")
	runner.advance()
	check_eq(runner.get_current_line().node_id, fnode(5), "OR link: the sword is enough")


func test_or_link_not_taken() -> void:
	var runner := features_runner()
	var finished := [false]
	runner.dialogue_finished.connect(func(): finished[0] = true)
	runner.start()
	runner.choose_id(fopt(4))
	runner.advance()
	check(finished[0], "OR link with no condition met is not followed")


func test_story_loads_a_folder() -> void:
	var story := Story.load_folder("res://tests/story")
	check_eq(story.get_dialogue_ids().size(), 7, "every export in the folder and its subfolders, other JSON skipped")
	check(story.has_route_map(), "route map")
	check_eq(story.get_game_start(), "start", "game start")
	check(story.is_hub(S_HUB), "a scope with three starts is a hub")
	check(not story.is_hub(S_CH1), "a scope with one start is not")
	check_eq(story.get_scope_of(D_INTRO), S_CH1, "scope of a dialogue")
	check_eq(story.get_parent_of(S_CH1), S_ACT, "parent scope")
	check_eq(story.get_dialogue(D_EPILOGUE).get_dialogue_name(), "Epilogue", "reads a dialogue on demand")


func play_story() -> Dictionary:
	var log := {"events": [], "routes": [], "finished": false}
	var runner := StoryRunner.new(Story.load_folder("res://tests/story"))
	runner.dialogue_started.connect(func(id, _name): log.events.append(id))
	runner.route_choices_presented.connect(func(choices): log.routes.append(choices))
	runner.story_finished.connect(func(): log.finished = true)
	log.runner = runner
	return log


func test_story_walks_the_route_map() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	check_eq(log.events, [D_INTRO], "START -> Act I -> Chapter 1 -> Intro")
	check_eq(runner.get_current_scope_id(), S_CH1, "on chapter 1's map")
	runner.runner.advance()
	check_eq(log.routes.size(), 1, "the intro forks")
	check_eq(log.routes[0].map(func(c): return c.id), [D_FORK_A, D_FORK_B], "both dialogues of the fork")
	check_eq(log.routes[0][1].name, "Ride on", "a route choice has the dialogue's name")
	runner.choose_route(log.routes[0][1])
	check_eq(log.events[-1], D_FORK_B, "the picked dialogue plays")
	runner.runner.advance()
	check_eq(log.routes.size(), 2, "Chapter 1 -> END -> the tavern hub")
	var hub: Array = log.routes[1]
	check_eq(hub.map(func(c): return c.kind), ["start", "start", "start"], "the hub's starts")
	check_eq(hub[2].name, "The ghost", "a start that requires night is open: the intro set it")
	runner.choose_route(hub[0])
	check_eq(log.events[-1], D_BARKEEP, "the barkeep")
	check_eq(runner.runner.get_variable("gold"), 6, "variables carry over from dialogue to dialogue")
	runner.runner.advance()
	check_eq(log.routes.size(), 3, "the barkeep's link out needs the key: back to the hub")
	check(log.routes[2][0].visited, "the start taken is visited")
	runner.choose_route_id(log.routes[2][1].id)
	check_eq(log.events[-1], D_BARD, "the bard")
	runner.runner.advance()
	check_eq(log.events[-1], D_EPILOGUE, "the bard's OR link leaves the hub, the act ends, the epilogue plays")
	check(not log.finished, "not finished during the epilogue")
	runner.runner.advance()
	check(log.finished, "the top level's END ends the story")
	check(not runner.is_running(), "not running")


func test_story_hub_start_needs_its_variable() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start(S_HUB)
	check_eq(log.routes[0].size(), 2, "the ghost's start is closed while night is false")


func test_story_save_and_load() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	runner.runner.advance()
	runner.choose_route_id(D_FORK_A)
	runner.runner.advance()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(runner.get_state()))
	var other := play_story()
	var restored: StoryRunner = other.runner
	restored.set_state(saved)
	restored.resume()
	check_eq(other.routes.size(), 1, "the hub's choices come back")
	check_eq(other.routes[0].size(), 3, "all three starts")
	restored.choose_route(other.routes[0][1])
	check_eq(other.events, [D_BARD], "and the story goes on")
	check(restored.runner.get_variable("night"), "with the variables of the save")


func test_story_starts_from_a_dialogue() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start(D_EPILOGUE)
	check_eq(log.events, [D_EPILOGUE], "starts at a dialogue")
	runner.runner.advance()
	check(log.finished, "and ends at the top level's END")


# --- Export Schema 2.3: the game end ---

# The story/ folder, with the Game resource of a 2.3 export that ends the game at [param game_end].
func story_ending_at(game_end: String) -> Dictionary:
	var sources: Array = []
	for path in ["act-i/chapter-1/intro.json", "act-i/chapter-1/help-the-farmer.json", "act-i/chapter-1/ride-on.json",
			"act-i/the-tavern/barkeep.json", "act-i/the-tavern/bard.json", "act-i/the-tavern/ghost.json", "epilogue.json"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/story/" + path))
		data.apiVersion = "2.3.0"
		for resource in data.resources:
			if resource.type == "@lorehub/game":
				resource.apiVersion = "1.1.0"
				resource.end = game_end
		sources.append(data)
	var log := {"events": [], "routes": [], "finished": 0}
	var runner := StoryRunner.new(Story.from_sources(sources))
	runner.dialogue_started.connect(func(id, _name): log.events.append(id))
	runner.route_choices_presented.connect(func(choices): log.routes.append(choices))
	runner.story_finished.connect(func(): log.finished += 1)
	log.runner = runner
	return log


func test_game_end_is_read() -> void:
	check_eq(Story.load_folder("res://tests/story").get_game_end(), "end", "2.2 exports end at the top level's END")
	check_eq(Dialogue.load_from_file("res://tests/story/epilogue.json").get_game_end(), "end", "a dialogue too")
	var runner: StoryRunner = story_ending_at(S_CH1 + "/end").runner
	check_eq(runner.story.get_game_end(), S_CH1 + "/end", "the game end of a 2.3 export")
	check_eq(story_ending_at("end").runner.story.get_game_end(), "end", "the top level's END")


func test_game_end_in_a_scope_finishes_the_story() -> void:
	var log := story_ending_at(S_CH1 + "/end")
	var runner: StoryRunner = log.runner
	runner.start()
	runner.runner.advance()
	runner.choose_route_id(D_FORK_B)
	runner.runner.advance()
	check_eq(log.finished, 1, "Chapter 1's END is the game end: the story finishes")
	check_eq(log.routes.size(), 1, "the tavern hub never opens")
	check(not runner.is_running(), "not running")


func test_game_end_of_an_outer_scope() -> void:
	var log := story_ending_at(S_ACT + "/end")
	var runner: StoryRunner = log.runner
	runner.start()
	runner.runner.advance()
	runner.choose_route_id(D_FORK_A)
	runner.runner.advance()
	check_eq(log.finished, 0, "Chapter 1's END only leaves the chapter")
	runner.choose_route(log.routes[1][1])
	runner.runner.advance()
	check_eq(log.events[-1], D_BARD, "the bard")
	check_eq(log.finished, 1, "leaving the act through its END finishes the game")
	check(not log.events.has(D_EPILOGUE), "the epilogue after the act never plays")


func test_game_end_at_the_top_level() -> void:
	var log := story_ending_at("end")
	var runner: StoryRunner = log.runner
	runner.start(D_EPILOGUE)
	runner.runner.advance()
	check_eq(log.finished, 1, "the top level's END ends the story once")


# --- Debug skip: pick a path, not variables ---

const SkipPicker := preload("res://addons/lorehub_dialogue/ui/lorehub_skip_picker.gd")


func labels(routes: Array) -> Array:
	return routes.map(func(r): return r.get_label())


func test_skip_routes_of_a_dialogue() -> void:
	var runner := Runner.new(load_tavern())
	runner.start()
	var routes := runner.get_skip_routes()
	check_eq(labels(routes), ['"Leave"', '"Ask about the road"  >  "Leave"'], "the two paths, shortest first")
	check_eq(routes[0].changes, {}, "leaving at once changes nothing")
	check_eq(routes[1].changes, {"trust": 2}, "the road adds trust")
	check_eq(routes[1].ends_at, "The dialogue ends", "where it ends")
	check(not routes[1].truncated, "the whole dialogue was explored")
	check(runner.is_running() and runner.get_current_line().node_id == N1, "finding routes doesn't move the runner")
	var changed := {}
	var finished := [0]
	runner.variable_changed.connect(func(n, v): changed[n] = v)
	runner.dialogue_finished.connect(func(): finished[0] += 1)
	runner.skip(routes[1])
	check_eq(finished[0], 1, "skipping ends the dialogue")
	check_eq(runner.get_variable("trust"), 2, "with the variables of the path")
	check_eq(changed, {"trust": 2}, "variable_changed fires for what changed")
	check(runner.is_node_played(N3) and runner.is_option_selected(O2), "played nodes and selected options of the path")


func test_skip_routes_follow_conditions() -> void:
	var runner := Runner.new(load_tavern())
	runner.set_variable("gold", 20)
	runner.start("", true)
	var routes := runner.get_skip_routes()
	check(routes.size() > 2, "with gold the drink opens more paths")
	var secret: Array = routes.filter(func(r): return r.changes.get("trust", 0) == 3)
	check(not secret.is_empty(), "a path reaches trust 3 and the secret")
	for route in routes:
		var replay := Runner.new(load_tavern())
		replay.set_variable("gold", 20)
		replay.start("", true)
		var again := replay.get_skip_routes()
		replay.skip(again[route.index])
		for variable_name in route.changes:
			check_eq(replay.get_variable(variable_name), route.changes[variable_name], "%s after %s" % [variable_name, route])


func test_skip_refuses_a_stale_route() -> void:
	var runner := Runner.new(load_tavern())
	runner.start()
	var routes := runner.get_skip_routes()
	runner.choose_id(O2)
	runner.skip(routes[0])
	check(runner.is_running(), "a route found at another node is refused")


func test_story_skip_targets() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	var targets := runner.get_skip_targets()
	check_eq(targets.map(func(t): return t.id), [D_INTRO, S_CH1, S_ACT], "the dialogue, then each scope around it")
	check_eq(targets.map(func(t): return t.kind), ["dialogue", "scope", "scope"], "kinds")


func test_story_skip_dialogue_goes_on_along_the_route() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	var routes := runner.get_skip_routes(D_INTRO)
	check_eq(routes.size(), 1, "the intro has one path")
	runner.skip(routes[0])
	check_eq(log.routes.size(), 1, "the route goes on from the intro: the fork")
	check(runner.runner.get_variable("night"), "the intro's variables are set")


func test_story_skip_scope() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	var routes := runner.get_skip_routes(S_CH1)
	check_eq(labels(routes), ["Play: Help the farmer", "Play: Ride on"], "a path for each side of the fork")
	check(routes[1].ends_at.begins_with("Next: pick a route"), "both end at the tavern hub")
	runner.skip(routes[1])
	check_eq(runner.get_current_scope_id(), S_HUB, "the route is in the hub")
	check_eq(log.routes[-1].map(func(c): return c.kind), ["start", "start", "start"], "the hub's starts are presented")
	check(runner.is_visited(D_FORK_B) and not runner.is_visited(D_FORK_A), "the path's dialogue counts as played")
	check_eq(runner.get_skip_targets().map(func(t): return t.kind), ["hub", "scope"], "now the hub can be skipped")


func test_story_skip_hub() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	runner.runner.advance()
	runner.choose_route_id(D_FORK_A)
	runner.runner.advance()
	var routes := runner.get_skip_routes(S_HUB)
	check(routes.size() >= 2, "several paths through the hub")
	check(routes.all(func(r): return r.ends_at == "Next: Epilogue"), "every path leaves the hub to the epilogue")
	var with_gold: Array = routes.filter(func(r): return r.changes.get("gold") == 6)
	check(not with_gold.is_empty(), "a path through the barkeep earns gold")
	check(with_gold[0].steps.has("Play: Barkeep"), "and it plays the barkeep")
	runner.skip(with_gold[0])
	check_eq(log.events[-1], D_EPILOGUE, "the epilogue starts after the skip")
	check_eq(runner.get_current_dialogue_id(), D_EPILOGUE, "the story is in the epilogue")
	check_eq(runner.runner.get_variable("gold"), 6, "with the gold of the path")
	runner.runner.advance()
	check(log.finished, "and the story goes on to its end")


func test_story_skip_to_the_game_end() -> void:
	var log := story_ending_at(S_ACT + "/end")
	var runner: StoryRunner = log.runner
	runner.start()
	var routes := runner.get_skip_routes(S_ACT)
	check(not routes.is_empty(), "paths through the act")
	check(routes.all(func(r): return r.ends_at == "The story ends"), "the act's END is the game end")
	runner.skip(routes[0])
	check_eq(log.finished, 1, "skipping the act finishes the story")
	check(not runner.is_running(), "not running")


func test_skip_picker() -> void:
	var log := play_story()
	var runner: StoryRunner = log.runner
	runner.start()
	var picker := SkipPicker.new()
	root.add_child(picker)
	picker.open_for_story(runner)
	check_eq(picker._level.item_count, 3, "a level for the dialogue and each scope")
	check_eq(picker._list.item_count, 1, "the intro's one path")
	picker._level.select(1)
	picker._on_level_selected(1)
	check_eq(picker._list.item_count, 2, "chapter 1's two paths")
	check(picker._details.get_parsed_text().contains("Help the farmer"), "the first path's steps are shown")
	picker._list.select(1)
	picker._on_confirmed()
	check(runner.is_visited(D_FORK_B), "Skip takes the picked path")
	check_eq(runner.get_current_scope_id(), S_HUB, "and the story is at the hub")
	picker.queue_free()
