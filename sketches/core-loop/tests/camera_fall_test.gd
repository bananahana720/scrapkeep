extends SceneTree
# smoke: owns=res://src/movement/chase_camera.gd res://tools/support/camera_walk.gd

# The ball rolls down the second fall of the Pit, a long bank of 40 degrees that every player rides, with the view level or
# lower. The lens stays over that ground, for the ball is in the picture from there. A lens in the ground would show a band
# of dark stone along the lower edge. The picture opens for the ball first, and then a tenth of the ball at most may be under
# that edge. The view stays the player's.
# A slow machine that draws 11 pictures a second shows the same: one picture alone never sends the lens into the ground.
# PLANT --plant-early -> [view 0 degrees up: no band of dark stone]
# PLANT --plant-one-picture -> [a lost ball sends the lens into the ground after the same short time at 30, 60, 90 and 120 pictures a second]

const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
# z and height of the ground.
const FALL: Array[Vector2] = [Vector2(-280, -18.8), Vector2(-196, -18.8), Vector2(-192.4, -19.0), Vector2(-190.3, -19.6), Vector2(-188.5, -20.9), Vector2(-184.8, -24.0),
	Vector2(-181.3, -26.8), Vector2(-177.3, -30.0), Vector2(-172.6, -33.8), Vector2(-167.1, -38.2), Vector2(-157.0, -39.0), Vector2(-40.0, -39.0)]
const FROM_Z := -204.0
const TO_Z := -146.0
const STONE := 0.025
const OUT := 0.1
# Where the ground falls away under the ball its edge covers some of the ball, never half of it and only so long.
const SEEN := 0.85
const HALF := 0.5
const EDGE_S := 0.15
const JUMP_M := 0.6
const SLOW: Array[int] = [11, 12, 20, 25]
# How soon the lens goes into the ground once the ball is lost from over it, at any rate from 30 pictures a second on.
const SURE_S := Vector2(0.03, 0.04)
const WIDE := 81
const DEEP := 121
const FAR_M := 28
const FACE := 200


class Early extends "res://src/movement/chase_camera.gd":
	func _fits_over(_ball: Vector3, _desired: Vector3, _floor_at: Callable) -> bool:
		return false


