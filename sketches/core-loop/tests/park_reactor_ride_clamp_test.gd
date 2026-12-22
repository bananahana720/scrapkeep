extends SceneTree

const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("park_reactor_ride_clamp_test")


# The water lifts a fast ball onto the drum, not over it. The powerhouse can throw one in at 47 m/s.
func _initialize() -> void:
	for hz in [60, 90, 120]:
		for speed in [16.5, 35.0, 47.0, 55.0]:
			var ball := Vector3(0, 0, -Count.RUN)
			var v: Vector3 = Vector3.BACK * speed
			var near := INF
			while ball.z < 4.0:
				v += (Count.lift(-ball.z, ball.y, v, 26.0) * float(ball.z < 0.0) + Vector3.DOWN * 26.0) / hz
				ball += v / hz
				near = minf(near, ball.distance_to(Vector3(0, Count.RISE, 0)))
			t.check("%d Hz: a ride at %.1f m/s meets the drum" % [hz, speed], near <= Dam.CORE_RADIUS + Tuning.RADIUS, "%.2f m off its middle" % near)
	quit(t.verdict())
