extends "res://src/dev/ground_yard.gd"
# The cart crew in grey cubes on a flat corner and on a slope of the round: `agent-play.mjs start --ground stokers`. Key 0
# starts the lane again, 9 is the next lane, 7 the next seed. The cubes are dressed here, what they do is world/stokers.gd.

const CrewDefs := preload("res://src/world/crew_defs.gd")
const Stokers := preload("res://src/world/stokers.gd")

const FLAT := Vector2(660, -660)
const SLOPE := Vector2(-200, 240)
# Where the crew works, which way the cart's line runs, and where the ball comes from: metres off, degrees round from the
# cart's line, speed. On the flat corner the line is as long as the top yard's, on the slope it runs straight down.
const LANES := [
	{"say": "flat, in front, 15", "at": FLAT, "far": 60.0, "round_deg": 0.0, "speed": 15.0},
	{"say": "flat, from the side, 25", "at": FLAT, "far": 80.0, "round_deg": 90.0, "speed": 25.0},
	{"say": "flat, in front, 40", "at": FLAT, "far": 95.0, "round_deg": 0.0, "speed": 40.0},
	{"say": "slope, the cart comes down at you, 15", "at": SLOPE, "far": 70.0, "round_deg": 0.0, "speed": 15.0},
	{"say": "slope, down onto them, 25", "at": SLOPE, "far": 70.0, "round_deg": 180.0, "speed": 25.0},
]
const SLOPE_LINE_M := 68.0
const BRONZE := Color(0.62, 0.42, 0.18)
const COAL := Color(1.0, 0.36, 0.08)
const RED := Color("#ff3420")
const RUMBLE_EVERY_S := 0.9
# A column over the coals, higher than a ball that hides the cart from the camera behind it. It leans when they push, and
# is torn back low, with sparks from the wheels, when the cart comes at somebody.
const SMOKE := Color(0.66, 0.50, 0.40, 0.55)
const SMOKE_UP := 8.0
const TORN := 1.7
const EMBER := Color(1.0, 0.72, 0.30)

var crew: Stokers
var seed_value := 1
var _folk: Array[Dictionary] = []
var _cart: Node3D
var _marks: Array[Node3D] = []
var _pots: Array[Node3D] = []
var _burning: Array[Node3D] = []
var _shown_fires: Array = []
var _rng := RandomNumberGenerator.new()
var _rumble_in := 0.0
var _was_heat := 0.0
var _smoke: GPUParticles3D
var _embers: GPUParticles3D
var _wheels: GPUParticles3D


func _lay() -> Array:
	name = "round"
	var rows := super()
	starts = LANES.map(func(_lane): return [Vector3.ZERO, Vector3.FORWARD])
	_rides = LANES.map(func(_lane): return [])
	return rows


func _next_ground() -> void:
	pass


func _tell(what: String) -> void:
	print("[crew] ", what)


func _new_crew() -> void:
	if crew != null:
		crew.reset()
		crew.queue_free()
	var row: Dictionary = LANES[lane]
	var way := Vector3(0, 0, -1)
	var mid := Vector3(row.at.x, 0, row.at.y)
	crew = Stokers.new()
	add_child(crew)
	var yard: Dictionary = CrewDefs.PLACES.top_yard
	var half: float = 0.5 * (SLOPE_LINE_M if row.at == SLOPE else yard.from.distance_to(yard.to))
	crew.setup(game.player, works, yard.crew, height, _grounded(mid - way * half), _grounded(mid + way * half), seed_value)
	_rng.seed = seed_value
	crew.braced.connect(func():
		_tell("BEHIND THE CART")
		_hear(crew.to_global(crew.cart_at), 2.0, 1.1, "guard_creak"))
	crew.wound_up.connect(func(who, _to): _hear(crew.to_global(crew.folk[who].at), 2.0, 1.4, "crater_hold"))
	crew.thrown.connect(func(who, from, _to, _s):
		_tell("pot from %d" % who)
		_hear(crew.to_global(from), 2.0, 1.2, "smash_whistle"))
	crew.landed.connect(func(at):
		_hear(crew.to_global(at), 4.0, 1.2, "destructible_masonry")
		_dust(crew.to_global(at), 14, 6.0, Vector3.UP, 70.0))
	crew.tipped.connect(_on_tipped)
	crew.ran_away.connect(func():
		_tell("THE CART GETS AWAY")
		_hear(crew.to_global(crew.cart_at), 4.0, 1.3, "guard_creak"))
	crew.righted.connect(func(): _hear(crew.to_global(crew.cart_at), 3.0, 0.8, "clank"))
	crew.shoved.connect(func(side): _tell("SHOVED %d" % side))
	crew.knocked_over.connect(_on_over)
	_dress()


