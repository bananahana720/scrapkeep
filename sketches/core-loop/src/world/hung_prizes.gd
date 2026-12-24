extends Node3D
# Prizes that hang in the open for all to see, each held by iron rings. What breaks a ring is the owner's business.

const Tuning := preload("res://src/movement/tuning.gd")

# A ring broke. `prize` is the entry in `prizes`, its "left" the rings that still hold.
signal loosened(prize: Dictionary)
signal won(prize: Dictionary)

# Each: "id", "at" where it hangs, "rings" how many held it, "left", "won". One that rides on something has its body in "on".
var prizes: Array[Dictionary] = []
var ball


# Whether the player could break a ring right now, so the rings can show it.
func ready_for(_prize: Dictionary) -> bool:
	return false


func _hold(prize: Dictionary, left: int) -> void:
	var broke: bool = left < prize.left
	prize.left = left
	if broke:
		loosened.emit(prize)
