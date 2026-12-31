extends Node3D
# The brush crew (world/sweepers.gd) in grey cubes, and what is heard of it. It hangs under its crew and goes when it goes.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const SWEEPER_SCENE: PackedScene = preload("res://assets/models/world_four/w4_sweeper.glb")
const BRUSH_SCENE: PackedScene = preload("res://assets/models/world_four/w4_brush.glb")

const BRONZE := StokerView.BRONZE
const CLAY := StokerView.CLAY
const BRISTLE := Color(0.80, 0.68, 0.42)
const TAIL := Color(1.0, 0.62, 0.28)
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
		var body := Node3D.new()
		root.add_child(body)
		var tall := _rng.randf_range(0.82, 1.18)
		var model: Node3D = SWEEPER_SCENE.instantiate()
		body.add_child(model)
		var skirt: Node3D = model.find_child("Sweeper_Skirt", true, false) as Node3D
		var head: Node3D = model.find_child("Sweeper_HeadPivot", true, false) as Node3D
		# Pale brow lamp halo (matches brow lamp position +4 cm forward from hat brim).
		head.add_child(StokerView.lamp_halo(Vector3(0, 0.08, -0.38)))
		add_child(root)
		_folk.append({"tall": tall, "root": root, "body": body, "head": head, "skirt": skirt, "tilt": Vector2.ZERO, "swing": Vector2.ZERO,
			"squash": 0.0, "habit": _rng.randi_range(0, 3), "every": _rng.randf_range(3.5, 8.0), "phase": _rng.randf_range(0.0, 8.0)})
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
	var walk := crew.walk
	var look := walk.heading()
	var face := Basis(look.cross(Vector3.UP), Vector3.UP, -look)
	var t: float = crew.clock
	# Taken along by a ball on the brush, their feet hardly keep up.
	var hurry := crew.catching or walk.rush > 0.0
	var stride := sin(t * TAU / CrewDefs.BEAT_S * (2.5 if crew.catching else (1.5 if hurry else 0.5)))
	_since_swept += delta
	var looks := walk.stands(t)
	for i in _folk.size():
		var one := _folk[i]
		one.root.visible = crew.standing[i]
		one.root.transform = Transform3D(face, crew.body_at(i))
		# Knocked about like a skittle that does not fall, then back to work.
		one.swing += (-one.tilt * 120.0 - one.swing * 5.0) * delta
		one.tilt += one.swing * delta
		one.squash = move_toward(one.squash, 0.0, delta * 2.5)
		var lean := (0.5 if hurry else 0.16) if walk.working() else 0.0
		var rock := stride * 0.10 if walk.working() else 0.0
		one.body.rotation = Vector3(-lean + one.tilt.x, 0.0, rock + one.tilt.y)
		one.body.position.y = absf(stride) * 0.12 if walk.working() else 0.0
		one.body.scale = Vector3(1.0 + one.squash * 0.2, (1.0 - one.squash * 0.35) * one.tall, 1.0 + one.squash * 0.2)
		_habit(one, t)
		_take_it(one, i)
		# The one time they look at anything: where one of them stood.
		var root: Node3D = one.root
		var to_gap: Vector3 = root.global_basis.inverse() * (_gap - root.global_position) if looks and _gap.is_finite() else Vector3.FORWARD
		one.head.rotation.y = lerp_angle(one.head.rotation.y, atan2(-to_gap.x, -to_gap.z), minf(1.0, delta * 14.0))
	var up: float = crew.upright()
	var tip := Basis(Vector3.RIGHT, deg_to_rad(CrewDefs.SWEEPERS.brush.upright_deg) * up)
	# It stands on its edge at their feet, a round shield as high as three of them.
	_brush.transform = Transform3D(face * tip, crew.brush_at() + Vector3.UP * CrewDefs.SWEEPERS.brush.radius * sin(up * PI * 0.5) * 0.95)
	_disc.rotation.y += crew.spin * delta * (2.5 + 12.0 * crew.warning) * (1.0 - up)
	_step_fan(delta)


# What each of them does now and then while working. Nobody ever looks at the great ball or at you.
func _habit(one: Dictionary, t: float) -> void:
	var into := fposmod(t + one.phase, one.every)
	var on := sin(PI * into) if into < 1.0 and crew.walk.on_the_groove() else 0.0
	one.head.rotation = Vector3(0.0, one.head.rotation.y, 0.0)
	one.head.position.y = 1.72
	match int(one.habit):
		0: one.head.rotation.z = on * 0.5
		1: one.head.position.y = 1.72 + on * 0.35
		2: one.head.rotation.x = -on * 0.6
		3: one.body.position.y += on * 0.3


# Half a beat after the brush has thrown somebody off, by the seed.
func _take_it(one: Dictionary, i: int) -> void:
	var into := _since_swept - 0.35
	if into < 0.0 or into > 0.6:
		return
	var on := sin(PI * into / 0.6)
	match _takes_it:
		PAT: one.body.rotation.x -= on * 0.5 if i == 1 else 0.0
		NOD: one.head.rotation.x = -on * 0.7
		SHAKE: one.head.rotation.z = sin(into * 32.0) * 0.4 * on if i != 1 else 0.0
		HOP: one.body.position.y += on * 0.5 if int(into / 0.2) == i else 0.0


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
