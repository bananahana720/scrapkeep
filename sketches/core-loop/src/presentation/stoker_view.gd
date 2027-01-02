extends Node3D
# The cart crew (world/stokers.gd) and what is heard of it. It hangs under its crew and goes when it goes.
# The column of smoke over the coals is higher than a ball that hides the cart from the camera behind it. It leans when they
# push, and is torn back low, with sparks from the wheels, when the cart comes at somebody.

const Stokers := preload("res://src/world/stokers.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const HeatBeds := preload("res://src/presentation/heat_beds.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const CrewBody := preload("res://src/presentation/crew_body.gd")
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
const BELLS := [0.9, 1.0, 1.15, 1.3]

# Where build_stokers.py has their joints.
const BODY := {"hip": Vector2(0.24, 0.62), "chest": 0.18, "head": 0.76, "shoulder": Vector2(0.62, 0.64), "thigh": 0.28, "shin": 0.27, "upper": 0.46, "fore": 0.40, "elbow": Vector3(0.75, 0.60, -0.30), "rim": Vector2(0.72, 0.28),
	"lamp": Vector3(0.35, 1.64, 0.10)}
const RESTS: Array[Vector3] = [Vector3(-0.24, 0.0, -0.08), Vector3(0.24, 0.0, 0.0)]
# Somebody who throws stands wide, the foot in front that is on the other side of the arm.
const WIDE: Array[Vector3] = [Vector3(-0.26, 0.0, -0.24), Vector3(0.28, 0.0, 0.10)]
const LOW: Array[Vector3] = [Vector3(-0.32, 0.0, -0.12), Vector3(0.32, 0.0, 0.10)]
const LAMP_IN := Vector3(0.0, -0.31, 0.0)
# The bar of the cart, as they see it from behind: height, how far it is behind the cart's middle, and between the hands.
const BAR := Vector3(0.28, 1.16, 1.82)
# How far they lean over it, more the harder they push.
const LEANS := 0.10
# So far a foot on the ground lets these short legs travel.
const REACH_M := 0.54
# So much taller they run than they walk.
const UPRIGHT := 0.07
const LEANS_PER_MPS := 0.022
# Down behind the cart: how far, and how far to the side one of them looks out.
const DUCKS_M := 0.24
const PEEKS_M := 0.34
const PEEKS_EVERY_S := 3.9
# They watch a ball that glows from as near as this, and turn the head no further than "TURNS".
const GLOWS := 0.3
const WATCHES_M := 45.0
const TURNS := 1.15
# Whoever turns on the spot turns no faster, radians a second.
const TURNS_RATE := 11.0
const RUNS_MPS := 4.0
# Somebody who throws on the run keeps the hips up and to the way they go.
const RUNNING := 0.15
const CLAPS_HZ := 3.0

# Seconds before the pot leaves the hand. So long before it somebody takes one, and has it from "READY" on.
const TAKES := -0.8
const READY := -0.45
const DONE := 0.45
# The shovel is as long as this from the grip to the middle of its blade, and the other hand is so far on.
const BLADE_M := 1.42
const HAND_M := 0.46
# Dropped, it turns no faster, radians a second.
const SHOVEL_RATE := 25.0
# How a throw goes, by the second. Hips begin, the chest follows, then the arms.
# With the shovel: hips, chest, lean, crouch, the grip (from the foot of the chest), the shovel's turn and pitch, and how much of
# the blade is down in the coals.
const SHOVELS := [
	[-0.80, 0.0, 0.10, 0.10, 0.0, -0.25, 0.56, -0.66, -1.15, 0.35, 0.0],
	[-0.62, -0.30, -0.40, 0.22, 0.10, -0.22, 0.54, -0.68, -1.30, 0.42, 1.0],
	[-0.45, -0.10, -0.15, -0.05, 0.02, -0.25, 0.60, -0.66, -1.20, 0.25, 0.0],
	[-0.19, -0.45, -0.85, 0.0, 0.13, -0.25, 0.54, -0.68, -1.25, 0.0, 0.0],
	[-0.10, 0.10, -0.40, 0.12, 0.12, -0.25, 0.56, -0.68, -1.20, 0.05, 0.0],
	[0.00, 0.60, 0.95, 0.26, 0.0, -0.28, 0.62, -0.68, -1.10, 0.50, 0.0],
	[0.12, 0.68, 1.20, 0.12, 0.0, -0.30, 0.68, -0.64, -1.05, 0.85, 0.0],
	[0.45, 0.0, 0.10, 0.10, 0.0, -0.25, 0.56, -0.66, -1.15, 0.35, 0.0]]
# Now and then, while the cart rolls: a blade full from the back of the heap to its front.
const TRIMS_EVERY_S := 4.6
const TRIMS := [
	[0.00, 0.0, 0.10, 0.10, 0.0, -0.25, 0.56, -0.66, -1.15, 0.35, 0.0],
	[0.38, -0.30, -0.50, 0.24, 0.08, -0.22, 0.54, -0.68, -1.30, 0.42, 1.0],
	[0.68, -0.15, -0.30, 0.0, 0.0, -0.25, 0.60, -0.66, -1.20, 0.65, 0.0],
	[0.95, 0.15, 0.10, 0.18, 0.05, -0.25, 0.56, -0.68, -1.00, 0.44, 0.7],
	[1.08, 0.18, 0.14, 0.18, 0.05, -0.25, 0.56, -0.68, -0.98, 0.50, 0.4],
	[1.45, 0.0, 0.10, 0.10, 0.0, -0.25, 0.56, -0.66, -1.15, 0.35, 0.0]]
# By hand: hips, chest, lean, crouch, the right hand and the left one, from the foot of the chest.
const HURLS := [
	[-0.80, 0.0, 0.0, 0.08, 0.0, 0.78, 0.20, -0.30, -0.78, 0.20, -0.30],
	[-0.62, 0.05, 0.10, 0.22, 0.06, 0.28, 0.40, -0.80, -0.30, 0.34, -0.78],
	[-0.45, -0.05, -0.15, 0.0, 0.02, 0.62, 0.72, -0.60, -0.45, 0.55, -0.76],
	[-0.17, -0.35, -0.80, -0.16, 0.12, 0.85, 1.05, 0.30, -0.85, 0.85, -0.50],
	[-0.09, 0.10, -0.40, 0.0, 0.10, 0.85, 1.15, 0.22, -0.82, 0.65, -0.45],
	[0.00, 0.45, 0.45, 0.26, 0.0, 0.55, 1.35, -0.50, -0.82, 0.30, 0.0],
	[0.13, 0.50, 0.75, 0.36, 0.05, 0.30, 0.55, -0.92, -0.84, 0.20, 0.15],
	[0.28, 0.25, 0.35, 0.20, 0.02, 0.82, 0.35, -0.62, -0.84, 0.20, -0.05],
	[0.45, 0.0, 0.0, 0.08, 0.0, 0.78, 0.20, -0.30, -0.78, 0.20, -0.30]]

# So long a thrown load takes from the blade to the way the rules have for it.
const LEAVES_S := 0.3

# Struck: so high it flies, so long, and so long until it has rolled out. The pot of its chest is so thick.
const FLIES_M := 1.0
const FLIES_S := 0.36
const ROLLS_S := 1.0
# How fast it turns over in the air, radians a second.
const TIPS_RATE := 9.0
const THICK_M := 0.64
# From the ground under it to the middle of its body.
const MIDDLE_M := 0.98
const LIES_DOWN_S := 0.3

var crew: Stokers
# Called with a place, decibels, a pitch and the name of a sound.
var hear: Callable
var _folk: Array[Dictionary] = []
var _cart: Node3D
var _turning: Array[Node3D] = []
var _cart_was := Vector3.ZERO
# Where the load was when it was thrown, so that it leaves the blade or the hand and not the head.
var _left_from := Vector3.INF
var _keys := PackedFloat32Array()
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
	var _thrown := crew.thrown.connect(func(who: int, at: Vector3, _to: Vector3, _s: float) -> void:
		_let_fly(_folk[who])
		_hear(at, 2.0, 1.2, "smash_whistle"))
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
		var away := end - start
		away.y = 0.0
		_folk[who].over = away.normalized() if away.length() > 0.2 else Vector3(velocity.x, 0.0, velocity.z).normalized()
		_folk[who].lies = 0.0001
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
		add_child(root)
		var body := CrewBody.new()
		var has_shovel := i == int(row.shovel.who)
		var measures := BODY.duplicate()
		measures.rests = RESTS
		body.dress(STOKER_SCENES[i % STOKER_SCENES.size()].instantiate(), "Stoker", measures, root)
		body.hang("Lamp", lamp_halo(LAMP_IN))
		body.piece("Load").visible = false
		body.has_tool = has_shovel
		body.hand_m = HAND_M
		var one: Dictionary = crew.folk[i]
		body.stand_at(one.at, face_of(one.way), crew.ground)
		body.feet.phase = _rng.randf()
		body.feet.reach_m = REACH_M
		_folk.append({"root": root, "body": body, "act": DONE, "load": 0.0, "trims": _rng.randf_range(1.0, TRIMS_EVERY_S), "at_rest": i * 1.9, "over": Vector3.FORWARD,
			"lies": 0.0, "whole": 0.0, "minds": 0.0, "drop": Transform3D.IDENTITY, "shovel": Quaternion.IDENTITY, "grip": 0.0, "glad": 0.0, "face": face_of(one.way), "side": 1.0 if i % 2 == 0 else -1.0})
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
		_step_one(i, delta)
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


func _step_one(i: int, delta: float) -> void:
	var view := _folk[i]
	var one: Dictionary = crew.folk[i]
	var body: CrewBody = view.body
	body.feel(delta, one.at, face_of(one.way), crew.ground)
	if view.lies > 0.0:
		_tumble(view, one, delta)
	else:
		_stand(i, view, one, delta)
	body.show_now(delta)
	var root: Node3D = view.root
	root.transform = body.root
	if body.has_tool:
		_lay_shovel(view, one, body, delta)
	_show_load(view, body)


func _stand(i: int, view: Dictionary, one: Dictionary, delta: float) -> void:
	var body: CrewBody = view.body
	# Nobody runs backwards: on the way to another place they look where they go.
	var goes: Vector3 = body.velocity() if one.winds <= 0.0 and view.grip <= 0.0 and one.speed > RUNS_MPS and body.velocity().length() > RUNS_MPS else one.way
	view.face = rotate_toward(view.face, face_of(goes), TURNS_RATE * delta)
	var face: float = view.face
	body.root = Transform3D(Basis(Vector3.UP, face), one.at)
	body.loose = 0.0
	body.quick = 1.0
	_step_act(i, view, one, delta)
	var acts: bool = view.act < DONE
	var ducks: bool = crew.state == Stokers.WATCH and one.speed < 1.0 and one.winds <= 0.0
	view.minds = move_toward(view.minds, float(ducks), delta / 0.25)
	body.size.rests = WIDE if acts and one.speed < 1.0 else (LOW if ducks else RESTS)
	body.feet.step(delta, one.at, face, body.velocity() if one.speed > 0.0 else Vector3.ZERO, body.size.rests, crew.ground)
	_walk_pose(body)
	_mind_the_bar(i, view, one, body, delta)
	if view.minds > 0.0:
		_duck(i, view, body)
	_look_at_the_ball(i, view, body, delta)
	if body.has_tool:
		_shovel_pose(view, body, delta)
	elif acts:
		_hurl_pose(view, body)


# Hips and chest turn against each other, and the arms swing against the legs.
func _walk_pose(body: CrewBody) -> void:
	var speed := Vector2(body.velocity().x, body.velocity().z).length() if body.feet.walking else 0.0
	var much := minf(1.0, speed / 4.0)
	var turn := TAU * body.feet.phase
	body.hips_yaw = -0.17 * much * cos(turn)
	body.chest_yaw = 0.14 * much * cos(turn - 0.35)
	body.lean = LEANS * much + LEANS_PER_MPS * speed
	# In a run it is lowest over the foot that carries it, twice a stride.
	var over := cos(2.0 * (turn - PI * body.feet.planted))
	# The faster, the taller: a leg that is nearly straight has to swing the least.
	body.crouch = much * (0.04 + 0.03 * over) - UPRIGHT * smoothstep(4.0, 9.0, speed)
	body.roll = 0.05 * much * sin(turn)
	body.shift = Vector3(-0.03 * much * sin(turn), 0.0, 0.0)
	var breath := 0.012 * sin(crew.clock * 2.1)
	for k in 2:
		var ahead := cos(turn - 0.45 + PI * (1 - k)) * much
		body.hands[k] = Vector3((2 * k - 1) * (0.94 - 0.08 * maxf(0.0, ahead)), breath - 0.14 + 0.08 * much + 0.15 * ahead + 0.13 * absf(ahead), -0.10 - 0.26 * much - 0.38 * ahead)


# The first two have the cart by its bar, and nobody else reaches it.
func _mind_the_bar(i: int, view: Dictionary, one: Dictionary, body: CrewBody, delta: float) -> void:
	var near := false
	if i < 2 and crew.state != Stokers.TIPPED and crew.state != Stokers.RUNAWAY and one.winds <= 0.0:
		var right := crew.cart_way.cross(Vector3.UP)
		var off: Vector3 = one.at - crew.cart_at
		var spot: Array = crew.row.spots[i]
		var mine: float = spot[0]
		near = absf(off.dot(right) - mine) < 0.45 and absf(off.dot(crew.cart_way) + 2.7) < 0.4 and absf(angle_difference(view.face, face_of(crew.cart_way))) < 0.6
		for k in 2:
			var bar := Vector3(clampf(mine + BAR.x * (2 * k - 1), -0.80, 0.80), BAR.y, BAR.z)
			body.holds[k] = body.root.affine_inverse() * (_cart.transform * bar)
			body.along[k] = body.root.basis.inverse() * _cart.transform.basis.x
	view.grip = move_toward(view.grip, float(near), delta / 0.2)
	for k in 2:
		body.grips[k] = view.grip
	if view.grip > 0.0:
		var hard: float = 1.0 if crew.state == Stokers.BRACE else 0.0
		body.lean += (0.16 + 0.16 * hard) * view.grip
		body.crouch += (0.03 + 0.05 * hard) * view.grip
		body.shift.z -= 0.06 * view.grip
	elif crew.state == Stokers.RUNAWAY:
		# After it, with the arms out.
		body.hands[0] += Vector3(0.0, 0.34, -0.22)
		body.hands[1] += Vector3(0.0, 0.40, -0.22)


# Down behind the cart. Now one and now another looks out on its own side, and goes back faster than it came.
func _duck(i: int, view: Dictionary, body: CrewBody) -> void:
	var minds: float = view.minds
	body.crouch += DUCKS_M * minds
	body.lean += 0.28 * minds
	var into := fposmod(crew.clock + i * PEEKS_EVERY_S * 0.27, PEEKS_EVERY_S)
	var out := smoothstep(0.0, 0.4, into) * (1.0 - smoothstep(1.3, 1.55, into)) * minds
	# Whoever has the bar leans only as far as the arms are long.
	out *= 1.0 - 0.75 * float(view.grip)
	var side := 1.0 if i % 2 == 1 else -1.0
	body.shift.x += PEEKS_M * 0.5 * side * out
	body.roll -= 0.30 * side * out
	body.crouch -= 0.10 * out
	if view.grip < 0.5 and not body.has_tool:
		body.hands[0] = Vector3(-0.62, 0.42, -0.80)
		body.hands[1] = Vector3(0.62, 0.42, -0.80)


# A ball that glows is what they work for. All look, the one with free hands claps.
func _look_at_the_ball(i: int, view: Dictionary, body: CrewBody, delta: float) -> void:
	var ball: Object = crew.ball
	var seen: Vector3 = ball.call("shown_position")
	var there: Vector3 = body.root.affine_inverse() * crew.to_local(seen)
	var glows: bool = crew.works.glow.value > GLOWS and there.length() < WATCHES_M and crew.state != Stokers.BRACE and view.load <= 0.0 and view.act >= DONE
	view.glad = move_toward(view.glad, float(glows), delta / 0.3)
	var sees: bool = glows or view.load > 0.0 or view.act < DONE or view.minds > 0.5
	var turn := atan2(-there.x, -there.z)
	body.look_yaw = clampf(turn, -TURNS, TURNS) if sees and absf(turn) < 2.4 else 0.0
	body.look_pitch = 0.08 if sees else 0.0
	var glad: float = view.glad
	if glad <= 0.0 or view.grip > 0.0:
		return
	# The eyes first, the chest after them.
	body.chest_yaw += clampf(turn, -0.6, 0.6) * smoothstep(0.4, 1.0, glad)
	if not body.has_tool:
		var beat := pow(absf(sin(PI * CLAPS_HZ * crew.clock + i)), 0.7)
		for k in 2:
			body.hands[k] = body.hands[k].lerp(Vector3((2 * k - 1) * (0.05 + 0.20 * beat), 0.50 + 0.05 * beat, -0.82), glad)
		body.quick = 1.0 + 1.5 * glad
		body.crouch += 0.03 * beat * glad


# --- the throw ---

# From taking a load to the hand that comes back. Whoever may be next has one ready before the arm goes up.
func _step_act(i: int, view: Dictionary, one: Dictionary, delta: float) -> void:
	if one.winds > 0.0:
		view.load = 1.0
		view.act = maxf(-one.winds, READY)
		_hurry(view, view.act)
		return
	if view.act >= 0.0 and view.act < DONE:
		view.act += delta
		_hurry(view, view.act)
		return
	var soon := crew.may_throw(i) and crew.throws_in() <= -TAKES
	view.load = move_toward(view.load, float(soon), delta / (READY - TAKES))
	view.act = lerpf(TAKES, READY, view.load) if view.load > 0.0 else DONE


static func _hurry(view: Dictionary, act: float) -> void:
	var body: CrewBody = view.body
	body.quick = lerpf(1.6, 4.0, smoothstep(READY, -0.2, act)) if act < 0.15 else 1.6


func _let_fly(view: Dictionary) -> void:
	_left_from = _load_at(view)
	view.act = 0.0001
	view.load = 0.0


func _shovel_pose(view: Dictionary, body: CrewBody, delta: float) -> void:
	var _size := _keys.resize(10)
	if view.act < DONE:
		CrewBody.keyed(SHOVELS, view.act, _keys)
	else:
		view.trims -= delta
		if view.trims < -1.45 or crew.state != Stokers.WORK:
			view.trims = TRIMS_EVERY_S
		CrewBody.keyed(TRIMS, maxf(0.0, -view.trims), _keys)
	var deep := _keys[9]
	body.hips_yaw += _keys[0] * (RUNNING if body.feet.walking else 1.0)
	body.chest_yaw += _keys[1]
	body.lean += _keys[2]
	body.crouch += _keys[3] * (RUNNING if body.feet.walking else 1.0)
	var heap := crew.state == Stokers.WORK or crew.state == Stokers.WATCH
	# Out of the cart where that is beside them, else off the ground.
	var pitch := _keys[8] - (0.0 if heap else 1.25 * deep)
	body.lean += 0.0 if heap else 0.15 * deep
	body.shift.x += 0.16 * deep if heap else 0.0
	body.tool = Transform3D(Basis.from_euler(Vector3(pitch, _keys[7], 0.0)), Vector3(_keys[4], _keys[5], _keys[6]) + Vector3.UP * (0.12 * deep if heap else 0.0))
	if view.glad > 0.0 and view.act >= DONE:
		var up := maxf(0.0, sin(TAU * crew.clock * 0.8)) * float(view.glad)
		body.tool.origin += Vector3(0.0, 0.30 * up, 0.0)
	for k in 2:
		body.grips[k] = 1.0


func _hurl_pose(view: Dictionary, body: CrewBody) -> void:
	var _size := _keys.resize(10)
	CrewBody.keyed(HURLS, view.act, _keys)
	var most := 1.0 - smoothstep(0.2, DONE, view.act)
	body.hips_yaw = lerpf(body.hips_yaw, _keys[0] * (RUNNING if body.feet.walking else 1.0), most)
	body.chest_yaw = lerpf(body.chest_yaw, _keys[1], most)
	body.lean += _keys[2]
	body.crouch += _keys[3] * (RUNNING if body.feet.walking else 1.0)
	body.hands[1] = body.hands[1].lerp(Vector3(_keys[4], _keys[5], _keys[6]), most)
	body.hands[0] = body.hands[0].lerp(Vector3(_keys[7], _keys[8], _keys[9]), most)


# It lies in both hands. Struck, they let go of it: it turns over by itself, comes down beside them, and they take it up again.
func _lay_shovel(view: Dictionary, one: Dictionary, body: CrewBody, delta: float) -> void:
	if view.lies <= 0.0:
		body.lay("Shovel", body.held)
		var held := body.root * body.held
		view.drop = held
		view.shovel = held.basis.get_rotation_quaternion()
		return
	var over: Vector3 = view.over
	var beside := Vector3.UP.cross(over).normalized()
	var flung: Dictionary = one.flung
	var lands: Vector3 = flung.to
	var left := pow(1.0 - minf(1.0, float(view.lies) / ROLLS_S), 2.0)
	var spot: Vector3 = _grounded(lands - beside * 0.35 * float(view.side) + over * 1.25) + Vector3.UP * 0.10
	var flat := Transform3D(Basis(Vector3.UP, atan2(beside.x, beside.z) + 2.5 * left), spot)
	var drop: Transform3D = view.drop
	var at := drop.interpolate_with(flat, 1.0 - left)
	at.origin.y += 1.5 * sin(PI * minf(1.0, float(view.lies) / 0.55))
	var up: float = 1.0 - clampf(one.down / float(crew.row.up_s), 0.0, 1.0)
	at = at.interpolate_with(body.root * body.held, smoothstep(0.45, 0.95, up))
	# Whichever way round it lies, it is not turned over at once.
	var was: Quaternion = view.shovel
	var now := at.basis.get_rotation_quaternion()
	var turn := was.angle_to(now)
	view.shovel = now if turn <= SHOVEL_RATE * delta else was.slerp(now, SHOVEL_RATE * delta / turn)
	at.basis = Basis(view.shovel)
	body.lay("Shovel", body.root.affine_inverse() * at)


# Where the load is, in the crew's metres: on the blade, or in the right hand.
func _load_at(view: Dictionary) -> Vector3:
	var body: CrewBody = view.body
	return body.root * body.place_of("Load").origin


func _show_load(view: Dictionary, body: CrewBody) -> void:
	var coal := body.piece("Load")
	# It shows when the blade or the hand comes up with it.
	coal.visible = view.load > 0.5
	if not coal.visible:
		return
	if body.has_tool:
		var tool := body.held
		body.lay("Load", Transform3D(tool.basis, tool * Vector3(0.0, 0.12, -BLADE_M)))
	else:
		var hand := body.place_of("HandR")
		body.lay("Load", Transform3D(hand.basis, hand * Vector3(0.0, 0.05, -0.20)))


# --- struck ---

# It flies off to the side, tips over as it goes, comes down on its side and rolls out. Then the hands go under the chest, one
# foot under the hips, and it stands.
func _tumble(view: Dictionary, one: Dictionary, delta: float) -> void:
	var body: CrewBody = view.body
	var row: Dictionary = crew.row
	view.lies += delta
	view.act = DONE
	view.load = 0.0
	view.grip = 0.0
	var t: float = view.lies
	var flung: Dictionary = one.flung
	var from: Vector3 = flung.from
	var to: Vector3 = one.at if one.down <= 0.0 else flung.to
	var over: Vector3 = view.over
	var far := (to - from).length()
	# Faster at first than the place it is flung to, then slower and slower.
	var left := pow(1.0 - minf(1.0, t / ROLLS_S), 3.0)
	var at := from.lerp(to, 1.0 - left)
	var ground := _grounded(at)
	var face: float = view.face
	var up: float = 1.0 - clampf(one.down / row.up_s, 0.0, 1.0) if one.down < row.up_s else 0.0
	var axis := Vector3.UP.cross(over).normalized()
	var long := axis * float(view.side)
	# Face down when it has rolled out, after rocking on its round front.
	var rest := Basis(long.cross(Vector3.UP), long, Vector3.UP)
	var rocks := 0.35 * sin((t - ROLLS_S) * 7.0) * exp(-(t - ROLLS_S) * 2.6) if t > ROLLS_S else 0.0
	# On the ground it rolls as far as it goes. In the air it only tips over.
	var touches := pow(1.0 - FLIES_S / ROLLS_S, 3.0)
	var rolls := far * minf(left, touches) / THICK_M + maxf(0.0, FLIES_S - t) * TIPS_RATE
	var turned := Basis(axis, rocks - rolls) * rest
	var stood := Basis(Vector3.UP, face)
	var tips := Basis(axis, minf(t * 7.0, 1.4)) * stood
	var falls := smoothstep(0.0, LIES_DOWN_S, t)
	var rises := smoothstep(0.1, 0.85, up)
	var lying := Basis(tips.get_rotation_quaternion().slerp(turned.get_rotation_quaternion(), falls))
	var turn := Basis(lying.get_rotation_quaternion().slerp(stood.get_rotation_quaternion(), rises))
	var arc := 4.0 * t / FLIES_S * (1.0 - t / FLIES_S) if t < FLIES_S else 0.0
	var hop := 0.13 * sin(PI * (t - FLIES_S) / 0.22) if t > FLIES_S and t < FLIES_S + 0.22 else 0.0
	var low := lerpf(MIDDLE_M, THICK_M, falls)
	var middle := ground + Vector3.UP * (lerpf(low, MIDDLE_M - 0.05 * sin(PI * up), rises) + FLIES_M * arc + hop)
	body.floor_y = ground.y
	body.root = Transform3D(turn, middle - turn * (Vector3.UP * MIDDLE_M))
	_flail(one, body, face, t, up)
	if one.down <= 0.0:
		view.lies = 0.0
		body.loose = 0.0


# Hips take the blow, the chest follows, then the arms, the head comes last.
func _flail(one: Dictionary, body: CrewBody, face: float, t: float, up: float) -> void:
	var limp := 1.0 - smoothstep(ROLLS_S * 0.6, ROLLS_S + 0.3, t)
	# The arms are flung out in the air and held to the chest on the ground.
	var wide := 1.0 - smoothstep(FLIES_S * 0.45, FLIES_S, t)
	var wave := sin(t * 11.0)
	body.quick = 1.5
	body.shift = Vector3.ZERO
	body.hips_yaw = 0.35 * limp * sin(t * 9.0)
	body.chest_yaw = -0.3 * limp * sin(t * 9.0 - 0.8)
	body.lean = (-0.35 * smoothstep(0.03, 0.12, t) + 0.55 * smoothstep(0.12, 0.35, t)) * limp + 0.25 * sin(PI * up)
	body.roll = 0.0
	body.crouch = 0.08 * sin(PI * smoothstep(0.1, 1.0, up))
	body.look_yaw = 0.0
	body.look_roll = 0.0
	body.look_pitch = (0.5 * smoothstep(0.08, 0.2, t) - 0.9 * smoothstep(0.2, 0.45, t)) * limp + 0.45 * smoothstep(0.0, 0.3, up) * (1.0 - smoothstep(0.6, 1.0, up))
	var push := smoothstep(0.0, 0.25, up) * (1.0 - smoothstep(0.55, 0.9, up))
	for k in 2:
		var side := 2.0 * k - 1.0
		body.grips[k] = smoothstep(0.6, 0.95, up) if body.has_tool else 0.0
		var flung := Vector3(side * (0.94 + 0.10 * wave), 0.70 + 0.30 * sin(t * 13.0 + k * 2.0), 0.12 * cos(t * 12.0 + k))
		body.hands[k] = Vector3(side * 0.88, 0.40, -0.50).lerp(flung, wide).lerp(Vector3(side * 0.70, 0.45, -0.75), push)
		body.dangles[k] = Vector3(side * (0.26 + 0.14 * limp), -0.44 + 0.10 * limp * sin(t * 10.0 + k * 2.6), -0.10 * limp * cos(t * 10.0 + k * 2.6))
	# One foot is set under the hips, then the other.
	var stands := smoothstep(0.35, 0.75, up)
	if stands <= 0.0:
		body.loose = 1.0
		body.feet.place(one.at, face, RESTS, crew.ground)
	else:
		body.loose = 1.0 - stands


# A pot in the air, and on the ground the ring it will come down in: it closes as the pot falls.
func _show_pots() -> void:
	var row: Dictionary = crew.row
	var first: CrewBody = _folk[0].body
	var coal: MeshInstance3D = first.piece("Load")
	while _pots.size() < crew.pots.size():
		var pot := MeshInstance3D.new()
		pot.mesh = coal.mesh
		pot.scale = Vector3.ONE * 1.3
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
			var gone: float = row.pots.fly_s - pot.left
			var way := Stokers.on_the_way(pot, row.pots.fly_s)
			_pots[i].position = _left_from.lerp(way, smoothstep(0.0, LEAVES_S, gone)) if gone < LEAVES_S and _left_from.is_finite() else way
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
