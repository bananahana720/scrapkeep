extends "res://src/combat/creature_counter.gd"

const Splitter := preload("res://src/combat/splitter.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const BODY := "res://assets/models/world_one/enemy_splitter_piece.glb"
const WIND_POSE := "e03_leap_spread"

const HP := 40.0
const WEIGHT := 0.6
const BODY_RADIUS := 0.6
const BODY_HALF := 0.9
const WALK := 10.0
const BLAST_RADIUS := 4.5
const BLAST_RANGE := 3.5
const BLAST_DAMAGE := 12.0
const BLAST_SHOVE := 8.0
const FUSE := 1.0
const GLOW_IDLE := 1.0
const GLOW_FUSE := 5.0
const GLOW_SPENT := 0.1
const CRUMBLE := 0.15

var blasts := 0
var spent := false
var _crumble := 0.0
var _ring_had_ball := false
var _glow: StandardMaterial3D
var _body: Node3D
var _spring: Node3D
var _mask: Forge.Assembly
var _harness: Node3D
var _landing_age := -1.0
var _rig: Node
var _husk_age := -1.0
var _fuse_collar: MeshInstance3D
var _fuse_collar_mat: StandardMaterial3D
var _fuse_spin := 0.0


func _configure(threat: float) -> void:
	_landing_age = -1.0
	if _spring != null:
		_spring.transform = Transform3D.IDENTITY
		_mask.rotation.x = 0.0
		_harness.transform = _body.transform
	_set_health(HP * threat)
	scrap_value = 1
	weight = WEIGHT
	walk_speed = WALK
	keep_near = 0.0
	keep_far = 0.0
	attack_range = BLAST_RANGE
	warn_seconds = FUSE
	live_seconds = 0.05
	rest_seconds = 2.6
	first_rest = 0.5


func _roam(to_ball: Vector3) -> Vector3:
	if spent:
		return Vector3.ZERO
	var distance := to_ball.length()
	return to_ball / distance * walk_speed if distance > 0.5 else Vector3.ZERO


func _build_crew() -> void:
	radius = BODY_RADIUS
	half_height = BODY_HALF
	_add_capsule(BODY_RADIUS, BODY_HALF * 2.0, Palette.RUST).free()
	_glow = Palette.solid(Palette.AMBER, GLOW_IDLE)
	_body = Node3D.new()
	_body.name = "PodBody"
	_visual_parent().add_child(_body)
	_spring = Node3D.new()
	_spring.name = "PodSpring"
	_body.add_child(_spring)
	var model := Splitter.SpecialRig.seat(self, _spring, BODY, "splitter_piece")
	if model != null:
		_rig = get_node_or_null("SpecialRig")
		_rig.moment("spawn")
	for part in Splitter.parts(BODY)["meshes"]:
		var mi: MeshInstance3D = model.find_child(part.name, true, false) as MeshInstance3D if model != null else null
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			_spring.add_child(mi)
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material if part.paint else _glow)
		if part.paint:
			_crew = mi
	_base_color = Color.WHITE
	_material.albedo_color = _base_color
	_material.vertex_color_use_as_albedo = true
	_harness = Node3D.new()
	_harness.name = "FuseHarness"
	_visual_parent().add_child(_harness)
	_mask = Forge.cluster(_harness, "FuseMask", 1, Palette.ICE)
	_mask.place(0, Transform3D.IDENTITY)
	var mantle := Forge.cluster(_harness, "FuseMantle", 1, Palette.TURQUOISE)
	mantle.set_instance_shader_parameter(&"inst_emit_energy", 0.18)
	mantle.place(0, Transform3D.IDENTITY)
	_fuse_collar = MeshInstance3D.new()
	_fuse_collar.name = "FuseCollar"
	_fuse_collar.mesh = CraftGeo.bevel_ring(BODY_RADIUS * 1.15, 0.14, 0.10, 16)
	_fuse_collar_mat = Palette.solid(Palette.AMBER, GLOW_IDLE, false)
	_fuse_collar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fuse_collar.material_override = _fuse_collar_mat
	_fuse_collar.position = Vector3(0.0, BODY_HALF * 0.45, 0.0)
	_fuse_collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_harness.add_child(_fuse_collar)


func _fitting_parent() -> Node3D:
	return _harness


func fuse_collar_scale() -> float:
	return _fuse_collar.scale.x if _fuse_collar != null else 1.0


func _commit(to_ball: Vector3) -> Node3D:
	_facing(to_ball)
	var ring := _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, BLAST_RADIUS, 2.2, Palette.HAZARD, true))
	_ring_had_ball = ring != null and ring.contains(_real_ball())
	return ring


func _go_live() -> void:
	blasts += 1
	var ring := telegraph()
	var ball := _real_ball()
	if ring != null and ring.contains(ball):
		var out: Vector3 = ball - global_position
		out.y = 0.0
		var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
		hit_player.emit(BLAST_DAMAGE, dir * BLAST_SHOVE + Vector3.UP * 3.0)
	elif ring != null and _ring_had_ball and fleet != null:
		fleet.discover("fuse_pod", ball)
	spent = true
	_husk_age = 0.0
	scrap_value = 0


