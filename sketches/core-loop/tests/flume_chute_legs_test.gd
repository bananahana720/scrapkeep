extends SceneTree

# PLANT --plant-sill -> [(a) a ball rolls between the posts of every pair]
# PLANT --plant-proud -> [(b) no sill stands out of the ground, (c) every plate lies in the ground]
# The legs under the Flume's first trough (flume_chute.gd), on the park's own row and the baked ground, with stand-in
# materials. A ball crosses the ground there, so nothing low may be in its way that does not break.
# (a) between the two posts of every pair a ball meets nothing solid, right across;
# (b) the model's sill, and the beam close over it, lie in the ground from end to end;
# (c) the plate under every post lies in the ground: no corner of it is more than 0.1 m out of the slope;
# (d) every post has its body, from the cap beam down into the ground.

const T := preload("res://tests/support/t.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PROUD_M := 0.1
const LIFT_M := 1.2
const TEST_LAYER := 1 << 30
# As the sill was: its length on the shortest model, its height and its thickness.
const OLD_SILL_M := Vector3(17.6, 0.68, 1.4)
# How far the sill reaches past the middle of a post.
const SILL_PAST_M := 0.9

var _t := T.new("flume_chute_legs_test")
var _ground := Callable()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = ParkSchema.read_file("res://src/world/park/park_flume.json").data
	_ground = ParkGround.ground("park_flume")
	FlumeChute.set_plates_view(TroughTimber.plates)
	var chute := FlumeChute.new()
	root.add_child(chute)
	chute.setup(park.chute_rows[0], _ground, null, func(_kind: String) -> Material: return StandardMaterial3D.new())
	var legs := chute.get_node("Legs") as StaticBody3D
	legs.collision_layer |= TEST_LAYER
	if T.plant_active("--plant-sill"):
		_lay_sill(chute.stands[0])
	await physics_frame
	await physics_frame
	_between(chute.stands)
	_sills(chute.stands)
	_plates(chute.get_node_or_null("Footings") as MeshInstance3D, chute.stands.size() * 2)
	_posts(chute.stands, legs)
	FlumeChute.reset_for_tests()
	chute.free()
	quit(_t.verdict())


func _between(stands: Array[Dictionary]) -> void:
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = TEST_LAYER
	var met := []
	var places := 0
	for stand in stands:
		var a: Vector3 = stand.feet[0]
		var b: Vector3 = stand.feet[1]
		var clear := TroughCourse.LEG_M + Tuning.RADIUS + 0.5
		var wide := a.distance_to(b)
		for k in 9:
			var at := a.lerp(b, lerpf(clear, wide - clear, k / 8.0) / wide)
			at.y = _high(at) + Tuning.RADIUS + 0.05
			ask.transform.origin = at
			places += 1
			if not root.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty():
				met.append("(%.0f, %.0f)" % [at.x, at.z])
	_t.check("(a) a ball rolls between the posts of every pair", places > 0 and met.is_empty(), "%d pairs, %d places, met something at %s" % [stands.size(), places, str(met.slice(0, 5))])


func _sills(stands: Array[Dictionary]) -> void:
	var lift := LIFT_M if T.plant_active("--plant-proud") else 0.0
	var out := []
	var worst := -INF
	for stand in stands:
		var top: float = stand.place.origin.y - (stand.kit - FlumeChute.SILL_M) * stand.stretch + lift
		for i in 2:
			var foot: Vector3 = stand.feet[i]
			var past: Vector3 = foot + stand.side * SILL_PAST_M * (i * 2.0 - 1.0)
			for k in 11:
				var at: Vector3 = stand.place.origin.lerp(past, k / 10.0)
				var proud := top - _high(at)
				worst = maxf(worst, proud)
				if proud > PROUD_M:
					out.append("(%.0f, %.0f) %.2f m" % [at.x, at.z, proud])
	_t.check("(b) no sill stands out of the ground", not stands.is_empty() and out.is_empty(), "highest %.2f m, %d places %s" % [worst, out.size(), str(out.slice(0, 6))])


func _plates(view: MeshInstance3D, feet: int) -> void:
	var lift := LIFT_M if T.plant_active("--plant-proud") else 0.0
	var out := []
	var worst := -INF
	var plates := 0
	if view != null:
		for s in view.mesh.get_surface_count():
			var points: PackedVector3Array = view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			@warning_ignore("integer_division")
			plates += points.size() / 36 if view.mesh.surface_get_name(s) == "stone" else 0
			for point in points:
				var p := view.global_transform * point
				var over := (p.y + lift - _high(p)) / _steep(p)
				worst = maxf(worst, over)
				if over > PROUD_M:
					out.append("(%.0f, %.0f) %.2f m" % [p.x, p.z, over])
	_t.check("(c) every plate lies in the ground", plates == feet and out.is_empty(), "%d plates for %d posts, highest %.2f m, %d corners %s" % [plates, feet, worst, out.size(), str(out.slice(0, 6))])


func _posts(stands: Array[Dictionary], legs: StaticBody3D) -> void:
	var short := []
	for post: CollisionShape3D in legs.get_children():
		var half := (post.shape as BoxShape3D).size.y * 0.5
		var foot := post.global_transform * (Vector3.DOWN * half)
		var head := post.global_transform * (Vector3.UP * half)
		if foot.y > _high(foot) or head.y < foot.y:
			short.append("(%.0f, %.0f) %.2f m" % [foot.x, foot.z, foot.y - _high(foot)])
	_t.check("(d) every post is solid down into the ground", legs.get_child_count() == stands.size() * 2 and short.is_empty(), "%d posts for %d pairs, short: %s" % [legs.get_child_count(), stands.size(), str(short.slice(0, 5))])


func _lay_sill(stand: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = TEST_LAYER
	var holder := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = OLD_SILL_M
	holder.shape = box
	body.add_child(holder)
	root.add_child(body)
	var cap: Transform3D = stand.place.orthonormalized()
	body.global_transform = Transform3D(cap.basis, Vector3(cap.origin.x, _high(cap.origin) + OLD_SILL_M.y * 0.5, cap.origin.z))


func _high(at: Vector3) -> float:
	return float(_ground.call(at.x, at.z))


# How much longer a height is than the way square to the slope there.
func _steep(p: Vector3) -> float:
	var slope := Vector2(_high(p + Vector3.RIGHT * 0.25) - _high(p - Vector3.RIGHT * 0.25), _high(p + Vector3.BACK * 0.25) - _high(p - Vector3.BACK * 0.25)) * 2.0
	return sqrt(1.0 + slope.length_squared())
