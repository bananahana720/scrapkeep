extends "res://src/combat/creature_counter.gd"

const LoosePaint := preload("res://src/core/loose_paint.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const FloorRule := preload("res://src/combat/floor_rule.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const HP := 60.0
const BODY_PATH := "res://assets/models/world_two/enemy_prop_crew.glb"
const ROOF_RADIUS := 3.3
const ROOF_HEIGHT := 3.3
const CANOPY_CENTRE := Vector3(0.0, 0.0, -1.3)
const ROOF_WARN := 1.0
const ROOF_DAMAGE := 120.0
const ROOF_BALL_DAMAGE := 12.0
const ROOF_SHOVE := Vector3(0.0, 4.0, 0.0)
const GATHER_M := 22.0
const SETTLE_M := 2.5
const WALK := 3.4
const PROP_OFFSET := Vector3(0.75, 0.0, 0.35)

const JACK_RANGE := 11.0
const JACK_RADIUS := 5.5
const JACK_WARN := 0.9
const JACK_LIVE := 0.30
const JACK_REST := 3.5
const JACK_DAMAGE := 9.0
const JACK_POP := 6.0
const JACK_SHOVE := 4.0
const STALL_TRIGGER_S := 0.35
const WALL_RAM_COLLAPSE_MULT := 2.0
const WALL_RAM_RADIUS_MULT := 1.35

var prop_up := true
var drops := 0
var jack_hammers := 0
var wall_ram_collapses := 0
var last_collapse_mult := 1.0
var jack_primed := false
var last_fall: Node3D
var _threat := 1.0
var _stall_s := 0.0
var _prop: Node3D
var _roof: Node3D
var _prop_from_glb := false
var _prop_rest := Vector3.ZERO
var _roof_rest := Vector3.ZERO
var _pose_clock := 0.0


func _configure(threat: float) -> void:
	hurry_speed = HURRY
	_threat = threat
	_set_health(HP * threat)
	scrap_value = 5
	weight = 1.3
	walk_speed = WALK
	keep_near = 6.0
	keep_far = 16.0
	attack_range = 0.0
	warn_seconds = ROOF_WARN
	interruptible = false


func _build_tool() -> void:
	var presence := FoleyAudio.player("prop_crew_presence", self)
	if presence != null:
		presence.autoplay = true
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		_roof = Node3D.new()
		_roof.name = "ShoredRoof"
		add_child(_roof)
		return
	var parts := _parts()
	if not parts.is_empty():
		_build_body(parts)
		return
	_prop = _cylinder(0.22, ROOF_HEIGHT, Palette.SANDSTONE, PROP_OFFSET + Vector3(0.0, ROOF_HEIGHT * 0.5 - CREW_HALF, 0.0))
	if _prop is MeshInstance3D and (_prop as MeshInstance3D).material_override is StandardMaterial3D:
		Palette.surface_grain((_prop as MeshInstance3D).material_override as StandardMaterial3D)
	_prop_rest = _prop.position
	_roof = _build_roof()
	_roof_rest = _roof.position
	add_child(_roof)


func telegraph() -> Node3D:
	var tele := super.telegraph()
	if tele != null:
		return tele
	if is_instance_valid(last_fall) and last_fall.hazard != null and is_instance_valid(last_fall.hazard) and not last_fall.hazard.is_done():
		return last_fall.hazard
	return null


func flash() -> void:
	if _dead:
		return
	super.flash()


func _die() -> void:
	if is_instance_valid(last_fall) and not last_fall.is_queued_for_deletion():
		# It stays where it fell: its parts and the throw of a ram start from there for some ticks yet.
		_leave_combat()
		shed_shell()
		died.emit(global_position, scrap_value)
		visible = false
		set_physics_process(false)
		set_process(false)
		if not last_fall.tree_exited.is_connected(queue_free):
			last_fall.tree_exited.connect(queue_free, CONNECT_ONE_SHOT)
		return
	super._die()


func _build_body(parts: Dictionary) -> void:
	_crew.free()
	_crew = null
	_base_color = Color.WHITE
	_material.albedo_color = _base_color
	EnemyModelKit.enamel_trim(_material, Palette.BRASS)
	_material.vertex_color_use_as_albedo = true
	var centre: Vector3 = parts.sockets.get("canopy_centre", CANOPY_CENTRE - Vector3(0.0, CREW_HALF, 0.0))
	_roof = Node3D.new()
	_roof.name = "ShoredRoof"
	_roof.position = Vector3(centre.x, centre.y + ROOF_HEIGHT, centre.z)
	_roof_rest = _roof.position
	add_child(_roof)
	for part in parts.meshes:
		var mi := MeshInstance3D.new()
		mi.name = part.name
		mi.mesh = part.mesh
		mi.transform = part.xform
		if part.flash >= 0:
			mi.set_surface_override_material(part.flash, _material)
		if part.name == "PropCanopy":
			mi.transform.origin -= _roof.position
			_roof.add_child(mi)
			continue
		_visual_parent().add_child(mi)
		if part.name == "PropShore":
			_prop = mi
			_prop_rest = mi.position
			_prop_from_glb = true


static func warm_model() -> void:
	_parts()


static func _finish(slot: String) -> StandardMaterial3D:
	var paint := EnemyModelKit.painted_material(
		0.45 if slot == "working_tool" else 0.0,
		0.5 if slot == "working_tool" else (0.9 if slot == "part_state" else 0.82))
	if slot == "part_state":
		paint.albedo_color = Color("66513e")
	return paint


static func _parts() -> Dictionary:
	return EnemyModelKit.parts_with_sockets(BODY_PATH, "prop_crew", ["canopy_centre", "prop_hit", "crew_head"], {
		"finish": _finish,
	})


func _build_roof() -> Node3D:
	var roof := Node3D.new()
	roof.name = "ShoredRoof"
	roof.position = CANOPY_CENTRE + Vector3(0.0, ROOF_HEIGHT - CREW_HALF, 0.0)
	var span := ROOF_RADIUS * 1.6
	for side in [-1.0, 1.0]:
		var beam_z := _box(Vector3(span, 0.3, 0.4), Palette.SANDSTONE.darkened(0.2), Vector3(0.0, 0.0, side * span * 0.5), 0.0, roof)
		Palette.surface_grain(beam_z.material_override as StandardMaterial3D)
		var beam_x := _box(Vector3(0.4, 0.3, span), Palette.SANDSTONE.darkened(0.2), Vector3(side * span * 0.5, 0.0, 0.0), 0.0, roof)
		Palette.surface_grain(beam_x.material_override as StandardMaterial3D)
	var plate_m := _box(Vector3(span * 0.7, 0.12, span * 0.7), Palette.SLATE.darkened(0.35), Vector3(0.0, 0.18, 0.0), 0.0, roof)
	Palette.surface_grain(plate_m.material_override as StandardMaterial3D)
	for i in 3:
		var band := _box(Vector3(span * 0.6, 0.02, 0.08), Palette.HAZARD, Vector3(0.0, 0.25, (i - 1) * span * 0.2), 0.6, roof)
		Palette.surface_grain(band.material_override as StandardMaterial3D)
	return roof


func _wants_attack(to_ball: Vector3) -> bool:
	var player = _player()
	if player == null or not FloorRule.on_floor(player.state) or player.speed_tier() >= SpeedTier.CRUISE:
		return false
	if to_ball.length() > JACK_RANGE:
		return false
	return jack_primed or _stall_s >= STALL_TRIGGER_S


func _commit(_to_ball: Vector3) -> Node3D:
	jack_primed = false
	_stall_s = 0.0
	warn_seconds = JACK_WARN
	live_seconds = JACK_LIVE
	rest_seconds = JACK_REST
	return _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, grown(JACK_RADIUS), 2.5, Palette.HAZARD, true))


