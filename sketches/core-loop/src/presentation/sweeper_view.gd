extends Node3D
# The brush crew (world/sweepers.gd) in grey cubes, and what is heard of it. It hangs under its crew and goes when it goes.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const CrewBody := preload("res://src/presentation/crew_body.gd")
const SWEEPER_SCENE: PackedScene = preload("res://assets/models/world_four/w4_sweeper.glb")
const BRUSH_SCENE: PackedScene = preload("res://assets/models/world_four/w4_brush.glb")

const BRONZE := StokerView.BRONZE
const CLAY := StokerView.CLAY
const BRISTLE := Color(0.80, 0.68, 0.42)
const DUST := StokerView.DUST
# Light dust: seen against the dark from far off, and it goes before them. Thin, so that it hides neither the road nor what comes.
const CLOUD := Color(0.72, 0.62, 0.50, 0.16)
const SWISH_EVERY_S := 0.7
# Slower than this they wait.
const WAITS := 1.0
const PIECES := 4
const PIECES_S := 9.0
# Further away than this nothing of it is drawn or heard.
const SEEN_M := 420.0

const BODY := {"hip": Vector2(0.24, 0.72), "chest": 0.10, "head": 0.64, "shoulder": Vector2(0.55, 0.44), "thigh": 0.30, "shin": 0.30, "upper": 0.42, "fore": 0.40}
const RESTS: Array[Vector3] = [Vector3(-0.26, 0.0, 0.16), Vector3(0.26, 0.0, -0.20)]
const HALO_AT := Vector3(0.0, 0.34, -0.38)
# The push bar and the rail at the brush's back, in its own metres: height and how far behind its middle. Hands so far apart.
const BAR := Vector2(1.0, 3.30)
const RAIL := Vector2(1.30, 2.3)
const HANDS_M := 0.23
# Between bar and rail, as the brush tips up: from when to when each hand is on its way, and how far it reaches out.
const CHANGES: Array[Vector2] = [Vector2(0.50, 0.75), Vector2(0.75, 1.0)]
const REACHES_M := 0.16
# Tipped up it is drawn in towards them by so much, and lifted, so that its bar is clear of the ground.
const DRAWN_IN_M := 1.8
const CLEAR_M := 0.54
# How they lean: at work, more for each metre a second, under a brush that has to catch something, and drawn along by it.
const LEANS := 0.16
const LEANS_PER_MPS := 0.008
const LEANS_CATCHING := 0.42
const LEANS_DRAWN := -0.14
# After the brush has gone silent they stand up, and then bend their knees for the leap, all on the same frame.
const BENDS_S := Vector2(0.35, 0.62)
const BENDS_M := 0.13
# Off the ground from this hop on. After it the knees take the weight.
const LEAPS_M := 0.03
const TAKES_S := 0.42
const TAKES_M := 0.22
const SETTLES_S := 0.3
const LOOKS := 1.4
# How they take it when the brush has thrown somebody off: one of these, by seed.
enum { PAT, NOD, SHAKE, HOP }

var crew: Sweepers
# Called with a place, decibels, a pitch and the name of a sound.
var hear: Callable
# Called with how much and for how long.
var shake: Callable
var _folk: Array[Dictionary] = []
var _brush: Node3D
var _disc: Node3D
var _fan: GPUParticles3D
var _cloud_ahead: GPUParticles3D
var _pieces: Array[RigidBody3D] = []
var _swish_in := 0.0
var _takes_it: int = PAT
var _since_swept := INF
# Seconds since the brush fell silent and since they came down, and whether they are off the ground.
var _silent := 0.0
var _down := INF
var _leaps := false
var _held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _gap := Vector3.INF
var _rng := RandomNumberGenerator.new()


func show_crew(from: Sweepers, heard: Callable, shaken: Callable, seed_value: int) -> void:
	crew = from
	hear = heard
	shake = shaken
	_rng.seed = seed_value
	crew.add_child(self)
	var _off_it := crew.stepped_off.connect(func() -> void: _hear(crew.body_at(1), 3.0, 1.0, "guard_creak"))
	var _stood := crew.stood.connect(func() -> void: _hear(crew.body_at(1), 6.0, 0.8, "kest_low_thump"))
	var _landed := crew.landed.connect(func(_off: float) -> void: _hear(crew.brush_at(), 3.0, 0.9, "clank"))
	var _swept := crew.swept.connect(_on_swept)
	var _bounced := crew.bounced.connect(_on_bounced)
	var _broke := crew.broke.connect(_on_broke)
	_dress()


