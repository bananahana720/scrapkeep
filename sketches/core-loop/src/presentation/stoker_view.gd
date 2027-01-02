extends Node3D
# The cart crew (world/stokers.gd), and what is heard of it. It hangs under its crew and goes when it goes.
# The column of smoke over the coals is higher than a ball that hides the cart from the camera behind it. It leans when they
# push, and is torn back low, with sparks from the wheels, when the cart comes at somebody.

const Stokers := preload("res://src/world/stokers.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const HeatBeds := preload("res://src/presentation/heat_beds.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
# Each of the four is somebody else. The third carries the shovel (crew_defs.gd, "shovel").
const STOKER_SCENES: Array[PackedScene] = [
	preload("res://assets/models/world_four/w4_stoker_1.glb"),
	preload("res://assets/models/world_four/w4_stoker_2.glb"),
	preload("res://assets/models/world_four/w4_stoker_3.glb"),
	preload("res://assets/models/world_four/w4_stoker_4.glb"),
]
const COAL_CART_SCENE: PackedScene = preload("res://assets/models/world_four/w4_coal_cart.glb")

const BRONZE := Color(0.62, 0.42, 0.18)
const CLAY := Color(0.55, 0.32, 0.22)
const COAL := Color(1.0, 0.36, 0.08)
# danger: the burning load that lands there
const RED := Color("#ff3420")
const DUST := Color(0.62, 0.52, 0.42, 0.34)
const RUMBLE_EVERY_S := 0.9
# Its fires go down over their last seconds.
const GOES_DOWN_S := 2.0
const SMOKE := Color(0.66, 0.50, 0.40, 0.55)
const SMOKE_UP := 8.0
const TORN := 1.7
const EMBER := Color(1.0, 0.84, 0.56)
# Further away than this nothing of it is drawn or heard.
const SEEN_M := 420.0
# A cloud is thin so close to the eye that it never covers the picture.
const THIN_M := Vector2(5.0, 26.0)
const NEAR_M := Vector2(9.0, 15.0)
# Everybody has a small lamp of their own, seen from far off. Pale, since what glows orange is the ball.
const LAMP := Color(0.93, 1.0, 0.80)
const LAMP_HALO_M := 2.6
const LAMP_HALO_FROM_M := Vector2(8.0, 45.0)
const WHEEL_M := 0.45
const BLADE := Color(0.80, 0.86, 0.88)
const BELLS := [0.9, 1.0, 1.15, 1.3]

# How far the shovel goes up for a throw, and how fast it falls back, radians a second.
const SHOVEL_UP := 1.9
const SHOVEL_FALLS := 9.0
# How far they lean forward behind the cart.
const STOOPS := 0.28

var crew: Stokers
# Called with a place, decibels, a pitch and the name of a sound.
var hear: Callable
var _folk: Array[Dictionary] = []
var _cart: Node3D
var _turning: Array[Node3D] = []
var _cart_was := Vector3.ZERO
var _marks: Array[Node3D] = []
var _pots: Array[Node3D] = []
var burning: Array[Node3D] = []
var _shown_fires: Array = []
var _rng := RandomNumberGenerator.new()
var _rumble_in := 0.0
var _smoke: GPUParticles3D
var _embers: GPUParticles3D
var _wheels: GPUParticles3D


func show_crew(from: Stokers, heard: Callable, seed_value: int) -> void:
	crew = from
	hear = heard
	_rng.seed = seed_value
	crew.add_child(self)
	var _braced := crew.braced.connect(func() -> void: _hear(crew.cart_at, 2.0, 1.1, "guard_creak"))
	var _wound := crew.wound_up.connect(func(who: int, _to: Vector3) -> void: _hear(crew.folk[who].at, 2.0, 1.4, "crater_hold"))
	var _thrown := crew.thrown.connect(func(_who: int, at: Vector3, _to: Vector3, _s: float) -> void: _hear(at, 2.0, 1.2, "smash_whistle"))
	var _landed := crew.landed.connect(func(at: Vector3) -> void:
		_hear(at, 4.0, 1.2, "destructible_masonry")
		_dust(at, 14, 6.0, 70.0))
	var _tipped := crew.tipped.connect(func(at: Vector3, _way: Vector3, _closing: float) -> void:
		_hear(at, 6.0, 0.9, "pins_crash")
		_dust(at, 40, 9.0, 80.0))
	var _ran := crew.ran_away.connect(func() -> void: _hear(crew.cart_at, 4.0, 1.3, "guard_creak"))
	var _startled := crew.startled.connect(func() -> void: _hear(crew.folk[crew.row.shovel.who].at, 0.0, 1.2, "clank"))
	var _righted := crew.righted.connect(func() -> void: _hear(crew.cart_at, 3.0, 0.8, "clank"))
	var _over := crew.knocked_over.connect(func(who: int, velocity: Vector3) -> void:
		var flung: Dictionary = crew.folk[who].flung
		var start: Vector3 = flung.from
		var end: Vector3 = flung.to
		_folk[who].over = (Vector3(velocity.x, 0.0, velocity.z).normalized() * 0.4 + (end - start).normalized()).normalized()
		_hear(crew.folk[who].at, 4.0, BELLS[who % BELLS.size()], "bay_bell_ring"))
	_dress()


func _hear(at: Vector3, db: float, pitch: float, sound: String) -> void:
	hear.call(crew.to_global(at), db, pitch, sound)


func _dust(at: Vector3, count: int, speed: float, spread: float) -> void:
	dust(self, at, count, speed, Vector3.UP, spread)


# A cloud thrown up once, under `on`.
static func dust(on: Node3D, at: Vector3, count: int, speed: float, way: Vector3, spread: float) -> void:
	var out := thin(HeatView.cloud(count, 1.4, Vector2(4.0, 4.0), DUST, Color(DUST, 0.0)))
	out.one_shot = true
	out.explosiveness = 0.95
	var how: ParticleProcessMaterial = out.process_material
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	how.emission_sphere_radius = 1.5
	how.direction = way
	how.spread = spread
	how.initial_velocity_min = speed * 0.4
	how.initial_velocity_max = speed
	how.damping_min = speed * 0.4
	how.damping_max = speed
	how.gravity = Vector3.ZERO
	out.position = at
	var _done := out.finished.connect(out.queue_free)
	on.add_child(out)
	out.emitting = true


static func thin(cloud: GPUParticles3D) -> GPUParticles3D:
	var look: StandardMaterial3D = cloud.draw_pass_1.surface_get_material(0)
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = THIN_M.x
	look.distance_fade_max_distance = THIN_M.y
	return cloud


# Everything solid under `on` goes thin where it is nearer to the eye than the ball is, so that it never stands before the ball.
static func clear_of_the_ball(on: Node3D) -> void:
	for part: MeshInstance3D in on.find_children("*", "MeshInstance3D", true, false):
		if part.material_override is StandardMaterial3D:
			part.material_override = near_thin(part.material_override)
		elif part.mesh != null:
			for s in part.mesh.get_surface_count():
				var surf := part.get_surface_override_material(s)
				if surf == null:
					surf = part.mesh.surface_get_material(s)
				if surf is StandardMaterial3D:
					part.set_surface_override_material(s, near_thin(surf.duplicate() as StandardMaterial3D))


static func near_thin(look: StandardMaterial3D) -> StandardMaterial3D:
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	look.distance_fade_min_distance = NEAR_M.x
	look.distance_fade_max_distance = NEAR_M.y
	return look


static func box(size: Vector3, at: Vector3, colour: Color, glow := 0.0) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	out.mesh = mesh
	out.position = at
	out.material_override = HeatView.paint(colour, glow)
	return out


func _dress() -> void:
	var row: Dictionary = crew.row
	for i in int(row.count):
		var root := Node3D.new()
		var body := Node3D.new()
		root.add_child(body)
		var has_shovel := i == int(row.shovel.who)
		var model: Node3D = STOKER_SCENES[i % STOKER_SCENES.size()].instantiate()
		body.add_child(model)
		var arm: Node3D = model.find_child("Stoker_ArmPivot", true, false) as Node3D
		var pot := box(Vector3(0.55, 0.55, 0.55), Vector3(0, 0.25, -0.95), COAL, 2.4)
		pot.visible = false
		arm.add_child(pot)
		body.add_child(lamp_halo(Vector3(0.35, 2.05, 0.1)))
		var shovel: Node3D = model.find_child("Stoker_LeftPivot", true, false) as Node3D if has_shovel else null
		add_child(root)
		_folk.append({"root": root, "body": body, "arm": arm, "shovel": shovel, "pot": pot, "phase": _rng.randf_range(0.0, TAU), "at_rest": i * 1.9, "over": Vector3.FORWARD, "fell": 0.0, "minds": 0.0})
	_cart = Node3D.new()
	var cart: Node3D = COAL_CART_SCENE.instantiate()
	_cart.add_child(cart)
	_turning.assign(cart.find_children("CoalCart_W?L", "Node3D", true, false))
	_cart_was = crew.cart_at
	add_child(_cart)
	_smoke = thin(HeatView.cloud(150, 2.6, Vector2(3.6, 3.6), SMOKE, Color(SMOKE.darkened(0.4), 0.0)))
	_embers = _bright(HeatView.cloud(90, 2.0, Vector2(0.34, 0.34), EMBER, Color(COAL, 0.0)))
	_wheels = _bright(HeatView.cloud(60, 0.5, Vector2(0.22, 0.22), EMBER, Color(COAL, 0.0)))
	for rising: GPUParticles3D in [_smoke, _embers, _wheels]:
		rising.local_coords = false
		rising.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
		var way: ParticleProcessMaterial = rising.process_material
		way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		way.emission_sphere_radius = 0.7 if rising != _wheels else 1.2
		way.spread = 7.0 if rising != _wheels else 22.0
		way.gravity = Vector3(0, 0.6, 0) if rising != _wheels else Vector3(0, -9, 0)
		add_child(rising)


static func lamp(at: Vector3) -> Node3D:
	var out := box(Vector3(0.26, 0.34, 0.26), at, LAMP, 2.2)
	out.add_child(lamp_halo(Vector3.ZERO))
	return out


static func lamp_halo(at: Vector3) -> MeshInstance3D:
	var halo := MeshInstance3D.new()
	halo.position = at
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * LAMP_HALO_M
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.albedo_color = Color(LAMP, 0.45)
	# The halo is for far off. Close by the lamp itself is enough.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = LAMP_HALO_FROM_M.x
	look.distance_fade_max_distance = LAMP_HALO_FROM_M.y
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0)])
	look.albedo_texture = soft
	quad.material = look
	halo.mesh = quad
	return halo


