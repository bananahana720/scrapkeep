extends "res://src/combat/ground_striker.gd"

const DrillRig := preload("res://src/combat/drill_crew_rig.gd")

const PLATING := 22.0
const HP := 90.0
const LEAD := 0.8
const BORE_RADIUS := 3.0
const BORE_DAMAGE := 11.0
const BORE_SHOVE := 7.0
const PRIMARY_WARN := 1.2
const PRIMARY_LIVE := 0.2

const JET_WARN := 0.90
const JET_LIVE := 0.55
const JET_LENGTH := 18.0
const JET_WIDTH := 2.6
const JET_DAMAGE := 10.0
const JET_SHOVE := 6.0
const JET_BLAST_RADIUS := 3.2
const JET_SAMPLE_STEP := 3.0

# A hit that leaves the plate on shakes it: this long, so often, and so far at first (radians, metres).
const RATTLE_S := 0.35
const RATTLES := 5.0
const RATTLE_TURN := 0.09
const RATTLE_M := 0.06

var plates := 1
var plates_popped := 0
var bores := 0
var stopped := 0
var core_jets := 0
var shortcuts_opened := 0
var next_attack := ""
var last_bore := {}
var last_jet := {}
var bore_fact := {}
var _absorb := false
var _core_jet := false
var _jet_origin := Vector3.ZERO
var _jet_dir := Vector3.FORWARD
var _jet_hit := false
var _plate: MeshInstance3D
var _bit: MeshInstance3D
var _bit_rest := Vector3.ZERO
var _bit_rest_basis := Basis.IDENTITY
var _plate_rest := Vector3.ZERO
var _auger_spin := 0.0
var _spin_start := 0.0
var _rig: DrillRig
var _settled := false
var _plate_rattle := 0.0
var _bore_teeth: Forge.Assembly


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	plating = float(spec.get("plating", PLATING))
	scrap_value = 7
	weight = 2.6
	walk_speed = 3.0
	attack_range = 20.0
	warn_seconds = 1.2
	live_seconds = 0.2
	rest_seconds = 3.0
	interruptible = false


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		_fit_bore_teeth(Palette.HAZARD)
		return
	var parts := _parts()
	if not parts.is_empty():
		_crew.free()
		_crew = null
		_base_color = Color.WHITE
		_material.albedo_color = _base_color
		_material.vertex_color_use_as_albedo = true
		Palette.machine_grain(_material)
		var body: MeshInstance3D
		for part in parts:
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			if part.flash >= 0:
				mi.set_surface_override_material(part.flash, _material)
			_visual_parent().add_child(mi)
			if part.name == "DrillCrewBody":
				body = mi
			elif part.name == "DrillPlate":
				_plate = mi
				_plate_rest = mi.position
			elif part.name == "DrillBit":
				_bit = mi
				_bit_rest = mi.position
				_bit_rest_basis = mi.basis
		_fit_screw(body)
		return
	var carriage := _box(Vector3(1.6, 0.9, 1.6), Palette.CHARCOAL, Vector3(0.0, 0.5, 1.3))
	_plate = _box(Vector3(2.2, 1.8, 0.25), Palette.BRASS, Vector3(0.0, 0.6, -1.0), 0.4)
	_plate_rest = _plate.position
	var bit := _cylinder(0.45, 2.4, Palette.HAZARD, Vector3(0.0, 0.5, 2.4), 0.6)
	bit.rotation.x = PI * 0.5
	_bit = bit
	_bit_rest = bit.position
	_bit_rest_basis = bit.basis
	_fit_screw(carriage)


func _fit_screw(body: Node3D) -> void:
	var thread := Forge.cluster(_bit, "Cutters", 12, Palette.SODIUM)
	_rig = DrillRig.new(self, body, thread, half_height)
	for index in 12:
		var turn := Basis(Vector3.BACK, index * 1.15)
		var mount := turn * Vector3(0.0, 0.41 - 0.023 * index, -1.0 + 0.18 * index)
		var tooth := turn * Basis(Vector3.RIGHT, 0.39)
		thread.place(index, Transform3D(tooth.scaled(Vector3.ONE * (0.94 - index * 0.035)), mount))
	_fit_bore_teeth(Palette.SODIUM)


