extends SceneTree

const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


func _area(tris: PackedVector3Array) -> float:
	var result := 0.0
	for i in range(0, tris.size(), 3):
		result += 0.5 * (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i]).length()
	return result


func _marks(telegraph) -> Dictionary:
	var result := {}
	for mark in Threat.static_marks(telegraph.descriptor()):
		result[mark.role] = mark
	return result


func _warnings(world: Node3D) -> Array:
	var flat := Flat.new()
	return [
		Telegraph.ring(world, flat, Threat.Type.INSTANT, Vector3.ZERO, 6.0),
		Telegraph.lane(world, flat, Threat.Type.LANE, Vector3.ZERO, Vector3.FORWARD, 16.0, 3.0),
		Telegraph.ring(world, flat, Threat.Type.PROJECTILE, Vector3.ZERO, 3.5),
		Telegraph.wave(world, flat, Vector3.ZERO, 10.0, 6.0, 0.5),
		Telegraph.ring(world, flat, Threat.Type.INSTANT, Vector3.ZERO, 6.0, 3.5, Palette.AMBER),
	]


func _run() -> void:
	var t := T.new("horde_warning_test")
	var world := Node3D.new()
	root.add_child(world)
	var ordinary := _warnings(world)
	var crowd := Node.new()
	world.add_child(crowd)
	for i in 60:
		var fighter := Node.new()
		crowd.add_child(fighter)
		fighter.add_to_group("enemy")
	var busy := _warnings(world)
	for i in 4:
		var a := _marks(ordinary[i])
		var b := _marks(busy[i])
		var kind: String = busy[i].threat_kind()
		t.eq(kind + " keeps its shape cues at full strength", b.keys(), a.keys())
		var tones_match := true
		for role in a:
			tones_match = tones_match and b.has(role) and b[role].tone == a[role].tone
		t.check(kind + " keeps warning and height contrast", tones_match)
		var role := "outline" if i == 3 else "edge"
		var old_area := _area(a[role].tris)
		# With the hard light, the look of today, a lane's rim is a thin line everywhere. The measure stays the thick one.
		if kind == "threat_lane":
			var lane: Telegraph = ordinary[i]
			old_area *= Threat.RAIL / Threat.lane_rail(lane.descriptor())
		var new_area := _area(b[role].tris)
		t.check(kind + " leaves room to see between adjacent strokes", new_area > 0.1 * old_area and new_area <= 0.56 * old_area, "%.2f of %.2f" % [new_area, old_area])
		t.check(kind + " keeps a dark keyline", _area(b[role + "_under"].tris) > new_area)
		if b.has("area"):
			t.check(kind + " covers the same ground", b.area.tris == a.area.tris)
		if b.has("band"):
			t.near(kind + " shows jump clearance", b.band.height, busy[i].reach_up)
		var accurate := true
		for x in range(0, 30):
			for z in range(0, 68):
				var point := Vector3(x * 0.25, 0.0, -z * 0.25)
				accurate = accurate and busy[i].contains(point) == ordinary[i].contains(point)
		t.check(kind + " covers the same target points", accurate)
	t.check("Player circles retain their own broken outline", _marks(busy[4]).edge.tris == _marks(ordinary[4]).edge.tris)
	var radius := 0.0
	for point in _marks(busy[0]).edge.tris:
		radius = maxf(radius, point.length())
	t.near("Outer ring still sits on the hit radius", radius, 6.0)
	for hz in [60, 90, 120]:
		var wave = Telegraph.wave(world, Flat.new(), Vector3.ZERO, 10.0, 6.0, 0.5)
		wave.lands_on_live = false
		for i in hz:
			wave.step(1.0 / hz)
		var motion: Dictionary = Threat.drive(wave.descriptor()).motion
		t.near("Wave centre at %d Hz" % hz, motion.radius, 3.0)
		t.check("Both lips still match the live band at %d Hz" % hz, wave.contains(Vector3.RIGHT * (motion.inner + 0.01)) and wave.contains(Vector3.RIGHT * (motion.outer - 0.01)) and not wave.contains(Vector3.RIGHT * (motion.inner - 0.01)) and not wave.contains(Vector3.RIGHT * (motion.outer + 0.01)))
		wave.free()
	crowd.free()
	world.free()
	quit(t.verdict())
