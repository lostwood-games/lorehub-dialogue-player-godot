class_name LoreHubStory
extends RefCounted
## A whole LoreHub story: every dialogue export of a game and its route map (Export Schema 2.1 and later).
##
## Point it at the folder Game Sync writes, or at the files you exported, and play it with [LoreHubStoryRunner]:
## [codeblock]
## var story := LoreHubStory.load_folder("res://story")
## var runner := LoreHubStoryRunner.new(story)
## runner.start()  # from the game start set in LoreHub
## [/codeblock]
## Every export holds the story's route scopes and route map, so the newest file's copy is used. Dialogues are read
## from disk when they are played, so a big story doesn't sit in memory.

const _Dialogue := preload("lorehub_dialogue.gd")

var _paths := {}  # "dialogue/<guid>" -> path, or the LoreHubDialogue when it was given in memory
var _names := {}  # "dialogue/<guid>" -> name
var _scope_of := {}  # "dialogue/<guid>" -> "scope/<guid>" or ""
var _scopes := {}  # "scope/<guid>" -> route scope resource
var _map := {}  # route map resource
var _map_version := ""
var _game_start := ""
var _game_end := "end"
var _cached_id := ""
var _cached: _Dialogue


## Reads every LoreHub export under [param folder], its subfolders included, such as the [code]res://story[/code]
## folder Game Sync writes. Other .json files are skipped.
static func load_folder(folder: String) -> LoreHubStory:
	var story := LoreHubStory.new()
	story._scan(folder)
	if story._paths.is_empty():
		push_error("LoreHub: no dialogue exports in %s." % folder)
	return story


## A story from dialogues you already have: anything [method LoreHubDialogue.from_source] reads, such as
## [code]preload("res://story/intro.json")[/code] or a path.
static func from_sources(sources: Array) -> LoreHubStory:
	var story := LoreHubStory.new()
	for source in sources:
		var dialogue := _Dialogue.from_source(source)
		if dialogue != null:
			story._add(dialogue, dialogue)
	return story


## True when the exports have the story's route map (Export Schema 2.1 and later).
func has_route_map() -> bool:
	return not _map.is_empty()


## Where the game begins: [code]"dialogue/<guid>"[/code], [code]"scope/<guid>/start/<guid>"[/code] or
## [code]"start"[/code] (the top level's START). Empty when the exports are older than schema 2.2 or the story has no
## dialogue.
func get_game_start() -> String:
	return _game_start


## Where the game ends: [code]"end"[/code] (the top level's END, also for exports older than schema 2.3) or
## [code]"scope/<guid>/end"[/code], the END of one route scope. Reaching it finishes the story.
func get_game_end() -> String:
	return _game_end


## Typed ids of every dialogue, [code]"dialogue/<guid>"[/code].
func get_dialogue_ids() -> Array:
	return _paths.keys()


func has_dialogue(dialogue_id: String) -> bool:
	return _paths.has(_typed_dialogue_id(dialogue_id))


func get_dialogue_name(dialogue_id: String) -> String:
	return _names.get(_typed_dialogue_id(dialogue_id), "")


## The dialogue with this id, read from its file. Null when the story has no such dialogue.
func get_dialogue(dialogue_id: String) -> _Dialogue:
	var id := _typed_dialogue_id(dialogue_id)
	if id == _cached_id and _cached != null:
		return _cached
	var source = _paths.get(id)
	if source == null:
		push_error("LoreHub: the story has no dialogue %s." % id)
		return null
	var dialogue := _Dialogue.from_source(source)
	if dialogue != null:
		_cached_id = id
		_cached = dialogue
	return dialogue


## Typed id of the scope the dialogue is in, empty when it is on the top level.
func get_scope_of(dialogue_id: String) -> String:
	return _scope_of.get(_typed_dialogue_id(dialogue_id), "")


## Route Scope resources by typed id, [code]"scope/<guid>"[/code].
func get_scopes() -> Dictionary:
	return _scopes


