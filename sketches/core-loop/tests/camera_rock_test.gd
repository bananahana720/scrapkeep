extends SceneTree

# PLANT --plant-thin-ground -> [a free camera position is used whenever the wall permits one]
# PLANT --plant-near-lens -> [0 bank shows the whole sphere wherever a free place does]
# PLANT --plant-big-ball -> [30 bank: the ball is at most 45 percent of the picture's height up to 30 degrees up]
# PLANT --plant-drawn-within -> [45 bank: a lens in the bank has the whole ball up to 30 degrees up]
# PLANT --plant-buried -> [15 bank never buries the lens]
# PLANT --plant-dot -> [30 bank keeps the ball off the crosshair]
# PLANT --plant-aside -> [90 Hz pan past the wall shows the whole sphere from side to side]
# PLANT --plant-late-cut -> [the cut in the rock begins before the lens is in it]
const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const BANKS := "res://tests/fixtures/sinkhole_banks.json"
const Terrain := preload("res://src/world/terrain.gd")
const Sites := preload("res://tools/support/cliff_sites.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const State := preload("res://src/movement/ball_state.gd")
# The lens walks out of the rock instead of jumping: so long may a free place wait for it.
const WAIT_S := 0.25
const FADE_M := 0.29
# How much of the picture's height the ball may take, up to 30 degrees up and at any angle.
const BIG := Vector2(0.45, 0.6)
# How far the ball may reach over the crosshair, looking 30 degrees down or higher. Behind level ground it does so too.
const DOT_DEG := 3.6
# Beside a wall it does so a little more, and did before the lens could stand in a bank.
const DOT_WALL_DEG := 5.0
# THE PLAYER NEVER SEES BLACK, NEVER SEES GREY GROUND ACROSS THE PICTURE, AND NEVER LOSES THE BALL. So the lens may
# stand in a bank that climbs at least this much behind the ball over the length of the arm and is this steep there,
# with the view up. The game does not draw the ground from below. Anywhere else the lens stays over the ground.
const BANK_CLIMBS_M := 1.5
const BANK_STEEP := 0.42
# So far under the ball's middle a lens in the bank may be. At 60 degrees up the ball leaves the picture there, as it
# does on level ground.
const UNDER_M := 1.5
var t := T.new("camera_rock_test")
var ground: ParkTerrain
var probe := PhysicsShapeQueryParameters3D.new()
var rig: Chase
var reads := 0
var cut := false
var told := false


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
	var sudden := 0
	for row in ParkDefs.DEFS:
		ground = ParkTerrain.new()
		root.add_child(ground)
		ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
		await physics_frame
		var sites := Sites.find(ground)
		t.check("%s finds six tall steep walls" % row.map, sites.size() == 6, str(sites.size()))
		var counts := {"below": 0, "avoidable": 0, "seconds": 0.0, "frames": 0, "reads": 0, "peak_reads": 0, "framing": 0, "altered": 0, "uncovered": 0, "sudden": 0, "late": 0}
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
		sudden += counts.sudden
		ground.free()
	ParkTerrain.draw_regions = original
	await _turn()
	await _banks()
	_retracting_hook()
	t.check("a free camera position is used whenever the wall permits one", missed == 0, str(missed))
	t.check("the whole shell fits", framing == 0, str(framing))
	t.check("neither arm nor aim was steered", altered == 0, str(altered))
	t.check("only a buried lens calls for shadow", uncovered == 0, str(uncovered))
	t.check("the cut in the rock begins before the lens is in it", sudden == 0, str(sudden))
	quit(t.verdict())


func _cut_rock(_eye: Vector3, _ball: Vector3, depth: float) -> void:
	cut = depth > 0.0
	told = cut or not T.plant_active("--plant-late-cut")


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
	# The camera learns here how long a picture lasts.
	rig._process(1.0 / hz)
	var cam := rig.cam
	cam.make_current()
	cam.fov = lerpf(Chase.CameraTuning.live().fov_rest, Chase.CameraTuning.live().fov_fast, speed / 24.0)
	probe.shape = rig.arm.shape
	probe.collision_mask = rig.arm.collision_mask
	var space := rig.get_world_3d().direct_space_state
	var basis := cam.global_basis
	var steps := roundi(hz * 0.1)
	var sample := Callable() if T.plant_active("--plant-thin-ground") else _height
	var late := 0
	var tick := -1
	# A lens still on its way at the end is watched until it has arrived or is too late.
	while tick + 1 < steps or late > 0 and late <= WAIT_S * hz:
		tick += 1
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
		told = false
		rig.frame_pod(sample, _cut_rock)
		counts.reads += reads
		counts.peak_reads = maxi(counts.peak_reads, reads)
		counts.frames += 1
		var eye := cam.global_position
		var local := cam.to_local(ball.at)
		var half := -local.z * tan(deg_to_rad(cam.fov) * 0.5)
		var bounds := _bounds(local.y, -local.z, tan(deg_to_rad(cam.fov) * 0.5))
		var size := (bounds.y - bounds.x) * 0.5
		if size < 0.04 or size > 0.25 or bounds.x < -1.0 or bounds.y > 1.0 or absf(local.x) + 1.1 > half * 1.6:
			counts.framing += 1
		if not basis.is_equal_approx(cam.global_basis) or arm != rig.arm.global_transform or sight != cam.sight.global_transform:
			counts.altered += 1
		var buried := eye.y < _height(eye.x, eye.z)
		if sample.is_valid() and cut != buried:
			counts.uncovered += 1
		if sample.is_valid() and not told and eye.y < _height(eye.x, eye.z) + FADE_M:
			counts.sudden += 1
		if buried:
			counts.below += 1
			counts.seconds += 1.0 / hz
			late = late + 1 if _has_exit(ball.at, basis, cam.fov, _height) else 0
			counts.late = maxi(counts.late, roundi(late * 1000.0 / hz))
			if late > WAIT_S * hz:
				if counts.avoidable == 0:
					probe.transform.origin = eye
					print("MISS ball=", ball.at, " camera=", eye, " floor=", _height(eye.x, eye.z),
						" overlaps=", space.intersect_shape(probe, 1).size(), " bearing=", angle, " speed=", speed)
				counts.avoidable += 1
				late = 0
		else:
			late = 0
	rig.free()


# Independent witnesses inside the permitted framing envelope. A free eye
# proves an avoidable failure even when the wall is too thin to hit a probe.
func _has_exit(ball: Vector3, basis: Basis, fov: float, height: Callable) -> bool:
	var space := rig.get_world_3d().direct_space_state
	for half in [4.5, 4.6]:
		for x in [0.0, -0.85, 0.85, -0.425, 0.425]:
			for y in [0.45, 0.0]:
				var eye: Vector3 = ball + basis * Vector3(x, y, 1.0 / tan(deg_to_rad(fov) * 0.5)) * half
				if eye.y < float(height.call(eye.x, eye.z)) + Chase.CAM_FLOOR_CLEARANCE:
					continue
				probe.transform.origin = eye
				if space.intersect_shape(probe, 1).is_empty():
					return true
	return false


# A continuous pan past a single planar 20 m wall. No neighbouring props
# or corners can explain a jump at either edge of the blocked arc. The view turns as a player turns it: set
# once, then turned from picture to picture. The ball stays whole all the way.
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
		var hidden := 0
		var aside := 0.0
		rig.snap(Vector3.FORWARD)
		for tick in 4 * hz + 1:
			var angle := -90.0 + 45.0 * tick / hz
			rig.yaw = deg_to_rad(90.0 + angle)
			rig._process(1.0 / hz)
			rig.cam.global_position = rig.global_position
			rig.frame_pod(_bench)
			var eye := rig.cam.global_position
			if tick > 0 and eye.distance_to(previous) > peak:
				peak = eye.distance_to(previous)
				when = angle
			previous = eye
			var local := rig.cam.to_local(ball.at)
			var bounds := _bounds(local.y, -local.z, tan(deg_to_rad(rig.cam.fov) * 0.5))
			hidden += int(-local.z <= Tuning.RADIUS or bounds.x < -1.0 or bounds.y > 1.0)
			if T.plant_active("--plant-aside"):
				rig.cam.global_position += rig.cam.global_basis.x * 8.0
			var sides := _bounds(rig.cam.to_local(ball.at).x, -local.z, tan(deg_to_rad(rig.cam.fov) * 0.5) * 16.0 / 9.0)
			aside = maxf(aside, maxf(-sides.x, sides.y))
		t.check("%d Hz pan past the wall stays continuous" % hz, peak * hz <= 18.0,
			"peak %.3f m at %.2f degrees" % [peak, when])
		t.check("%d Hz pan past the wall shows the whole sphere" % hz, hidden == 0, str(hidden))
		t.check("%d Hz pan past the wall shows the whole sphere from side to side" % hz, aside <= 1.0, "%.2f of half the picture" % aside)
	rig.free()
	wall.free()


func _bench(x: float, _z: float) -> float:
	return clampf(10.0 * x, 0.0, 20.0)


# A point or a projected centre can pass while a tangent to the sphere
# crosses the bottom edge. Measure both tangents, including perspective.
func _bounds(c: float, depth: float, half: float) -> Vector2:
	var spread := Tuning.RADIUS * sqrt(maxf(0.0, depth * depth + c * c - Tuning.RADIUS * Tuning.RADIUS))
	return Vector2(c * depth - spread, c * depth + spread) / (half * (depth * depth - Tuning.RADIUS * Tuning.RADIUS))


func _banks() -> void:
	for degrees: int in [0, 15, 30, 45, 60]:
		var grade := tan(deg_to_rad(degrees))
		var bank := func(x: float, _z: float) -> float: return x * grade
		var centre := Vector3(0, Tuning.RADIUS / cos(deg_to_rad(degrees)), 0)
		await _bank(str(degrees), bank, centre, 0.0)
	# The three Sinkhole bank reports, on the ground they came from: the park has been built over there since. Use
	# --bank-grid=/path/to/ground.bin to repeat them on a park's whole ground.
	var spots: Array = JSON.parse_string(FileAccess.get_file_as_string(BANKS))
	var whole := PackedFloat32Array()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bank-grid="):
			var file := FileAccess.open_compressed(arg.trim_prefix("--bank-grid="), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
			whole = file.get_buffer(ParkTerrain.SIDE * ParkTerrain.SIDE * 4).to_float32_array()
	var marks := [Vector4(9.180, -114.903, 364.287, -174.94), Vector4(14.079, -104.360, 323.270, 129.79), Vector4(-26.201, -98.909, 322.970, 176.47)]
	for k in marks.size():
		var mark: Vector4 = marks[k]
		var data := _spread(spots[k]) if whole.is_empty() else whole
		var bowl := func(x: float, z: float) -> float: return Terrain.grid_height(data, x, z)
		var at := Vector3(mark.x, mark.y, mark.z)
		var floor_y: float = bowl.call(at.x, at.z)
		if absf(at.y - floor_y) > 4.0:
			at.y = floor_y + Tuning.RADIUS
		await _bank("bowl %.1f" % mark.x, bowl, at, deg_to_rad(mark.w))


# A piece of ground at its place in a park's grid. Round it its edge goes on.
func _spread(spot: Dictionary) -> PackedFloat32Array:
	var rows: Array = spot.rows
	var data := PackedFloat32Array()
	data.resize(ParkTerrain.SIDE * ParkTerrain.SIDE)
	for z in ParkTerrain.SIDE:
		var row: Array = rows[clampi(z - int(spot.corner[1]), 0, rows.size() - 1)]
		for x in ParkTerrain.SIDE:
			data[z * ParkTerrain.SIDE + x] = row[clampi(x - int(spot.corner[0]), 0, row.size() - 1)]
	return data


func _bank(label: String, bank: Callable, at: Vector3, heading: float) -> void:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var map := HeightMapShape3D.new()
	map.map_width = 33
	map.map_depth = 33
	var data := PackedFloat32Array()
	var origin := Vector3(snappedf(at.x, 2), 0, snappedf(at.z, 2))
	for z in range(-16, 17):
		for x in range(-16, 17):
			data.append(bank.call(origin.x + x * 2, origin.z + z * 2))
	map.map_data = data
	collider.shape = map
	collider.scale = Vector3(2, 1, 2)
	body.add_child(collider)
	body.position = origin
	root.add_child(body)
	await physics_frame
	var ball := Target.new()
	ball.at = at
	rig = Chase.new()
	root.add_child(rig)
	rig.setup(ball, Tuning.new())
	var cam := rig.cam
	cam.make_current()
	var lo := 1.0
	var hi := 0.0
	var clipped := 0
	var missed := 0
	var least := 1.0
	var low := INF
	var inside := 1.0
	var steep := 1.0
	var under := 0.0
	var within := 0
	var big := Vector2.ZERO
	var covers := -INF
	var level := 0
	var steered := 0
	var frames := 0
	for speed: float in [0.0, 30.0]:
		for hz: int in [60, 90, 120]:
			for bearing in 16:
				var forward := Vector3.BACK.rotated(Vector3.UP, heading + bearing * TAU / 16.0)
				ball.state.velocity = forward * speed
				ball.state.grounded = true
				for pitch: int in [-60, -30, -10, 0, 15, 30, 45, 60]:
					rig.snap(forward, deg_to_rad(pitch))
					rig.arm.rest.position = Vector3.BACK * rig.arm.spring_length
					rig._process(1.0 / hz)
					cam.fov = Chase.CameraTuning.live().fov_fast if speed > 0.0 else Chase.CameraTuning.live().fov_rest
					var arm := rig.arm.global_transform
					var shot := cam.sight.global_transform
					var axes := cam.global_basis
					rig.frame_pod(bank)
					if T.plant_active("--plant-near-lens") or T.plant_active("--plant-big-ball") and pitch == 30:
						cam.global_position = at + (cam.global_position - at) * 0.3
					if T.plant_active("--plant-buried"):
						cam.global_position.y -= 1.0
					if T.plant_active("--plant-dot") and pitch == 30:
						cam.global_position = at + cam.global_basis.z * at.distance_to(cam.global_position)
					if arm != rig.arm.global_transform or shot != cam.sight.global_transform or not axes.is_equal_approx(cam.global_basis):
						steered += 1
					var local := cam.to_local(at)
					var half := tan(deg_to_rad(cam.fov) * 0.5)
					var vertical := _bounds(local.y, -local.z, half)
					var horizontal := _bounds(local.x, -local.z, half * 16.0 / 9.0)
					var height := (vertical.y - vertical.x) * 0.5
					var over := cam.global_position.y - float(bank.call(cam.global_position.x, cam.global_position.z))
					if over < 0.25 and pitch >= 0 and _climbs_behind(bank, at, -forward):
						within += 1
						var share := _share(cam, at, true)
						if pitch <= 30:
							inside = minf(inside, share)
						elif pitch <= 45:
							steep = minf(steep, share)
						under = minf(under, cam.global_position.y - at.y)
					else:
						low = minf(low, over)
					if pitch <= 15:
						least = minf(least, _share(cam, at))
					if -local.z <= Tuning.RADIUS or vertical.x < -1 or vertical.y > 1 or horizontal.x < -1 or horizontal.y > 1:
						clipped += 1
						level += int(pitch <= 30)
						probe.shape = rig.arm.shape
						probe.collision_mask = rig.arm.collision_mask
						missed += int(_has_exit(at, axes, Chase.CameraTuning.live().fov_fast if speed > 0.0 else Chase.CameraTuning.live().fov_rest, bank))
					elif pitch <= 15:
						lo = minf(lo, height)
						hi = maxf(hi, height)
					var far := cam.global_position.distance_to(at)
					var wide := asin(minf(Tuning.RADIUS / far, 1.0))
					var fills := wide / deg_to_rad(cam.fov * 0.5)
					big = Vector2(maxf(big.x, fills) if pitch <= 30 else big.x, maxf(big.y, fills))
					if pitch >= -30:
						covers = maxf(covers, rad_to_deg(wide - (-axes.z).angle_to(at - cam.global_position)))
					frames += 1
	print("BANK ", label, " frames=%d clipped=%d missed=%d least=%.2f height=%.4f..%.4f low=%.2f steered=%d within=%d ball %.2f %.2f under %.2f size %.2f %.2f covers %.1f" % [frames, clipped, missed, least, lo, hi, low, steered, within, inside, steep, under, big.x, big.y, covers])
	t.check(label + " bank shows the whole sphere wherever a free place does", missed == 0, str(missed))
	t.check(label + " bank shows half the sphere up to 15 degrees up", least >= 0.5, "%.0f%%" % (least * 100.0))
	t.check(label + " bank shows a whole sphere at 4 to 25 percent", lo >= 0.04 and hi <= 0.25, "%.3f to %.3f" % [lo, hi])
	t.check(label + " bank leaves arm and aim alone", steered == 0, str(steered))
	t.check(label + " bank: the ball is at most 45 percent of the picture's height up to 30 degrees up", big.x <= BIG.x, "%.2f" % big.x)
	t.check(label + " bank: the ball is at most 60 percent of the picture's height at any angle", big.y <= BIG.y, "%.2f" % big.y)
	t.check(label + " bank keeps the ball off the crosshair", covers <= (DOT_WALL_DEG if label in ["60", "bowl -26.2"] else DOT_DEG), "%.1f degrees over it" % covers)
	if label == "0":
		t.check("flat ground shows the whole sphere up to 30 degrees up", level == 0, str(level))
	if label != "60":
		t.check(label + " bank never buries the lens", low >= 0.25, "%.2f m" % low)
	if within > 0:
		t.check(label + " bank: a lens in the bank has the whole ball up to 30 degrees up", inside >= 1.0, "%.0f%%" % (inside * 100.0))
		t.check(label + " bank: a lens in the bank has half the ball at 45 degrees up", steep >= 0.5, "%.0f%%" % (steep * 100.0))
		t.check(label + " bank: a lens in the bank never goes far under the ball", under >= -UNDER_M, "%.2f m" % under)
	rig.free()
	body.free()


# Whether the ground behind the ball is a bank the lens may stand in.
func _climbs_behind(bank: Callable, at: Vector3, back: Vector3) -> bool:
	var foot := float(bank.call(at.x, at.z))
	var mid := at + back * 4.0
	var slope := Vector2(float(bank.call(mid.x + 1.0, mid.z)) - float(bank.call(mid.x - 1.0, mid.z)), float(bank.call(mid.x, mid.z + 1.0)) - float(bank.call(mid.x, mid.z - 1.0))) / 2.0
	return slope.length() >= BANK_STEEP and float(bank.call(at.x + back.x * 7.0, at.z + back.z * 7.0)) - foot >= BANK_CLIMBS_M


# How much of the sphere stands inside the picture, over forty places spread evenly on it. With `seen` only what
# no ground stands before, on the half that faces the lens. Ground met from below is not drawn and hides nothing.
func _share(cam: Camera3D, at: Vector3, seen_only := false) -> float:
	var half := tan(deg_to_rad(cam.fov) * 0.5)
	var seen := 0
	var counted := 0
	var ray := PhysicsRayQueryParameters3D.new()
	ray.hit_back_faces = T.plant_active("--plant-drawn-within")
	ray.from = cam.global_position
	for k in 40:
		var up := 1.0 - (k + 0.5) / 20.0
		var place := at + Vector3(sqrt(1.0 - up * up), 0.0, 0.0).rotated(Vector3.UP, k * 2.399963) * Tuning.RADIUS + Vector3.UP * up * Tuning.RADIUS
		var spot := cam.to_local(place)
		if seen_only and (place - at).dot(cam.global_position - at) <= 0.0:
			continue
		counted += 1
		if -spot.z <= cam.near or absf(spot.y) >= -spot.z * half or absf(spot.x) >= -spot.z * half * 16.0 / 9.0:
			continue
		ray.to = place
		seen += int(not seen_only or rig.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
	return float(seen) / maxi(counted, 1)


func _retracting_hook() -> void:
	var ball := Target.new()
	ball.at = Vector3(230, -13, 480)
	var floor_at := func(_x: float, _z: float) -> float: return -14.0
	rig = Chase.new()
	root.add_child(rig)
	rig.setup(ball, Tuning.new())
	var cam := rig.cam
	cam.make_current()
	for hz: int in [60, 90, 120]:
		rig.snap(Vector3.FORWARD, 0.5)
		rig._process(1.0 / hz)
		var axes := cam.global_basis
		for angle: float in [63.5, 70.33, 74.5, 78.0]:
			cam.fov = angle
			cam.global_position = ball.at + axes.z * 9.0
			cut = false
			rig.frame_pod(floor_at, _cut_rock)
			var local := cam.to_local(ball.at)
			var bounds := _bounds(local.y, -local.z, tan(deg_to_rad(angle) * 0.5))
			t.check("%d Hz hook clears the drum floor" % hz, not cut and cam.global_position.y >= -13.71)
			t.check("upward aim and whole pod survive", axes.is_equal_approx(cam.global_basis) and bounds.x > -1.0 and bounds.y < 1.0 and bounds.y - bounds.x <= 0.50)
	rig.free()
