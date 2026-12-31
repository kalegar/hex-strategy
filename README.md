# Hex Strategy

A turn-based fantasy strategy game on a hex grid, built with Godot. Working title.

The design is in [docs/DESIGN.md](docs/DESIGN.md), and the work is tracked in the [issues](https://github.com/kalegar/hex-strategy/issues).

## Requirements

[Godot 4.7](https://godotengine.org/download) (standard build; .NET is not needed).

## Open and run

In the Godot project manager, choose **Import** and select `project.godot`. Press **F5** to run.

## Playing

The start screen offers a two-player game, with both players at this machine taking turns, or a game against the computer. Enter names first if you like. Then choose each player's civilization and leader, or leave them at Random, and start the game.

The computer opponent is still being built: it founds cities, builds, researches, improves its land, explores, trades, uses ships, makes deals and goes to war.

## Tests

Tests use [GUT](https://github.com/bitwes/Gut) 9.7.1, included in `addons/gut`. Put test scripts in `tests/`, named `test_*.gd`.

In the editor, use the **GUT** panel.

Headless, with `godot` standing for your Godot executable (on Windows, use the `_console` build to see output):

```sh
godot --headless --path . -s tools/run_tests.gd
```

This imports the project, then runs the whole suite in several processes: each full game between AI players in its own, and everything else in one. It exits with a non-zero code if a test fails, a script has an error, or the run takes more than 10 minutes (change that with `-- --timeout=SECONDS`). Full logs are in `test_logs/` in the game's user folder, and a failure names its log.

A script whose tests each play a whole game belongs in `SLOW` in `tools/test_plan.gd`.

To run one script:

```sh
godot --headless --path . --import   # first run after cloning, or after adding scripts with class_name
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= -gtest=res://tests/unit/test_hex.gd
```

## Layout

| Folder | Contents |
| --- | --- |
| `src/sim/` | Rules and game state. No nodes, rendering or input. |
| `src/ai/` | What AI players choose to do |
| `src/session/` | Local and (later) network sessions |
| `src/view/` | Map rendering (2D and 3D) and camera |
| `src/ui/` | HUD and menus |
| `data/` | Unit, building and terrain definitions, and which meshes to use |
| `art/` | Models. Placeholders for now. |
| `maps/` | Hand-made maps |
| `tests/` | Automated tests |
| `docs/` | Design documents |

## Code style

Use static types everywhere. Untyped declarations raise a warning.