# Sparks are seen from close by too, they never cover the picture.
static func _bright(sparks: GPUParticles3D) -> GPUParticles3D:
	var look: StandardMaterial3D = sparks.draw_pass_1.surface_get_material(0)
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return sparks


func _step_smoke() -> void:
	var torn := crew.state == Stokers.BRACE or crew.state == Stokers.RUNAWAY
	var lean := TORN if torn else (0.22 if crew.state == Stokers.WORK and crew.pushers() > 0 else 0.0)
	var over := crew.cart_at + Vector3.UP * 2.0
	for rising: GPUParticles3D in [_smoke, _embers]:
		rising.position = over
		rising.emitting = crew.state != Stokers.TIPPED
		var way: ParticleProcessMaterial = rising.process_material
		way.direction = (Vector3.UP - crew.cart_way * lean).normalized()
		way.initial_velocity_min = SMOKE_UP * (1.6 if torn else 0.85)
		way.initial_velocity_max = SMOKE_UP * (2.2 if torn else 1.15)
	_wheels.position = crew.cart_at + Vector3.UP * 0.3
	_wheels.emitting = torn
	var back: ParticleProcessMaterial = _wheels.process_material
	back.direction = (Vector3.UP * 0.5 - crew.cart_way).normalized()
	back.initial_velocity_min = 7.0
	back.initial_velocity_max = 14.0


