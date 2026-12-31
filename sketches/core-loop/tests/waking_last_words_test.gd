# smoke: solo timeout=300s
# slow: two whole visits to the arena, each with half a minute in which nothing may be said
# old map: the fight is in its own arena, the stage before it is only passed through
extends "res://tests/waking_first_words_test.gd"
# guards: src/core/moment_watch.gd _end_fight_lines step setup

# The second share of waking_first_words_test: what still waits when a phase or the fight ends is never said.