func _go_live() -> void:
	jack_hammers += 1
	var ring := telegraph()
	if ring == null:
		return
	var player = _player()
	var ball := _real_ball()
	if player == null or not FloorRule.on_floor(player.state) or player.speed_tier() >= SpeedTier.CRUISE:
		return
	if ring.contains(ball):
		var out: Vector3 = ball - ring.center
		out.y = 0.0
		var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
		hit_player.emit(JACK_DAMAGE, dir * JACK_SHOVE + Vector3.UP * JACK_POP)


func _on_end() -> void:
	warn_seconds = ROOF_WARN
	if _prop != null and prop_up:
		_prop.position = _prop_rest
		_prop.rotation = Vector3.ZERO
	if _roof != null and is_instance_valid(_roof) and prop_up:
		_roof.position = _roof_rest
		_roof.rotation = Vector3.ZERO


func _pose() -> void:
	var motion := EnemyMotion.motion_scale if EnemyMotion.active() else 0.0
	if motion <= 0.0 or not prop_up:
		if prop_up and _prop != null:
			_prop.position = _prop_rest
			_prop.rotation = Vector3.ZERO
		if prop_up and _roof != null and is_instance_valid(_roof):
			_roof.position = _roof_rest
			_roof.rotation = Vector3.ZERO
		return
	var dt := get_physics_process_delta_time()
	_pose_clock += dt
	var heave := 0.0
	var tilt := 0.0
	if phase == Phase.WARN:
		var p := clampf(_warn_progress(), 0.0, 1.0)
		var tremor := 0.025 * p * sin(_pose_clock * 32.0) if p > 0.6 else 0.0
		heave = 0.24 * p + tremor
		tilt = deg_to_rad(-8.0 * p)
	elif phase == Phase.LIVE:
		var u := clampf(_t / maxf(JACK_LIVE, 0.05), 0.0, 1.0)
		heave = -0.18 * (1.0 - u)
		tilt = deg_to_rad(10.0 * (1.0 - u))
	else:
		heave = 0.04 * sin(_pose_clock * 2.4)
		tilt = deg_to_rad(2.5 * sin(_pose_clock * 1.8))
	if _prop != null:
		_prop.position = _prop_rest + Vector3(0.0, heave * 0.65 * motion, 0.0)
		_prop.rotation.z = tilt * motion
	if _roof != null and is_instance_valid(_roof):
		_roof.position = _roof_rest + Vector3(0.0, heave * motion, 0.0)
		_roof.rotation.z = -tilt * 0.55 * motion


