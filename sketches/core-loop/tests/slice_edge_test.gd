extends SceneTree
# guards: src/boss/hazard.gd contains sweep_offset

# A slice hurts only what it paints: the ball's centre just outside either painted edge, or beside the band, is safe,
# whichever way round the slice turns.

const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const BAND := Vector2(4.0, 12.0)
const FROM := 0.4
const TO := 1.4
const EDGE := 0.02


func _initialize() -> void:
	var t := T.new("slice_edge_test")
	for turn: Array in [[FROM, TO], [TO, FROM]]:
		var slice := Hazard.new()
		slice.commit_sector("cut", Threat.Type.INSTANT, Vector3.ZERO, BAND, turn[0], turn[1], 6.0, 1.8, 2.5)
		var seen := PackedFloat32Array()
		for step in 629:
			var angle := step * 0.01 - PI
			if slice.contains(_at(angle, 8.0)):
				seen.append(angle)
		var name := "%.1f to %.1f" % turn
		t.check(name + ": it hurts inside", slice.contains(_at(0.9, 8.0)))
		for radius: float in [4.5, 8.0, 11.5]:
			t.check("%s: safe beside both edges, %.1f m out" % [name, radius],
				not slice.contains(_at(FROM - EDGE, radius)) and not slice.contains(_at(TO + EDGE, radius)))
			t.check("%s: hurts just inside both edges, %.1f m out" % [name, radius],
				slice.contains(_at(FROM + EDGE, radius)) and slice.contains(_at(TO - EDGE, radius)))
		t.near(name + ": it is as wide as it is painted", seen.size() * 0.01, TO - FROM, 0.03)
		t.check(name + ": safe nearer and farther than its band",
			not slice.contains(_at(0.9, 3.9)) and not slice.contains(_at(0.9, 12.1)))
		slice.free()
	quit(t.verdict())


func _at(angle: float, radius: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle)) * radius
