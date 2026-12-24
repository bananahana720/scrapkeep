extends SceneTree
# A ball that only just reaches the lip. A round hall, foot of the rim at 30 m, 48 sides, twelve directions straight out.
# -- --air=now|repaired|free --rim=mine|fine|wave|park (the Great Room's catch wall, on flat ground, met square on at twelve places) [--from=10 --to=20]
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const CatchWall := preload("res://src/world/catch_wall.gd")
const G := 26.0
# The foot of the rim, from the middle, and the twelve ways out.
var _foot := 30.0
var _ways: Array[Vector3] = []
var _player
var _args := {"air": "now", "rim": "mine", "from": "10", "to": "20", "hz": "60,90,120"}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		_args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	var world := Node3D.new()
	root.add_child(world)
	for k in 12:
		_ways.append(Vector3(cos(TAU * k / 12.0 + 0.01), 0, sin(TAU * k / 12.0 + 0.01)))
	var cut := PackedVector2Array([Vector2(1, 0), Vector2(30, 0)])
	# "fine" is my lip cut into 126 pieces of one degree instead of 14 of nine, and 360 sides instead of 48.
	var sides := 360 if _args.rim == "fine" else 48
	if _args.rim in ["mine", "fine"]:
		var pieces := 126 if _args.rim == "fine" else 14
		for j in range(1, pieces + 1):
			var a := 2.2 * j / pieces
			cut.append(Vector2(30 + 4.2 * sin(a), 4.2 - 4.2 * cos(a)))
	else:
		# 5 m to 40 degrees, then 2.2 m to 165.
		var turn := deg_to_rad(40.0)
		for j in range(1, 7):
			cut.append(Vector2(30 + 5.0 * sin(turn * j / 6.0), 5.0 - 5.0 * cos(turn * j / 6.0)))
		var c := Vector2(30 + 2.8 * sin(turn), 5.0 - 2.8 * cos(turn))
		for j in range(1, 17):
			var a := lerpf(turn, deg_to_rad(165.0), j / 16.0)
			cut.append(c + Vector2(sin(a), -cos(a)) * 2.2)
	var faces := PackedVector3Array()
	for i in sides:
		var u := Vector2.from_angle(TAU * i / sides)
		var w := Vector2.from_angle(TAU * (i + 1) / sides)
		for j in cut.size() - 1:
			var p := cut[j]
			var q := cut[j + 1]
			var a := Vector3(u.x * p.x, p.y, u.y * p.x)
			var b := Vector3(w.x * p.x, p.y, w.y * p.x)
			var c := Vector3(u.x * q.x, q.y, u.y * q.x)
			var d := Vector3(w.x * q.x, q.y, w.y * q.x)
			faces.append_array([a, b, d, a, d, c])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var hold := CollisionShape3D.new()
	hold.shape = shape
	var hall := StaticBody3D.new()
	hall.add_child(hold)
	if _args.rim == "park":
		_foot = _catch(world)
	else:
		world.add_child(hall)
	var events := GameEvents.new()
	world.add_child(events)
	_player = PlayerBall.new()
	world.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3(0, 50, 0))
	_player.source = Intent.Scripted.new()
	var body: RigidBody3D = _player.find_children("*", "RigidBody3D", true, false)[0]
	body.set("free_spin", _args.air == "free")
	if _args.air == "now":
		body.set("steep_spin_s", 0.0)
	for of: String in String(_args.hz).split(","):
		var hz := int(of)
		Engine.physics_ticks_per_second = hz
		var speed := float(_args.from)
		while speed <= float(_args.to) + 0.01:
			var rows: Array = []
			for k in 12:
				rows.append(await _go(hz, speed, _ways[k]))
			for part in 5:
				print("R|%s|%s|%d|%.2f|%s|%s" % [_args.rim, _args.air, hz, speed, ["share", "high", "energy", "fall", "before"][part], " ".join(rows.map(func(r): return "%.2f" % r[part]))])
			speed += 0.25
	quit()