func _roam(to_ball: Vector3) -> Vector3:
	var dt := get_physics_process_delta_time()
	var player = _player()
	if player != null and FloorRule.on_floor(player.state) and player.speed_tier() < SpeedTier.CRUISE and to_ball.length() <= JACK_RANGE:
		_stall_s += dt
	else:
		_stall_s = maxf(0.0, _stall_s - dt * 2.0)
	if not prop_up:
		return super._roam(to_ball)
	var mates := pack_centre()
	if mates == Vector3.INF:
		return super._roam(to_ball)
	var to := mates - roof_centre()
	to.y = 0.0
	# While its pack runs to a ball far off it runs along, or it would be left behind.
	var pace := _hurry(to_ball.length())
	if to.length() <= SETTLE_M:
		return super._roam(to_ball) if pace > walk_speed else Vector3.ZERO
	var way := _firm_way(to.normalized()) if pace > walk_speed else Vector3.ZERO
	return way * pace if way != Vector3.ZERO else to.normalized() * walk_speed


func pack_centre() -> Vector3:
	if not is_inside_tree():
		return Vector3.INF
	var sum := Vector3.ZERO
	var count := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy == self or DamageDoor.dead(enemy):
			continue
		if String(enemy.get("kind")) == kind:
			continue
		var offset: Vector3 = enemy.global_position - global_position
		offset.y = 0.0
		if offset.length() <= GATHER_M:
			sum += enemy.global_position
			count += 1
	return sum / count if count > 0 else Vector3.INF