func get_scope(scope_id: String) -> Dictionary:
	return _scopes.get(scope_id, {})


## The Route Map resource of the top level.
func get_route_map() -> Dictionary:
	return _map


## The scope's parent, empty for a top-level scope.
func get_parent_of(scope_id: String) -> String:
	var parent = _scopes.get(scope_id, {}).get("parentId")
	return "" if parent == null else str(parent)


## Links of a scope's route map, or of the top level when [param scope_id] is empty.
func get_links(scope_id: String) -> Array:
	var links = (_map if scope_id == "" else _scopes.get(scope_id, {})).get("links", [])
	return links if typeof(links) == TYPE_ARRAY else []


## Starts of a scope, in order. Two or more make it a hub. The top level has the one START, [code]"start"[/code].
func get_starts(scope_id: String) -> Array:
	if scope_id == "":
		return [{"id": _Dialogue.ROUTE_START, "name": "Start", "requires": []}]
	var starts = _scopes.get(scope_id, {}).get("starts", [])
	return starts if typeof(starts) == TYPE_ARRAY else []


## True for a scope with two or more starts: the player picks a start, and a route that ends with no link out comes
## back to the hub.
func is_hub(scope_id: String) -> bool:
	return scope_id != "" and get_starts(scope_id).size() > 1


## The scope that holds a start id [code]"scope/<s>/start/<t>"[/code], empty for anything else.
static func scope_of_start(start_id: String) -> String:
	var at := start_id.find("/start/")
	return start_id.substr(0, at) if start_id.begins_with("scope/") and at != -1 else ""


## Display name of a typed id: a dialogue's or scope's name, a start's name, or "End".
func get_name_of(typed_id: String) -> String:
	if typed_id.begins_with("dialogue/"):
		return get_dialogue_name(typed_id)
	if typed_id == _Dialogue.ROUTE_END:
		return "End"
	if typed_id == _Dialogue.ROUTE_START:
		return "Start"
	var owner := scope_of_start(typed_id)
	if owner != "":
		for start in get_starts(owner):
			if str(start.get("id", "")) == typed_id:
				return str(start.get("name", ""))
		return ""
	return str(_scopes.get(typed_id, {}).get("name", ""))


func _scan(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		push_error("LoreHub: can't open the folder %s." % folder)
		return
	var base := folder.trim_suffix("/")
	for sub in dir.get_directories():
		_scan(base + "/" + sub)
	for file_name in dir.get_files():
		# Exported games may list a .json file under its original name or with .remap.
		var name := file_name.trim_suffix(".remap")
		if name.get_extension().to_lower() != "json":
			continue
		var path := base + "/" + name
		var text := FileAccess.get_file_as_string(path)
		if not text.contains("@lorehub/export-schema"):
			continue
		var parsed: Variant = JSON.parse_string(text)
		if _Dialogue.validate(parsed) != "":
			continue
		var dialogue := _Dialogue.new()
		dialogue.data = parsed
		_add(dialogue, path)


func _add(dialogue: _Dialogue, source: Variant) -> void:
	var id := dialogue.get_dialogue_id()
	if id == "":
		return
	_paths[id] = source
	_names[id] = dialogue.get_dialogue_name()
	_scope_of[id] = dialogue.get_scope_id()
	if not dialogue.has_route_map():
		return
	# Every file of one sync holds the same route map; keep the copy of the newest schema.
	var version := dialogue.get_schema_version()
	if _map.is_empty() or _newer(version, _map_version):
		_map = dialogue.get_route_map()
		_scopes = dialogue.get_route_scopes()
		_map_version = version
		_game_start = dialogue.get_game_start()
		_game_end = dialogue.get_game_end()


static func _newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := pa[i].to_int() if i < pa.size() else 0
		var y := pb[i].to_int() if i < pb.size() else 0
		if x != y:
			return x > y
	return false


static func _typed_dialogue_id(dialogue_id: String) -> String:
	return dialogue_id if dialogue_id.begins_with("dialogue/") else "dialogue/" + dialogue_id
