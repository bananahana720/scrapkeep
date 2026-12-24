extends "res://src/world/device.gd"


const Altar := preload("res://src/world/ambush_altar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Lean := preload("res://src/core/lean.gd")
const Shoved := preload("res://src/world/shoved.gd")
const ODDS := 0.5
const SPIN := 0.9
const LAND := 0.35
const TURNS := 3.0
# What the ball meets, from the ground up: the box, the post and the dial on it.
const BLOCKS: Array[Dictionary] = [
	{"low": 0.0, "high": 1.84, "half": Vector2(1.22, 1.22)},
	{"low": 1.84, "high": 3.36, "half": Vector2(0.26, 0.26)},
	{"low": 3.36, "high": 5.86, "half": Vector2(1.24, 0.2)},
]
const DIAL_AT := Vector3(0.0, 4.6, 0.0)
# It never goes farther than this from where it was set down, nor up a bank steeper than this.
const MOST_M := 9.0
const STEEP := 0.7
const FEEL_M := 1.3
const ROCKS := 0.07
const RATTLES := 0.34
const NEEDLE_SHAKES := 0.5
const NEEDLE_RATE := 34.0
const NEEDLE_REST := 4.5
# The whole of it is gone when any of it is this near to the lens, and whole again from the second distance on.
const LENS_M := Vector2(4.5, 6.5)

var _hopper: Altar.Hopper
var _signal: SalvageSignal
var stake := 0
var outcome := false
var rolling := false
var last := {}
var _clock := 0.0
var _idle_clock := 0.0
var _needle: Node3D
var _beacon_mat: StandardMaterial3D
var _landed := false
var _needle_rest := 0.0
var _needle_kick := 0.0
var _needle_s := 0.0
var _views: Array[MeshInstance3D] = []
var _faded := 0.0
var _lamp: MeshInstance3D
var _lamp_paint: ShaderMaterial
var _body: Node3D
var _dial: Node3D
var _leans: Array[Lean] = []
# What leans with the box without being a part of it.
var _riders := {}
var _shoved: Shoved
var _home := Vector3.ZERO
var _lid: StaticBody3D

const ModelKit := preload("res://src/world/model_kit.gd")
const MODEL := "res://assets/models/world_one/bet_crate.glb"
const REQUIRED := ["BetHousing", "OddsDial", "OddsNeedle"]


static func parts() -> Array:
	return ModelKit.device_parts(MODEL, REQUIRED)


func _init() -> void:
	family = "bet"


func build() -> void:
	var kit := parts()
	_mount()
	if not kit.is_empty():
		var housing := ModelKit.attach(kit, "BetHousing", _body)
		housing.material_override = Altar.finish(Palette.VERDIGRIS)
		var dial := ModelKit.attach(kit, "OddsDial", _dial)
		dial.position -= DIAL_AT
		dial.material_override = Altar.finish(Palette.BRASS)
		_needle = ModelKit.attach(kit, "OddsNeedle", _dial)
		_needle.position -= DIAL_AT
		_needle.material_override = Altar.finish(Palette.CHARCOAL)
	else:
		_build_greybox()
	_build_status_lantern()
	ClearViewProps.mark(_body)
	_lamp_paint = _lamp.material_override
	_hopper = Altar.Hopper.mount(self, 2.12, 1.38)
	_signal = SalvageSignal.mount(self, Vector3.UP * 7.05, Interactables.row(family).shape, 0.86)
	for rider: Node3D in [_hopper, _signal]:
		_riders[rider] = rider.transform
	_leans = [Lean.new(_body, ROCKS), Lean.new(_dial, RATTLES)]
	_views.assign(find_children("*", "MeshInstance3D", true, false))
	_sync_state_visuals()


func _mount() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_dial = Node3D.new()
	_dial.name = "DialMount"
	_dial.position = DIAL_AT
	_body.add_child(_dial)


func _build_greybox() -> void:
	if not is_instance_valid(_body):
		_mount()
	var verdigris := Altar.finish(Palette.VERDIGRIS)
	var sand := Altar.finish(Palette.SAND)
	var copper := Altar.finish(Palette.COPPER)
	var brass := Altar.finish(Palette.BRASS)
	box(Vector3(2.4, 1.8, 2.4), Vector3.UP * 0.9, verdigris, false, _body)
	box(Vector3(2.55, 0.32, 2.55), Vector3.UP * 1.2, sand, false, _body)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(0.24, 1.86, 0.24), Vector3(sx * 1.18, 0.93, sz * 1.18), brass, false, _body)
	cylinder(0.18, 2.6, Vector3(0.0, 3.1, 0.0), copper, _body)
	var bezel := cylinder(1.32, 0.16, Vector3(0.0, 0.0, -0.02), brass, _dial)
	bezel.rotation.x = PI * 0.5
	var face := cylinder(1.2, 0.12, Vector3.ZERO, sand, _dial)
	face.rotation.x = PI * 0.5
	box(Vector3(1.1, 2.2, 0.06), Vector3(-0.56, 0.0, 0.08), Palette.solid(Palette.ARC, 0.8), false, _dial)
	box(Vector3(1.1, 2.2, 0.06), Vector3(0.56, 0.0, 0.08), Palette.solid(Palette.RUST), false, _dial)
	_needle = Node3D.new()
	_needle.position = Vector3(0.0, 0.0, 0.16)
	_dial.add_child(_needle)
	box(Vector3(0.14, 1.0, 0.05), Vector3(0.0, 0.45, 0.0), Palette.solid(Palette.CHARCOAL), false, _needle)


