extends "res://src/dev/sandbox_item_entry.gd"

# Two rings of machines close enough to go up together.


func _init() -> void:
	use("no_floor")
	poke_name = "throw up"
	for i in 14:
		var turn := TAU * i / 14.0
		var out := 4.5 if i % 2 == 0 else 8.0
		machines.append(["chaser", roundf(cos(turn) * out), roundf(2.0 + sin(turn) * out)])


func poke(_room) -> void:
	fitted.throw_up()