func _fit_bore_teeth(light: Color) -> void:
	_bore_teeth = Forge.cluster(_visual_parent(), "Cutters", 10, light)
	_bore_teeth.top_level = true
	_bore_teeth.visible = false
	for index in 10:
		var turn := Basis(Vector3.UP, index * TAU / 10.0)
		_bore_teeth.place(index, Transform3D(turn, turn * Vector3(0.0, 0.0, 0.83)))


static func warm_model() -> void:
	_parts()


static func _finish(slot: String) -> StandardMaterial3D:
	return EnemyModelKit.painted_material(
		0.45 if slot == "working_tool" else (0.25 if slot == "part_state" else 0.0),
		0.5 if slot == "working_tool" else 0.82)


static func _parts() -> Array:
	return EnemyModelKit.parts("res://assets/models/world_two/enemy_drill_crew.glb", "drill_crew", {
		"finish": _finish,
		"cache_tag": "drill_crew",
	})


func _wind_turn(progress: float) -> float:
	var high_gear := maxf(0.0, progress - 0.55)
	return warn_seconds * (3.0 * progress + 5.0 * progress * progress + 25.0 * high_gear * high_gear)


func _withdrawal() -> float:
	match phase:
		Phase.WARN:
			return clampf(_warn_progress(), 0.0, 1.0)
		Phase.LIVE:
			return 1.0 - clampf(_t / live_seconds, 0.0, 1.0)
	return 0.0


# How far the auger has turned in this phase: slow while it waits, up through the gears in the warning, down in the blow.
func _phase_turn(withdrawal: float) -> float:
	match phase:
		Phase.WARN:
			return _wind_turn(withdrawal)
		Phase.LIVE:
			var age := 1.0 - withdrawal
			return _wind_turn(1.0) + live_seconds * age * (35.5 - 16.55 * age)
	return _t * 2.4


# The ground is cut up where the bore will come down.
func _pose_bore_teeth(withdrawal: float, motion: float) -> void:
	var ring := telegraph() if not _core_jet and phase != Phase.ROAM else null
	if _bore_teeth.visible != (ring != null):
		_bore_teeth.visible = ring != null
	if ring != null:
		var yaw := Basis(Vector3.UP, -_auger_spin * 0.4 * motion)
		_bore_teeth.transform = Transform3D(yaw.scaled(Vector3.ONE * (1.0 + withdrawal * 0.52)),
			ring.center + Vector3.UP * lerpf(-0.25, 0.06, withdrawal))


# The body holds its poses itself. The drill's running and the plate's rattle come on top.
func _pose_machine() -> void:
	var body: EnemyClips.MachineBody = machine
	var motion := _creature_motion()
	var withdrawal := _withdrawal()
	_auger_spin = wrapf(_spin_start + _phase_turn(withdrawal) * motion, -PI, PI) if motion > 0.0 else 0.0
	body.stir("DrillBit", Quaternion(Vector3.BACK, _auger_spin))
	_pose_bore_teeth(withdrawal, motion)
	_plate_rattle = maxf(0.0, _plate_rattle - get_physics_process_delta_time() / RATTLE_S)
	var buzz := (0.2 * withdrawal + _plate_rattle) * sin(_auger_spin * 5.0 + _plate_rattle * RATTLES * TAU) * motion
	body.stir("DrillPlate", Quaternion(Vector3.BACK, RATTLE_TURN * buzz), Vector3(0.0, absf(buzz) * RATTLE_M, 0.0))