func _build_status_lantern() -> void:
	_beacon_mat = Palette.solid(Palette.ARC, 1.0)
	_beacon_mat.vertex_color_use_as_albedo = true
	_lamp = MeshInstance3D.new()
	_lamp.name = "BetStatusLantern"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.34
	cyl.height = 0.36
	_lamp.mesh = cyl
	_lamp.material_override = _beacon_mat
	_lamp.position = Vector3(0.0, 2.02, 0.0)
	_body.add_child(_lamp)


func reach_point() -> Vector3:
	return global_position + Vector3.UP * 1.2


func ready_now() -> bool:
	return not spent and not rolling and ctx != null and ctx.run.bonus_cores >= 1


func visual_state() -> String:
	if rolling:
		return "active"
	if spent:
		return "spent_won" if outcome else "spent_lost"
	return "armed" if ready_now() else "cooling"


func gauge() -> float:
	return _clock / (SPIN + LAND) if rolling else 0.0


func terms() -> String:
	var n: int = ctx.run.bonus_cores
	return "%d %s or none" % [n, "core" if n == 1 else "cores"]


func fire() -> bool:
	if _given() != null and id != "":
		_given().take("bet/" + id, ctx.run.bonus_cores)
	return _roll(ctx.run.bonus_cores)


# A bet that was rolling when the run was closed rolls to its end.
func roll_on() -> void:
	var laid: Variant = _given().left_of("bet/" + id) if _given() != null else null
	if not spent and (laid is int or laid is float):
		_roll(int(laid))


func _roll(cores: int) -> bool:
	stake = cores
	outcome = system.luck(id).randf() < ODDS
	rolling = true
	_landed = false
	_clock = 0.0
	_needle_kick = 0.0
	_sync_state_visuals()
	return false


# The needle sweeps TURNS turns and eases onto the middle of the winning half: left
# (mint) for heads, right (rust) for tails.
func tick(delta: float) -> void:
	_idle_clock += delta
	_feel_ball(delta)
	_make_way_for_lens()
	if not rolling:
		_shake_needle(delta)
		_sync_state_visuals()
		return
	_clock += delta
	var rest := PI * 0.5 if outcome else -PI * 0.5
	var t := clampf(_clock / SPIN, 0.0, 1.0)
	_needle_rest = rest
	_needle.rotation.z = rest + TAU * TURNS * (1.0 - t) * (1.0 - t)
	_sync_state_visuals()
	if _clock >= SPIN:
		_hopper.open(_clock - SPIN)
	if not _landed and _clock >= SPIN:
		_landed = true
		system.fired(self)
	if _clock >= SPIN + LAND:
		rolling = false
		_resolve()


# The ball shoves it out of its way and pays nothing for that: no speed, and no bet.
func _feel_ball(delta: float) -> void:
	var player = ctx.get("player") if ctx != null else null
	if player == null or ctx.get("terrain") == null:
		return
	if _shoved == null:
		_home = global_position
		_shoved = Shoved.new(_home, rotation.y, BLOCKS, _may_stand, _ground_at)
	var ball: Vector3 = player.ball_position()
	var velocity: Vector3 = player.state.velocity
	_hold_lid(ball, velocity, delta)
	var share := _shoved.step(delta, ball, velocity)
	if share > 0.0:
		_answer(ball, velocity, share)
	global_position = _shoved.at + Vector3.UP * _shoved.lift
	rotation.y = _shoved.turn
	if _leans.all(func(lean: Lean) -> bool: return lean.still()):
		return
	for lean in _leans:
		lean.step(delta)
	for rider: Node3D in _riders:
		rider.transform = _body.transform * (_riders[rider] as Transform3D)


func _answer(ball: Vector3, velocity: Vector3, share: float) -> void:
	var presentation = ctx.root.get("presentation") if ctx.get("root") != null else null
	if presentation != null and presentation.get("juice") != null:
		presentation.juice.on_prop_kicked(ball.lerp(global_position + Vector3.UP * 0.9, 0.5), "shove", share * Shoved.FULL_SPEED, ["machine"])
	var push := global_basis.inverse() * velocity
	for lean in _leans:
		lean.knock(push, share)
	_needle_kick = NEEDLE_SHAKES * share
	_needle_s = 0.0