# Share of its speed at 24 m, highest place, speed it would have at the floor for what it has at the highest place, hardest fall on
# the floor, and that same speed just before it first comes down on the floor.
func _go(hz: int, speed: float, out: Vector3) -> Array:
	_player.reset_to(out * (_foot - 5.0) + Vector3.UP * 1.02, out * speed)
	var high := 0.0
	var energy := 0.0
	var fall := 0.0
	var before := 0.0
	var last := 0.0
	var free := false
	var left := false
	var spin := Vector3.ZERO
	var log := PackedStringArray()
	var body: RigidBody3D = _player.find_children("*", "RigidBody3D", true, false)[0]
	var was := Vector3.ZERO
	var went := false
	for i in 6 * hz:
		await physics_frame
		var p: Vector3 = _player.ball_position()
		var v: Vector3 = _player.state.velocity
		var r := Vector2(p.x, p.z).length()
		went = went or r > _foot + 0.5
		if p.y > high:
			high = p.y
			energy = sqrt(v.length_squared() + 2.0 * G * (p.y - 1.0))
		if went and p.y < 1.6 and v.y - was.y > 1.0:
			fall = maxf(fall, -was.y)
		var now := sqrt(v.length_squared() + 2.0 * G * maxf(0.0, p.y - 1.0))
		var st := PhysicsServer3D.body_get_direct_state(body.get_rid())
		var n := Vector3.DOWN * 9.0
		for c in st.get_contact_count():
			if st.get_contact_local_normal(c).y > n.y:
				n = st.get_contact_local_normal(c)
		var touches := n.y > -8.0
		if touches and free and left and r > _foot - 2.0:
			# Skin: how fast the ball's surface turns the way it would roll on this face. Below its speed along it, or minus, the touch brakes.
			var along := was - n * was.dot(n)
			var skin := spin.dot(n.cross(along).normalized()) if along.length() > 0.1 else 0.0
			log.append("%d:%.2f/%d %.2f>%.2f E%.2f>%.2f a%.2f s%.2f i%.1f" % [i, p.y, roundi(rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))), was.length(), v.length(), last, now, along.length(), skin, -was.dot(n)])
		free = not touches
		left = left or (free and went and p.y > 1.6)
		spin = body.angular_velocity
		if before == 0.0 and high > 1.8 and p.y < 1.3 and v.dot(p * Vector3(1, 0, 1)) < 0.0:
			before = last
		last = now
		was = v
		if went and r < _foot - 6.0:
			_tell(hz, speed, out, log)
			return [Vector2(v.x, v.z).length() / speed, high, energy, fall, before]
	_tell(hz, speed, out, log)
	return [0.0, high, energy, fall, before]

# Every touch after the first leaving: step:height/slant of the face, speed before>after, energy before>after, along the face, skin, into it.
func _tell(hz: int, speed: float, out: Vector3, log: PackedStringArray) -> void:
	print("C|%s|%s|%d|%.2f|%d|%s" % [_args.rim, _args.air, hz, speed, _ways.find(out), "; ".join(log)])


# The wall as the park builds it, with the middle of its arc put at zero.
func _catch(world: Node3D) -> float:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_sinkhole.json"))
	var spec: Dictionary = {}
	for row: Dictionary in park["contraption_rows"]:
		if row["id"] == "great_room_catch":
			spec = row
	var turn := deg_to_rad(float(spec["turn_deg"]))
	var radius := float(spec["radius"])
	var first := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(float(spec["heading_deg"])))
	var out := -first.rotated(Vector3.UP, PI * 0.5 * signf(turn))
	spec["from"] = [out.x * radius, out.z * radius]
	_ways.clear()
	for k in 12:
		_ways.append(out.rotated(Vector3.UP, turn * (36.0 + 4.0 * k) / (radius * absf(turn))))
	var wall := CatchWall.new()
	world.add_child(wall)
	wall.build(spec, func(x: float, z: float, _y := 0.0) -> Vector3: return Vector3(x, 0, z))
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(600, 4, 600)
	var ground := StaticBody3D.new()
	ground.position.y = -2.0
	ground.add_child(floor_shape)
	world.add_child(ground)
	return radius - float(spec["foot"])
