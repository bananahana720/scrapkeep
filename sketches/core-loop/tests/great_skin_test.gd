extends SceneTree
# guards: src/world/great_body.gd carry
#
# A great stone that rolls fast does not fling whoever touches its top: the skin of its solid stays under what a solid may
# strike with. What is seen still turns as far as it rolls, and a slow stone's solid turns with it.
# PLANT --plant-full-spin -> [32 m/s: no spot of its skin is faster than a solid may strike with]

const GreatBody := preload("res://src/world/great_body.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const T := preload("res://tests/support/t.gd")
const SPEEDS: Array[float] = [12.0, 32.0, 46.0]
const TICKS := 60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("great_skin_test")
	var ok := true
	for fast in SPEEDS:
		var body := GreatBody.new()
		root.add_child(body)
		var gone := 0.0
		var skin := 0.0
		var along := 0.0
		for i in TICKS:
			await physics_frame
			var rid := body.get_rid()
			if i > 5:
				var going: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
				var turning: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
				along = going.length()
				skin = maxf(skin, along + turning.length() * GreatBody.RADIUS)
			gone += fast / Engine.physics_ticks_per_second
			var at := Vector3(0.0, GreatBody.RADIUS, gone)
			body.carry(at, Vector3.BACK, fast, wrapf(gone / GreatBody.RADIUS, -PI, PI))
			if T.plant_active("--plant-full-spin"):
				# The engine hands the node's own place on first.
				body.force_update_transform()
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, body.skin.global_transform)
		ok = t.near("%.0f m/s: the solid goes as fast as the stone" % fast, along, fast, 0.3) and ok
		ok = t.check("%.0f m/s: no spot of its skin is faster than a solid may strike with" % fast, skin <= SolidWatch.MOST_MPS, "%.1f m/s" % skin) and ok
		ok = t.check("%.0f m/s: what is seen turns as far as it rolls" % fast, body.skin.global_basis.is_equal_approx(GreatBody.posture(Vector3.BACK, wrapf(gone / GreatBody.RADIUS, -PI, PI)))) and ok
		if fast * 2.0 < SolidWatch.MOST_MPS - 2.0:
			ok = t.near("%.0f m/s: a slow one's solid turns with it" % fast, skin, fast * 2.0, 0.5) and ok
		if not ok:
			print("something above is red at %.0f m/s or slower" % fast)
		body.free()
	quit(t.verdict())