func _make_way_for_lens() -> void:
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not is_instance_valid(lens):
		return
	var seen := to_local(lens.global_position)
	var near := INF
	for block in BLOCKS:
		var half: Vector2 = block["half"]
		near = minf(near, seen.distance_to(seen.clamp(Vector3(-half.x, block["low"], -half.y), Vector3(half.x, block["high"], half.y))))
	var fade := snappedf(1.0 - smoothstep(LENS_M.x, LENS_M.y, near), 0.02)
	if fade == _faded:
		return
	_faded = fade
	for view in _views:
		if is_instance_valid(view):
			view.set_instance_shader_parameter("rout_fade", fade)


func _shake_needle(delta: float) -> void:
	if _needle_kick == 0.0:
		return
	_needle_s += delta
	var left := _needle_kick * exp(-NEEDLE_REST * _needle_s) * (Lean.CALM_SHARE if MotionPrefs.reduced_motion else 1.0)
	if left < 0.004:
		_needle_kick = 0.0
		left = 0.0
	_needle.rotation.z = _needle_rest + left * sin(NEEDLE_RATE * _needle_s)


# A lid to land on. It is there only while the ball is above it: from the side the box gives way.
func _hold_lid(ball: Vector3, velocity: Vector3, delta: float) -> void:
	var reach := 4.0 + velocity.length() * delta * 2.0
	var needed := _shoved.over_lid(ball) and Vector2(ball.x - global_position.x, ball.z - global_position.z).length() < reach
	if needed and _lid == null:
		_lid = StaticBody3D.new()
		_lid.name = "Lid"
		var shape := CollisionShape3D.new()
		var slab := BoxShape3D.new()
		slab.size = Vector3(2.44, 0.6, 2.44)
		shape.shape = slab
		shape.position.y = float(BLOCKS[0]["high"]) - 0.3
		_lid.add_child(shape)
		add_child(_lid)
	if _lid != null:
		_lid.collision_layer = 1 if needed else 0


func _ground_at(x: float, z: float) -> float:
	return ctx.terrain.height(x, z)


# Not over an edge, up a bank, into a rock or a wall, or far from its place.
func _may_stand(from: Vector3, to: Vector3) -> bool:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if Vector2(to.x - _home.x, to.z - _home.z).length() > MOST_M:
		return false
	var ahead := to + way.normalized() * FEEL_M
	if absf(_ground_at(ahead.x, ahead.z) - from.y) > STEEP * (way.length() + FEEL_M):
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var room := BoxShape3D.new()
	room.size = Vector3(2.2, 0.7, 2.2)
	query.shape = room
	query.transform = Transform3D(Basis(Vector3.UP, rotation.y), Vector3(to.x, _ground_at(to.x, to.z) + 1.5, to.z))
	query.collision_mask = 1
	if _lid != null:
		query.exclude = [_lid.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func stand_spent() -> void:
	super()
	_signal.finish(false)
	_hopper.settle(false)
	_sync_state_visuals()


func _sync_state_visuals() -> void:
	if not is_instance_valid(_beacon_mat):
		return
	_light_lantern()
	if _lamp_paint:
		_lamp_paint.set_shader_parameter("paint", _beacon_mat.albedo_color)
		_lamp_paint.set_shader_parameter("glow", _beacon_mat.emission)
		_lamp_paint.set_shader_parameter("energy", _beacon_mat.emission_energy_multiplier if _beacon_mat.emission_enabled else 0.0)


func _light_lantern() -> void:
	var calm := MotionPrefs.reduced_motion
	var st := visual_state()
	_signal.available(st == "armed")
	match st:
		"active":
			var wave := 1.0 if calm else 0.5 + 0.5 * sin(_clock * TAU * FlashGuard.rate(2.0))
			_beacon_mat.albedo_color = Palette.AMBER
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(1.5, 1.5 + 0.9 * wave)
		"armed":
			var breathe := 1.0 if calm else 0.75 + 0.25 * sin(_idle_clock * 3.0)
			_beacon_mat.albedo_color = Palette.ARC
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.ARC
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(0.9, 1.2 * breathe)
		"cooling":
			_beacon_mat.albedo_color = Palette.SAND.darkened(0.25)
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = 0.35
		"spent_won":
			_beacon_mat.albedo_color = Palette.ARC
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.ARC
			_beacon_mat.emission_energy_multiplier = 0.75
		_:
			_beacon_mat.albedo_color = Palette.CHARCOAL
			_beacon_mat.emission_enabled = false


func _resolve() -> void:
	var at := reach_point()
	if outcome:
		for i in stake:
			ctx.run.add_core("bet", at)
	else:
		ctx.run.burn_cores()
	spent = true
	_signal.finish(false)
	_hopper.settle(outcome)
	if outcome:
		Altar.spill(self, _hopper.position, ctx)
	_sync_state_visuals()
	last = {"won": outcome, "stake": stake, "cores": ctx.run.bonus_cores}
	ctx.events.bet_resolved.emit(id, outcome, stake, at)
