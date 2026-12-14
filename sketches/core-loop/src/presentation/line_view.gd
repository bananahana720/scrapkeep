extends Node3D

const EventKinds := preload("res://src/core/event_kinds.gd")
const DamageFamilies := preload("res://src/combat/damage_families.gd")
const Roster := preload("res://src/combat/roster.gd")
const Augments := preload("res://src/movement/augments.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const HarpoonPhysicsRig := preload("res://src/presentation/harpoon_physics_rig.gd")
const GrappleSockets := preload("res://src/presentation/grapple_sockets.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Parts := preload("res://src/build/parts.gd")
const BITE_SPARK_TIME := 0.24
const LOAD_SPARK_TIME := 0.28
const CAST_SPEED := 112.0
const CAST_MAX_TIME := 0.25


const MIN_PX := 5.0
const REF_HEIGHT := 1080.0
const SLACK_RADIUS := 0.09
const TAUT_RADIUS := 0.14
const TAUT_LIGHTEN := 0.4
const TAUT_MIN_PX := 14.0
const TAUT_MAX_PX := 19.0
const INK_PX := 2.4
const BRIDLE_REACH := 2.7
const BRIDLE_TRAVEL_TIME := 0.1
const BRIDLE_ANGLE := 1.07
const STAY_RADIUS := 0.055
const SERVING_SPACING := 3.6
const SEGMENTS := 20
const MAX_SAG := 3.0
const TAKE_UP_SPEED := 34.0
const FALL_SPEED := 16.0
const TAUT_MARGIN := 0.4

const LOCK_CLOSE := 0.1
const LOCK_FROM_SCALE := 1.8
const BRACKET_BASE := 0.9
const BRACKET_PER_METRE := 0.015
const BRACKET_TICK := 0.45
const POLE_RING := 0.7
const HOOK_DROP := 1.15
const HOOK_SIZE := 0.5
const MARK_PX := 3.0
const PULSE_HZ := 2.0
const PULSE_DEPTH := 0.14

const FAIRLEAD_RADIUS := 1.06
const FAIRLEAD_TURN_RATE := 15.0
const ANCHOR_JUMP := 2.0
const COLLAR_MIN := 0.9
const COLLAR_MAX := 3.2
const COLLAR_PER_METRE := 0.07
const POST_RING := 1.1
const RING_CAP := 6
const RING_STEP := 0.22
const BARB_SIZE := 0.55

const CLAMP_HALF := 0.35
const CLAMP_RADIUS := 0.3
const CABLE_RADIUS := 0.18

const DRY_DART := 8.0
const DRY_TIME := 0.25
const DRY_REACH_AT := 0.08
const DRY_SAG := 1.6
const LET_GO_TIME := 0.15
const BROKE_TIME := 0.3
const SMASH_FLASH := 0.12
const POP_TIME := 0.1

var player
var camera: Camera3D
var events

var _chords: Array = []
var _wire: MeshInstance3D
var _wire_braid: MeshInstance3D
var _wire_ink: ImmediateMesh
var cable: MeshInstance3D
var _cable_ink: ImmediateMesh
var _swage: MeshInstance3D
var _ferrule := "bank_shot"
var _line_mutation := ""
var _det_nodes: Array[MeshInstance3D] = []
var _dunk
var _dunk_runner: MeshInstance3D
var _jacket: Texture2D
var _hot_jacket: Texture2D
var _bridle_reach := 0.0
var _sag := 0.0
var cable_taut := false
var cable_tension := 0.0
var cable_radius := SLACK_RADIUS
var cable_origin := Vector3.ZERO
var cable_tip := Vector3.ZERO
var cast_progress := 1.0
var _cast_duration := 0.0
var _cast_contact := Vector3.INF
var _cast_socket := Vector3.ZERO
var _cast_body: Node3D
var _cast_wake: MeshInstance3D
var _load_sparks: MeshInstance3D
var _haul_heat: MeshInstance3D
var _haul_age := LOAD_SPARK_TIME
var _clamp_shoes: MeshInstance3D
var _load_age := LOAD_SPARK_TIME
var _load_at := Vector3.ZERO
var _load_size := 1.0
var _body_return := false
var bite_spark: MeshInstance3D
var _bite_spark_mat: StandardMaterial3D
var _bite_spark_age := -1.0
var _bite_spark_at := Vector3.ZERO
var _fairlead_yaw := 0.0
var hanger: MeshInstance3D
var hanger_from := Vector3.ZERO
var hanger_to := Vector3.ZERO
var _hanger_yaw := 0.0
var _hanger_was_on := false
var hanger_fresh := false
var _ride
var _hanger_material: StandardMaterial3D
var _hanger_ink: ImmediateMesh
var _was_hooked := false
var _last_anchor := Vector3.ZERO
var brackets: MeshInstance3D
var lock_scale := 1.0
var barb: MeshInstance3D
var collar: MeshInstance3D
var collar_radius := 0.0
var collar_scale := 1.0
var collar_rings := 0
var post_ring: MeshInstance3D
var pop: MeshInstance3D
var cable_solver: HarpoonPhysicsRig.CableSolver
var fairlead_spool: HarpoonPhysicsRig.FairleadSpool
var flight_head: HarpoonPhysicsRig.HarpoonHead
var hardware_delegated := false
var swing_arc: MeshInstance3D
var _swing_arc_material: StandardMaterial3D

var _clock := 0.0
var _state := "searching"
var _lock_age := 0.0
var _lock_target: Node3D
var _smash_age := 0.0
var _dry_age := -1.0
var _dry_dir := Vector3.FORWARD
var _let_go_age := -1.0
var _broke_age := -1.0
var _gone_anchor := Vector3.ZERO
var _pop_age := -1.0
var _pop_at := Vector3.ZERO
var _cable_material: StandardMaterial3D
var _bracket_material: StandardMaterial3D
var _collar_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _pop_material: StandardMaterial3D


func setup(player_ref, camera_ref: Camera3D, events_ref, live_chords: Array = []) -> void:
	_chords = live_chords
	player = player_ref
	camera = camera_ref
	events = events_ref
	name = "LineView"
	cable_solver = HarpoonPhysicsRig.CableSolver.new(SEGMENTS)
	_cable_material = _wound_steel()
	_jacket = _cable_material.albedo_texture
	cable = _node("Cable", _cable_material)
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_cable_ink = _add_ink_underlay(cable, "CableInk", false).mesh
	_swage = HarpoonPhysicsRig.make_swage()
	_swage.visible = false
	add_child(_swage)
	var wake := _material()
	wake.vertex_color_use_as_albedo = true
	wake.render_priority = 2
	_cast_wake = _node("HarpoonWake", wake)
	_load_sparks = _node("LoadSparks", wake)
	_haul_heat = _node("HaulHeat", wake)
	var shoes := _material(true)
	shoes.vertex_color_use_as_albedo = true
	shoes.vertex_color_is_srgb = true
	shoes.render_priority = 11
	_clamp_shoes = _node("ClampShoes", shoes)
	_bracket_material = _material(true)
	_bracket_material.vertex_color_use_as_albedo = true
	brackets = _node("LockBrackets", _bracket_material)
	_ring_material = _material(true)
	post_ring = _node("PostRing", _ring_material)
	_add_ink_underlay(post_ring, "PostRingInk", true)
	_pop_material = _material(true)
	pop = _node("SmashPop", _pop_material)
	_hanger_material = _cable_material.duplicate()
	hanger = _node("Hanger", _hanger_material)
	_hanger_ink = _add_ink_underlay(hanger, "HangerInk", false).mesh
	_swing_arc_material = _material(true)
	swing_arc = _node("SwingArc", _swing_arc_material)
	fairlead_spool = HarpoonPhysicsRig.make_spool()
	fairlead_spool.visible = false
	add_child(fairlead_spool)
	flight_head = HarpoonPhysicsRig.make_head()
	flight_head.name = "FlightHarpoonHead"
	flight_head.visible = false
	add_child(flight_head)
	bite_spark = MeshInstance3D.new()
	bite_spark.name = "LineBiteSpark"
	bite_spark.mesh = HarpoonPhysicsRig.bite_spark_mesh()
	_bite_spark_mat = _material(true)
	_bite_spark_mat.emission_enabled = true
	bite_spark.material_override = _bite_spark_mat
	bite_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bite_spark.visible = false
	add_child(bite_spark)
	events.line_state_changed.connect(_on_line_state)
	if events.has_signal("grapple_fired"):
		events.grapple_fired.connect(_on_grapple_fired)
	if events.has_signal("harpoon_bit"):
		events.harpoon_bit.connect(_on_harpoon_bit)
	_dunk = player.get("dunk")
	if _dunk != null:
		_dunk.spent.connect(_on_dunk_spent)


func set_fittings(line_id: String, mutation: String) -> void:
	var ferrule := "link_clips" if line_id == "link_double" else line_id
	if ferrule != _ferrule:
		_ferrule = ferrule
		_swage.free()
		_swage = HarpoonPhysicsRig.make_swage(ferrule)
		_swage.visible = false
		add_child(_swage)
	if mutation == _line_mutation:
		return
	_line_mutation = mutation
	for fitting in _det_nodes:
		fitting.free()
	_det_nodes.clear()
	_cable_material.albedo_texture = _jacket
	if mutation == "hot_wire":
		if _hot_jacket == null:
			_hot_jacket = _wound_steel(true).albedo_texture
		_cable_material.albedo_texture = _hot_jacket
	elif mutation == "det_cord":
		for index in int(Parts.GRAPPLE_MUTATIONS.det_cord.max_nodes):
			var charge := HarpoonPhysicsRig.make_swage("cable_charge") if index == 0 else _det_nodes[0].duplicate() as MeshInstance3D
			charge.name = "CordBand%d" % index
			charge.visible = false
			add_child(charge)
			_det_nodes.append(charge)


func _node(label: String, material: StandardMaterial3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = ImmediateMesh.new()
	node.material_override = material
	node.visible = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 4096.0
	add_child(node)
	return node


static func _material(over := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = over
	if over:
		mat.render_priority = 10
	return mat


static func _wound_steel(hot := false) -> StandardMaterial3D:
	var weave := Image.create_empty(16, 256, false, Image.FORMAT_RGB8)
	var brass := EventKinds.role_color("amber")
	var seam := brass.darkened(0.74)
	for column in weave.get_width():
		var across := (column + 0.5) / weave.get_width() * 2.0 - 1.0
		var bevel := sqrt(1.0 - across * across)
		var glint := exp(-15.0 * pow(across + 0.32, 2.0))
		var serving := brass * (0.63 + 0.46 * bevel + 0.43 * glint)
		var winding := asin(across) * 0.36
		for row in weave.get_height():
			var twist := TAU * (row / 16.0 + winding)
			var groove := pow(0.5 + 0.5 * cos(twist), 4.0)
			var steel := 0.23 + 0.58 * bevel + 0.47 * glint - 0.30 * groove
			var color := Color(steel, steel, steel)
			if hot and absf(absf(across) - 0.46) < 0.14:
				color = Parts.GRAPPLE_MUTATIONS.hot_wire.color.lightened(0.4)
			var band := absi(row - 128)
			if band <= 15:
				color = serving if band >= 3 and band <= 12 else seam
			weave.set_pixel(column, row, color)
	weave.generate_mipmaps()
	var material := _material()
	material.albedo_texture = ImageTexture.create_from_image(weave)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.emission_enabled = true
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission_energy_multiplier = 0.0
	material.render_priority = 1
	return material


static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	im.surface_set_uv(Vector2.ZERO)
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_set_uv(Vector2.RIGHT)
	im.surface_add_vertex(Vector3(0.02, 0.0, 0.0))
	im.surface_set_uv(Vector2.DOWN)
	im.surface_add_vertex(Vector3(0.0, 0.0, 0.02))
	im.surface_end()
	for spec in [[true, false, false], [false, false, false], [false, true, true], [true, true, false]]:
		var m := _wound_steel() if bool(spec[2]) else _material(bool(spec[0]))
		if bool(spec[1]):
			m.emission_enabled = true
			m.emission_energy_multiplier = 0.0
		var mi := MeshInstance3D.new()
		mi.mesh = im
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(spec[2]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out


var _lv_horde_accum := 0.0
var _lv_last_pframe := 0


func _process(delta: float) -> void:
	var root_node := get_tree().root if is_inside_tree() else null
	if root_node != null and bool(root_node.get_meta("horde_active", false)):
		_lv_horde_accum += delta
		var pframe := Engine.get_physics_frames()
		var ran_phys := pframe != _lv_last_pframe
		_lv_last_pframe = pframe
		if _lv_horde_accum < (0.022 if ran_phys else 0.015):
			return
		var dt := _lv_horde_accum
		_lv_horde_accum = 0.0
		step(dt)
		return
	_lv_horde_accum = 0.0
	step(delta)


static func fairlead_yaw(yaw: float, centre: Vector3, anchor: Vector3, delta: float) -> float:
	var flat := Vector2(anchor.x - centre.x, anchor.z - centre.z)
	if flat.length_squared() < 0.0001:
		return yaw
	var gap := wrapf(atan2(-flat.x, -flat.y) - yaw, -PI, PI)
	var most := FAIRLEAD_TURN_RATE * delta
	return wrapf(yaw + clampf(gap, -most, most), -PI, PI)


static func fairlead_point(centre: Vector3, yaw: float, bank := Basis.IDENTITY) -> Vector3:
	return centre + bank * (Vector3(-sin(yaw), 0.0, -cos(yaw)) * FAIRLEAD_RADIUS)


func step(delta: float) -> void:
	if player == null or camera == null:
		return
	_clock += delta
	var snap := Harpoon.line_snapshot(player)
	var kit = player.kit
	var ball: Vector3 = snap.get("shown_position", player.shown_position())
	_advance(delta)
	var smash: bool = bool(snap.get("hooked", false)) and int(snap.get("line_state", Augments.LINE_IDLE)) == Augments.LINE_SMASH
	_smash_age = _smash_age + delta if smash else 0.0
	_draw_cable(kit, ball, smash, delta)
	_draw_wires()
	_draw_lock(kit, ball)
	_draw_latch(kit, ball, delta, snap)
	_draw_swing_arc(snap, ball)
	_draw_pop()
	_draw_hanger(ball, delta)


func _draw_wires() -> void:
	if _chords.is_empty():
		if _wire != null:
			_wire.visible = false
			_wire_braid.visible = false
		return
	if _wire == null:
		var mat := _material()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.render_priority = 2
		_wire = _node("LiveWire", mat)
		var jacket := mat.duplicate() as StandardMaterial3D
		jacket.render_priority = 1
		jacket.albedo_texture = _jacket
		jacket.texture_filter = _cable_material.texture_filter
		_wire_braid = _node("LiveBraid", jacket)
		_wire_ink = _add_ink_underlay(_wire_braid, "LiveInk", false).mesh
	_wire_braid.visible = true
	_wire_braid.mesh.clear_surfaces()
	_wire_ink.clear_surfaces()
	var mesh: ImmediateMesh = _wire.mesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for chord in _chords:
		_draw_wire(mesh, chord)
	mesh.surface_end()
	_wire.visible = true


func _draw_wire(mesh: ImmediateMesh, chord: Dictionary) -> void:
	var start: Vector3 = chord.from
	var finish: Vector3 = chord.to
	var along := start.direction_to(finish)
	var lens := _line_lens()
	var eye := lens.global_position - start.lerp(finish, 0.5)
	var side := along.cross(eye).normalized()
	if side.is_zero_approx():
		side = lens.global_basis.x
	var span := start.distance_to(finish)
	var radius := clampf(0.085 * sqrt(float(chord.width)), SLACK_RADIUS, TAUT_RADIUS)
	var contact := minf(span * 0.18, radius * 4.5)
	var live: Color = chord.color
	var ink := EventKinds.role_color("slate").darkened(0.75)
	var still := HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion)
	var beat := 0.5 if still else clampf(1.0 - float(chord.tick) / float(chord.period), 0.0, 1.0)
	var recoil := 0.0 if still else clampf(1.0 - float(chord.get("left", LET_GO_TIME)) / LET_GO_TIME, 0.0, 1.0)
	var bow := Vector3.DOWN.slide(along) * minf(span * 0.024, float(chord.width) * 0.12) * sin(PI * beat)
	var kick := side * minf(1.2, span * 0.08) * sin(PI * recoil)
	var points: Array[Vector3] = []
	for index in 9:
		var part := index / 8.0
		var flick := kick * sin(TAU * (part - recoil))
		points.append(start.lerp(finish, part) + (bow + flick) * (4.0 * part * (1.0 - part)))
	_ribbon_points(_wire_braid.mesh, points, radius, _wire_ink, live.lightened(0.36))
	for end in [start, finish]:
		var travel := along if end == start else -along
		mesh.surface_set_color(ink)
		_bar(mesh, end, end + travel * contact, side, radius * 5.2)
		var pulse := beat if end == start else 1.0 - beat
		var spread := 0.6 + 1.8 * smoothstep(0.68, 1.0, pulse) + recoil * 2.6
		mesh.surface_set_color(EventKinds.role_color("amber"))
		for hand in [-1.0, 1.0]:
			var jaw: Vector3 = side * hand * radius
			_bar(mesh, end + jaw * 1.8, end + travel * contact * 0.84 + jaw * spread, side, radius * 1.25)
		if recoil > 0.0:
			_swarf(mesh, end, contact * 1.8, recoil, lens.global_basis)
	var spark := start.lerp(finish, beat) + (bow + kick * sin(TAU * (beat - recoil))) * (4.0 * beat * (1.0 - beat))
	for hand in [-1.0, 1.0]:
		var crest: Vector3 = spark + side * hand * radius * 2.5
		mesh.surface_set_color(live.lightened(0.75))
		_bar(mesh, spark - along * radius * 4.0, crest, side, radius)
		_bar(mesh, crest, spark + along * radius * 4.0, side, radius)


func _advance(delta: float) -> void:
	_load_age = minf(LOAD_SPARK_TIME, _load_age + delta)
	if _dry_age >= 0.0:
		_dry_age += delta
		if _dry_age >= DRY_TIME:
			_dry_age = -1.0
	if _let_go_age >= 0.0:
		_let_go_age += delta
		if _let_go_age >= LET_GO_TIME:
			_let_go_age = -1.0
	if _broke_age >= 0.0:
		_broke_age += delta
		if _broke_age >= BROKE_TIME:
			_broke_age = -1.0
	if _pop_age >= 0.0:
		_pop_age += delta
		if _pop_age >= POP_TIME:
			_pop_age = -1.0
	if _bite_spark_age >= 0.0:
		_bite_spark_age += delta
		if _bite_spark_age >= BITE_SPARK_TIME:
			_bite_spark_age = -1.0
	if _state == "locked":
		_lock_age += delta


func _on_grapple_fired(anchor: Vector3) -> void:
	var redirect: bool = cast_progress < 1.0 and player.kit.on_body
	cast_progress = 1.0
	_bite_spark_age = -1.0
	_load_age = LOAD_SPARK_TIME
	_cast_body = player.kit.anchor_body
	_cast_contact = anchor
	var aim: Dictionary = player.kit.aim
	_cast_socket = aim.get("socket", anchor) if not player.kit.on_body and aim.get("point") == anchor else anchor
	if redirect or HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
		return
	cable_tip = player.shown_position()
	_cast_duration = clampf(cable_tip.distance_to(_cast_socket) / CAST_SPEED, 0.06, CAST_MAX_TIME)
	cast_progress = 0.0
	cable_solver.trigger_launch()
	flight_head.set_mode("launch")


func has_fixed_eye() -> bool:
	return _cast_contact != Vector3.INF and _cast_body == null and _cast_socket != _cast_contact


func _on_line_state(state: String, target: Node3D, at: Vector3, _cause: String) -> void:
	if state.begins_with("chain_"):
		if state == "chain_link":
			_set_rings(player.chain.links)
		elif state == "chain_end":
			_set_rings(0)
		return
	if state == "locked" and (_state != "locked" or target != _lock_target):
		_lock_age = 0.0
	if state == "locked":
		_lock_target = target
	if state == "smash_lands":
		_pop_age = 0.0
		_pop_at = at
		if not _was_hooked or not cable.visible:
			return
		state = "let_go"
	if state == "let_go" or state == "broke":
		_gone_anchor = cable_tip if cast_progress < 1.0 or (cable.visible and (_body_return or at == _cast_contact)) else at
		_cast_contact = Vector3.INF
		_cast_body = null
		cast_progress = 1.0
	_state = state
	match state:
		"dry_fire":
			_dry_age = 0.0
			_dry_dir = _aim_direction(at)
			if cable_solver != null:
				cable_solver.trigger_launch()
			if flight_head != null:
				flight_head.set_mode("launch")
		"let_go":
			_let_go_age = 0.0
			if cable_solver != null:
				cable_solver.trigger_retract()
			if flight_head != null:
				flight_head.set_mode("retract")
		"broke":
			_broke_age = 0.0
			if cable_solver != null:
				cable_solver.trigger_broke()


func _on_harpoon_bit(enemy: Node3D, at: Vector3) -> void:
	if cast_progress < 1.0 and enemy == _cast_body:
		return
	if cable_solver != null:
		cable_solver.trigger_bite(1.0)
	if barb is HarpoonPhysicsRig.HarpoonHead:
		(barb as HarpoonPhysicsRig.HarpoonHead).set_mode("bite", true, MotionPrefs.reduced_motion)
	_trigger_bite_spark(at)


func _on_dunk_spent(_record: Dictionary, enemy: Node3D) -> void:
	if is_instance_valid(enemy) and enemy.is_inside_tree():
		_pop_age = 0.0
		_pop_at = enemy.global_position
		cable_solver.trigger_strum(1.0)
		if _was_hooked and _body_return and cast_progress >= 1.0:
			_load_at = cable_tip
			_load_age = 0.0


func _trigger_bite_spark(at: Vector3) -> void:
	_bite_spark_age = 0.0
	_bite_spark_at = at


func bite_spark_active() -> bool:
	return bite_spark != null and bite_spark.visible


func _set_rings(links: int) -> void:
	collar_rings = mini(links, RING_CAP) if links >= 2 else 0


func _aim_direction(from: Vector3) -> Vector3:
	var aim: Dictionary = player.kit.aim
	if aim.get("state", Augments.AIM_NONE) != Augments.AIM_NONE:
		var to: Vector3 = (aim["point"] as Vector3) - from
		if to.length() > 0.1:
			return to.normalized()
	return -camera.global_basis.z


func motion_factor(state: String) -> float:
	if String(EventKinds.line_row(state).get("motion", "none")) == "pulse":
		return 1.0 + PULSE_DEPTH * sin(TAU * PULSE_HZ * _clock)
	return 1.0


func half_width(radius: float, depth: float) -> float:
	return maxf(radius, MIN_PX * depth * 0.5 / focal_px())


func focal_px(lens: Camera3D = camera) -> float:
	return lens.get_camera_projection()[1][1] * REF_HEIGHT * 0.5


func projected_px(radius: float, depth: float) -> float:
	return half_width(radius, depth) * 2.0 * focal_px() / depth


func _advance_cast(toward: Vector3, delta: float) -> bool:
	cable_tip = toward
	if cast_progress >= 1.0:
		return false
	cast_progress += delta / _cast_duration
	if cast_progress >= 1.0 - 0.00001 or HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
		cast_progress = 1.0
		return true
	var travel := cast_progress * lerpf(0.38, 1.0, cast_progress)
	cable_tip = cable_origin.lerp(toward, travel)
	_draw_cast_wake()
	return false


func _draw_cast_wake() -> void:
	var lens := _line_lens()
	var to_eye := lens.global_position - cable_tip
	var side := (cable_tip - cable_origin).cross(to_eye).normalized()
	if side.is_zero_approx():
		return
	var along := to_eye.normalized().cross(side)
	var pixel := to_eye.length() / focal_px(lens)
	var span := minf(0.55, 16.0 * pixel) * (0.72 + 0.28 * sin(PI * cast_progress))
	var tip := cable_tip + along * span * 0.9
	var brass := EventKinds.role_color("amber")
	var glint := brass.lightened(FlashGuard.whiten(0.85))
	var ink := EventKinds.role_color("slate").darkened(0.8)
	var wake: ImmediateMesh = _cast_wake.mesh
	wake.clear_surfaces()
	wake.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for hand in [-1.0, 1.0]:
		var out := side * span * float(hand)
		var shoulder := cable_tip + out - along * span * 0.65
		var barb := cable_tip + out * 0.48 - along * span * 0.42
		wake.surface_set_color(ink)
		wake.surface_add_vertex(tip + along * pixel * 3.0)
		wake.surface_add_vertex(shoulder + out * 0.22 - along * pixel * 4.0)
		wake.surface_add_vertex(cable_tip - along * span * 0.18)
		wake.surface_set_color(glint)
		wake.surface_add_vertex(tip)
		wake.surface_add_vertex(cable_tip)
		wake.surface_set_color(brass)
		wake.surface_add_vertex(shoulder)
		wake.surface_add_vertex(shoulder)
		wake.surface_set_color(glint)
		wake.surface_add_vertex(barb)
		wake.surface_set_color(Color(brass, 0.0))
		wake.surface_add_vertex(cable_tip + out * 1.18 - along * span * (3.7 if hand > 0.0 else 2.9))
	wake.surface_end()
	_cast_wake.visible = true


func _swarf(mesh: ImmediateMesh, centre: Vector3, reach: float, age: float, lens: Basis) -> void:
	var brass := EventKinds.role_color("amber")
	var hot := Color(brass.lightened(FlashGuard.whiten(0.84)), FlashGuard.alpha(1.0 - age * age))
	for index in 10:
		var angle := index * 2.4 + 0.32
		var out := lens.x * cos(angle) + lens.y * sin(angle)
		var across := lens.z.cross(out) * reach * 0.052 * (1.0 - age)
		var speed := 1.35 + 0.36 * (index % 4)
		var tip := centre + out * reach * (0.82 + speed * age) + Vector3.DOWN * reach * age * age
		var tail := tip - (out * speed + Vector3.DOWN * 2.0 * age) * reach * 0.32
		mesh.surface_set_color(Color(brass, 0.0))
		mesh.surface_add_vertex(tail)
		mesh.surface_set_color(Color(brass, hot.a))
		mesh.surface_add_vertex(tip - across)
		mesh.surface_set_color(hot)
		mesh.surface_add_vertex(tip + across)


func _draw_heat(on_body: bool) -> void:
	var lens := _line_lens().global_basis
	var pull := cable_tip.direction_to(cable_origin)
	var side := lens.z.cross(pull).normalized()
	if side.is_zero_approx():
		side = lens.x
	var mesh: ImmediateMesh = _haul_heat.mesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var brass := EventKinds.role_color("amber")
	var hot := brass.lightened(FlashGuard.whiten(0.84))
	var phase := _clock * FlashGuard.rate(4.5)
	for end in 2:
		var along := pull if end == 1 else -pull
		var source := cable_tip if end == 1 else cable_origin
		var radius := 0.36 if end == 0 else 0.56
		var hub := source + lens.z * radius + along * radius * 0.45
		mesh.surface_set_color(Color(hot, FlashGuard.alpha(0.94)))
		_bar(mesh, hub - side * radius, hub + side * radius, lens.z.cross(side), 0.12)
		for index in 6:
			var age := fposmod(phase + index * 0.39 + end * 0.27, 1.0)
			var out := side if index % 2 == 0 else -side
			var direction := out * (1.5 + (index % 3) * 0.45) + along * (0.6 + index * 0.49)
			var point := hub + (out * 0.62 + direction * age + Vector3.DOWN * age * age) * radius
			var edge := lens.z.cross(direction).normalized() * radius * 0.1 * (1.0 - age)
			mesh.surface_set_color(Color(brass, 0.0))
			mesh.surface_add_vertex(point - direction * radius * 0.54)
			mesh.surface_set_color(Color(hot, FlashGuard.alpha(1.0 - age * age)))
			mesh.surface_add_vertex(point - edge)
			mesh.surface_add_vertex(point + edge)
	if on_body and _haul_age < LOAD_SPARK_TIME:
		var age := _haul_age / LOAD_SPARK_TIME
		for hand: float in [-1.0, 1.0]:
			var streak := cable_tip + side * hand * _load_size * 1.1 + pull * age * 3.0
			mesh.surface_set_color(Color(brass, 0.0))
			mesh.surface_add_vertex(streak - pull * 2.1 + side * hand * 0.46)
			mesh.surface_set_color(Color(hot, FlashGuard.alpha(1.0 - age)))
			mesh.surface_add_vertex(streak + side * 0.11)
			mesh.surface_add_vertex(streak - side * 0.11)
	mesh.surface_end()
	_haul_heat.visible = true


func _draw_cable(kit, centre: Vector3, smash: bool, delta: float) -> void:
	var toward: Vector3 = kit.anchor if kit.hooked else (_gone_anchor if _broke_age >= 0.0 or _let_go_age >= 0.0 else centre + _dry_dir)
	_cast_wake.visible = false
	_haul_heat.visible = false
	_swage.visible = false
	if _dunk_runner != null:
		_dunk_runner.visible = false
	for charge in _det_nodes:
		charge.visible = false
	if not kit.hooked and _let_go_age < 0.0:
		_bridle_reach = 0.0
	if cable_solver != null:
		cable_solver.reduced_motion = MotionPrefs.reduced_motion
	var tracking: bool = kit.hooked and kit.on_body and is_instance_valid(_cast_body) and _cast_body == kit.anchor_body
	if tracking:
		_cast_socket = kit.anchor
	elif kit.hooked and not kit.on_body and kit.anchor == _cast_contact:
		toward = _cast_socket
	else:
		cast_progress = 1.0
		_cast_contact = Vector3.INF
		_cast_body = null
	var on_socket := has_fixed_eye()
	var fresh: bool = not cable.visible or (kit.hooked and (not _was_hooked or (not tracking and kit.anchor.distance_to(_last_anchor) > ANCHOR_JUMP)))
	_was_hooked = kit.hooked
	if kit.hooked:
		_body_return = kit.on_body
		_last_anchor = kit.anchor
	_fairlead_yaw = fairlead_yaw(_fairlead_yaw, centre, kit.anchor if kit.hooked else toward, INF if fresh else delta)
	var bank: Basis = player.get_meta("carrier_bank", Basis.IDENTITY)
	var ball := fairlead_point(centre, _fairlead_yaw, bank)
	cable_origin = ball
	var mesh: ImmediateMesh = cable.mesh
	mesh.clear_surfaces()
	_cable_ink.clear_surfaces()
	var live := EventKinds.line_color("latched_world")
	var show_flight_head := false
	var flight_tip := Vector3.ZERO
	var flight_dir := _dry_dir
	var flight_live := false
	if kit.hooked:
		var arrived := _advance_cast(toward, _cast_duration if smash else delta)
		_dry_age = -1.0
		_let_go_age = -1.0
		_broke_age = -1.0
		var casting := cast_progress < 1.0
		var bite := arrived or (fresh and not casting)
		var gap: float = centre.distance_to(kit.anchor)
		var hauling: bool = smash or kit.winching or (kit.on_body and kit.reel_left > 0.0 and kit.reel_body == kit.anchor_body)
		var taut: bool = not casting and (hauling or gap >= kit.rope - TAUT_MARGIN)
		if not casting and (kit.on_body or on_socket):
			_load_at = cable_tip
			_load_size = clampf(COLLAR_MIN + gap * COLLAR_PER_METRE, COLLAR_MIN, COLLAR_MAX) if kit.on_body else GrappleSockets.RIM_RADIUS
			if bite or (taut and (not cable_taut or (hauling and cable_tension < 1.0)) and _load_age >= LOAD_SPARK_TIME):
				_load_age = 0.0
		if hauling and not casting:
			_haul_age = 0.0 if bite or cable_tension < 1.0 else minf(LOAD_SPARK_TIME, _haul_age + delta)
		else:
			_haul_age = LOAD_SPARK_TIME
		cable_taut = taut
		cable_tension = (1.0 if hauling else 0.78) if taut else clampf(gap / maxf(1.0, kit.rope), 0.15, 0.45)
		cable_radius = TAUT_RADIUS if taut else SLACK_RADIUS
		var color := live.lightened(TAUT_LIGHTEN) if taut else live.lightened(0.09)
		if casting:
			cable_tension = 0.0
			color = live.lightened(0.25)
		elif smash:
			color = EventKinds.line_color("smash_committed").lightened(FlashGuard.whiten(1.0 - clampf(_smash_age / SMASH_FLASH, 0.0, 1.0)))
		elif _line_mutation == "hot_wire":
			color = Parts.GRAPPLE_MUTATIONS.hot_wire.color.lightened(0.16 + 0.28 * cable_tension)
		var slack := maxf(kit.rope - gap - TAUT_MARGIN, 0.0)
		var target_sag := 0.0 if taut else minf(sqrt(3.0 * slack * gap / 8.0), MAX_SAG)
		if casting:
			_sag = minf(0.8, gap * 0.03) * sin(PI * cast_progress)
		elif bite or smash or HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
			_sag = target_sag
		else:
			_sag = move_toward(_sag, target_sag, delta * (TAKE_UP_SPEED if taut else FALL_SPEED))
		if bite:
			_trigger_bite_spark(cable_tip)
			if cable_solver != null:
				cable_solver.trigger_bite(1.0 if kit.on_body else 0.7)
		if cable_solver != null:
			cable_solver.step(delta, ball, cable_tip, taut, hauling)
		var shimmer := 0.0 if MotionPrefs.reduced_motion else (0.14 * sin(_clock * TAU * FlashGuard.rate(6.0)) * cable_tension)
		if taut and cable_solver != null:
			shimmer += 0.045 * cable_solver.load_energy * sin(_clock * TAU * FlashGuard.rate(9.0))
		_cable_material.albedo_color = color.lightened(clampf(0.18 * cable_tension + shimmer, 0.0, 0.5))
		_cable_material.emission_enabled = true
		_cable_material.emission = color
		_cable_material.emission_energy_multiplier = FlashGuard.spike(0.8, 1.8 * cable_tension) if cable_tension > 0.5 else 0.0
		var pts := _solve_points(ball, cable_tip, _sag, taut)
		if on_socket and not casting:
			GrappleSockets.lead_over_rim(pts, kit.anchor_normal)
		_ribbon_points(mesh, pts, cable_radius, _cable_ink)
		if casting:
			_bridle_reach = 0.0
		else:
			_draw_bridle(pts, centre, bank, _sag, delta)
			_draw_fittings(pts, gap)
			if hauling and not HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
				_draw_heat(kit.on_body)
		if (casting or not kit.on_body) and flight_head != null:
			if not casting and (bite or not flight_head.visible):
				flight_head.set_mode("world", bite, MotionPrefs.reduced_motion)
			show_flight_head = true
			flight_tip = cable_tip
			flight_dir = toward - ball
			flight_live = not casting
	elif _broke_age >= 0.0:
		cable_tension = 0.0
		_cable_material.emission_enabled = true
		_cable_material.emission_energy_multiplier = 0.0
		var t := _broke_age / BROKE_TIME
		cable_radius = TAUT_RADIUS
		_cable_material.albedo_color = Color(EventKinds.line_color("broke"), 1.0 - t * 0.5)
		var mid := ball.lerp(_gone_anchor, 0.5)
		var near := ball.lerp(mid, 1.0 - t * 0.35)
		var far := _gone_anchor.lerp(mid, 1.0 - t * 0.35)
		if cable_solver != null:
			cable_solver.step(delta, ball, near, false)
		var near_pts := _solve_points(ball, near, t * DRY_SAG, false)
		_ribbon_points(mesh, near_pts, cable_radius, _cable_ink)
		_ribbon(mesh, far, _gone_anchor, t * DRY_SAG, cable_radius, _cable_ink)
	elif _let_go_age >= 0.0:
		var t := _let_go_age / LET_GO_TIME
		cable_tension = 0.0
		cable_radius = SLACK_RADIUS
		cable_taut = false
		_cable_material.albedo_color = live
		_cable_material.emission_energy_multiplier = 0.0
		var tip := _gone_anchor.lerp(ball, t)
		if _body_return and not HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
			tip += _line_lens().global_basis.y * 1.35 * sin(PI * t)
		cable_tip = tip
		if cable_solver != null:
			cable_solver.step(delta, ball, tip, false)
		var pts := _solve_points(ball, tip, 0.0, false)
		_ribbon_points(mesh, pts, cable_radius, _cable_ink)
		_draw_bridle(pts, centre, bank, 0.0, delta)
		show_flight_head = true
		flight_tip = tip
		flight_dir = _gone_anchor - ball
	elif _dry_age >= 0.0:
		var reach := DRY_DART * clampf(_dry_age / DRY_REACH_AT, 0.0, 1.0)
		var slack := clampf((_dry_age - DRY_REACH_AT) / (DRY_TIME - DRY_REACH_AT), 0.0, 1.0)
		cable_radius = SLACK_RADIUS
		cable_taut = false
		_cable_material.albedo_color = Color(EventKinds.line_color("dry_fire"), 1.0 - slack * 0.6)
		_cable_material.emission_energy_multiplier = 0.0
		var tip := ball + _dry_dir * reach
		cable_tip = tip
		if cable_solver != null:
			cable_solver.step(delta, ball, tip, false)
		var pts := _solve_points(ball, tip, slack * DRY_SAG, false)
		_ribbon_points(mesh, pts, cable_radius, _cable_ink)
		show_flight_head = true
		flight_tip = tip
		flight_dir = _dry_dir
	cable.visible = mesh.get_surface_count() > 0
	_load_sparks.visible = _load_age < LOAD_SPARK_TIME and not HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion)
	if _load_sparks.visible:
		var sparks: ImmediateMesh = _load_sparks.mesh
		sparks.clear_surfaces()
		sparks.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_swarf(sparks, _load_at, _load_size, _load_age / LOAD_SPARK_TIME, _line_lens().global_basis)
		sparks.surface_end()
	if fairlead_spool != null:
		fairlead_spool.visible = cable.visible and not hardware_delegated
		if fairlead_spool.visible:
			var angle := cable_solver.spool_angle if cable_solver != null else 0.0
			fairlead_spool.sync(ball, toward, angle)
	if flight_head != null:
		flight_head.visible = show_flight_head and cable.visible and not hardware_delegated
		if flight_head.visible:
			flight_head.aim_along(flight_tip, flight_dir)
			flight_head.step_head(delta, flight_live, MotionPrefs.reduced_motion, live, cable_tension)
	if bite_spark != null and _bite_spark_mat != null:
		if _bite_spark_age >= 0.0 and _bite_spark_age < BITE_SPARK_TIME:
			var u := clampf(_bite_spark_age / BITE_SPARK_TIME, 0.0, 1.0)
			var spark_col := live.lightened(0.35)
			bite_spark.visible = true
			bite_spark.global_position = cable_tip if tracking else _bite_spark_at
			var size := 1.15 if MotionPrefs.reduced_motion else lerpf(1.7, 4.2, 1.0 - (1.0 - u) * (1.0 - u))
			if (on_socket or tracking) and not HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
				size *= 2.35 if on_socket else 1.8
				spark_col = EventKinds.role_color("amber").lightened(0.38)
			var spokes := Basis(Vector3.RIGHT, -atan2(1.0, 0.45))
			bite_spark.global_basis = (_line_lens().global_basis * spokes).scaled(Vector3.ONE * size)
			_bite_spark_mat.albedo_color = Color(spark_col.r, spark_col.g, spark_col.b, FlashGuard.alpha(1.0 - u))
			_bite_spark_mat.emission = spark_col
			_bite_spark_mat.emission_energy_multiplier = FlashGuard.spike(1.0, 3.2 * (1.0 - u * 0.6))
		else:
			bite_spark.visible = false


func _solve_points(from: Vector3, to: Vector3, sag: float, taut: bool) -> Array[Vector3]:
	if cable_solver != null:
		return cable_solver.sample_points(from, to, sag, taut)
	var points: Array[Vector3] = []
	for i in SEGMENTS + 1:
		var f := float(i) / float(SEGMENTS)
		points.append(from.lerp(to, f) + Vector3.DOWN * sag * 4.0 * f * (1.0 - f))
	return points


func _ribbon(mesh: ImmediateMesh, from: Vector3, to: Vector3, sag: float, radius: float, ink: ImmediateMesh = null, steps := SEGMENTS) -> void:
	var points: Array[Vector3] = []
	for index in steps + 1:
		var part := float(index) / float(steps)
		points.append(from.lerp(to, part) + Vector3.DOWN * sag * 4.0 * part * (1.0 - part))
	_ribbon_points(mesh, points, radius, ink)


func _line_lens() -> Camera3D:
	var active := get_viewport().get_camera_3d() if is_inside_tree() else null
	return active if active != null else camera


func _draw_bridle(points: Array[Vector3], centre: Vector3, bank: Basis, sag: float, delta: float) -> void:
	var target := 0.0 if _let_go_age >= 0.0 else BRIDLE_REACH
	var travel := BRIDLE_REACH * delta / BRIDLE_TRAVEL_TIME
	_bridle_reach = target if HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion) else move_toward(_bridle_reach, target, travel)
	var reach := minf(_bridle_reach, cable_origin.distance_to(cable_tip) * 0.5)
	if reach < 0.001:
		return
	for index in range(1, points.size()):
		var start := points[index - 1]
		var segment := points[index] - start
		var length := segment.length()
		if length < reach:
			reach -= length
			continue
		var joint := start + segment * (reach / length)
		var axis := segment / length
		_swage.global_position = joint
		_swage.global_basis = Basis.looking_at(axis, Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT)
		_swage.visible = true
		for angle in [-BRIDLE_ANGLE, BRIDLE_ANGLE]:
			var root := fairlead_point(centre, _fairlead_yaw + angle, bank)
			_ribbon(cable.mesh, root, joint, sag * 0.125, STAY_RADIUS, _cable_ink, 5)
		return


func _draw_fittings(points: Array[Vector3], span: float) -> void:
	if span < 1.5:
		return
	if not _det_nodes.is_empty():
		var count := clampi(ceili(span / float(Parts.GRAPPLE_MUTATIONS.det_cord.spacing_m)), 2, _det_nodes.size())
		for index in count:
			_seat_fitting(_det_nodes[index], points, float(index + 1) / (count + 1))
	if _dunk != null and _dunk.held():
		if _dunk_runner == null:
			_dunk_runner = HarpoonPhysicsRig.make_swage("line_drive")
			_dunk_runner.name = "DunkRunner"
			var finish := _cable_material.duplicate() as StandardMaterial3D
			finish.albedo_texture = null
			finish.albedo_color = Color.WHITE
			finish.vertex_color_use_as_albedo = true
			finish.vertex_color_is_srgb = true
			finish.emission_enabled = true
			finish.emission = EventKinds.role_color("amber")
			finish.emission_energy_multiplier = 0.6
			_dunk_runner.material_override = finish
			add_child(_dunk_runner)
		var remaining: float = 0.5 if MotionPrefs.reduced_motion else _dunk.window_ratio()
		_seat_fitting(_dunk_runner, points, lerpf(0.84, 0.36, remaining))


static func _seat_fitting(fitting: MeshInstance3D, points: Array[Vector3], fraction: float) -> void:
	var sample := fraction * (points.size() - 1)
	var index := floori(sample)
	var axis := points[index].direction_to(points[index + 1])
	if axis.is_zero_approx():
		return
	fitting.global_position = points[index].lerp(points[index + 1], sample - index)
	fitting.global_basis = Basis.looking_at(axis, Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT)
	fitting.visible = true


func _ribbon_points(mesh: ImmediateMesh, points: Array[Vector3], radius: float, ink: ImmediateMesh = null, tint := Color.WHITE) -> void:
	var lens := _line_lens()
	var eye := lens.global_position
	var focal := focal_px(lens)
	var to_tip := 0.0
	if ink != null:
		for index in range(1, points.size()):
			to_tip += points[index - 1].distance_to(points[index])
		ink.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	if tint != Color.WHITE:
		mesh.surface_set_color(tint)
	for index in points.size():
		var point := points[index]
		var tangent := points[mini(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]
		var to_eye := eye - point
		var side := tangent.cross(to_eye)
		side = side.normalized() if side.length_squared() > 0.000001 else lens.global_basis.x
		var dist := maxf(to_eye.length(), 0.5)
		var pixel := dist / focal
		var half := maxf(radius, MIN_PX * 0.5 * pixel)
		if ink != null:
			if index > 0:
				to_tip -= points[index - 1].distance_to(point)
			var scale_px := 0.5 * pixel * radius / TAUT_RADIUS
			half = clampf(radius, TAUT_MIN_PX * scale_px, TAUT_MAX_PX * scale_px)
			var backing := point - (to_eye / dist) * 0.014
			var edge := side * (half + INK_PX * pixel * minf(radius / SLACK_RADIUS, 1.0))
			ink.surface_add_vertex(backing + edge)
			ink.surface_add_vertex(backing - edge)
			mesh.surface_set_uv(Vector2(0.0, to_tip / SERVING_SPACING))
		mesh.surface_add_vertex(point + side * half)
		if ink != null:
			mesh.surface_set_uv(Vector2(1.0, to_tip / SERVING_SPACING))
		mesh.surface_add_vertex(point - side * half)
	mesh.surface_end()
	if ink != null:
		ink.surface_end()


func set_ride(ride) -> void:
	_ride = ride


static func clamp_on_cable(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < 0.0001:
		return a
	return a + ab * clampf((p - a).dot(ab) / len2, 0.0, 1.0)


func _draw_hanger(centre: Vector3, delta: float) -> void:
	var mesh: ImmediateMesh = hanger.mesh
	mesh.clear_surfaces()
	_hanger_ink.clear_surfaces()
	var on: bool = _ride != null and _ride.active and _ride.cable_from != _ride.cable_to
	var fresh := on and not _hanger_was_on
	hanger_fresh = fresh
	_hanger_was_on = on
	hanger.visible = on
	if not on:
		return
	var clamp_at := clamp_on_cable(_ride.cable_from, _ride.cable_to, centre)
	_hanger_yaw = fairlead_yaw(_hanger_yaw, centre, clamp_at, INF if fresh else delta)
	var bank: Basis = player.get_meta("carrier_bank", Basis.IDENTITY)
	hanger_from = fairlead_point(centre, _hanger_yaw, bank)
	hanger_to = clamp_at
	_hanger_material.albedo_color = EventKinds.line_color("latched_world").lightened(TAUT_LIGHTEN)
	_ribbon(mesh, hanger_from, hanger_to, 0.0, TAUT_RADIUS, _hanger_ink)
	var joint := hanger_from.move_toward(hanger_to, minf(BRIDLE_REACH, hanger_from.distance_to(hanger_to) * 0.5))
	for angle in [-BRIDLE_ANGLE, BRIDLE_ANGLE]:
		_ribbon(mesh, fairlead_point(centre, _hanger_yaw + angle, bank), joint, 0.0, STAY_RADIUS, _hanger_ink, 5)
	var along: Vector3 = (_ride.cable_to - _ride.cable_from).normalized() * CLAMP_HALF
	var grip := Vector3.DOWN * (CLAMP_RADIUS - CABLE_RADIUS)
	_ribbon(mesh, clamp_at - along + grip, clamp_at + along + grip, 0.0, CLAMP_RADIUS, _hanger_ink, 2)


func _draw_lock(kit, ball: Vector3) -> void:
	var mesh: ImmediateMesh = brackets.mesh
	mesh.clear_surfaces()
	var casting := cast_progress < 1.0
	var locked: bool = casting or (_state == "locked" and not kit.hooked)
	brackets.visible = locked
	if not locked:
		lock_scale = 1.0
		return
	var at: Vector3 = _cast_socket if casting else kit.aim.get("socket", kit.aim.get("point", Vector3.ZERO))
	var closing := LOCK_FROM_SCALE - (LOCK_FROM_SCALE - 1.0) * clampf(_lock_age / LOCK_CLOSE, 0.0, 1.0)
	lock_scale = lerpf(1.0, 0.7, cast_progress) if casting else closing * motion_factor("locked")
	var lens := _line_lens()
	var depth := maxf(lens.global_position.distance_to(at), 0.5)
	var half := (BRACKET_BASE + depth * BRACKET_PER_METRE) * lock_scale
	_bracket_material.albedo_color = EventKinds.line_color("locked")
	var right := lens.global_basis.x
	var up := lens.global_basis.y
	var width := MARK_PX * depth / focal_px(lens)
	# Project the cage into the socket plane. Close around the true target
	# before the corners touch the uprights, retaining a legible minimum.
	var centre := lens.to_local(ball)
	var socket := lens.to_local(at)
	var offset := Vector2.ZERO
	var rim := 0.0
	if centre.z < -Tuning.RADIUS and socket.z < 0.0:
		var scale := socket.z / centre.z
		var gap := socket - centre * scale
		offset = Vector2(gap.x, gap.y)
		rim = Tuning.RADIUS * scale
		var room := maxf(absf(gap.x) - 1.20 * rim, absf(gap.y) - 1.40 * rim)
		half = minf(half, maxf(9.0 * width, room - width))
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]:
		var tip: Vector3 = at + (right * corner.x + up * corner.y) * half
		var reach := half * BRACKET_TICK * 2.0
		if rim > 0.0:
			# Fade only the crossing corner. A lock directly over the pilot stays readable.
			var edge: Vector2 = offset + corner * half
			var outside := smoothstep(1.05, 1.34, edge.length() / rim)
			var direct := 1.0 - smoothstep(0.70, 1.12, offset.length() / rim)
			mesh.surface_set_color(Color(Color.WHITE, maxf(outside, direct)))
		_bar(mesh, tip, tip - right * corner.x * reach, up, width)
		_bar(mesh, tip, tip - up * corner.y * reach, right, width)
	if casting:
		mesh.surface_end()
		return
	mesh.surface_set_color(Color.WHITE)
	var lock_grip := String(kit.aim.get("grip", ""))
	if lock_grip == "flail":
		_hook_mark(mesh, at - up * half * HOOK_DROP, right, up, half * HOOK_SIZE, width)
	elif lock_grip == "reel" or (lock_grip == "" and int(kit.aim.get("state", Augments.AIM_NONE)) == Augments.AIM_BODY):
		# Inward pull chevron ticks (colour-independent REEL carrier)
		var che := half * 0.45
		_bar(mesh, at + right * (half + che), at + right * half * 0.72 + up * che * 0.5, up, width)
		_bar(mesh, at + right * (half + che), at + right * half * 0.72 - up * che * 0.5, up, width)
		_bar(mesh, at - right * (half + che), at - right * half * 0.72 + up * che * 0.5, up, width)
		_bar(mesh, at - right * (half + che), at - right * half * 0.72 - up * che * 0.5, up, width)
	if Harpoon.warden_guarded(kit.aim):
		# Crossed guard bars for unstaggered Warden lock
		var diag := half * 0.68
		_bar(mesh, at - right * diag - up * diag, at + right * diag + up * diag, (up - right).normalized(), width * 1.15)
		_bar(mesh, at - right * diag + up * diag, at + right * diag - up * diag, (up + right).normalized(), width * 1.15)
	mesh.surface_end()
	if lock_grip == "pole":
		_circle(mesh, at, half * POLE_RING, camera.global_position)


func _draw_swing_arc(snap: Dictionary, ball: Vector3) -> void:
	if swing_arc == null:
		return
	var mesh: ImmediateMesh = swing_arc.mesh
	mesh.clear_surfaces()
	var hooked := bool(snap.get("hooked", false))
	var on_body := bool(snap.get("on_body", false))
	var aim: Dictionary = snap.get("aim", {})
	var aim_state := int(aim.get("state", Augments.AIM_NONE))
	var show_world_swing := (hooked and not on_body) or (not hooked and (aim_state == Augments.AIM_REACH or aim_state == Augments.AIM_ASSIST))
	swing_arc.visible = show_world_swing
	if not show_world_swing:
		return
	var anchor: Vector3 = snap.get("anchor", Vector3.ZERO) if hooked else aim.get("point", Vector3.ZERO)
	var rope: float = float(snap.get("rope", ball.distance_to(anchor)))
	var vel: Vector3 = snap.get("velocity", Vector3.ZERO)
	var pts := Harpoon.swing_arc_points(ball, vel, anchor, rope, 10)
	if pts.size() < 2:
		swing_arc.visible = false
		return
	var col := EventKinds.line_color("latched_world" if hooked else "locked")
	_swing_arc_material.albedo_color = Color(col, 0.58 if hooked else 0.45)
	var lens := _line_lens()
	var focal := focal_px(lens)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(1, pts.size()):
		var point := pts[index]
		var step_vector := point - pts[index - 1]
		var to_eye := lens.global_position - point
		var taper := 1.0 - 0.6 * index / pts.size()
		var wing := step_vector.cross(to_eye).normalized() * (3.0 * taper * to_eye.length() / focal)
		var tail := point - step_vector * 0.42
		mesh.surface_add_vertex(tail + wing)
		mesh.surface_add_vertex(point)
		mesh.surface_add_vertex(tail - wing)
	mesh.surface_end()


func _hook_mark(mesh: ImmediateMesh, top: Vector3, right: Vector3, up: Vector3, size: float, width: float) -> void:
	var bottom := top - up * size
	_bar(mesh, top, bottom, right, width)
	_bar(mesh, bottom, bottom - right * size * 0.6, up, width)
	_bar(mesh, bottom - right * size * 0.6, bottom - right * size * 0.6 + up * size * 0.4, right, width)


func _add_ink_underlay(parent_node: MeshInstance3D, label: String, over := true) -> MeshInstance3D:
	var underlay := MeshInstance3D.new()
	underlay.name = label
	underlay.mesh = ImmediateMesh.new()
	underlay.material_override = HarpoonPhysicsRig.ink_material(over)
	underlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	underlay.extra_cull_margin = 4096.0
	parent_node.add_child(underlay)
	return underlay


func _draw_latch(kit, ball: Vector3, delta: float, snap := {}) -> void:
	var on_body: bool = kit.hooked and kit.on_body and cast_progress >= 1.0
	var on_world: bool = kit.hooked and not kit.on_body and cast_progress >= 1.0
	if on_body:
		_seat_barb(kit, ball, delta)
	else:
		_free_barb()
	post_ring.visible = on_world
	var ring: ImmediateMesh = post_ring.mesh
	ring.clear_surfaces()
	var ring_ink := post_ring.get_node_or_null("PostRingInk") as MeshInstance3D
	if ring_ink != null:
		(ring_ink.mesh as ImmediateMesh).clear_surfaces()
	if on_world:
		_ring_material.albedo_color = EventKinds.line_color("latched_world")
		var r := POST_RING * motion_factor("latched_world")
		if _bite_spark_age >= 0.0 and not HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
			r *= 1.0 + 0.48 * pow(1.0 - _bite_spark_age / BITE_SPARK_TIME, 2.0)
		var eye := _line_lens().global_position
		_circle(ring, cable_tip, r, eye)
		if ring_ink != null:
			_circle(ring_ink.mesh as ImmediateMesh, cable_tip, r, eye, 2.2)
	if on_body and collar != null:
		var grip := String(snap.get("grip", kit.grip))
		var mesh: ImmediateMesh = collar.mesh
		var eye := _line_lens().global_position
		if grip == "pole":
			var frac := Harpoon.pole_countdown_fraction(snap)
			var pole_r := collar_radius * collar_scale * (1.25 + 0.35 * frac)
			_arc(mesh, kit.anchor, pole_r, eye, frac)
		var grace_frac := Harpoon.chain_grace_fraction(snap)
		if grace_frac > 0.0:
			_arc(mesh, kit.anchor, collar_radius * collar_scale * 1.48, eye, grace_frac)


func _seat_barb(kit, ball: Vector3, delta: float) -> void:
	if barb == null:
		var head := HarpoonPhysicsRig.make_head()
		head.name = "Barb"
		head.scale = Vector3.ONE * (BARB_SIZE / 0.34)
		head.set_mode("bite", true)
		add_child(head)
		barb = head
		_collar_material = _material(true)
		collar = _node("Collar", _collar_material)
		_add_ink_underlay(collar, "CollarInk")
	var color := EventKinds.line_color("latched_body")
	_collar_material.albedo_color = color
	barb.visible = not hardware_delegated
	if barb.visible and barb is HarpoonPhysicsRig.HarpoonHead:
		var head := barb as HarpoonPhysicsRig.HarpoonHead
		head.aim_along(kit.anchor, kit.anchor - ball)
		head.step_head(delta, true, false, color)
	else:
		barb.global_position = kit.anchor
	var gap: float = ball.distance_to(kit.anchor)
	collar_radius = clampf(COLLAR_MIN + gap * COLLAR_PER_METRE, COLLAR_MIN, COLLAR_MAX)
	collar_scale = motion_factor("latched_body")
	collar.visible = true
	var mesh: ImmediateMesh = collar.mesh
	mesh.clear_surfaces()
	var collar_ink := collar.get_node_or_null("CollarInk") as MeshInstance3D
	var ink_mesh: ImmediateMesh = collar_ink.mesh as ImmediateMesh if collar_ink != null else null
	if ink_mesh != null:
		ink_mesh.clear_surfaces()
	var eye := _line_lens().global_position
	_draw_shoes(kit, collar_radius * collar_scale)
	_circle(mesh, kit.anchor, collar_radius * collar_scale, eye)
	if ink_mesh != null:
		_circle(ink_mesh, kit.anchor, collar_radius * collar_scale, eye, 2.2)
	for i in collar_rings:
		var rr := collar_radius * collar_scale * (1.0 + RING_STEP * float(i + 1))
		_circle(mesh, kit.anchor, rr, eye)
		if ink_mesh != null:
			_circle(ink_mesh, kit.anchor, rr, eye, 2.2)


func _draw_shoes(kit, radius: float) -> void:
	if not is_instance_valid(kit.anchor_body):
		_clamp_shoes.visible = false
		return
	var target: Node3D = kit.anchor_body
	var heavy: bool = kit.grip == "pole" or Augments.anchor_line(target)
	if not heavy:
		heavy = DamageFamilies.armour_of(target) == "plated" or ("kind" in target and Roster.row(target.kind).get("chassis") == "heavy")
	var count := 4 if heavy else 2
	var spread := 1.0
	if not HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
		if _bite_spark_age >= 0.0:
			spread += 0.52 * (1.0 - smoothstep(0.0, 0.105, _bite_spark_age))
		var stroke := _haul_age / LOAD_SPARK_TIME
		spread -= sin(TAU * stroke) * (1.0 - stroke) * (0.26 if heavy else 0.18)
	var lens := _line_lens().global_basis
	var mesh: ImmediateMesh = _clamp_shoes.mesh
	var ink := EventKinds.role_color("slate").darkened(0.75)
	var brass := EventKinds.role_color("amber")
	var edge := brass.lightened(0.32)
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in count:
		var radial := lens.x.rotated(lens.z, TAU * index / count + (PI * 0.25 if heavy else 0.0))
		var tangent := lens.z.cross(radial)
		var joint: Vector3 = kit.anchor + radial * radius * spread
		var wing := tangent * radius * (0.34 if heavy else 0.43)
		mesh.surface_set_color(ink)
		_bar(mesh, joint - wing, joint + wing, radial, radius * 0.28)
		mesh.surface_set_color(brass)
		_bar(mesh, joint - wing * 0.82, joint + wing * 0.82, radial, radius * 0.16)
		for hand: float in [-1.0, 1.0]:
			var heel := joint + wing * hand
			var tooth := heel - (radial + tangent * hand * 0.46) * radius * 0.27
			mesh.surface_set_color(ink)
			_bar(mesh, heel + radial * radius * 0.14, tooth, tangent, radius * 0.2)
			mesh.surface_set_color(edge)
			_bar(mesh, heel + radial * radius * 0.08, tooth + radial * radius * 0.05, tangent, radius * 0.1)
	mesh.surface_end()
	_clamp_shoes.visible = true


func _free_barb() -> void:
	_clamp_shoes.visible = false
	if barb != null:
		barb.free()
		barb = null
	if collar != null:
		collar.free()
		collar = null
	collar_radius = 0.0
	collar_scale = 1.0


func _draw_pop() -> void:
	var mesh: ImmediateMesh = pop.mesh
	mesh.clear_surfaces()
	pop.visible = _pop_age >= 0.0
	if _pop_age < 0.0:
		return
	var progress := _pop_age / POP_TIME
	_pop_material.albedo_color = Color(EventKinds.line_color("smash_lands"), FlashGuard.alpha(1.0 - progress))
	var radius := COLLAR_MIN * (2.0 if MotionPrefs.reduced_motion else 1.0 + progress * 2.0)
	_circle(mesh, _pop_at, radius, _line_lens().global_position)


func _circle(mesh: ImmediateMesh, centre: Vector3, radius: float, toward: Vector3, width_scale := 1.0) -> void:
	_arc(mesh, centre, radius, toward, 1.0, width_scale)


func _arc(mesh: ImmediateMesh, centre: Vector3, radius: float, toward: Vector3, fraction: float, width_scale := 1.0) -> void:
	var segs := maxi(2, ceili(32.0 * clampf(fraction, 0.0, 1.0)))
	if fraction <= 0.01:
		return
	var axis := (toward - centre).normalized()
	if axis.length_squared() < 0.5:
		axis = Vector3.UP
	var basis := Basis.looking_at(axis, Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT)
	var lens := _line_lens()
	var depth := maxf(lens.global_position.distance_to(centre), 0.5)
	var half := MARK_PX * width_scale * depth * 0.5 / focal_px(lens)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in segs + 1:
		var angle := TAU * clampf(fraction, 0.0, 1.0) * float(i) / float(segs)
		var out: Vector3 = basis * Vector3(cos(angle), sin(angle), 0.0)
		mesh.surface_add_vertex(centre + out * (radius + half))
		mesh.surface_add_vertex(centre + out * (radius - half))
	mesh.surface_end()


func _bar(mesh: ImmediateMesh, a: Vector3, b: Vector3, across: Vector3, width: float) -> void:
	var side := across * width * 0.5
	mesh.surface_add_vertex(a + side)
	mesh.surface_add_vertex(a - side)
	mesh.surface_add_vertex(b + side)
	mesh.surface_add_vertex(a - side)
	mesh.surface_add_vertex(b - side)
	mesh.surface_add_vertex(b + side)
