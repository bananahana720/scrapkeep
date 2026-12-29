extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-shut -> [every ball under the low planks finds its way onto the climb]

# Every ball that lies under the low planks of the climb on the last floor of the Waking, beside the prow of its foot and
# behind it, steers out and rides, by nothing but its look and forward. Printed: the longest time that took.
# Evidence limit: no blow falls meanwhile, and the player knows where the foot is.

const LONGEST := 20.0
# So many held balls are proof enough.
const ENOUGH := 5


func _suite_name() -> String:
	return "waking_low_planks_test"


func _judge() -> void:
	if T.plant_active("--plant-shut"):
		_shut()
	var slowest := 0.0
	var where := ""
	var tried := 0
	for row in 10:
		var angle := 1.2 + row * 0.1
		for off: float in [-6.0, -4.0, -2.0, 0.0, 2.0, 4.0, 6.0]:
			# The foot itself fills the middle.
			if absf(off) < Floors.RAMP_WIDTH * 0.5 * maxf(0.0, 1.0 - (angle - Floors.FOOT_ARC) / Floors.PROW_ARC) + 1.1 and angle < Floors.FOOT_ARC + Floors.PROW_ARC + 0.05:
				continue
			if held.size() >= ENOUGH:
				continue
			_calm()
			hands.hold = {}
			ball.reset_to(boss.arena_center() + _at(angle, Floors.ENTRY + off), Vector3.ZERO)
			for i in 12:
				await physics_frame
			tried += 1
			var from: float = boss.clock
			var rides := await _climbs(LONGEST)
			var took: float = boss.clock - from
			print("low planks: %.1f rad, r %.1f: %s after %.1f s" % [angle, Floors.ENTRY + off, "rides" if rides else "HELD", took])
			if not rides:
				held.append("%.1f rad, r %.1f" % [angle, Floors.ENTRY + off])
			elif took > slowest:
				slowest = took
				where = "%.1f rad, r %.1f" % [angle, Floors.ENTRY + off]
	print("low planks: %d balls, the slowest rides after %.1f s, from %s" % [tried, slowest, where])
	t.check("every ball under the low planks finds its way onto the climb", tried == 36 and held.is_empty(), "%d of %d held: %s" % [held.size(), tried, "; ".join(held)])


# A wall all round the outside of the strip and one at its inner side.
func _shut() -> void:
	for far: float in [13.0, 29.0]:
		for i in 24:
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = Vector3(3.2, 12.0, 0.6)
			wall.add_child(shape)
			boss.add_child(wall)
			var angle := 0.9 + i * 0.1
			wall.global_position = boss.arena_center() + _out(angle) * far + Vector3.UP * 5.0
			wall.rotation.y = atan2(_out(angle).x, _out(angle).z)
	for angle: float in [0.9, 3.2]:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(0.6, 12.0, 18.0)
		wall.add_child(shape)
		boss.add_child(wall)
		wall.global_position = boss.arena_center() + _out(angle) * Floors.ENTRY + Vector3.UP * 5.0
		wall.rotation.y = atan2(_out(angle).x, _out(angle).z)
