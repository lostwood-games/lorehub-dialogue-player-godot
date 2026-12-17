# LoreHub Dialogue for Godot

[![CI](https://github.com/lostwood-games/lorehub-dialogue-player-godot/actions/workflows/ci.yml/badge.svg)](https://github.com/lostwood-games/lorehub-dialogue-player-godot/actions/workflows/ci.yml)

Play dialogues written in [LoreHub](https://lorehub.app) in Godot 4.3 and later. The addon reads LoreHub's
[Export Schema v2](https://lorehub.app/documentation/dialogue-schema-api/export-schema-v2) (2.0 to 2.3) and follows the same rules as the player in LoreHub: nodes,
options, links with conditions (all or any one), return to options, boolean, number, text list and document variables,
played and selected state, node meta data and connected documents. It also plays a whole story along its Route
Planner map: from the game start through route scopes, forks and hubs to the END.

Pure GDScript: works in the standard and .NET builds of Godot and in every export target, web included. Open source
under MIT at [lostwood-games/lorehub-dialogue-player-godot](https://github.com/lostwood-games/lorehub-dialogue-player-godot).

**Guide with screenshots: [Dialogue System for Godot](https://lorehub.app/documentation/tutorials/dialogue-system-for-godot)** in the LoreHub docs. It covers installing,
exporting from LoreHub, the drop-in dialogue box, building your own UI on `LoreHubRunner`, the playback rules, save
and load, and C#.

## Quick start

1. Install **LoreHub Dialogue Player** from the Asset Store tab in the Godot editor (search for LoreHub), or copy
   `addons/lorehub_dialogue` into your project's `addons/` folder.
2. Turn on **LoreHub Dialogue** in **Project > Project Settings > Plugins**.
3. In LoreHub open the dialogue, go to **Export** and click **Export JSON**. Put the `.json` file anywhere under
   `res://`: Godot imports it as a `JSON` resource, so there is nothing to convert.
4. Add `addons/lorehub_dialogue/ui/lorehub_dialogue_box.tscn` to a scene, drag the `.json` onto its **Dialogue**
   property and turn on **Autostart**. Or play it from code:

```gdscript
$LoreHubDialogueBox.play(preload("res://dialogues/tavern.json"))
```

For your own UI, `LoreHubRunner` emits `line_started`, `choices_presented` and `dialogue_finished`, takes the
player's pick with `choose()` and `advance()`, and saves with `get_state()` / `set_state()`. See the
[guide](https://lorehub.app/documentation/tutorials/dialogue-system-for-godot).

## Play a whole story

With Game Sync (or exports of every dialogue) in a folder, play the story as planned on LoreHub's route map:

```gdscript
var story_runner := LoreHubStoryRunner.new(LoreHubStory.load_folder("res://story"))
story_runner.runner.line_started.connect(_on_line)               # the dialogue's lines and choices,
story_runner.runner.choices_presented.connect(_on_choices)       # as with LoreHubRunner
story_runner.route_choices_presented.connect(_on_route_choices)  # a hub's starts or a fork between dialogues
story_runner.story_finished.connect(_on_story_finished)
story_runner.start()  # from the game start set in LoreHub
```

It starts at the story's game start, goes from dialogue to dialogue along the links whose conditions are met, enters
scopes from their open starts and leaves them through END. In a hub (a scope with two or more starts) the player picks
a start, and a dialogue with no open link out comes back to the hub. Variables, played nodes and selected options
carry over between dialogues, and `get_state()` / `set_state()` save the whole route.
The story finishes at the game end set in LoreHub (Export Schema 2.3): the top level's END, or the END of the route
scope you chose, which then ends the game instead of leaving the scope.

## Debug skip

While testing, skip a dialogue, a route scope or a hub by picking a **path** through it instead of setting variables
by hand. The player tries every option and route choice from where you are and lists each different way through,
with what it sets: skipping along a path leaves the variables, played nodes and selected options that path would.

- `LoreHubDialogueBox`: turn on **Debug Skip** (for example `debug_skip = OS.is_debug_build()`) to get a **Skip...**
  button that opens the path picker.
- Your own UI: `LoreHubSkipPicker` is a window that does the same for a `LoreHubRunner` or a `LoreHubStoryRunner`.
  For a story it offers the dialogue being played and each scope and hub around it.

```gdscript
var picker := LoreHubSkipPicker.new()
add_child(picker)
picker.open_for_story(story_runner)  # or picker.open_for_dialogue(runner)
```

From code: `runner.get_skip_routes()` and `runner.skip(route)`; for stories `story_runner.get_skip_targets()`,
`story_runner.get_skip_routes(target_id)` and `story_runner.skip(route)`. Skipping a dialogue ends it and the route
goes on as usual; skipping a scope or hub puts the story where the path leaves it. Paths that end in the same state are
listed once, a hub dialogue is replayed at most twice on one path, and the search stops after 5000 steps
(`LoreHubSkipRoute.truncated` says so).

## Sample project

Open the repo folder in Godot 4.3+ and press Play. `samples/tavern/` is a small game screen built on `LoreHubRunner`
with its own UI: a typewriter line with a speaker badge, choices, node meta data driving the scene (`mood` tints the
background, `wait` delays the line), gold buttons that feed game state into LoreHub variables, and save/load
mid-dialogue. `demo/` shows the drop-in `LoreHubDialogueBox`. Both play `demo/tavern.json`, a LoreHub export.

## Demo and tests

Open this folder as a Godot project and run it to play `demo/tavern.json`. Tests run headless:

```sh
godot --headless --path . --import
godot --headless --path . -s res://tests/run_tests.gd
```

## Versions

The addon's version follows the OSF schema version; 0.1.0 is the first build. It reads LoreHub's Export Schema 2.x
JSON (2.0 to 2.3) today and refuses a file from an unknown major schema version with an error that says to update the addon.

## Releasing

1. Set the version in `addons/lorehub_dialogue/plugin.cfg`.
2. Add a section for it to `CHANGELOG.md`.
3. Push the tag `vX.Y.Z`. CI runs the tests, builds the zip, creates the GitHub release and writes the Asset Store
   fields in the job summary.
4. Upload the zip by hand in the asset's **Versions** tab on [store.godotengine.org](https://store.godotengine.org)
   (the store has no upload API yet).

MIT licensed. Made by [Lostwood Games](https://lorehub.app).
