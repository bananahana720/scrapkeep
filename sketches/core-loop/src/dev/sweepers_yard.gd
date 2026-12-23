extends "res://src/dev/ground_yard.gd"
# The round with the brush crew in grey cubes: `agent-play.mjs start --ground sweepers`. Key 0 starts the lane again, 9 is the next
# lane, 7 the next seed. The cubes are dressed here, what they do is world/sweepers.gd.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Sweepers := preload("res://src/world/sweepers.gd")

# "from" metres behind the crew (below 0: in front of it), "speed" the ball starts with, "passes_s" when the great ball
# comes through, "face" which way they work, "aside" metres off the groove.
const SWEEP_LANES := [
	{"say": "behind them, 15", "at": 720.0, "face": 1, "from": 40.0, "speed": 15.0, "passes_s": 11.0},
	{"say": "behind them, 25", "at": 720.0, "face": 1, "from": 60.0, "speed": 25.0, "passes_s": 9.0},
	{"say": "behind them, 40", "at": 720.0, "face": 1, "from": 90.0, "speed": 40.0, "passes_s": 8.0},
	{"say": "head on, 15", "at": 900.0, "face": -1, "from": -70.0, "speed": 15.0, "passes_s": 11.0},
	{"say": "head on, 25", "at": 900.0, "face": -1, "from": -110.0, "speed": 25.0, "passes_s": 9.0},
	{"say": "head on, 40", "at": 900.0, "face": -1, "from": -150.0, "speed": 40.0, "passes_s": 8.0},
	{"say": "watching from 60 m", "at": 900.0, "face": 1, "from": 14.0, "speed": 0.0, "passes_s": 6.0, "aside": 24.0},
	{"say": "onto the brush, hands off", "at": 760.0, "face": 1, "from": 13.0, "speed": 16.0, "passes_s": 7.0},
]
# They leave the groove about so long before the great ball is there.
const OFF_S := 1.6
const BRONZE := Color(0.62, 0.42, 0.18)
const BRISTLE := Color(0.80, 0.68, 0.42)
const LANTERN := Color(1.0, 0.82, 0.5)
const TAIL := Color(1.0, 0.62, 0.28)
# Light dust: seen against the dark from far off, and it goes before them.
const CLOUD := Color(0.92, 0.84, 0.70, 0.42)
const SWISH_EVERY_S := 0.7
const PIECES := 4
const PIECES_S := 9.0
# What tells of the great ball to somebody who looks ahead: its shadow runs on before it along the groove, so many seconds,
# one patch behind the other, the farther the narrower and the fainter; and grit in the groove hops.
const SHADOW_S := 2.8
const SHADOW_PATCHES := 9
const SHADOW_WIDE := Vector2(9.0, 21.0)
const SHADOW_DARK := Vector2(0.35, 0.92)
# Ground and cubes take the shadow, the player's ball does not.
const SHADED := 1 << 11
const GRIT := 150
const GRIT_EVERY_M := 0.55
const GRIT_FROM_S := 3.0
const GRIT_HOPS_M := 0.75
const RUMBLE_FROM_S := 3.2
const RUMBLE_EVERY_S := 0.4
# Heard from this near, on the side it comes from.
const RUMBLE_AT_M := 24.0
# How they take it when the brush has thrown somebody off: one of these, by seed.
enum { PAT, NOD, SHAKE, HOP }

var crew: Sweepers
var seed_value := 1
var _folk: Array[Dictionary] = []
var _brush: Node3D
var _disc: Node3D
var _fan: GPUParticles3D
var _cloud_ahead: GPUParticles3D
var _pieces: Array[RigidBody3D] = []
var _swish_in := 0.0
var _takes_it := PAT
var _since_swept := INF
var _gap := Vector3.INF
var _shadow: Array[Decal] = []
var _grit: MultiMeshInstance3D
var _rumble_in := 0.0
var _rng := RandomNumberGenerator.new()