func _process(delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	visible = eye == null or eye.global_position.distance_to(crew.to_global(crew.cart_at)) < SEEN_M
	if not visible:
		return
	var ahead := _grounded(crew.cart_at + crew.cart_way * 1.5) - _grounded(crew.cart_at - crew.cart_way * 1.5)
	var frame := Basis.looking_at(ahead.normalized(), Vector3.UP)
	_cart.transform = Transform3D(frame * Basis(Vector3.BACK, -PI * 0.5 * crew.tip_side * ease(crew.tip, 2.0)), crew.cart_at + Vector3.UP * 0.9 * crew.tip)
	var rolled := (crew.cart_at - _cart_was).dot(crew.cart_way) if crew.state != Stokers.TIPPED else 6.0 * delta * (1.0 - crew.tip)
	_cart_was = crew.cart_at
	for wheel in _turning:
		wheel.rotation.x -= rolled / WHEEL_M
	for i in _folk.size():
		_step_one(_folk[i], crew.folk[i], delta)
	_step_smoke()
	_show_pots()
	_show_fires()
	_rumble_in -= delta
	if _rumble_in <= 0.0 and crew.state != Stokers.TIPPED and crew.state != Stokers.WATCH:
		_rumble_in = RUMBLE_EVERY_S * (1.0 if crew.state == Stokers.WORK else 0.5)
		_hear(crew.cart_at, -4.0 + (0.0 if crew.state == Stokers.WORK else 5.0), 1.0, "ride_rolling_metal")


func _grounded(at: Vector3) -> Vector3:
	return Vector3(at.x, crew.ground.call(at.x, at.z), at.z)


static func face_of(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


func _step_one(view: Dictionary, one: Dictionary, delta: float) -> void:
	view.root.transform = Transform3D(Basis.looking_at(one.way, Vector3.UP), one.at)
	view.phase += delta * one.speed * 1.6
	var row: Dictionary = crew.row
	if one.down > 0.0:
		view.fell = move_toward(view.fell, 1.0 if one.down > row.up_s else 0.0, delta / (0.22 if one.down > row.up_s else row.up_s))
	else:
		view.fell = move_toward(view.fell, 0.0, delta / 0.2)
	var root: Node3D = view.root
	var over: Vector3 = view.over
	var axis: Vector3 = (root.basis.inverse() * Vector3.UP.cross(over)).normalized()
	# While machines fight near by they stoop behind the cart, and now one and now another looks out beside it.
	view.minds = move_toward(view.minds, float(crew.state == Stokers.WATCH and one.speed < 1.0 and one.winds <= 0.0), delta / 0.25)
	var peers: float = sin(crew.clock * 1.6 + view.at_rest) * 0.3 * view.minds
	view.body.basis = Basis(axis, PI * 0.5 * view.fell) * Basis(Vector3.BACK, sin(view.phase) * 0.13 * minf(1.0, one.speed / 4.0) + peers) * Basis(Vector3.RIGHT, -STOOPS * view.minds)
	view.body.position.y = absf(sin(view.phase)) * 0.14 * minf(1.0, one.speed / 4.0) + 0.5 * view.fell
	var up: float = 1.0 - one.winds / row.pots.wind_s if one.winds > 0.0 else 0.0
	view.arm.rotation.x = lerpf(0.0, 2.2, up)
	view.pot.visible = one.winds > 0.0
	if view.shovel != null:
		# Its blade rests on the ground, however they stoop. It goes up with the pot, and falls back when that is thrown.
		view.shovel.rotation.x = maxf(SHOVEL_UP * up, move_toward(view.shovel.rotation.x, STOOPS * view.minds, delta * SHOVEL_FALLS))


# A pot in the air, and on the ground the ring it will come down in: it closes as the pot falls.
func _show_pots() -> void:
	var row: Dictionary = crew.row
	while _pots.size() < crew.pots.size():
		var pot := box(Vector3(0.7, 0.7, 0.7), Vector3.ZERO, COAL, 2.6)
		add_child(pot)
		_pots.append(pot)
		var mark := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.92
		ring.outer_radius = 1.0
		ring.rings = 24
		mark.mesh = ring
		mark.material_override = HeatView.paint(RED, 1.6)
		add_child(mark)
		_marks.append(mark)
	for i in _pots.size():
		var here := i < crew.pots.size()
		_pots[i].visible = here
		_marks[i].visible = here
		if here:
			var pot: Dictionary = crew.pots[i]
			_pots[i].position = Stokers.on_the_way(pot, row.pots.fly_s)
			_pots[i].rotation = Vector3(pot.left * 7.0, pot.left * 3.0, 0)
			_marks[i].position = pot.to + Vector3.UP * 0.15
			_marks[i].scale = Vector3.ONE * row.fire.across * 0.5 * (1.0 + 1.2 * pot.left / row.pots.fly_s)


func _show_fires() -> void:
	for i in range(_shown_fires.size() - 1, -1, -1):
		if not crew.fires.any(func(fire: Dictionary) -> bool: return is_same(fire.built, _shown_fires[i])):
			burning[i].queue_free()
			burning.remove_at(i)
			_shown_fires.remove_at(i)
	for fire in crew.fires:
		if not _shown_fires.any(func(known: Variant) -> bool: return is_same(known, fire.built)):
			burning.append(_bed(fire.built))
			_shown_fires.append(fire.built)
		for i in _shown_fires.size():
			if is_same(_shown_fires[i], fire.built):
				HeatBeds.go_down(burning[i], fire.built, smoothstep(0.0, GOES_DOWN_S, fire.left))


# It looks as every fire here does, on the ground as it lies.
func _bed(built: Dictionary) -> Node3D:
	var drawn := built.duplicate()
	drawn.row = HeatWorks.laid([built.row], func(x: float, z: float) -> float:
		var here: Vector3 = crew.to_local(Vector3(x, 0.0, z))
		return crew.to_global(_grounded(here)).y)[0]
	var bed := HeatBeds.fire(drawn)
	bed.top_level = true
	add_child(bed)
	bed.global_transform = drawn.frame
	return bed