func _pose() -> void:
	if machine != null:
		_pose_machine()
		return
	if _bit == null:
		return
	var motion := _creature_motion()
	var idle := phase == Phase.ROAM and not recovering() and _plate_rattle <= 0.0
	if idle and _settled:
		if motion > 0.0 or _auger_spin != 0.0:
			_auger_spin = wrapf(_spin_start + _t * 2.4 * motion, -PI, PI) if motion > 0.0 else 0.0
			_bit.basis = _bit_rest_basis * Basis(Vector3.BACK, _auger_spin)
		return
	_settled = idle
	var withdrawal := 0.0 if is_dead() else _withdrawal()
	var brace := withdrawal
	var heat := 0.0
	var drive := 0.0
	var kick := 0.0
	var turn := _phase_turn(withdrawal)
	if phase == Phase.WARN:
		heat = 0.32 * withdrawal + 0.68 * smoothstep(0.55, 0.94, withdrawal)
	elif phase == Phase.LIVE:
		var age := 1.0 - withdrawal
		brace = 1.0 - smoothstep(0.0, 0.32, age)
		drive = (1.0 - brace) * (1.0 - 0.38 * smoothstep(0.38, 1.0, age))
		kick = smoothstep(0.18, 0.46, age) * (1.0 - smoothstep(0.5, 1.0, age))
		heat = 1.0 - smoothstep(0.34, 1.0, age)
	elif recovering():
		drive = 0.62 * smoothstep(0.16, 0.88, recover_left / recovery_seconds)
	var chassis := _rig.pose(brace * motion, drive * motion, kick * motion, heat)
	_auger_spin = wrapf(_spin_start + turn * motion, -PI, PI) if motion > 0.0 else 0.0
	var extension := 0.42 * drive * motion - 0.25 * withdrawal
	_bit.transform = chassis * Transform3D(_bit_rest_basis * Basis(Vector3.BACK, _auger_spin),
		_bit_rest + Vector3.BACK * extension)
	_pose_bore_teeth(withdrawal, motion)
	if _plate != null and _plate.visible:
		_plate_rattle = maxf(0.0, _plate_rattle - get_physics_process_delta_time() * 4.0)
		var buzz := (0.012 * withdrawal + 0.04 * _plate_rattle) * sin(_auger_spin * 5.0) * motion
		var target := chassis * _plate_rest + Vector3(buzz, absf(buzz) * 0.5, 0.0)
		if _plate.position != target:
			_plate.position = target


func absorbs_hit(result: Dictionary) -> bool:
	return bool(result.get("full", false)) and plates > 0


func _on_end() -> void:
	_spin_start = _auger_spin
	_core_jet = false
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	if _bore_teeth != null:
		_bore_teeth.visible = false
	if _bit != null:
		_rig.pose(0.0, 0.0, 0.0, 0.0)
		_bit.position = _bit_rest
		_bit.basis = _bit_rest_basis
	if _plate != null:
		_plate.position = _plate_rest


# The cave-in also meets a fast ball, from farther off. The jet keeps to its own length.
func _wants_attack(to_ball: Vector3) -> bool:
	remove_from_group(HEADING_OFF)
	if not _is_fast():
		return super(to_ball)
	return _on_its_feet() and _may_head_off() or _use_core_jet() and super(to_ball)


func _use_core_jet() -> bool:
	if next_attack == "core_jet":
		return true
	if next_attack == "bore":
		return false
	return bores > core_jets


func _commit(to_ball: Vector3) -> Node3D:
	_spin_start = _auger_spin
	var is_jet := _use_core_jet() and (not _is_fast() or to_ball.length() <= attack_range)
	_core_jet = is_jet
	next_attack = ""
	if is_jet:
		warn_seconds = JET_WARN
		live_seconds = JET_LIVE
		var flat := Vector3(to_ball.x, 0.0, to_ball.z)
		_jet_dir = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
		_jet_origin = global_position
		_jet_hit = false
		_facing(_jet_dir)
		return _commit_lane(Threat.Type.LANE, global_position, _jet_dir, JET_LENGTH, JET_WIDTH, 3.0)
	warn_seconds = PRIMARY_WARN
	live_seconds = PRIMARY_LIVE
	var aim: Vector3 = _ball() + target.planar_velocity() * LEAD
	if _is_fast():
		aim = _crossing()
		add_to_group(HEADING_OFF)
	_facing(aim - global_position)
	return _seat_strike(Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, aim, grown(BORE_RADIUS), 2.0, Palette.HAZARD, true))