func _lay() -> Array:
	name = "round"
	var rows := super()
	starts = SWEEP_LANES.map(func(_lane): return [Vector3.ZERO, Vector3.FORWARD])
	_rides = SWEEP_LANES.map(func(_lane): return [])
	stone.set_physics_process(false)
	crew = Sweepers.new()
	add_child(crew)
	crew.hushed.connect(func(): _tell("the brush falls silent"))
	crew.stepped_off.connect(func():
		_tell("STEP OFF, the ball is here in %.2f s" % crew.walk.beat_in(stone.clock))
		_hear(crew.to_global(crew.body_at(1)), 3.0, 1.0, "guard_creak"))
	crew.stood.connect(func(): _hear(crew.to_global(crew.body_at(1)), 6.0, 0.8, "kest_low_thump"))
	crew.stepped_back.connect(func(): _tell("back on"))
	crew.swept.connect(_on_swept)
	crew.bounced.connect(_on_bounced)
	crew.broke.connect(_on_broke)
	crew.tossed.connect(func(): _tell("tossed off with the brush"))
	crew.landed.connect(func(off):
		_tell("down on the brush, %.1f m from its middle" % off)
		_hear(crew.to_global(crew.brush_at()), 3.0, 0.9, "clank"))
	_lay_signs()
	_new_crew()
	return rows


func _new_crew() -> void:
	crew.setup(game.player, stone.path, CrewDefs.SWEEPERS, height, CrewDefs.SWEEPERS.stretch[0], CrewDefs.SWEEPERS.stretch[1], seed_value)
	if not crew.walk.fits():
		push_error("the great ball is too slow for the sweepers' stretch")
	_rng.seed = seed_value
	_dress()


func _next_ground() -> void:
	pass


func _tell(what: String) -> void:
	print("[crew] %.2f " % stone.clock, what)


func place() -> void:
	works.reset()
	_flight = {}
	var row: Dictionary = SWEEP_LANES[lane]
	crew.reset()
	crew.walk.setup(stone.path, crew.walk.row, CrewDefs.SWEEPERS.stretch[0], CrewDefs.SWEEPERS.stretch[1], row.at, row.face, crew.walk.side)
	# They walk on until it comes, so it is timed for the place where they are then.
	var there: float = row.at + row.face * CrewDefs.SWEEPERS.walk.speed * (row.passes_s - OFF_S)
	stone.clock = fposmod(stone.path.wait_for(stone.path.along(there).at, 0.0) - row.passes_s, stone.path.lap_s())
	stone.now = stone.path.where(stone.clock)
	var spot: Vector3 = stone.path.along(row.at - row.face * row.from).at
	var next: Vector3 = stone.path.along(row.at).at - spot
	var way := Vector3(next.x, 0.0, next.z).normalized()
	if row.has("aside"):
		# On the bank beside them, looking at the place where they will step off, 60 m away.
		spot += way.cross(Vector3.UP) * float(row.aside)
		next = stone.path.along(there).at - spot
		way = Vector3(next.x, 0.0, next.z).normalized()
	spot.y = height(spot.x, spot.z) + Tuning.RADIUS + 0.1
	game.player.reset_to(to_global(spot), way * row.speed)
	game.camera.yaw = atan2(-way.x, -way.z)
	game.camera.pitch = -0.16
	_tell("lane %d, seed %d: %s. They work %s" % [lane, seed_value, row.say, crew.manner])


func _physics_process(delta: float) -> void:
	super(delta)
	if works == null or crew == null:
		return
	var down := Input.is_physical_key_pressed(KEY_7)
	if down and not _was.get(KEY_7, false):
		seed_value += 1
		_new_crew()
		place()
	_was[KEY_7] = down
	stone.step(delta)
	crew.step(delta, stone.clock)
	_sweep_pieces()


# What lies in front of the brush goes off to the side like everything else.
func _sweep_pieces() -> void:
	_pieces = _pieces.filter(func(piece): return is_instance_valid(piece))
	if not crew.walk.on_the_groove():
		return
	var brush := crew.brush_at()
	for piece in _pieces:
		var off := piece.position - brush
		if Vector2(off.x, off.z).length() < CrewDefs.SWEEPERS.brush.radius + 0.4 and piece.linear_velocity.length() < 9.0:
			piece.linear_velocity = crew.walk.heading().cross(Vector3.UP) * crew.spin * 13.0 + Vector3.UP * 5.0


# --- cubes ---

