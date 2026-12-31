# smoke: solo timeout=300s
extends "res://tests/rogue_warden_ground_test.gd"
# guards: src/combat/rogue.gd _short_of_sky _back_on_deck _round_block

# The part of rogue_warden_ground_test where a rogue sent home has no bridge: it goes over the rim and is gone. One frame rate.
const ISLANDS := "park_islands"
const RATE := 90


func _run() -> void:
	t.suite = "rogue_over_the_rim_test"
	await _start()
	var maps := ParkDefs.PARKS.map(func(row: Dictionary) -> String: return row.map)
	Engine.physics_ticks_per_second = RATE
	await _enter(maps.find(ISLANDS) + 1)
	await _over_the_rim(RATE)
	var played: Node = game
	played.free()
	quit(t.verdict())