func _hear(at: Vector3, db: float, pitch: float, sound: String) -> void:
	if visible:
		hear.call(crew.to_global(at), db, pitch, sound)


# What lies in front of the brush goes off to the side like everything else.
func _sweep_pieces() -> void:
	_pieces = _pieces.filter(func(piece: Variant) -> bool: return is_instance_valid(piece))
	if not crew.walk.on_the_groove():
		return
	var brush := crew.brush_at()
	for piece in _pieces:
		var off := piece.position - brush
		if Vector2(off.x, off.z).length() < CrewDefs.SWEEPERS.brush.radius + 0.4 and piece.linear_velocity.length() < 9.0:
			piece.linear_velocity = crew.walk.heading().cross(Vector3.UP) * crew.spin * 13.0 + Vector3.UP * 5.0


func _box(size: Vector3, at: Vector3, colour: Color, glow := 0.0) -> MeshInstance3D:
	return StokerView.box(size, at, colour, glow)


func _dress() -> void:
	var row: Dictionary = CrewDefs.SWEEPERS
	var spots: Array = row.spots
	for i: int in spots.size():
		var root := Node3D.new()
		add_child(root)
		var body := CrewBody.new()
		var measures := BODY.duplicate()
		measures.rests = RESTS
		body.dress(SWEEPER_SCENE.instantiate(), "Sweeper", measures, root)
		body.tall = _rng.randf_range(0.82, 1.18)
		body.piece("Head").add_child(StokerView.lamp_halo(HALO_AT))
		body.stand_at(crew.body_at(i), StokerView.face_of(crew.walk.heading()), crew.ground)
		_folk.append({"root": root, "body": body, "tilt": Vector2.ZERO, "swing": Vector2.ZERO, "squash": 0.0,
			"habit": _rng.randi_range(0, 3), "every": _rng.randf_range(3.5, 8.0), "phase": _rng.randf_range(0.0, 8.0)})
	_brush = Node3D.new()
	add_child(_brush)
	var brush_model: Node3D = BRUSH_SCENE.instantiate()
	_brush.add_child(brush_model)
	_disc = brush_model.find_child("Brush_Disc", true, false) as Node3D
	StokerView.clear_of_the_ball(_brush)
	_fan = StokerView.thin(HeatView.cloud(70, 0.8, Vector2(1.8, 1.8), Color(DUST, 0.3), Color(DUST, 0.0)))
	_fan.local_coords = false
	var way: ParticleProcessMaterial = _fan.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(0.4, 0.2, 2.0)
	way.gravity = Vector3(0, -4, 0)
	way.spread = 14.0
	_brush.add_child(_fan)
	_cloud_ahead = StokerView.thin(HeatView.cloud(90, 1.2, Vector2(3.6, 3.6), CLOUD, Color(CLOUD, 0.0)))
	_cloud_ahead.local_coords = false
	var drift: ParticleProcessMaterial = _cloud_ahead.process_material
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(3.4, 0.3, 0.8)
	drift.spread = 26.0
	# Faster than they walk, so that it stays in front of them.
	drift.direction = Vector3(0, 0.3, -1).normalized()
	drift.initial_velocity_min = 16.0
	drift.initial_velocity_max = 23.0
	drift.damping_min = 4.0
	drift.damping_max = 7.0
	drift.gravity = Vector3(0, 1.0, 0)
	add_child(_cloud_ahead)
	_takes_it = _rng.randi_range(PAT, HOP)