func _box(size: Vector3, at: Vector3, colour: Color, glow := 0.0) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	out.mesh = mesh
	out.position = at
	out.material_override = _paint(colour, glow)
	out.layers |= SHADED
	return out


# --- the great ball, seen from ahead of it ---

func _lay_signs() -> void:
	for view in get_children():
		if view is MeshInstance3D:
			view.layers |= SHADED
	var dark := ImageTexture.create_from_image(_shadow_picture(false))
	var fringe := ImageTexture.create_from_image(_shadow_picture(true))
	for i in SHADOW_PATCHES:
		var patch := Decal.new()
		patch.texture_albedo = dark
		patch.texture_emission = fringe
		patch.cull_mask = SHADED
		patch.upper_fade = 0.01
		patch.lower_fade = 0.01
		add_child(patch)
		_shadow.append(patch)
	_grit = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	var stone_mesh := BoxMesh.new()
	stone_mesh.size = Vector3(0.34, 0.26, 0.3)
	many.mesh = stone_mesh
	many.instance_count = GRIT
	_grit.multimesh = many
	_grit.material_override = _paint(CLOUD.lerp(CLAY, 0.25), 0.35)
	_grit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# It goes along with the player, so it has no box of its own.
	_grit.custom_aabb = AABB(Vector3.ONE * -HALF, Vector3.ONE * HALF * 2.0)
	add_child(_grit)


# Soft at both ends, so that patches that lie half over each other make one shadow. The fringe is the light of the fire
# behind the great ball, left and right of it.
static func _shadow_picture(fringe: bool) -> Image:
	var out := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var along := pow(sin(PI * (y + 0.5) / 32.0), 2.0)
		for x in 64:
			var beside := absf((x + 0.5) / 32.0 - 1.0)
			if fringe:
				var glow := along * smoothstep(0.62, 0.78, beside) * (1.0 - smoothstep(0.78, 1.0, beside))
				out.set_pixel(x, y, Color(FIRE.r * glow, FIRE.g * glow, FIRE.b * glow, 1.0))
			else:
				out.set_pixel(x, y, Color(0.004, 0.005, 0.012, along * (1.0 - smoothstep(0.55, 0.78, beside))))
	return out


func _show_signs(delta: float) -> void:
	for i in SHADOW_PATCHES:
		var far := (i + 1.0) / SHADOW_PATCHES
		var there: Dictionary = stone.path.where(stone.clock + SHADOW_S * far)
		var way := Vector3(there.way.x, 0.0, there.way.z).normalized()
		var patch := _shadow[i]
		patch.size = Vector3(lerpf(SHADOW_WIDE.y, SHADOW_WIDE.x, far), 16.0, maxf(there.speed * SHADOW_S / SHADOW_PATCHES * 2.0, 4.0))
		patch.transform = Transform3D(Basis(way.cross(Vector3.UP), Vector3.UP, -way), there.at)
		patch.modulate = Color(1, 1, 1, lerpf(SHADOW_DARK.y, SHADOW_DARK.x, far))
		patch.emission_energy = lerpf(0.5, 0.12, far)
	var here := to_local(game.player.shown_position())
	var wait: float = stone.path.wait_for(here, stone.clock)
	var lap: float = stone.path.lap_m()
	var mark := fposmod(stone.path.where(stone.clock + wait).gone, lap)
	var speed: float = maxf(stone.path.where(stone.clock + wait).speed, 1.0)
	if wait > stone.path.lap_s() * 0.5:
		wait -= stone.path.lap_s()
	var span := GRIT * GRIT_EVERY_M
	for k in GRIT:
		# Each has its own place on the round and stays there while the player goes by.
		var own := k * GRIT_EVERY_M
		var at := own + span * roundf((mark + span * 0.25 - own) / span)
		var spot: Vector3 = stone.path.along(at).at
		var way: Vector3 = stone.path.along(at).way
		var beside := sin(at * 91.7) * 7.0
		spot += way.cross(Vector3.UP).normalized() * beside
		var left := wait + (at - mark) / speed
		var stirred := smoothstep(GRIT_FROM_S, 0.4, left) if left > 0.0 else exp(left * 2.5)
		var hop := absf(sin(stone.clock * (15.0 + 6.0 * sin(at * 37.0)) + at * 13.0)) * stirred * GRIT_HOPS_M
		spot.y = height(spot.x, spot.z) + 0.1 + hop
		_grit.multimesh.set_instance_transform(k, Transform3D(Basis.from_euler(Vector3(hop * 5.0, at * 7.0, hop * 3.0)), spot))
	_rumble_in -= delta
	if _rumble_in <= 0.0 and wait > 0.0 and wait < RUMBLE_FROM_S:
		_rumble_in = RUMBLE_EVERY_S
		var near := 1.0 - wait / RUMBLE_FROM_S
		var from: Vector3 = game.player.shown_position()
		_hear(from + (stone.centre() - from).limit_length(RUMBLE_AT_M), lerpf(-8.0, 6.0, near), lerpf(0.45, 0.6, near), "rockfall_boom")