func _grounded(at: Vector3) -> Vector3:
	return Vector3(at.x, height(at.x, at.z), at.z)


func place() -> void:
	works.reset()
	_flight = {}
	_new_crew()
	var row: Dictionary = LANES[lane]
	var from := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(row.round_deg)) * float(row.far)
	# The cart starts at the middle of its line and heads for the ball or away from it, as the seed says.
	var spot := _grounded(crew.cart_at + from) + Vector3.UP * (Tuning.RADIUS + 0.1)
	var way := Vector3(-from.x, 0.0, -from.z).normalized()
	game.player.reset_to(to_global(spot), way * row.speed)
	game.camera.yaw = atan2(-way.x, -way.z)
	game.camera.pitch = -0.16
	_tell("lane %d, seed %d: %s" % [lane, seed_value, row.say])


func _physics_process(delta: float) -> void:
	super(delta)
	if works == null or crew == null:
		return
	var down := Input.is_physical_key_pressed(KEY_7)
	if down and not _was.get(KEY_7, false):
		seed_value += 1
		place()
	_was[KEY_7] = down
	crew.step(delta)
	if works.glow.value > 0.3 and _was_heat <= 0.3:
		_tell("GLOWING")
	_was_heat = works.glow.value


# --- cubes ---

func _box(size: Vector3, at: Vector3, colour: Color, glow := 0.0) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	out.mesh = mesh
	out.position = at
	out.material_override = _paint(colour, glow)
	return out


func _dress() -> void:
	for old in _folk.map(func(one): return one.root) + _marks + _pots + _burning + ([_cart] if _cart != null else []):
		old.queue_free()
	_folk.clear()
	_marks.clear()
	_pots.clear()
	_burning.clear()
	_shown_fires.clear()
	var row: Dictionary = CrewDefs.STOKERS
	for i in int(row.count):
		var root := Node3D.new()
		var body := Node3D.new()
		root.add_child(body)
		var clay := CLAY.lightened(_rng.randf_range(0.0, 0.2))
		body.add_child(_box(Vector3(row.wide, 1.05, 1.3), Vector3(0, 0.75, 0), clay, 0.10))
		# The hopper: coals glow in the belly.
		body.add_child(_box(Vector3(0.9, 0.5, 0.1), Vector3(0, 0.8, -0.66), COAL, 1.8))
		body.add_child(_box(Vector3(0.6, 0.42, 0.6), Vector3(0, 1.55, 0), clay.darkened(0.15), 0.12))
		var arm := Node3D.new()
		arm.position = Vector3(0.75, 1.2, 0)
		arm.add_child(_box(Vector3(0.24, 0.24, 1.0), Vector3(0, 0, -0.5), clay, 0.1))
		var pot := _box(Vector3(0.55, 0.55, 0.55), Vector3(0, 0.3, -1.0), COAL, 2.4)
		pot.visible = false
		arm.add_child(pot)
		body.add_child(arm)
		add_child(root)
		_folk.append({"root": root, "body": body, "arm": arm, "pot": pot, "phase": _rng.randf_range(0.0, TAU), "over": Vector3.FORWARD, "fell": 0.0})
	_cart = Node3D.new()
	var size: Array = row.cart.size
	_cart.add_child(_box(Vector3(size[0], 1.2, size[2]), Vector3(0, 1.1, 0), BRONZE.darkened(0.2), 0.1))
	_cart.add_child(_box(Vector3(size[0] * 0.85, 0.3, size[2] * 0.9), Vector3(0, 1.75, 0), COAL, 1.6))
	for x in [-1, 1]:
		for z in [-1, 1]:
			_cart.add_child(_box(Vector3(0.25, 0.9, 0.9), Vector3(x * size[0] * 0.5, 0.45, z * size[2] * 0.32), BRONZE, 0.12))
	add_child(_cart)
	if _smoke != null:
		return
	_smoke = _cloud(150, 2.6, Vector2(3.6, 3.6), SMOKE, Color(SMOKE.darkened(0.4), 0.0))
	_embers = _bright(_cloud(90, 2.0, Vector2(0.34, 0.34), EMBER, Color(COAL, 0.0)))
	_wheels = _bright(_cloud(60, 0.5, Vector2(0.22, 0.22), EMBER, Color(COAL, 0.0)))
	for rising: GPUParticles3D in [_smoke, _embers, _wheels]:
		rising.local_coords = false
		rising.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
		var way: ParticleProcessMaterial = rising.process_material
		way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		way.emission_sphere_radius = 0.7 if rising != _wheels else 1.2
		way.spread = 7.0 if rising != _wheels else 22.0
		way.gravity = Vector3(0, 0.6, 0) if rising != _wheels else Vector3(0, -9, 0)
		add_child(rising)