# As it was: the first picture decides.
class OnePicture extends "res://src/movement/chase_camera.gd":
	func _short_drop(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
		_occ.drop_low = INF
		return super(ball, desired, floor_at)


# From half way down on the ball is lost from over the ground.
class Lost extends "res://src/movement/chase_camera.gd":
	const FROM_Z := -180.0
	var waits := 0.0
	var went := -1.0
	var one_picture := false

	func _fits_over(ball: Vector3, _desired: Vector3, _floor_at: Callable) -> bool:
		return ball.z < FROM_Z

	func _short_drop(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
		if one_picture:
			_occ.drop_low = INF
		var out := super(ball, desired, floor_at)
		if ball.z >= FROM_Z and went < 0.0:
			if out:
				went = waits
			waits += _picture_step()
		return out


class Fall extends "res://tools/support/camera_walk.gd":
	var _gravity := Tuning.new().f("gravity")

	func plant(parent: Node3D, faulty: Script) -> void:
		rig.free()
		rig = faulty.new()
		parent.add_child(rig)
		rig.set_process(false)
		rig.setup(_ball, Tuning.new())
		rig.cam.make_current()

	# Answers the lowest lens over the ground, the most dark stone, how much of the ball is under the lower edge and how much
	# is in sight at least and for how long, the longest step of the picture and how far the view turned.
	func down(speed: float, degrees: float, hz: int) -> Dictionary:
		var out := {"low": INF, "stone": 0.0, "under": 0.0, "least": 1.0, "jump": 0.0, "turned": 0.0, "short": 0.0}
		var step := 1.0 / hz
		var z := FROM_Z
		var falls := 0.0
		var physics := 1.0
		var shown := Vector3.INF
		var before := Vector3.INF
		var run := 0.0
		_ball.at = _on_ground(Vector3(0.0, 0.0, z), float(floor_at.call(0.0, z)) + 1.0)
		_ball.state.grounded = true
		rig.snap(Vector3.BACK, deg_to_rad(degrees))
		var yaw := rig.yaw
		while z < TO_Z:
			z += speed * step
			# Where the ground falls away faster than the ball does, it flies.
			var next := _on_ground(Vector3(0.0, 0.0, z), float(floor_at.call(0.0, z)) + 1.0)
			falls -= _gravity * step
			if _ball.at.y + falls * step > next.y:
				next.y = _ball.at.y + falls * step
			else:
				falls = minf((next.y - _ball.at.y) / step, 0.0)
			_ball.at = next
			_ball.state.velocity = Vector3(0.0, falls, speed)
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			var eye := rig.cam.global_position
			var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
			shown = eye - _ball.at
			var local := rig.cam.global_basis.inverse() * -shown
			out.low = minf(out.low, eye.y - float(floor_at.call(eye.x, eye.z)))
			out.stone = maxf(out.stone, _stone(eye, half))
			out.under = maxf(out.under, _under(eye, half))
			var share := _share(eye, half)
			out.least = minf(out.least, share)
			run = run + step if share < SEEN else 0.0
			out.short = maxf(out.short, run)
			out.turned = maxf(out.turned, absf(angle_difference(rig.yaw, yaw)) + absf(rig.pitch - deg_to_rad(degrees)))
			if before.is_finite():
				out.jump = maxf(out.jump, local.distance_to(before))
			before = local
		return out

	# The share of the ball's face under the lower edge of the picture.
	func _under(eye: Vector3, half: float) -> float:
		var way := (_ball.at - eye).normalized()
		var side := way.cross(Vector3.UP).normalized()
		var up := side.cross(way)
		var far := eye.distance_to(_ball.at)
		var wide := Tuning.RADIUS * sqrt(1.0 - pow(Tuning.RADIUS / far, 2.0))
		var gone := 0
		for k in FACE:
			var spot := Vector2.from_angle(TAU * 0.618034 * k) * wide * sqrt((k + 0.5) / FACE)
			var local := rig.cam.global_basis.inverse() * (way * (far - Tuning.RADIUS * Tuning.RADIUS / far) + side * spot.x + up * spot.y)
			gone += int(local.y < local.z * half)
		return float(gone) / FACE

	# The share of the picture whose sight lines never leave the ground: that is painted as dark stone.
	func _stone(eye: Vector3, half: float) -> float:
		if eye.y >= float(floor_at.call(eye.x, eye.z)):
			return 0.0
		var held := 0
		for j in 20:
			for i in 20:
				var way := (rig.cam.global_basis * Vector3(((i + 0.5) / 10.0 - 1.0) * half * ASPECT, (1.0 - (j + 0.5) / 10.0) * half, -1.0)).normalized()
				held += int(range(1, FAR_M + 1).all(func(m: int) -> bool: return eye.y + way.y * m <= float(floor_at.call(eye.x + way.x * m, eye.z + way.z * m))))
		return held / 400.0


var t := T.new("camera_fall_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	var ground := _land()
	await physics_frame
	await physics_frame
	for degrees: float in [0.0, -10.0, -17.0]:
		var most := {"low": INF, "stone": 0.0, "under": 0.0, "least": 1.0, "jump": 0.0, "turned": 0.0, "short": 0.0}
		var at := {}
		for speed: float in [5.0, 8.0, 14.0, 25.0]:
			for hz: int in [60, 90, 120]:
				var walk := Fall.new(world, ground)
				if T.plant_active("--plant-early"):
					walk.plant(world, Early)
				var got := walk.down(speed, degrees, hz)
				walk.rig.free()
				for key: String in got:
					if got[key] < most[key] if key in ["low", "least"] else got[key] > most[key]:
						most[key] = got[key]
						at[key] = "%d m/s, %d Hz" % [speed, hz]
		var view := "view %d degrees up" % degrees
		t.check("%s: the lens stays over the ground" % view, most.low >= 0.0, "%.2f m, %s" % [most.low, at.low])
		t.check("%s: no band of dark stone" % view, most.stone <= STONE, "%.1f%% of the picture, %s" % [most.stone * 100.0, at.get("stone", "")])
		t.check("%s: a tenth of the ball at most is under the lower edge" % view, most.under <= OUT, "%.0f%%, %s" % [most.under * 100.0, at.get("under", "")])
		t.check("%s: the ball stays in sight over the edge" % view, most.least > HALF and most.short <= EDGE_S,
			"%.0f%% at least, %s, less than %.0f%% for %.2f s" % [most.least * 100.0, at.get("least", "all"), SEEN * 100.0, most.short])
		t.check("%s: the lens never jumps" % view, most.jump <= JUMP_M, "%.2f m from one picture to the next, %s" % [most.jump, at.jump])
		t.check("%s: the view stays the player's" % view, most.turned == 0.0, "%.4f" % most.turned)
	_slow(ground)
	_sure(ground)
	quit(t.verdict())


func _slow(ground: Callable) -> void:
	var low := INF
	var under := 0.0
	var where := ""
	for degrees: float in [0.0, -10.0]:
		for speed: float in [5.0, 8.0, 14.0]:
			for hz in SLOW:
				var walk := Fall.new(world, ground)
				if T.plant_active("--plant-one-picture"):
					walk.plant(world, OnePicture)
				var got := walk.down(speed, degrees, hz)
				walk.rig.free()
				under = maxf(under, got.under)
				if got.low < low:
					low = got.low
					where = "view %d, %d m/s, %d Hz" % [degrees, speed, hz]
	t.check("a slow machine: the lens stays over the ground", low >= 0.0, "%.2f m, %s" % [low, where])
	t.check("a slow machine: an eighth of the ball at most is under the lower edge", under <= 0.125, "%.0f%%" % (under * 100.0))


func _sure(ground: Callable) -> void:
	var took := []
	for hz: int in [30, 60, 90, 120]:
		var walk := Fall.new(world, ground)
		walk.plant(world, Lost)
		walk.rig.one_picture = T.plant_active("--plant-one-picture")
		walk.down(8.0, 0.0, hz)
		took.append(snappedf(walk.rig.went, 0.001))
		walk.rig.free()
	t.check("a lost ball sends the lens into the ground after the same short time at 30, 60, 90 and 120 pictures a second",
		took.all(func(s: float) -> bool: return s >= SURE_S.x and s <= SURE_S.y), str(took))


# The fall as the parks have ground: heights on a 2 m grid, and the solid world to them.
func _land() -> Callable:
	var data := PackedFloat32Array()
	for j in DEEP:
		var z := FALL[0].x + j * 2.0
		var k := 0
		while k < FALL.size() - 2 and FALL[k + 1].x < z:
			k += 1
		var height := lerpf(FALL[k].y, FALL[k + 1].y, clampf(inverse_lerp(FALL[k].x, FALL[k + 1].x, z), 0.0, 1.0))
		for i in WIDE:
			data.append(height)
	var map := HeightMapShape3D.new()
	map.map_width = WIDE
	map.map_depth = DEEP
	map.map_data = data
	var part := CollisionShape3D.new()
	part.shape = map
	part.scale = Vector3(2, 1, 2)
	var body := StaticBody3D.new()
	body.add_child(part)
	body.position.z = FALL[0].x + DEEP - 1
	world.add_child(body)
	return func(_x: float, z: float) -> float:
		var row := clampf((z - FALL[0].x) / 2.0, 0.0, DEEP - 1.001)
		return lerpf(data[int(row) * WIDE], data[(int(row) + 1) * WIDE], fmod(row, 1.0))