func _process(delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	visible = eye == null or eye.global_position.distance_to(crew.to_global(crew.body_at(1))) < SEEN_M
	_sweep_pieces()
	if not visible:
		return
	_since_swept += delta
	_lay_brush(delta)
	_mind_the_beat(delta)
	for i in _folk.size():
		_step_one(i, delta)
	_step_fan(delta)


# It stands on its edge before them, a round shield as high as three of them.
func _lay_brush(delta: float) -> void:
	var look := crew.walk.heading()
	var up: float = crew.upright()
	var tip := Basis(Vector3.RIGHT, deg_to_rad(CrewDefs.SWEEPERS.brush.upright_deg) * up)
	var high: float = CrewDefs.SWEEPERS.brush.radius * sin(up * PI * 0.5) * 0.95 + CLEAR_M * up
	var at := crew.brush_at() + Vector3.UP * high - look * DRAWN_IN_M * smoothstep(0.3, 1.0, up)
	_brush.transform = Transform3D(Basis(look.cross(Vector3.UP), Vector3.UP, -look) * tip, at)
	_disc.rotation.y += crew.spin * delta * (2.5 + 12.0 * crew.warning) * (1.0 - up)


# One clock for all three: they bend, leap and come down as one.
func _mind_the_beat(delta: float) -> void:
	var walk := crew.walk
	_silent = _silent + delta if walk.hushed else 0.0
	var leaps := walk.hop() > LEAPS_M
	if _leaps and not leaps:
		_down = 0.0
	_leaps = leaps
	_down += delta


func _step_one(i: int, delta: float) -> void:
	var one := _folk[i]
	var root: Node3D = one.root
	var body: CrewBody = one.body
	var face := StokerView.face_of(crew.walk.heading())
	var at := crew.body_at(i)
	if crew.standing[i] and not root.visible:
		body.stand_at(at, face, crew.ground)
	root.visible = crew.standing[i]
	if not root.visible:
		return
	body.feel(delta, at, face, crew.ground)
	body.root = Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * body.tall), at)
	_step_feet(body, at, face, delta)
	# Knocked about like a skittle that does not fall, then back to work.
	one.swing += (-one.tilt * 120.0 - one.swing * 5.0) * delta
	one.tilt += one.swing * delta
	one.squash = move_toward(one.squash, 0.0, delta * 2.5)
	_push_pose(body)
	_beat_pose(body)
	body.lean -= one.tilt.x
	body.roll += one.tilt.y
	body.crouch += one.squash * 0.16
	body.look_pitch = one.tilt.x * 0.5
	body.look_roll = 0.0
	_look(body)
	_habit(one, crew.clock)
	_hold_brush(body)
	_take_it(body, i)
	body.show_now(delta)
	root.transform = body.root


# Just back on the groove they go as fast as they walk, not as fast as they leapt.
func _goes(body: CrewBody) -> Vector3:
	if not crew.walk.working():
		return Vector3.ZERO
	return crew.walk.velocity() if _down < SETTLES_S else body.velocity()


func _step_feet(body: CrewBody, at: Vector3, face: float, delta: float) -> void:
	if not _leaps:
		if body.feet.flying:
			body.feet.land()
		body.feet.step(delta, at, face, _goes(body), RESTS, crew.ground)
		return
	# Pushed off behind them, drawn up, and out to where they come down.
	var out: float = crew.walk.out if crew.walk.state == GrooveWalk.OFF else 1.0 - crew.walk.out
	var aside := body.root.basis.inverse() * crew.walk.aside() * (1.0 if crew.walk.state == GrooveWalk.OFF else -1.0)
	for k in 2:
		_held[k] = RESTS[k] + aside.normalized() * lerpf(-0.34, 0.26, out) + Vector3.UP * 0.26 * sin(PI * out)
	body.feet.fly(delta, at, face, _held)


