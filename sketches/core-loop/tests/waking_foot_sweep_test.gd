extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=60 (every wait is counted in physics frames)

# No place on the last floor of the Waking holds a ball for good. One is set down at rest every two metres, wherever it
# has room, and steers for the foot of the climb by nothing but its look and forward: from every place it gets away, and from
# every third one it is followed until it rides.

const STEP := 2
const FARTHEST := 33.0
const WHOLE_WAY := 14.0


func _judge() -> void:
	var places := 0
	var lost: Array[String] = []
	for x in range(-32, 33, STEP):
		for z in range(-32, 33, STEP):
			var far := Vector2(x, z).length()
			if far > FARTHEST:
				continue
			var at := Vector3(x, 0.0, z)
			var up: float = boss.ground_height_at(boss.arena_center() + at) - boss.arena_center().y
			var angle := f.ramp_angle(at)
			var planks := f.ramp_height(at)
			if planks > 0.0:
				# Under the planks where there is room for it. On top of the low ones it only has to roll down.
				up = 0.0 if planks > 3.0 and angle > Floors.FOOT_ARC + Floors.PROW_ARC else planks
			elif far > 30.0:
				up += 0.4
			at.y = up + 1.05
			places += 1
			_calm()
			hands.hold = {}
			ball.reset_to(boss.arena_center() + at, Vector3.ZERO)
			for i in 12:
				await physics_frame
			var follow := places % 3 == 0
			var free: bool = await _climbs(WHOLE_WAY) if follow else await _gets_away(3.0, FREE_IN)
			if not free:
				var here := _rel()
				lost.append("from (%d, %d) to r %.1f, %.2f rad, %.1f m up" % [x, z, (here * Vector3(1, 0, 1)).length(), f.ramp_angle(here), here.y])
				print("held: ", lost.back())
	t.check("no place of the last floor holds a ball", lost.is_empty(), "%d of %d: %s" % [lost.size(), places, "; ".join(lost.slice(0, 12))])
