extends SceneTree

# The part of a story scene that moves answers the ball and a shot, comes to rest again, and is within a rider's reach.
# guards: src/presentation/scene_touch.gd step, src/presentation/scene_touch.gd shot, src/presentation/park_scenes.gd attach_for_map

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const ParkScenes := preload("res://src/presentation/park_scenes.gd")
const SceneTouch := preload("res://src/presentation/scene_touch.gd")
const Trough := preload("res://src/world/trough.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const STEP := 1.0 / 60.0
const PARKS := {"park_dam": 4, "park_flume": 1}

var _t := T.new("scene_touch_test")


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	var _held := _t.check(label, ok)


func _run() -> void:
	for park: String in PARKS:
		var props: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/props/%s.json" % park))
		var stand := Node3D.new()
		root.add_child(stand)
		var holders := ParkScenes.attach_for_map(stand, park, props.get("scenes", []), func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z))
		_check(holders.size() == PARKS[park], "%s has %d scenes" % [park, holders.size()])
		var touch := SceneTouch.new()
		touch.index(holders)
		for holder in holders:
			_answers(touch, holder)
		stand.free()
	_rider_reaches_the_bell()
	ParkScenes.reset_cache()
	quit(_t.verdict())


func _answers(touch: SceneTouch, holder: Node3D) -> void:
	var id := String(holder.get_meta("scene_id"))
	var kind := String(holder.get_meta("hit_kind"))
	var parts := holder.find_children(String(holder.get_meta("hit_node")) + "*", "MeshInstance3D", true, false)
	_check(parts.size() == 3, "%s: the moving part is there at every distance (%d)" % [id, parts.size()])
	_check((EventKinds.juice("scene_struck") as Dictionary).has(kind), "%s: its answer has a sound" % id)
	var near: MeshInstance3D = parts[0]
	var middle: Vector3 = near.global_transform * near.get_aabb().get_center()
	var across := holder.global_basis.z if kind != "spin" else holder.global_basis.x
	var rest := near.basis
	_check(touch.step(STEP, middle, across * 2.0, Tuning.RADIUS).is_empty(), "%s: a ball that creeps moves nothing" % id)
	_check(touch.step(STEP, middle + across * 40.0, across * 20.0, Tuning.RADIUS).is_empty(), "%s: a ball far away moves nothing" % id)
	var struck := touch.step(STEP, middle, across * 20.0, Tuning.RADIUS)
	_check(struck.size() == 1 and struck[0]["kind"] == kind, "%s: the ball strikes it once" % id)
	_plays_out(touch, parts, rest, kind, id + " after the ball")
	rest = near.basis
	var way := (holder.global_basis.z if near.get_aabb().size.x > 0.3 else holder.global_basis.x).normalized()
	_check(touch.shot(middle - way * 9.0 + Vector3.UP * 9.0, middle + way * 9.0 + Vector3.UP * 9.0).is_empty(), "%s: a shot over it moves nothing" % id)
	_check(touch.shot(middle - way * 2.0, middle + way * 2.0).size() == 1, "%s: a shot strikes it" % id)
	_plays_out(touch, parts, rest, kind, id + " after the shot")
	var usual := _under_fire(touch, near, middle, way, 1)
	var hammered := _under_fire(touch, near, middle, way, 12)
	_check(hammered <= usual * SceneTouch.FULL_SPEED / SceneTouch.SHOT_SPEED * 1.05, "%s: under steady fire it never jumps (%.2f rad a tick, %.2f after one shot)" % [id, hammered, usual])
	MotionPrefs.reduced_motion = true
	var calm := _under_fire(touch, near, middle, way, 1)
	MotionPrefs.reduced_motion = false
	_check(calm < usual * 0.5, "%s: with reduced motion it moves less (%.2f of %.2f)" % [id, calm, usual])


# The furthest it turns in one tick while so many shots hit it, half a second apart.
func _under_fire(touch: SceneTouch, part: Node3D, middle: Vector3, way: Vector3, shots: int) -> float:
	var most := 0.0
	var last := part.basis.get_rotation_quaternion()
	for i in 900 + shots * 30:
		if i % 30 == 0 and i < shots * 30:
			var _struck := touch.shot(middle - way * 2.0, middle + way * 2.0)
		var _none := touch.step(STEP, Vector3.UP * 900.0, Vector3.ZERO, Tuning.RADIUS)
		var now := part.basis.get_rotation_quaternion()
		most = maxf(most, last.angle_to(now))
		last = now
	return most


func _plays_out(touch: SceneTouch, parts: Array[Node], rest: Basis, kind: String, label: String) -> void:
	var furthest := 0.0
	for i in 900:
		var _none := touch.step(STEP, Vector3.UP * 900.0, Vector3.ZERO, Tuning.RADIUS)
		furthest = maxf(furthest, (parts[0] as Node3D).basis.get_rotation_quaternion().angle_to(rest.get_rotation_quaternion()))
	var same := parts.all(func(part: Node3D) -> bool: return part.basis.is_equal_approx((parts[0] as Node3D).basis))
	_check(furthest > 0.2, "%s: it moves (%.2f rad)" % [label, furthest])
	_check(touch.moving() == 0 and same, "%s: it stands still again, alike at every distance" % label)
	_check((parts[0] as Node3D).basis.is_equal_approx(rest), "%s: it lies or hangs as before" % label)
	if kind == "roll":
		_stays_on_the_pile(touch, parts[0], label)


# It lies flat on a pile: a corner lifts, and none goes into what is under it.
func _stays_on_the_pile(touch: SceneTouch, beam: MeshInstance3D, label: String) -> void:
	var body := beam.get_aabb()
	var under := (beam.transform * body).position.y
	var across := beam.global_basis * Vector3.BACK * 2.0
	var middle := beam.global_transform * body.get_center()
	var _struck := touch.shot(middle + across, middle - across)
	var lifted := 0.0
	var sunk := 0.0
	for i in 600:
		var _none := touch.step(STEP, Vector3.UP * 900.0, Vector3.ZERO, Tuning.RADIUS)
		var now := beam.transform * body
		sunk = maxf(sunk, under - now.position.y)
		lifted = maxf(lifted, (beam.transform * body.get_center()).y - under - body.size.y * 0.5)
	_check(lifted > 0.03 and sunk < 0.001, "%s: it lifts %.2f m and sinks %.3f m into the pile" % [label, lifted, sunk])


# The bell over the Flume's trough rings for a rider high on the wall and not for one on the floor.
func _rider_reaches_the_bell() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough: Trough = Trough.from_row(Trough.row_in(park, "trough_big"))
	var props: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/props/park_flume.json"))
	var stand := Node3D.new()
	root.add_child(stand)
	var holders := ParkScenes.attach_for_map(stand, "park_flume", props["scenes"], Callable())
	for deg: int in [0, 45, 80, 105]:
		var touch := SceneTouch.new()
		touch.index(holders)
		var rung := false
		for i in 300:
			var d := 165.0 + i * 0.2
			var wall := trough.on_wall(d, deg_to_rad(deg))
			var hub := trough.on_wall(d, 0.0) + Vector3.UP * trough.radius
			var ball := wall + (hub + trough.line.side(d) * trough.flat * 0.5 - wall).normalized() * Tuning.RADIUS if deg > 0 else wall + Vector3.UP * Tuning.RADIUS
			rung = rung or not touch.step(STEP, ball, Vector3.FORWARD * 30.0, Tuning.RADIUS).is_empty()
		_check(rung == (deg >= 105), "a rider %d degrees up the wall %s the bell" % [deg, "rings" if rung else "passes"])
	stand.free()
