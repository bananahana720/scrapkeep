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
# The blow ends this far inside the ring that is drawn. The ball is drawn up to a tick behind where it is, and on a slope a
# ball that saw itself outside was hit at the very edge.
const EDGE_M := 0.25
const BLAST_RANGE := 3.5
# Near enough: here it stands and waits for its turn. Running on, it met the ball first and was knocked away unlit.
const STAND_OFF := 3.2
# Nearer than this it steps back while it waits. Three that stood closer held a slow ball fast between their bodies.
const GIVE_WAY_M := 2.9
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
var _pod_player: AnimationPlayer
var _fuse_idle := false
var _armor_pose := Vector4(-1.0, -1.0, -1.0, -1.0)
var _eye_intent := -1.0
var _eye_energy := -1.0
var _plunger_energy := -1.0
var _husk_age := -1.0
var _shoulders: Forge.Assembly
var _plungers: Forge.Assembly
var _rings: Forge.Assembly
var _eyes: Forge.Assembly


func _configure(threat: float) -> void:
	_fuse_idle = false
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
	var rush := to_ball / distance * walk_speed if distance > STAND_OFF else Vector3.ZERO
	if distance < GIVE_WAY_M and distance > 0.01:
		rush = -to_ball / distance * walk_speed
	var room := _waiting_room()
	if room >= PackPressure.WAIT_M:
		var own := WaitingPlaces.toward(self, _ball(), PackPressure.WAIT_M + 0.5, walk_speed)
		if own != Vector3.INF:
			rush = own
	return PackPressure.elbow_room(rush, global_position, target, walk_speed, room)


func _build_crew() -> void:
	radius = BODY_RADIUS
	half_height = BODY_HALF
	_add_capsule(BODY_RADIUS, BODY_HALF * 2.0, Palette.RUST).free()
	_glow = Palette.solid(Palette.AMBER, GLOW_IDLE)
	var model := Splitter.SpecialRig.seat(self, _visual_parent(), BODY, "splitter_piece")
	if model != null:
		_body = model
		_spring = model.get_node("SplitterPiece/SplitterPieceRig")
		var rig := get_node("SpecialRig")
		rig.model_root = model.get_node("SplitterPiece")
		_pod_player = rig.player
		_pod_player.reparent(rig.model_root)
		_pod_player.root_node = _pod_player.get_path_to(_body)
		rig.moment("spawn")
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
	_rings = _hardware(_harness, "PodRings", 6, _ring_mesh)
	_rings.set_instance_shader_parameter(&"inst_emit_color", Palette.SODIUM.srgb_to_linear())
	_rings.set_instance_shader_parameter(&"inst_emit_energy", 0.66)
	_eyes = _hardware(_mask, "PodEyes", 2, _eye_mesh)
	_pose_armor(0.0, 0.0, 0.0)


static func _hardware(parent: Node3D, design: String, count: int, build: Callable) -> Forge.Assembly:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = EnemyModelKit.cached_mesh(design, build)
	batch.instance_count = count
	var part := Forge.Assembly.new(batch)
	part.name = design
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.material_override = EnemyModelKit.shared_archetype_material("pod_hardware", {
		"use_vertex_color": true, "mask_reaction": true, "use_painted_tex": false,
		"metallic": 0.56, "roughness": 0.26, "specular": 0.8,
	})
	parent.add_child(part)
	return part


static func _ring_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Palette.LEDGER.srgb_to_linear())
	Forge.Geo.add_bevel_ring(surface, Vector3.ZERO, 0.18, 0.28, 0.1, 12, 0.025)
	surface.index()
	return surface.commit()


static func _eye_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color(Palette.CHARCOAL.srgb_to_linear(), 0.0))
	Forge.Geo.add_bevel_box(surface, Vector3.ZERO, Vector3(0.44, 0.32, 0.14), 0.05)
	surface.set_color(Palette.SAND.srgb_to_linear())
	Forge.Geo.add_bevel_box(surface, Vector3(0.0, 0.0, 0.08), Vector3(0.36, 0.22, 0.1), 0.04)
	surface.index()
	return surface.commit()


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
	if ring != null and ring.contains(ball) and ((ball - ring.center) * Vector3(1.0, 0.0, 1.0)).length() <= ring.radius - EDGE_M:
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
	var target := slam_pose(_body.transform * pounce, stroke, motion)
	if not _harness.transform.is_equal_approx(target):
		_harness.transform = target
	if _spring != null:
		var local := pounce if stroke <= 0.36 else _body.transform.affine_inverse() * target
		if not _spring.transform.is_equal_approx(local):
			_spring.transform = local
	var pitch := -0.56 * pounce.basis.get_euler().x - 0.31 * recoil
	if not is_equal_approx(_mask.rotation.x, pitch):
		_mask.rotation.x = pitch
	if not is_equal_approx(_mask.position.z, -0.2 * recoil):
		_mask.position.z = -0.2 * recoil
	if stroke == 0.0 and recoil == 0.0 and _armor_pose == Vector4.ZERO and _eye_intent == 0.0 and _plunger_energy == 0.45:
		return
	_pose_armor(stroke, motion, recoil)