func _open_rubble_shortcuts() -> int:
	var opened := 0
	var destructibles = fleet.ctx.destructibles if fleet != null and fleet.ctx != null and "destructibles" in fleet.ctx else null
	if destructibles != null and is_instance_valid(destructibles) and destructibles.has_method("on_blast"):
		var before: int = destructibles.break_order().size() if destructibles.has_method("break_order") else 0
		var dist := JET_SAMPLE_STEP
		while dist <= JET_LENGTH + 0.01:
			var pt := _jet_origin + _jet_dir * minf(dist, JET_LENGTH)
			destructibles.on_blast(pt, JET_BLAST_RADIUS, "drill_core_jet", 5, 5)
			dist += JET_SAMPLE_STEP
		if destructibles.has_method("break_order"):
			opened += maxi(0, destructibles.break_order().size() - before)
	if is_inside_tree():
		for wall in get_tree().get_nodes_in_group("rubble_wall"):
			if not is_instance_valid(wall) or not (wall is Node3D) or wall.get_meta("shortcut_opened", false):
				continue
			var rel: Vector3 = (wall as Node3D).global_position - _jet_origin
			rel.y = 0.0
			var along := rel.dot(_jet_dir)
			if along < -1.0 or along > JET_LENGTH + 1.5:
				continue
			if (rel - _jet_dir * along).length() <= grown(JET_WIDTH) * 0.5 + 1.8:
				wall.set_meta("shortcut_opened", true)
				if wall.has_method("shatter"):
					wall.shatter()
				else:
					wall.visible = false
					if wall is CollisionObject3D:
						(wall as CollisionObject3D).collision_layer = 0
						(wall as CollisionObject3D).collision_mask = 0
				opened += 1
	return opened


func _go_live() -> void:
	if _core_jet:
		core_jets += 1
		_jet_hit = false
		var opened := _open_rubble_shortcuts()
		shortcuts_opened += opened
		last_jet = {"from": _jet_origin, "dir": _jet_dir, "length": JET_LENGTH, "width": grown(JET_WIDTH),
			"opened": opened, "frame": Engine.get_physics_frames()}
		if opened > 0 and fleet != null:
			fleet.discover("bore_breach", _jet_origin + _jet_dir * minf(6.0, JET_LENGTH))
		_jet_hit_check()
		return
	bores += 1
	var ring := telegraph()
	if ring == null:
		return
	last_bore = {"at": ring.center, "radius": grown(BORE_RADIUS), "frame": Engine.get_physics_frames()}
	var ball := _real_ball()
	var player = _player()
	if not ring.contains(ball) or player == null or not FloorRule.on_floor(player.state):
		return
	var out: Vector3 = ball - ring.center
	out.y = 0.0
	var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	hit_player.emit(BORE_DAMAGE, dir * BORE_SHOVE + Vector3.UP * 5.0)


func _live(_delta: float) -> bool:
	if _core_jet:
		_jet_hit_check()
	return true


func _jet_hit_check() -> void:
	if _jet_hit:
		return
	var tele := telegraph()
	if tele == null:
		return
	var player = _player()
	var ball := _real_ball()
	if player == null or not FloorRule.on_floor(player.state) or player.speed_tier() >= SpeedTier.CRUISE:
		return
	if tele.contains(ball):
		_jet_hit = true
		var side := _jet_dir.cross(Vector3.UP).normalized()
		hit_player.emit(JET_DAMAGE, side * JET_SHOVE + Vector3.UP * 4.0)


func on_struck(kind_hit: String, _part: String, result: Dictionary) -> void:
	note_player_bait(kind_hit)
	_plate_rattle = 1.0
	if _gait != null:
		_gait.flinch(_react_direction, 0.85)
	if result.get("full", false) and plates > 0:
		var _shed := shed_plate()
		_absorb = true
	if kind_hit == "slam" and phase == Phase.WARN:
		stopped += 1
		if fleet != null:
			fleet.discover("bore_breach", _real_ball())
		_end()


# Torn off by the flail on the line, or popped by a full hit.
func shed_plate() -> bool:
	if plates <= 0:
		return false
	plates -= 1
	plates_popped += 1
	if _plate != null:
		_plate.visible = false
	elif machine != null:
		var loose: Node3D = machine.take_off("Part_Shield")
		if loose != null:
			var flung := EnemyMotion.fling_plate(loose, loose.transform, self, world_root, _real_ball(), _shed_floor())
			if flung != null:
				flung.name = "FlungDrillPlate"
	return true


# The popped plate took that hit whole: the body is untouched this once.
func take_damage(amount: float) -> float:
	if _absorb:
		_absorb = false
		flash()
		return 0.0
	return super.take_damage(amount)


func _die() -> void:
	bore_fact = {"breached": true, "kind": "drill_crew", "id": "drill_%d" % get_instance_id(),
		"at": global_position, "radius": grown(BORE_RADIUS), "last_bore": last_bore}
	super._die()