# The brush is pushed with the hips, by short steps: hips and chest turn against each other over them.
func _push_pose(body: CrewBody) -> void:
	var walk := crew.walk
	var speed := Vector2(body.velocity().x, body.velocity().z).length() if body.feet.walking else 0.0
	var much := minf(1.0, speed / 5.0)
	var turn := TAU * body.feet.phase
	body.hips_yaw = -0.12 * much * cos(turn)
	body.chest_yaw = 0.10 * much * cos(turn - 0.35)
	body.lean = LEANS + LEANS_PER_MPS * speed if walk.working() else 0.0
	body.crouch = much * (0.04 + 0.025 * cos(2.0 * (turn - PI * body.feet.planted)))
	body.roll = 0.05 * much * sin(turn)
	body.shift = Vector3(-0.03 * much * sin(turn), 0.0, 0.0)
	body.quick = 1.0
	if crew.catching:
		body.lean = LEANS_CATCHING
		body.crouch += 0.04
		body.quick = 1.6
	elif walk.rush > 0.0:
		body.lean = LEANS_DRAWN
		body.shift.z = -0.10
		body.crouch += 0.05
	elif walk.working() and speed < WAITS:
		# Where they wait they brush on the spot, from the hips.
		var stroke := sin(TAU * crew.clock / CrewDefs.BEAT_S)
		body.shift.z = -0.07 * stroke
		body.lean += 0.05 * stroke


# Up when the brush falls silent, down for the leap, and down again under their own weight when they have landed.
func _beat_pose(body: CrewBody) -> void:
	if _silent > 0.0:
		var bends := smoothstep(BENDS_S.x, BENDS_S.y, _silent)
		body.lean *= 0.4 + 0.6 * bends
		body.crouch += BENDS_M * bends - 0.03 * smoothstep(0.0, 0.2, _silent)
		body.quick = 1.8
	elif _leaps:
		body.quick = 2.2
		body.lean = 0.12
		body.roll = 0.22 * sin(TAU * crew.walk.out) * (body.root.basis.inverse() * crew.walk.aside()).x
	if _down < TAKES_S:
		body.quick = 2.2
		body.crouch += TAKES_M * smoothstep(0.0, 0.09, _down) * (1.0 - smoothstep(0.13, TAKES_S, _down))
	if _since_swept < 0.5:
		var jolt := sin(PI * _since_swept / 0.5) * (1.0 - _since_swept)
		body.lean -= 0.22 * jolt
		body.crouch += 0.06 * jolt


# The one time they look at anything: where one of them stood.
func _look(body: CrewBody) -> void:
	body.look_yaw = 0.0
	if crew.walk.stands(crew.clock) and _gap.is_finite():
		var there := body.root.affine_inverse() * _gap
		body.look_yaw = clampf(atan2(-there.x, -there.z), -LOOKS, LOOKS)


# Both hands on the bar. As it goes up with the brush they let go of it one after the other, for the rail.
func _hold_brush(body: CrewBody) -> void:
	var into := body.root.affine_inverse() * _brush.transform
	var beside := (into.affine_inverse() * Vector3.ZERO).x
	for k in 2:
		var x := beside + HANDS_M * (2 * k - 1)
		var on := smoothstep(CHANGES[k].x, CHANGES[k].y, crew.upright())
		var to := into * Vector3(x, BAR.x, BAR.y).lerp(Vector3(x, RAIL.x, RAIL.y), on)
		to += Vector3(0.0, 0.5, 1.0) * REACHES_M * sin(PI * on)
		body.holds[k] = to
		body.along[k] = into.basis.x
		body.grips[k] = 1.0


# What each of them does now and then while working. Nobody ever looks at the great ball or at you.
func _habit(one: Dictionary, t: float) -> void:
	var into := fposmod(t + one.phase, one.every)
	if into >= 1.0 or not crew.walk.on_the_groove() or crew.walk.hushed:
		return
	var on := sin(PI * into)
	var body: CrewBody = one.body
	match int(one.habit):
		0: body.look_roll = on * 0.45
		1:
			body.look_pitch = on * 0.35
			body.crouch -= on * 0.05
		2: body.look_pitch = -on * 0.5
		3:
			body.roll += 0.16 * sin(TAU * into)
			body.crouch += on * 0.05


# Half a beat after the brush has thrown somebody off, by the seed.
func _take_it(body: CrewBody, i: int) -> void:
	var into := _since_swept - 0.35
	if into < 0.0 or into > 0.75:
		return
	var on := sin(PI * into / 0.75)
	match _takes_it:
		PAT:
			if i == 1:
				body.lean += on * 0.2
				body.holds[1] += Vector3(0.10, 0.24 * absf(sin(TAU * into / 0.5)), -0.12) * on
		NOD: body.look_pitch = -absf(sin(TAU * into / 0.75)) * 0.5
		SHAKE: body.look_yaw = sin(into * 25.0) * 0.5 * on if i != 1 else 0.0
		HOP: body.crouch += 0.18 * sin(PI * clampf((into - 0.2 * i) / 0.35, 0.0, 1.0))