func _pose_armor(stroke: float, motion: float, recoil: float) -> void:
	var fire := smoothstep(0.88, 1.0, stroke)
	var charge := smoothstep(0.12, 0.72, stroke) * (1.0 - fire)
	var release := smoothstep(1.035, 1.145, stroke)
	var spring := (release - smoothstep(1.16, 1.42, stroke)) * motion
	var brace := charge * motion
	var press := fire * (1.0 - release) * motion
	var fade := smoothstep(1.04, 1.32, stroke)
	_pose_eyes(smoothstep(0.28, 0.82, stroke) - fade, fade)
	var energy := GLOW_SPENT if spent else FlashGuard.spike(0.45, 0.45 + 2.3 * charge)
	if not is_equal_approx(energy, _plunger_energy):
		_plungers.set_instance_shader_parameter(&"inst_emit_energy", energy)
		_plunger_energy = energy
	var pose := Vector4(brace, press, spring, recoil)
	if _armor_pose.is_equal_approx(pose):
		return
	_armor_pose = pose
	var flare := 0.28 + 0.35 * brace + 2.5 * press + 0.48 * spring
	var lift := 0.72 + 1.02 * brace - 0.36 * press + 0.85 * spring
	var plate := Basis(Vector3.BACK, -0.22 + 0.92 * brace - 0.48 * press + 0.7 * spring + 0.42 * recoil)
	var piston := Basis(Vector3.BACK, -flare) * Basis.from_scale(Vector3(1.0, lift, 1.0))
	var socket := Vector3(0.64 + 0.2 * brace, -0.11 + 0.64 * brace - 0.19 * press + 0.43 * spring, -0.06 + 0.25 * press - 0.23 * recoil)
	var pivot := Vector3(0.29 + 0.41 * press, 0.4 - 0.69 * press, -0.34 + 0.73 * press)
	var pin := Basis(Vector3.RIGHT, PI * 0.5)
	for index in 2:
		var mirror := Basis(Vector3.UP, PI * index)
		var side := Vector3(1 - 2 * index, 1.0, 1.0)
		_shoulders.place(index, Transform3D(mirror * plate, side * socket))
		var shaft := Transform3D(mirror * piston, side * pivot)
		_plungers.place(index, shaft)
		_rings.place(index, Transform3D(pin, side * socket + Vector3.BACK * 0.44))
		_rings.place(index + 2, Transform3D(pin.scaled(Vector3.ONE * 0.76), side * pivot + Vector3.BACK * 0.21))
		_rings.place(index + 4, shaft * Transform3D(Basis.from_scale(Vector3.ONE * 0.79), Vector3.UP * 0.65))


func _pose_eyes(intent: float, fade: float) -> void:
	var light := FlashGuard.spike(1.35, 1.35 + 1.65 * intent)
	var energy := lerpf(light, GLOW_SPENT, fade)
	if not is_equal_approx(energy, _eye_energy):
		_eyes.set_instance_shader_parameter(&"inst_emit_energy", energy)
		_eye_energy = energy
	if is_equal_approx(intent, _eye_intent):
		return
	_eye_intent = intent
	for index in 2:
		var side := Vector3(1 - 2 * index, 1.0, 1.0)
		var brow := Basis(Vector3.BACK, side.x * (0.06 + 0.37 * intent))
		_eyes.place(index, Transform3D(brow * Basis.from_scale(Vector3(1.0, 1.0 - 0.42 * intent, 1.0)), side * Vector3(0.23, 0.07, 1.0)))
	_eyes.set_instance_shader_parameter(&"inst_emit_color", Palette.ICE.lerp(Palette.AMBER, intent).srgb_to_linear())


static func slam_pose(rest: Transform3D, stroke: float, motion: float) -> Transform3D:
	var weight := (smoothstep(0.36, 0.78, stroke) - smoothstep(1.24, 1.68, stroke)) * motion
	if weight <= 0.0:
		return rest
	var drive := smoothstep(0.88, 1.0, stroke)
	var pitch := lerpf(-0.49, 0.53, drive)
	var shape := Vector3(1.04 + 0.22 * drive, 1.18 - 0.4 * drive, 0.96 + 0.1 * drive)
	var shift := Vector3(0.0, 0.38 - 0.61 * drive, -0.23 + 0.55 * drive)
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
	var burn := fuse_progress()
	if _fuse_idle and not spent and burn == 0.0:
		return
	_fuse_idle = not spent and burn == 0.0
	_wind_up(burn)
	if spent:
		var spent_energy := FlashGuard.emit(GLOW_SPENT)
		if not is_equal_approx(_glow.emission_energy_multiplier, spent_energy):
			_glow.emission_energy_multiplier = spent_energy
		return
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	var blink := 1.0 if calm else (0.5 + 0.5 * sin(_t * TAU * FlashGuard.rate(lerpf(3.0, 10.0, burn))))
	var col := Palette.AMBER.lerp(Palette.HAZARD, burn)
	if not _glow.albedo_color.is_equal_approx(col):
		_glow.albedo_color = col
	if not _glow.emission.is_equal_approx(col):
		_glow.emission = col
	var energy := FlashGuard.spike(GLOW_IDLE, lerpf(GLOW_IDLE, GLOW_FUSE, burn * blink))
	if not is_equal_approx(_glow.emission_energy_multiplier, energy):
		_glow.emission_energy_multiplier = energy


func fuse_progress() -> float:
	return clampf(_warn_progress(), 0.0, 1.0) if phase == Phase.WARN and not spent else 0.0


func wind_basis() -> Basis:
	var tele := telegraph()
	var age: float = tele.age if tele != null and is_instance_valid(tele) else _t
	return WindupPoses.windup(WIND_POSE, fuse_progress(), age, EnemyMotion.motion_scale)


func release_basis() -> Basis:
	return WindupPoses.release(WIND_POSE, _husk_age, EnemyMotion.motion_scale)


func _wind_up(burn: float) -> void:
	if _body != null:
		var tilt := release_basis() if spent else wind_basis()
		var target := Transform3D(tilt, Vector3.UP * BODY_HALF * (tilt.y.length() - 1.0))
		if not _body.transform.is_equal_approx(target):
			_body.transform = target
	var speed := 0.0 if spent else 1.0 - burn
	if _pod_player != null and not is_equal_approx(_pod_player.speed_scale, speed):
		_pod_player.speed_scale = speed
