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
var _shoulders: Forge.Assembly
var _plungers: Forge.Assembly


func _configure(threat: float) -> void:
	_landing_age = -1.0
	_husk_age = -1.0
	_crumble = 0.0
	spent = false
	blasts = 0
	if _spring != null:
		_spring.transform = Transform3D.IDENTITY
	if _body != null:
		_body.transform = Transform3D.IDENTITY
		_harness.transform = Transform3D.IDENTITY
		_mask.transform = Transform3D.IDENTITY
		_pose_armor(0.0, 0.0, 0.0)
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
	var model := Splitter.SpecialRig.seat(self, _visual_parent(), BODY, "splitter_piece")
	if model != null:
		_body = model
		_spring = model.get_node("SplitterPiece/SplitterPieceRig")
		_rig = get_node("SpecialRig")
		_rig.model_root = model.get_node("SplitterPiece")
		_rig.player.reparent(_rig.model_root)
		_rig.player.root_node = _rig.player.get_path_to(_body)
		_rig.moment("spawn")
	else:
		_body = Node3D.new()
		_visual_parent().add_child(_body)
	_body.name = "PodBody"
	for part in Splitter.parts(BODY)["meshes"]:
		var mi: MeshInstance3D = model.find_child(part.name, true, false) as MeshInstance3D if model != null else null
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			_body.add_child(mi)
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
	_shoulders = Forge.cluster(_harness, "FuseShoulders", 2, Palette.TURQUOISE)
	_shoulders.set_instance_shader_parameter(&"inst_emit_energy", 0.32)
	_plungers = Forge.cluster(_harness, "FusePlungers", 2, Palette.TURQUOISE)
	_pose_armor(0.0, 0.0, 0.0)


func _fitting_parent() -> Node3D:
	return _harness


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
	if spent:
		_husk_age += delta
	super(delta, tick_dt)
	if not _dead and lod_tier == LodTier.NEAR:
		if _landing_age >= 0.0:
			_landing_age += delta
			if _landing_age >= 0.4:
				_landing_age = -1.0
		if (dropping and is_on_floor()) or (chasing and phase == Phase.WARN and _landing_age < 0.0):
			_landing_age = 0.0
		_pose_harness()
	if not spent or _dead or phase != Phase.ROAM or recovering():
		return
	_crumble += delta
	if _crumble >= CRUMBLE:
		last_damage_source = "fuse"
		_die()


func _pose_harness() -> void:
	var motion := _creature_motion()
	var rush := clampf(Vector2(velocity.x, velocity.z).length() / WALK - velocity.y * 0.12, 0.0, 1.0)
	var pounce := pounce_pose(rush, _landing_age, motion)
	var stroke := 1.0 + _husk_age if spent else fuse_progress()
	var recoil := flash_amount() * motion
	_harness.transform = slam_pose(_body.transform * pounce, stroke, motion)
	if _spring != null:
		_spring.transform = _body.transform.affine_inverse() * _harness.transform
	_mask.rotation.x = -0.56 * pounce.basis.get_euler().x - 0.31 * recoil
	_mask.position.z = -0.2 * recoil
	_pose_armor(stroke, motion, recoil)


func _pose_armor(stroke: float, motion: float, recoil: float) -> void:
	var fire := smoothstep(0.85, 1.0, stroke)
	var charge := smoothstep(0.12, 0.82, stroke) * (1.0 - fire)
	var brace := charge * motion
	var press := fire * (1.0 - smoothstep(1.32, 1.7, stroke)) * motion
	var flare := 0.28 + 0.66 * charge * (0.32 + 0.68 * motion) + 0.81 * fire * motion
	var lift := 0.72 + 0.54 * brace - 0.36 * fire
	var plate := Basis(Vector3.BACK, -0.22 + 0.64 * brace - 0.48 * press + 0.42 * recoil)
	var piston := Basis(Vector3.BACK, -flare) * Basis.from_scale(Vector3(1.0, lift, 1.0))
	var socket := Vector3(0.64 + 0.19 * brace, -0.11 + 0.17 * brace - 0.19 * press, -0.06 + 0.25 * press - 0.23 * recoil)
	for index in 2:
		var mirror := Basis(Vector3.UP, PI * index)
		var side := Vector3(1 - 2 * index, 1.0, 1.0)
		_shoulders.place(index, Transform3D(mirror * plate, side * socket))
		_plungers.place(index, Transform3D(mirror * piston, side * Vector3(0.29, 0.4, -0.34)))
	_plungers.set_instance_shader_parameter(&"inst_emit_energy", GLOW_SPENT if spent else FlashGuard.spike(0.45, 0.45 + 2.3 * charge))


static func slam_pose(rest: Transform3D, stroke: float, motion: float) -> Transform3D:
	var weight := (smoothstep(0.36, 0.78, stroke) - smoothstep(1.24, 1.68, stroke)) * motion
	if weight <= 0.0:
		return rest
	var drive := smoothstep(0.85, 1.0, stroke)
	var pitch := lerpf(-0.49, 0.53, drive)
	var shape := Vector3(1.04 + 0.22 * drive, 1.18 - 0.4 * drive, 0.96 + 0.1 * drive)
	var shift := Vector3(0.0, 0.14 - 0.37 * drive, -0.23 + 0.55 * drive)
	return rest.interpolate_with(Transform3D(Basis(Vector3.RIGHT, pitch) * Basis.from_scale(shape), shift), weight)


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
		return
	var burn := fuse_progress()
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	var blink := 1.0 if calm else (0.5 + 0.5 * sin(_t * TAU * FlashGuard.rate(lerpf(3.0, 10.0, burn))))
	var col := Palette.AMBER.lerp(Palette.HAZARD, burn)
	_glow.albedo_color = col
	_glow.emission = col
	_glow.emission_energy_multiplier = FlashGuard.spike(GLOW_IDLE, lerpf(GLOW_IDLE, GLOW_FUSE, burn * blink))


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
		else:
			_body.basis = wind_basis()
		_body.position = Vector3(0.0, -BODY_HALF * (1.0 - _body.basis.y.length()), 0.0)
	if _rig != null:
		_rig.player.speed_scale = 0.0 if spent else 1.0 - fuse_progress()
