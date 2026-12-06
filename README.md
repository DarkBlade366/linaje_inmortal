# Linaje Inmortal

Idle cultivation game made with Godot 4.7 (GDScript).

Design documents live in `~/WorkSpace/docs/015-LinajeInmortal`; models live in the
Modelador app under `LinajeInmortal/`.

## Layout

- `data/` — content tables (realms, stages, rules). No numbers in code.
- `src/sim/` — game rules, independent from the screen.
- `src/ui/` — the screens. `app.tscn` is the main scene; `style.gd` holds the look.
- `assets/fonts/` — Noto Serif (SIL Open Font License).
- `test/unit/` — GUT tests.
- `addons/gut/` — GUT 9.7.1 (vendored).

## Running the game

    godot --path .

Development options go after `--` (see `src/ui/dev_arguments.gd`), for example to open
the game straight into playing with a separate save:

    godot --path . -- --screen=play --save-folder=user://dev/
    godot --path . -- --screen=play --skip-panels --place=family --member=2

## Running the tests

    godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json

Run one file (keeps the machine load low):

    godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://test/unit -gselect=<file name without .gd> -gexit

After adding a script with `class_name`, run `godot --headless --path . --import` once so the tests can see it.
