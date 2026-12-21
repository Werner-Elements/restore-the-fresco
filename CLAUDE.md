# Notes for AI assistants working on this repository

- Godot 4.7, GDScript only (Standard build, no C#). Mobile renderer, landscape.
- Never add AI-generated art, music, sound or player-facing text. Werner makes all shipped assets and
  writes the final words; placeholder text in code must be clearly marked as placeholder.
- Tuning numbers live in `data/balance.json`, mirroring the balance sheet. Don't hard-code balance
  values in scripts; read them through the `Balance` autoload.
- After changing any rule or number, run:
  `godot --headless --path . --script res://tests/run_tests.gd` and keep it at 0 failed.
- Scripts that may load outside the normal game (tests, tools) must not use autoload names as
  identifiers at compile time; look autoloads up with `get_node("/root/Balance")` instead.
- Keep the design doc's rules: every in-game menu pauses the bell timer and the helpers; seals don't
  stack on replays; assistants can't use tools above level 3; the plasterer never refits fallen fragments.