func _step_fan(delta: float) -> void:
	var side := crew.warning_side if crew.warning > 0.0 else crew.spin
	_fan.emitting = crew.upright() < 0.05 and crew.walk.working()
	_fan.position = Vector3(side * CrewDefs.SWEEPERS.brush.radius, 0.3, 0.0)
	_fan.amount_ratio = 0.25 + 0.75 * crew.warning
	var way: ParticleProcessMaterial = _fan.process_material
	way.direction = Vector3(side, 0.35, 0.0)
	way.initial_velocity_min = 4.0 + 12.0 * crew.warning
	way.initial_velocity_max = 7.0 + 18.0 * crew.warning
	var look := crew.walk.heading()
	# Where they wait at a road they brush on the spot and raise none.
	_cloud_ahead.emitting = _fan.emitting and crew.walk.pace > WAITS
	# Thin for somebody on the brush, so that they see past it.
	_cloud_ahead.amount_ratio = 0.3 if crew.riding else 1.0
	_cloud_ahead.position = crew.brush_at() + look * (CrewDefs.SWEEPERS.brush.radius + 0.8) + Vector3.UP * 0.6
	_cloud_ahead.basis = Basis(look.cross(Vector3.UP), Vector3.UP, -look)
	_swish_in -= delta * (1.0 + 2.0 * crew.warning)
	if _swish_in <= 0.0 and crew.walk.working() and not crew.walk.hushed and not crew.walk.stands(crew.clock):
		_swish_in = SWISH_EVERY_S
		_hear(crew.brush_at(), -4.0 + 8.0 * crew.warning, 1.3 + 0.5 * crew.warning, "rock_grind_dust_hiss")


func _on_swept(side: int, _closing: float) -> void:
	var at := crew.brush_at()
	_hear(at, 4.0, 0.9, "tele_crane_sweep")
	StokerView.dust(self, at, 50, 16.0, crew.walk.heading().cross(Vector3.UP) * side + Vector3.UP * 0.4, 35.0)
	shake.call(0.2, 0.25)
	_since_swept = 0.0


func _on_bounced(who: int, closing: float) -> void:
	var one := _folk[who]
	one.squash = 1.0
	one.swing += Vector2(-6.0, _rng.randf_range(-4.0, 4.0)) * clampf(closing / 15.0, 0.4, 1.5)
	_hear(crew.body_at(who), 4.0, [0.9, 1.0, 1.2][who], "bay_bell_ring")


func _on_broke(who: int, velocity: Vector3) -> void:
	var at := crew.body_at(who)
	_gap = at + Vector3.UP
	var look := crew.walk.heading()
	_hear(at, 5.0, 1.0, "smash_crack")
	StokerView.dust(self, at + Vector3.UP, 16, 5.0, Vector3.UP, 80.0)
	for k in PIECES:
		var piece := RigidBody3D.new()
		var size := Vector3(_rng.randf_range(0.6, 1.0), _rng.randf_range(0.6, 0.9), _rng.randf_range(0.5, 0.9))
		piece.add_child(_box(size, Vector3.ZERO, CLAY.lightened(0.15), 0.1))
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		piece.add_child(shape)
		# The ground stops them, the ball rolls through.
		piece.collision_layer = 0
		add_child(piece)
		piece.position = at + Vector3(_rng.randf_range(-0.4, 0.4), 0.5 + 0.45 * k, _rng.randf_range(-0.4, 0.4))
		# In front of the brush, where they will sweep it up.
		piece.linear_velocity = velocity * _rng.randf_range(0.05, 0.2) + look * _rng.randf_range(12.0, 17.0) + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(2, 6), _rng.randf_range(-3, 3))
		piece.angular_velocity = Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
		_pieces.append(piece)
		var _gone := get_tree().create_timer(PIECES_S).timeout.connect(piece.queue_free)
