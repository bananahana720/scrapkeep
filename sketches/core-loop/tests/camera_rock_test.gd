extends SceneTree

# PLANT --plant-thin-ground -> [a free camera position is used whenever the wall permits one]
const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Sites := preload("res://tools/support/cliff_sites.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const State := preload("res://src/movement/ball_state.gd")
var t := T.new("camera_rock_test")
var ground: ParkTerrain
var probe := PhysicsShapeQueryParameters3D.new()
var rig: Chase
var reads := 0
var cut := false


class Target:
	var at := Vector3.ZERO
	var state := State.new()

	func shown_position() -> Vector3:
		return at


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := ParkTerrain.draw_regions
	ParkTerrain.draw_regions = false
	var missed := 0
	var framing := 0
	var altered := 0
	var uncovered := 0
	for row in ParkDefs.DEFS:
		ground = ParkTerrain.new()
		root.add_child(ground)
		ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
		await physics_frame
		var sites := Sites.find(ground)
		t.check("%s finds six tall steep walls" % row.map, sites.size() == 6, str(sites.size()))
		var counts := {"below": 0, "avoidable": 0, "seconds": 0.0, "frames": 0, "reads": 0, "peak_reads": 0, "framing": 0, "altered": 0, "uncovered": 0}
		for site in sites:
			for hz: int in [60, 90, 120]:
				for speed in [0.0, 14.0, 24.0]:
					for bearing in 16:
						_track(site.at, site.wall, TAU * bearing / 16, hz, speed, counts)
		print("WALL ", row.map, " ", JSON.stringify(counts))
		missed += counts.avoidable
		framing += counts.framing
		altered += counts.altered
		uncovered += counts.uncovered
		ground.free()
	ParkTerrain.draw_regions = original
	await _turn()
	t.check("a free camera position is used whenever the wall permits one", missed == 0, str(missed))
	t.check("the whole shell fits", framing == 0, str(framing))
	t.check("neither arm nor aim was steered", altered == 0, str(altered))
	t.check("only a buried lens calls for shadow", uncovered == 0, str(uncovered))
	quit(t.verdict())


func _cut_rock(_eye: Vector3, _ball: Vector3, depth: float) -> void:
	cut = depth > 0.0


func _height(x: float, z: float) -> float:
	reads += 1
	return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)


# Feed the last presentation step the result of a spring sphere sweep. The
# native SpringArm ticks at the physics rate, independently of the picture.
func _track(at: Vector3, wall: Vector3, angle: float, hz: int, speed: float, counts: Dictionary) -> void:
	var ball := Target.new()
	ball.at = at
	ball.state.velocity = wall.cross(Vector3.UP) * speed
	var heading := -wall.rotated(Vector3.UP, angle)
	rig = Chase.new()
	root.add_child(rig)
	rig.setup(ball, Tuning.new())
	rig.snap(heading)
	var cam := rig.cam
	cam.make_current()
	cam.fov = lerpf(Chase.FOV_REST, Chase.FOV_FAST, speed / 24.0)
	probe.shape = rig.arm.shape
	probe.collision_mask = rig.arm.collision_mask
	var space := rig.get_world_3d().direct_space_state
	var basis := cam.global_basis
	var steps := roundi(hz * 0.1)
	var sample := Callable() if T.plant_active("--plant-thin-ground") else _height
	for tick in steps:
		ball.at = at + ball.state.velocity * (float(tick) / hz - 0.05)
		ball.at.y = _height(ball.at.x, ball.at.z) + Tuning.RADIUS
		rig.global_position = ball.at + Vector3.UP * 0.8
		probe.transform.origin = rig.global_position
		probe.motion = basis.z * rig.arm.spring_length
		var reach := maxf(0.0, space.cast_motion(probe)[0] * rig.arm.spring_length - rig.arm.margin)
		cam.global_position = rig.global_position + basis.z * reach
		probe.motion = Vector3.ZERO
		var arm := rig.arm.global_transform
		var sight := cam.sight.global_transform
		reads = 0
		cut = false
		rig.frame_pod(sample, _cut_rock)
		counts.reads += reads
		counts.peak_reads = maxi(counts.peak_reads, reads)
		counts.frames += 1
		var eye := cam.global_position
		var local := cam.to_local(ball.at)
		var half := -local.z * tan(deg_to_rad(cam.fov) * 0.5)
		if half < 3.49 or absf(local.y) + 1.1 > half or absf(local.x) + 1.1 > half * 1.6:
			counts.framing += 1
		if not basis.is_equal_approx(cam.global_basis) or arm != rig.arm.global_transform or sight != cam.sight.global_transform:
			counts.altered += 1
		var buried := eye.y < _height(eye.x, eye.z)
		if sample.is_valid() and cut != buried:
			counts.uncovered += 1
		if buried:
			counts.below += 1
			counts.seconds += 1.0 / hz
			if _has_exit(ball.at, basis, cam.fov):
				if counts.avoidable == 0:
					probe.transform.origin = eye
					print("MISS ball=", ball.at, " camera=", eye, " floor=", _height(eye.x, eye.z),
						" overlaps=", space.intersect_shape(probe, 1).size(), " bearing=", angle, " speed=", speed)
				counts.avoidable += 1
	rig.free()


# Independent witnesses inside the permitted framing envelope. A free eye
# proves an avoidable failure even when the wall is too thin to hit a probe.
func _has_exit(ball: Vector3, basis: Basis, fov: float) -> bool:
	var space := ground.get_world_3d().direct_space_state
	for half in [3.5, 4.6]:
		for x in [0.0, -0.85, 0.85, -0.425, 0.425]:
			for y in [0.62, 0.0]:
				var eye: Vector3 = ball + basis * Vector3(x, y, 1.0 / tan(deg_to_rad(fov) * 0.5)) * half
				if eye.y < _height(eye.x, eye.z) + Chase.CAM_FLOOR_CLEARANCE:
					continue
				probe.transform.origin = eye
				if space.intersect_shape(probe, 1).is_empty():
					return true
	return false


# A continuous pan past a single planar 20 m wall. No neighbouring props
# or corners can explain a jump at either edge of the blocked arc.
func _turn() -> void:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var map := HeightMapShape3D.new()
	map.map_width = 33
	map.map_depth = 33
	var data := PackedFloat32Array()
	for j in 33:
		for i in 33:
			data.append(_bench(i - 16, j - 16))
	map.map_data = data
	collider.shape = map
	wall.add_child(collider)
	root.add_child(wall)
	await physics_frame
	var ball := Target.new()
	ball.at = Vector3(-1, 1, 0)
	rig = Chase.new()
	root.add_child(rig)
	rig.setup(ball, Tuning.new())
	rig.cam.make_current()
	for hz: int in [60, 90, 120]:
		var previous := Vector3.ZERO
		var peak := 0.0
		var when := 0.0
		for tick in 4 * hz + 1:
			var angle := -90.0 + 45.0 * tick / hz
			rig.snap(Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(angle)))
			rig.cam.global_position = rig.global_position
			rig.frame_pod(_bench)
			var eye := rig.cam.global_position
			if tick > 0 and eye.distance_to(previous) > peak:
				peak = eye.distance_to(previous)
				when = angle
			previous = eye
		t.check("%d Hz pan past the wall stays continuous" % hz, peak * hz <= 18.0,
			"peak %.3f m at %.2f degrees" % [peak, when])
	rig.free()
	wall.free()


func _bench(x: float, _z: float) -> float:
	return clampf(10.0 * x, 0.0, 20.0)
