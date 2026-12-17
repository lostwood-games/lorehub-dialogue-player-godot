class_name LoreHubSkipPicker
extends ConfirmationDialog
## Debug window that skips a dialogue, a route scope or a hub. It lists the paths through what is skipped, found by
## [method LoreHubRunner.get_skip_routes] or [method LoreHubStoryRunner.get_skip_routes], and shows what each one
## sets. Picking a path and pressing Skip leaves the variables, played nodes and selected options that path would.
##
## [codeblock]
## var picker := LoreHubSkipPicker.new()
## add_child(picker)
## picker.open_for_story(story_runner)  # or open_for_dialogue(runner)
## [/codeblock]

## The player skipped along [param route].
signal skipped(route)

const _SkipRoute := preload("../lorehub_skip_route.gd")

var _runner: RefCounted  # LoreHubRunner, when skipping a lone dialogue
var _story_runner: RefCounted  # LoreHubStoryRunner
var _targets: Array = []
var _routes: Array = []
var _level: OptionButton
var _list: ItemList
var _details: RichTextLabel


func _init() -> void:
	title = "Skip (debug)"
	ok_button_text = "Skip"
	min_size = Vector2i(720, 460)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	add_child(rows)
	_level = OptionButton.new()
	_level.item_selected.connect(_on_level_selected)
	rows.add_child(_level)
	var hint := Label.new()
	hint.text = "Pick a path through it. Skipping sets what that path would."
	rows.add_child(hint)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(split)
	_list = ItemList.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size = Vector2(320, 0)
	_list.item_selected.connect(_on_route_selected)
	_list.item_activated.connect(_on_route_activated)
	split.add_child(_list)
	_details = RichTextLabel.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.custom_minimum_size = Vector2(300, 0)
	_details.bbcode_enabled = true
	_details.selection_enabled = true
	split.add_child(_details)
	confirmed.connect(_on_confirmed)


## Opens the window for a [LoreHubRunner] playing a dialogue on its own.
func open_for_dialogue(runner: RefCounted) -> void:
	_runner = runner
	_story_runner = null
	_targets = []
	if runner != null and runner.is_running():
		_targets.append({"id": "", "kind": "dialogue", "name": runner.dialogue.get_dialogue_name()})
	_open()


## Opens the window for a [LoreHubStoryRunner]: the dialogue being played and each scope and hub around it.
func open_for_story(story_runner: RefCounted) -> void:
	_runner = null
	_story_runner = story_runner
	_targets = story_runner.get_skip_targets() if story_runner != null else []
	_open()


func _open() -> void:
	_level.clear()
	for target in _targets:
		_level.add_item("%s: %s" % [str(target.kind).capitalize(), target.name])
	_level.disabled = _targets.size() < 2
	if _targets.is_empty():
		_show_routes([])
		_details.text = "Nothing to skip: no dialogue is playing."
	else:
		_level.select(0)
		_on_level_selected(0)
	if is_inside_tree():
		popup_centered()


func _on_level_selected(index: int) -> void:
	var target: Dictionary = _targets[index]
	if _story_runner != null:
		_show_routes(_story_runner.get_skip_routes(target.id))
	else:
		_show_routes(_runner.get_skip_routes())


func _show_routes(routes: Array) -> void:
	_routes = routes
	_list.clear()
	for route in routes:
		var label: String = route.get_label()
		_list.add_item(label)
		_list.set_item_tooltip(_list.item_count - 1, label)
	get_ok_button().disabled = routes.is_empty()
	if routes.is_empty():
		_details.text = "No path leads out of it from here."
	else:
		_list.select(0)
		_on_route_selected(0)


func _on_route_selected(index: int) -> void:
	var route: _SkipRoute = _routes[index]
	var text := "[b]Path[/b]\n"
	if route.steps.is_empty():
		text += "Straight to the end, no choices.\n"
	for i in route.steps.size():
		text += "%d. %s\n" % [i + 1, _escape(route.steps[i])]
	text += "\n[b]Sets[/b]\n"
	if route.changes.is_empty():
		text += "No variable changes.\n"
	for variable_name in route.changes:
		text += "%s = %s\n" % [_escape(variable_name), _escape(_value_text(route.changes[variable_name]))]
	text += "\n[b]Then[/b]\n%s\n" % _escape(route.ends_at)
	if route.truncated:
		text += "\n[i]The search stopped at its step limit: there may be more paths than these.[/i]"
	_details.text = text


func _on_route_activated(index: int) -> void:
	_list.select(index)
	hide()
	_on_confirmed()


func _on_confirmed() -> void:
	var selected := _list.get_selected_items()
	if selected.is_empty():
		return
	var route: _SkipRoute = _routes[selected[0]]
	if _story_runner != null:
		_story_runner.skip(route)
	else:
		_runner.skip(route)
	skipped.emit(route)


static func _value_text(value: Variant) -> String:
	if typeof(value) == TYPE_ARRAY:
		return JSON.stringify(value)
	return str(value)


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