# Sparks stay seen from close by, they never cover the picture.
static func _bright(sparks: GPUParticles3D) -> GPUParticles3D:
	var look: StandardMaterial3D = sparks.draw_pass_1.surface_get_material(0)
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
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
	super(delta)
	if works == null or crew == null or _cart == null:
		return
	var ahead := _grounded(crew.cart_at + crew.cart_way * 1.5) - _grounded(crew.cart_at - crew.cart_way * 1.5)
	var frame := Basis.looking_at(ahead.normalized(), Vector3.UP)
	_cart.transform = Transform3D(frame * Basis(Vector3.BACK, -PI * 0.5 * ease(crew.tip, 2.0)), crew.cart_at + Vector3.UP * 0.9 * crew.tip)
	for i in _folk.size():
		_step_one(_folk[i], crew.folk[i], delta)
	_step_smoke()
	_show_pots()
	_show_fires()
	_rumble_in -= delta
	if _rumble_in <= 0.0 and crew.state != Stokers.TIPPED:
		_rumble_in = RUMBLE_EVERY_S * (1.0 if crew.state == Stokers.WORK else 0.5)
		_hear(crew.to_global(crew.cart_at), -4.0 + (0.0 if crew.state == Stokers.WORK else 5.0), 1.0, "ride_rolling_metal")


func _step_one(view: Dictionary, one: Dictionary, delta: float) -> void:
	view.root.transform = Transform3D(Basis.looking_at(one.way, Vector3.UP), one.at)
	view.phase += delta * one.speed * 1.6
	var row: Dictionary = CrewDefs.STOKERS
	if one.down > 0.0:
		view.fell = move_toward(view.fell, 1.0 if one.down > row.up_s else 0.0, delta / (0.22 if one.down > row.up_s else row.up_s))
	else:
		view.fell = move_toward(view.fell, 0.0, delta / 0.2)
	var axis: Vector3 = (view.root.basis.inverse() * Vector3.UP.cross(view.over)).normalized()
	view.body.basis = Basis(axis, PI * 0.5 * view.fell) * Basis(Vector3.BACK, sin(view.phase) * 0.13 * minf(1.0, one.speed / 4.0))
	view.body.position.y = absf(sin(view.phase)) * 0.14 * minf(1.0, one.speed / 4.0) + 0.5 * view.fell
	var up: float = 1.0 - one.winds / row.pots.wind_s if one.winds > 0.0 else 0.0
	view.arm.rotation.x = lerpf(0.0, 2.2, up)
	view.pot.visible = one.winds > 0.0


# A pot in the air, and on the ground the ring it will come down in: it closes as the pot falls.
func _show_pots() -> void:
	var row: Dictionary = CrewDefs.STOKERS
	while _pots.size() < crew.pots.size():
		var pot := _box(Vector3(0.7, 0.7, 0.7), Vector3.ZERO, COAL, 2.6)
		add_child(pot)
		_pots.append(pot)
		var mark := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.92
		ring.outer_radius = 1.0
		ring.rings = 24
		mark.mesh = ring
		mark.material_override = _paint(RED, 1.6)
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
		if not crew.fires.any(func(fire): return is_same(fire.built, _shown_fires[i])):
			_burning[i].queue_free()
			_burning.remove_at(i)
			_shown_fires.remove_at(i)
	for fire in crew.fires:
		if _shown_fires.any(func(known): return is_same(known, fire.built)):
			continue
		var bed := _box(Vector3(fire.size.x, 0.14, fire.size.z), Vector3.ZERO, FIRE, 1.8)
		bed.add_child(_flames(fire.size, false))
		add_child(bed)
		bed.transform = Transform3D(Basis.looking_at(-fire.way, Vector3.UP), fire.at + Vector3.UP * 0.08)
		_burning.append(bed)
		_shown_fires.append(fire.built)


func _on_tipped(at: Vector3, _way: Vector3, closing: float) -> void:
	_tell("TIPPED, closing %.0f, ball %.0f" % [closing, game.player.state.velocity.length()])
	_hear(crew.to_global(at), 6.0, 0.9, "pins_crash")
	_dust(crew.to_global(at), 40, 9.0, Vector3.UP, 80.0)
	if closing > 0.0:
		game.camera.shake(0.3, 0.3)


func _on_over(who: int, velocity: Vector3) -> void:
	_tell("%d goes over at %.0f" % [who, velocity.length()])
	_folk[who].over = Vector3(velocity.x, 0.0, velocity.z).normalized()
	_hear(crew.to_global(crew.folk[who].at), 4.0, [0.9, 1.0, 1.15, 1.3][who], "bay_bell_ring")
