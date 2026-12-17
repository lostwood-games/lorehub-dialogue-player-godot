# Changelog

All notable changes to LoreHub Dialogue Player for Godot. The version follows the OSF schema version. Each release
copies its section into the GitHub release notes and the Godot Asset Store changelog.

## 0.3.1

- **Debug skip: pick a path, not variables.** Skip a dialogue, a route scope or a hub while testing. The new
  `LoreHubSkipPicker` window lists the paths through it (the options and route choices taken, the dialogues played)
  and what each sets; skipping along one leaves the variables, played nodes and selected options of that path.
  `LoreHubDialogueBox` gets a `debug_skip` property with a Skip button, and the demo turns it on. API:
  `LoreHubRunner.get_skip_routes()` / `skip()`, `LoreHubStoryRunner.get_skip_targets()` / `get_skip_routes()` /
  `skip()`, and `LoreHubSkipRoute`.

## 0.3.0

Reads LoreHub's Export Schema 2.3.

- **Game end.** `LoreHubStory.get_game_end()` and `LoreHubDialogue.get_game_end()` read the Game resource's `end`
  (Game 1.1): `"end"`, the top level's END, or `"scope/<guid>/end"`, one route scope's END. `LoreHubStoryRunner` fires
  `story_finished` when the route reaches that END instead of leaving the scope; any other END still only leaves its
  scope. Exports older than 2.3 end at the top level's END as before.

## 0.2.1

Reads LoreHub's Export Schema 2.0, 2.1 and 2.2.

- **Whole stories.** `LoreHubStory.load_folder("res://story")` reads every export in a folder, such as the one Game
  Sync writes, and `LoreHubStoryRunner` plays it along the Route Planner's map: from the game start (the Game
  resource of 2.2), dialogue to dialogue, into and out of route scopes, and to the top level's END. Forks between
  dialogues fire `route_choices_presented`; the game picks with `choose_route()`.
- **Hubs and linked hubs.** A scope with two or more starts is a hub: the player picks one of the starts whose
  `requires` are met, and a dialogue with no open link out comes back to the hub. Links out of a card can have a
  condition (`requires`, `requiresMatch: "any"`), so a hub dialogue leaves the hub only when it ended that way.
  Scopes link to scopes, and START and END on the top level, as on the map.
- **Variables and history carry over** from dialogue to dialogue; `get_state()` / `set_state()` save the route too.
- **Return to options** (Link 1.1 `entry: "options"`): back to a node's options without its line or its variable
  changes, with the options checked again. New signal `options_returned`.
- **Any one condition (OR)**: `requiredVariablesMatch: "any"` on options (Option 2.1) and links (Link 1.2).
- **New variable types**: `textList` and `document` (String), `documentList` (Array of document ids) with `==`,
  `!=`, `contains` and `!contains` conditions, and add or remove one document.
- **Meta data types**: boolean (bool), integer list (int), text list, document, document list (Array) and asset.
  Boolean meta data was a `"true"`/`"false"` String before and is a bool now.
- **Documents**: `LoreHubLine.connected_document_ids` (Node 2.1), `LoreHubDialogue.get_document()` with the
  template and fields of Document 1.1, and the dialogue's route scope with `get_scope_id()`.

## 0.1.0

First build.


- Plays dialogues from LoreHub's JSON export (Export Schema v2) by the same rules as the player in LoreHub: options,
  links with conditions, number and boolean variables, played and selected state, node meta data.
- `LoreHubRunner` with signals for lines, choices, variable changes and the end of a dialogue; save and load with
  `get_state()` / `set_state()`.
- Loads a `.json` export as a Godot `JSON` resource, from a path, a Dictionary or JSON text.
- Sample `LoreHubDialogueBox` scene, demo and headless tests. Godot 4.3 and later, standard and .NET builds.