func _dress() -> void:
	for one in _folk:
		one.root.queue_free()
	_folk.clear()
	if _brush != null:
		_brush.queue_free()
		_cloud_ahead.queue_free()
	var row: Dictionary = CrewDefs.SWEEPERS
	for i in row.spots.size():
		var root := Node3D.new()
		var body := Node3D.new()
		root.add_child(body)
		var clay := CLAY.lightened(_rng.randf_range(0.0, 0.25))
		var tall := _rng.randf_range(0.82, 1.18)
		var skirt := _box(Vector3(row.wide, 0.75, 1.5), Vector3(0, 0.375, 0), BRISTLE, 0.08)
		body.add_child(skirt)
		body.add_child(_box(Vector3(1.15, 0.7, 0.9), Vector3(0, 1.1, 0), clay, 0.10))
		var head := _box(Vector3(0.62, 0.5, 0.62), Vector3(0, 1.72, 0), clay, 0.14)
		body.add_child(head)
		# A lamp on the brow: it says where they look, and three in a row are seen from far off.
		head.add_child(_box(Vector3(0.34, 0.2, 0.1), Vector3(0, 0.05, -0.34), LANTERN, 2.2))
		# And one low at the back, for whoever comes up behind them.
		body.add_child(_box(Vector3(0.42, 0.16, 0.1), Vector3(0, 0.42, 0.78), TAIL, 2.0))
		add_child(root)
		_folk.append({"tall": tall, "root": root, "body": body, "head": head, "skirt": skirt, "tilt": Vector2.ZERO, "swing": Vector2.ZERO,
			"squash": 0.0, "habit": _rng.randi_range(0, 3), "every": _rng.randf_range(3.5, 8.0), "phase": _rng.randf_range(0.0, 8.0)})
	_brush = Node3D.new()
	add_child(_brush)
	_disc = Node3D.new()
	_brush.add_child(_disc)
	var hub := MeshInstance3D.new()
	var plate := CylinderMesh.new()
	plate.top_radius = row.brush.radius * 0.7
	plate.bottom_radius = row.brush.radius * 0.8
	plate.height = 0.3
	hub.mesh = plate
	hub.position.y = 0.75
	hub.material_override = _paint(BRONZE, 0.12)
	_disc.add_child(hub)
	for k in 12:
		var spoke := Node3D.new()
		spoke.rotation.y = TAU * k / 12.0
		spoke.add_child(_box(Vector3(0.75, 0.6, 1.0), Vector3(0, 0.35, row.brush.radius - 0.5), BRISTLE.darkened(0.45 * (k % 2)), 0.10))
		_disc.add_child(spoke)
	_brush.add_child(_box(Vector3(5.2, 0.16, 0.16), Vector3(0, 1.0, row.brush.ahead - 0.9), BRONZE, 0.1))
	_brush.add_child(_box(Vector3(0.16, 0.16, 2.6), Vector3(0, 1.0, 2.0), BRONZE, 0.1))
	_fan = _cloud(70, 0.8, Vector2(1.8, 1.8), Color(DUST, 0.5), Color(DUST, 0.0))
	_fan.local_coords = false
	var way: ParticleProcessMaterial = _fan.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(0.4, 0.2, 2.0)
	way.gravity = Vector3(0, -4, 0)
	way.spread = 14.0
	_brush.add_child(_fan)
	_cloud_ahead = _cloud(130, 1.5, Vector2(4.2, 4.2), CLOUD, Color(CLOUD, 0.0))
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
	super(delta)
	if works == null or crew == null:
		return
	var walk := crew.walk
	var look := walk.heading()
	var face := Basis(look.cross(Vector3.UP), Vector3.UP, -look)
	var t: float = stone.clock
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
		var to_gap: Vector3 = one.root.global_basis.inverse() * (_gap - one.root.global_position) if looks and _gap.is_finite() else Vector3.FORWARD
		one.head.rotation.y = lerp_angle(one.head.rotation.y, atan2(-to_gap.x, -to_gap.z), minf(1.0, delta * 14.0))
	var up: float = crew.upright()
	var tip := Basis(Vector3.RIGHT, deg_to_rad(CrewDefs.SWEEPERS.brush.upright_deg) * up)
	# It stands on its edge at their feet, a round shield as high as three of them.
	_brush.transform = Transform3D(face * tip, crew.brush_at() + Vector3.UP * CrewDefs.SWEEPERS.brush.radius * sin(up * PI * 0.5) * 0.95)
	_disc.rotation.y += crew.spin * delta * (2.5 + 12.0 * crew.warning) * (1.0 - up)
	_step_fan(delta)
	_show_signs(delta)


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
	_cloud_ahead.emitting = _fan.emitting and not crew.walk.stands(stone.clock)
	_cloud_ahead.position = crew.brush_at() + look * (CrewDefs.SWEEPERS.brush.radius + 0.8) + Vector3.UP * 0.6
	_cloud_ahead.basis = Basis(look.cross(Vector3.UP), Vector3.UP, -look)
	_swish_in -= delta * (1.0 + 2.0 * crew.warning)
	if _swish_in <= 0.0 and crew.walk.working() and not crew.walk.hushed and not crew.walk.stands(stone.clock):
		_swish_in = SWISH_EVERY_S
		_hear(crew.to_global(crew.brush_at()), -4.0 + 8.0 * crew.warning, 1.3 + 0.5 * crew.warning, "rock_grind_dust_hiss")


