# smoke: timeout=1800s fixed-fps=60 (the real Pit, the real ball, headless)
extends "res://tests/pit_cage_test.gd"

# The same fight from the timbers to its end. The checks stand in pit_cage_test.gd beside their helpers. They are run here so
# that each half ends in good time on a busy machine.

const END := ["logs", "one_ram_one", "run_up", "last_blow", "waits_in_cream", "struck_down", "deck_holds", "no_other_mark"]


func parts() -> Array:
	return END