func roof_centre() -> Vector3:
	return _roof_now().origin if _roof != null and _roof.is_inside_tree() else global_position


# The roof as it is drawn: a machine carries it about on its own bone.
func _roof_now() -> Transform3D:
	return machine.load_at() if machine != null else _roof.global_transform


func _is_wall_ram(kind_hit: String) -> bool:
	if kind_hit != "ram":
		return false
	if phase == Phase.WARN or phase == Phase.LIVE:
		return true
	var player = _player()
	if player == null:
		return false
	if not FloorRule.on_floor(player.state):
		return true
	return player.speed_tier() >= SpeedTier.FAST


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	if _gait != null:
		_gait.flinch(_react_direction, 1.0)
	if kind_hit in ["ram", "stomp", "slam"]:
		var mult := WALL_RAM_COLLAPSE_MULT if _is_wall_ram(kind_hit) else 1.0
		if phase == Phase.WARN or phase == Phase.LIVE:
			_end()
		knock_prop(mult)


# A lethal ram can release the prop just before the killing hit is resolved.
func leave_roof() -> Node3D:
	return last_fall if is_instance_valid(last_fall) else knock_prop()


func knock_prop(collapse_mult := 1.0) -> Node3D:
	if not prop_up or world_root == null or not is_instance_valid(_roof):
		return null
	prop_up = false
	drops += 1
	last_collapse_mult = maxf(1.0, collapse_mult)
	if last_collapse_mult > 1.0:
		wall_ram_collapses += 1
	var drawn := _roof_now() if _roof.is_inside_tree() else Transform3D(Basis.IDENTITY, roof_centre())
	var at := drawn.origin
	var ground_y: float = terrain.height(at.x, at.z) if terrain != null else at.y - ROOF_HEIGHT
	var slab := _roof
	slab.get_parent().remove_child(slab)
	slab.transform = drawn
	if machine != null:
		var canopy_mesh: MeshInstance3D = machine.shot()
		if canopy_mesh != null:
			canopy_mesh.position = Vector3.ZERO
			slab.add_child(canopy_mesh)
		machine.show_load(0.0)
	else:
		# It comes down right behind the ball that broke the prop, in front of the camera.
		for view in slab.find_children("*", "MeshInstance3D", true, false):
			EnemyModelKit.wear(view)
	LoosePaint.wear(slab)
	if _prop != null:
		if _prop_from_glb:
			_prop.rotation.x = PI * 0.4
		else:
			_prop.rotation.z = PI * 0.4
	var fall = RubbleFall.new()
	var ball_hit := Callable()
	if fleet != null and fleet.combat != null:
		ball_hit = Callable(fleet.combat, "_on_player_hit").bind(ROOF_BALL_DAMAGE, ROOF_SHOVE, kind)
	var fall_key := "prop_roof_%d" % get_instance_id()
	var drop_radius := grown(ROOF_RADIUS) * (WALL_RAM_RADIUS_MULT if last_collapse_mult > 1.0 else 1.0)
	fall.configure(fall_key, Vector3(at.x, ground_y, at.z), drop_radius, ROOF_WARN,
		terrain,
		_player(), ball_hit, ROOF_DAMAGE * _threat * last_collapse_mult, slab)
	fall.voice = Roster.voiced(String(Roster.faction(faction)["voice"]), _motif())
	fall.tag = String(row.get("tag", ""))
	fall.on_crush = _crush_discovery(fleet)
	fall.warn_sound = "prop_crew_strain"
	fall.land_sound = "prop_crew_collapse"
	fall.land_lead = FoleyAudio.COLLAPSE_LAND
	fall.spare_id = get_instance_id()
	fall.by_hand = had_hand()
	world_root.add_child(fall)
	slab.global_transform = drawn
	last_fall = fall
	_roof = null
	return fall


static func _crush_discovery(fleet_ref) -> Callable:
	return func(at: Vector3) -> void:
		if fleet_ref != null and is_instance_valid(fleet_ref):
			fleet_ref.discover("roof_drop", at)