func _wants_attack(to_ball: Vector3) -> bool:
	return not spent and super(to_ball)


func _step_counter(delta: float, tick_dt: float) -> void:
	var dropping := velocity.y < -1.5
	var chasing := phase == Phase.ROAM
	super(delta, tick_dt)
	if not _dead and lod_tier == LodTier.NEAR:
		if _landing_age >= 0.0:
			_landing_age += delta
			if _landing_age >= 0.4:
				_landing_age = -1.0
		if (dropping and is_on_floor()) or (chasing and phase == Phase.WARN and _landing_age < 0.0):
			_landing_age = 0.0
		var rush := clampf(Vector2(velocity.x, velocity.z).length() / WALK - velocity.y * 0.12, 0.0, 1.0)
		_spring.transform = pounce_pose(rush, _landing_age, _creature_motion())
		_harness.transform = _body.transform * _spring.transform
		_mask.rotation.x = -0.56 * _spring.rotation.x
	if not spent or _dead or phase != Phase.ROAM or recovering():
		return
	_crumble += delta
	if _crumble >= CRUMBLE:
		last_damage_source = "fuse"
		_die()


static func pounce_pose(rush: float, landing_age: float, motion: float) -> Transform3D:
	var contact := landing_age >= 0.0 and landing_age < 0.4
	var brake := smoothstep(0.0, 0.08, landing_age) if contact else 0.0
	var return_up := smoothstep(0.09, 0.23, landing_age) if contact else 0.0
	var settle := smoothstep(0.23, 0.4, landing_age) if contact else 1.0
	var lead := lerpf(1.0 - brake, rush, settle) * motion
	var compress := (brake - return_up) * motion
	var rebound := (return_up - settle) * motion if contact else 0.0
	var pitch := 0.54 * lead + 0.22 * compress - 0.23 * rebound
	var height := 1.0 + 0.1 * lead - 0.34 * compress + 0.17 * rebound
	var shape := Vector3(1.0 + 0.23 * compress, height, 1.0 + 0.22 * lead - 0.11 * rebound)
	var offset := Vector3(0.0, BODY_HALF * (height - 1.0), 0.28 * lead + 0.17 * compress - 0.09 * rebound)
	return Transform3D(Basis(Vector3.RIGHT, pitch) * Basis.from_scale(shape), offset)


func _pose() -> void:
	if _glow == null:
		return
	_wind_up()
	if spent:
		_glow.emission_energy_multiplier = GLOW_SPENT
		if _fuse_collar != null:
			_fuse_collar.visible = false
		return
	var burn := clampf(_warn_progress(), 0.0, 1.0) if phase == Phase.WARN else 0.0
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	var blink := 1.0 if calm else (0.5 + 0.5 * sin(_t * TAU * FlashGuard.rate(lerpf(3.0, 10.0, burn))))
	var col := Palette.AMBER.lerp(Palette.HAZARD, burn)
	_glow.albedo_color = col
	_glow.emission = col
	_glow.emission_energy_multiplier = FlashGuard.spike(GLOW_IDLE, lerpf(GLOW_IDLE, GLOW_FUSE, burn * blink))
	if is_instance_valid(_fuse_collar) and _fuse_collar_mat != null:
		_fuse_collar.visible = true
		var dt := get_physics_process_delta_time()
		if not calm:
			_fuse_spin += dt * lerpf(1.6, 12.0, burn)
			_fuse_collar.rotation.y = _fuse_spin
		var swell := 1.0 + burn * (0.35 if calm else (0.55 + 0.25 * blink))
		_fuse_collar.scale = Vector3(swell, 1.0 + burn * 0.4, swell)
		_fuse_collar_mat.albedo_color = col
		_fuse_collar_mat.emission = col
		_fuse_collar_mat.emission_energy_multiplier = FlashGuard.spike(GLOW_IDLE, lerpf(GLOW_IDLE, GLOW_FUSE, burn))


func fuse_progress() -> float:
	return clampf(_warn_progress(), 0.0, 1.0) if phase == Phase.WARN and not spent else 0.0


func wind_basis() -> Basis:
	var tele := telegraph()
	var age: float = tele.age if tele != null and is_instance_valid(tele) else _t
	return WindupPoses.windup(WIND_POSE, fuse_progress(), age, EnemyMotion.motion_scale)


func release_basis() -> Basis:
	return WindupPoses.release(WIND_POSE, _husk_age, EnemyMotion.motion_scale)


func _wind_up() -> void:
	if _body != null:
		if spent:
			_body.basis = release_basis()
			_husk_age += get_physics_process_delta_time()
		else:
			_body.basis = wind_basis()
		_body.position = Vector3(0.0, -BODY_HALF * (1.0 - _body.basis.y.length()), 0.0)
	if _rig != null:
		_rig.player.speed_scale = 0.0 if spent else 1.0 - fuse_progress()