func _on_swept(side: int, closing: float) -> void:
	_tell("SWEPT to their %s, closing %.0f, ball %.0f" % ["right" if side > 0 else "left", closing, game.player.state.velocity.length()])
	var at := crew.to_global(crew.brush_at())
	_hear(at, 4.0, 0.9, "tele_crane_sweep")
	_dust(at, 50, 16.0, crew.walk.heading().cross(Vector3.UP) * side + Vector3.UP * 0.4, 35.0)
	game.camera.shake(0.2, 0.25)
	_since_swept = 0.0


func _on_bounced(who: int, closing: float) -> void:
	_tell("over the head of %d, closing %.0f" % [who, closing])
	var one := _folk[who]
	one.squash = 1.0
	one.swing += Vector2(-6.0, _rng.randf_range(-4.0, 4.0)) * clampf(closing / 15.0, 0.4, 1.5)
	_hear(crew.to_global(crew.body_at(who)), 4.0, [0.9, 1.0, 1.2][who], "bay_bell_ring")


func _on_broke(who: int, velocity: Vector3) -> void:
	_tell("BROKE %d at %.0f" % [who, velocity.length()])
	var at := crew.to_global(crew.body_at(who))
	_gap = at + Vector3.UP
	var look := crew.walk.heading()
	_hear(at, 5.0, 1.0, "smash_crack")
	_dust(at + Vector3.UP, 16, 5.0, Vector3.UP, 80.0)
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
		piece.global_position = at + Vector3(_rng.randf_range(-0.4, 0.4), 0.5 + 0.45 * k, _rng.randf_range(-0.4, 0.4))
		# In front of the brush, where they will sweep it up.
		piece.linear_velocity = velocity * _rng.randf_range(0.05, 0.2) + look * _rng.randf_range(12.0, 17.0) + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(2, 6), _rng.randf_range(-3, 3))
		piece.angular_velocity = Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
		_pieces.append(piece)
		get_tree().create_timer(PIECES_S).timeout.connect(piece.queue_free)
