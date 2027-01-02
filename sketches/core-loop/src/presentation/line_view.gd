extends Node3D

const EventKinds := preload("res://src/core/event_kinds.gd")
const Augments := preload("res://src/movement/augments.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const HarpoonPhysicsRig := preload("res://src/presentation/harpoon_physics_rig.gd")
const GrappleSockets := preload("res://src/presentation/grapple_sockets.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const Parts := preload("res://src/build/parts.gd")
const HotWire := preload("res://src/combat/hot_wire.gd")
const BITE_SPARK_TIME := 0.24
# A ray of the bite's star is this long before it is scaled, and at most this share of its distance to the lens: a bite
# close by never covers the ball.
const BITE_SPARK_RAY := 0.48
const BITE_SPARK_MOST := 0.17
const LOAD_SPARK_TIME := 0.28
const CAST_SPEED := 112.0
const CAST_MAX_TIME := 0.25
const CAST_START := 0.38
const HOOK_MARK_M := 0.55
# A hook that is stopped close by is home again at once, instead of standing on the arm as a stub.
const EMPTY_HOME_SPEED := 40.0
const EMPTY_HOME_MIN_S := 0.08
# A rope towards the lens: from which share of the ball's depth it thins, where it is gone, how wide it stays over the ball.
const LENS_THINS := 0.7
const LENS_GONE := 0.3
const OVER_BALL := 0.2


const MIN_PX := 6.0
const REF_HEIGHT := 1080.0
const SLACK_RADIUS := 0.115
const TAUT_RADIUS := 0.2
# A hot line that swings fast enough to cut is this much thicker, and burns in its full colour.
const CUTTING_THICK := 1.7
const CUTTING_BRIGHT := 0.0
const TAUT_LIGHTEN := 0.4
const TAUT_MIN_PX := 16.0
const TAUT_MAX_PX := 26.0
const INK_PX := 2.4
# A line about to part: how thick the knot on it is, and how far it reaches, as a share of the line.
# It runs into the collar before the ball, where the line parts, and from there on only a thin core goes on.
const KNOT := 2.3
const KNOT_LENGTH := 0.16
const KNOT_COLLAR := 1.7
const KNOT_CORE := 0.4
# How far to each side of the collar's middle the line changes from thick to thin: inside the collar, where nobody sees it.
const KNOT_STEP_M := 0.3
# Over which share of the line behind the collar its waves grow: a straight line runs through the collar.
const KNOT_CALM := 0.25
# That line is drawn with this many pieces for each of the others, so a swelling has no corners.
const KNOT_FINE := 4
# The knot starts at the far end of the rope that keeps this much of its width.
const KNOT_SHARE := 0.75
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
# How high an empty throw's hook comes home over the line it flew out on, as a share of its length. The rope hangs
# through by a quarter of that, so no part of it dips below that line and into the ground.
const EMPTY_RISE := 0.06
# How long a rope that flew all the way takes to drop.
const DRY_DROP := 0.35
const LET_GO_TIME := 0.15
const BROKE_TIME := 0.3
# A hook that came off with its work not done: the rope falls for this long, then it is drawn home. The whole of it is
# dull, so it never looks like a release that worked.
const SLACK_FALL := 0.5
const SLACK_TIME := 0.75
const SLACK_DROP := 22.0
const SLACK_SAG := 0.3
const SLACK_SAG_MOST := 5.0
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
var _hot_wire := HotWire.new()
var cable_origin := Vector3.ZERO
var cable_tip := Vector3.ZERO
var cast_progress := 1.0
var _cast_duration := 0.0
var _cast_contact := Vector3.INF
var _cast_socket := Vector3.ZERO
var _cast_body: Node3D
var _cast_wake: MeshInstance3D
var _load_sparks: MeshInstance3D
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
# Set by the rig while the forged ring holds the anchor: the post ring is then only the bite's flash.
var ring_marks := false
var pop: MeshInstance3D
var cable_solver: HarpoonPhysicsRig.CableSolver
var fairlead_spool: HarpoonPhysicsRig.FairleadSpool
var flight_head: HarpoonPhysicsRig.HarpoonHead
var hardware_delegated := false
var swing_arc: MeshInstance3D
var _swing_arc_material: StandardMaterial3D

var _knot_from := -1.0
var _knot_at := -1.0
var _collar_at := 0.0
var _collar_step := 0.0
# How far the line has settled after the warning began, 0 to 1.
var _calm := 0.0
var _clock := 0.0
var _state := "searching"
var _lock_age := 0.0
var _lock_target: Node3D
var _smash_age := 0.0
var _dry_age := -1.0
var _dry_dir := Vector3.FORWARD
var _empty_out := false
var _empty_was := -1.0
# Where throw_to sent the empty throw that is out, and how long it flies there. 0 seconds: it flies where it was thrown.
var _sent_at := Vector3.ZERO
var _sent_s := 0.0
var _sent_new := false
var _empty_age_was := -1.0
var _dry_reach := DRY_DART
var _dry_out := DRY_REACH_AT
var _dry_time := DRY_TIME
var _let_go_age := -1.0
var _broke_age := -1.0
var _slack_age := -1.0
var _gone_anchor := Vector3.ZERO
var _pop_age := -1.0
var _pop_at := Vector3.ZERO
var _cable_material: StandardMaterial3D
var _fuse_material: StandardMaterial3D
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
	_fuse_material = _material()
	_fuse_material.vertex_color_use_as_albedo = true
	_fuse_material.vertex_color_is_srgb = true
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
	if events.has_signal("hook_went_slack"):
		events.hook_went_slack.connect(_on_slack)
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
	var brass := EventKinds.role_color("amber").darkened(0.35)
	var seam := brass.darkened(0.74)
	# The line's own colour multiplies this picture. Three lays of the rope take it back out and stay bare steel, the
	# fourth carries it, so the rope reads as wire and still says whose it is.
	var live := EventKinds.line_color("latched_world").lightened(TAUT_LIGHTEN)
	var least := minf(live.r, minf(live.g, live.b))
	var bare := Color(least / live.r, least / live.g, least / live.b) * 1.15
	for column in weave.get_width():
		var across := (column + 0.5) / weave.get_width() * 2.0 - 1.0
		var bevel := sqrt(1.0 - across * across)
		var glint := exp(-15.0 * pow(across + 0.32, 2.0))
		var serving := brass * (0.63 + 0.46 * bevel + 0.43 * glint)
		var winding := asin(across) * 0.36
		for row in weave.get_height():
			var twist := TAU * (row / 16.0 + winding)
			var groove := pow(0.5 + 0.5 * cos(twist), 4.0)
			var steel := 0.20 + 0.58 * bevel + 0.47 * glint - 0.42 * groove
			var color := Color(steel, steel, steel)
			if not hot and floori(twist / TAU + 0.5) & 3 != 0:
				color = bare * steel
			if hot and absf(absf(across) - 0.46) < 0.14:
				color = Parts.GRAPPLE_MUTATIONS.hot_wire.color.lightened(0.4)
			var band := absi(row - 128)
			if band <= 11:
				color = serving if band >= 2 and band <= 9 else seam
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
		if _dry_age >= _dry_time:
			_dry_age = -1.0
	if _let_go_age >= 0.0:
		_let_go_age += delta
		if _let_go_age >= LET_GO_TIME:
			_let_go_age = -1.0
	if _broke_age >= 0.0:
		_broke_age += delta
		if _broke_age >= BROKE_TIME:
			_broke_age = -1.0
	if _slack_age >= 0.0:
		_slack_age += delta
		if _slack_age >= SLACK_TIME:
			_slack_age = -1.0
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
	var from: Vector3 = player.shown_position()
	var gap := from.distance_to(_cast_socket)
	_cast_duration = clampf(gap / CAST_SPEED, 0.06, CAST_MAX_TIME)
	# A hook that is out already goes on from there.
	cast_progress = _cast_at(from.distance_to(cable_tip) / maxf(gap, 0.01)) if _empty_out and cable.visible else 0.0
	cable_tip = from
	cable_solver.trigger_launch()
	flight_head.set_mode("launch")


# How far a cast has flown at this progress, and the progress at which it has flown so far.
static func _cast_travel(progress: float) -> float:
	return progress * lerpf(CAST_START, 1.0, progress)


static func _cast_at(travel: float) -> float:
	var bend := 1.0 - CAST_START
	return clampf((sqrt(CAST_START * CAST_START + 4.0 * bend * travel) - CAST_START) / (2.0 * bend), 0.0, 0.95)


# An empty throw on its way: 0 to 1 out, 1 to 2 home again, below 0 none.
func empty_way() -> float:
	var age: float = player.kit.empty_age
	if age < 0.0:
		return -1.0
	age += Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var out := _sent_s if _sent_s > 0.0 else clampf(player.kit.empty_reach / CAST_SPEED, 0.06, CAST_MAX_TIME)
	var back: float = FeelTuning.live().empty_throw_s - out
	if _sent_s <= 0.0:
		back = clampf(player.kit.empty_reach / EMPTY_HOME_SPEED, EMPTY_HOME_MIN_S, back)
	if age < out:
		return age / out
	# At home it is drawn once more, or the rope would end on its way.
	return minf(2.0, 1.0 + (age - out) / back) if age < out + back + 1.0 / Engine.physics_ticks_per_second else -1.0


func has_fixed_eye() -> bool:
	return _cast_contact != Vector3.INF and _cast_body == null and _cast_socket != _cast_contact


func _on_line_state(state: String, target: Node3D, at: Vector3, cause: String) -> void:
	if state == "dry_fire" and cause == "home":
		_state = state
		return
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
			_dry_reach = DRY_DART
			_dry_out = DRY_REACH_AT
			_dry_time = DRY_TIME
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


# The line's own end follows in the same tick (_on_line_state) and says where the hook was. The falling rope is drawn
# instead of it.
func _on_slack(_reason: String, _at: Vector3) -> void:
	_slack_age = 0.0


# How far a hook that came off undone is on its way: 0 as it slips, 1 as it is home again. -1: none is.
func slack_way() -> float:
	return _slack_age / SLACK_TIME if _slack_age >= 0.0 else -1.0


# The throw that just found no hold was meant for something: the rope flies there for all to see. A hook that is out
# comes home from there, a throw that is already over drops.
func throw_to(at: Vector3, seconds: float) -> void:
	if player.kit.empty_age >= 0.0:
		_sent_at = at
		_sent_s = clampf(seconds, 0.06, FeelTuning.live().empty_throw_s * 0.8)
		_sent_new = true
		return
	var from: Vector3 = player.shown_position()
	_dry_age = 0.0
	_dry_dir = from.direction_to(at)
	_dry_reach = from.distance_to(at)
	_dry_out = seconds
	_dry_time = seconds + DRY_DROP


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


# The level direction in which the rope leaves the ball.
func rope_way() -> Vector3:
	return Vector3(-sin(_fairlead_yaw), 0.0, -cos(_fairlead_yaw))


# Where the hook is while it is out and holds nothing, Vector3.INF at any other time.
func loose_hook() -> Vector3:
	return cable_tip if cable.visible and not player.kit.hooked else Vector3.INF


# How much of its width the rope keeps at this place. It runs out before the lens would cut it open, and over the ball it
# is a wire that still shows the way.
func rope_share(at: Vector3) -> float:
	var lens := _line_lens()
	var eye := lens.global_position
	var ahead := -lens.global_basis.z
	var ball: Vector3 = player.shown_position() - eye
	var depth := ball.dot(ahead)
	if depth <= 0.0:
		return 1.0
	var deep := (at - eye).dot(ahead)
	var gone := clampf((cable_tip - eye).dot(ahead) / depth, LENS_GONE, LENS_THINS - 0.1)
	var share := smoothstep(gone, LENS_THINS, deep / depth)
	var beside := ball.cross(eye.direction_to(at)).length()
	var over := smoothstep(0.0, 1.0, depth - deep) * smoothstep(FAIRLEAD_RADIUS + 0.1, FAIRLEAD_RADIUS - 0.1, beside)
	return share * lerpf(1.0, OVER_BALL, over)


# How many metres one pixel covers at this place.
func metres_per_px(at: Vector3) -> float:
	var lens := _line_lens()
	return lens.global_position.distance_to(at) / focal_px(lens)


func _advance_cast(toward: Vector3, delta: float) -> bool:
	cable_tip = toward
	if cast_progress >= 1.0:
		return false
	cast_progress += delta / _cast_duration
	if cast_progress >= 1.0 - 0.00001 or HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion):
		cast_progress = 1.0
		return true
	cable_tip = cable_origin.lerp(toward, _cast_travel(cast_progress))
	_draw_hook_mark(HOOK_MARK_M, sin(PI * cast_progress))
	return false


# Pale barbs round the end of a rope in flight: the pilots' hooks are dark, and so is much of the ground.
# `limp`: the claw hangs open and grey, its barbs spread and its point gone.
func _draw_hook_mark(most_m: float, swell: float, limp := false) -> void:
	var lens := _line_lens()
	var to_eye := lens.global_position - cable_tip
	var side := (cable_tip - cable_origin).cross(to_eye).normalized()
	if side.is_zero_approx():
		return
	var along := to_eye.normalized().cross(side)
	var pixel := to_eye.length() / focal_px(lens)
	var span := minf(most_m, 16.0 * pixel) * (0.72 + 0.28 * swell) * rope_share(cable_tip)
	if span < pixel:
		return
	var tip := cable_tip + along * span * (0.15 if limp else 0.9)
	var brass := EventKinds.line_color("dry_fire") if limp else EventKinds.role_color("amber")
	var glint := brass.lightened(0.2) if limp else brass.lightened(FlashGuard.whiten(0.85))
	var ink := EventKinds.role_color("slate").darkened(0.8)
	var wake: ImmediateMesh = _cast_wake.mesh
	wake.clear_surfaces()
	wake.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for hand in [-1.0, 1.0]:
		var out := side * span * float(hand)
		var shoulder := cable_tip + out * (1.35 if limp else 1.0) + along * span * (0.75 if limp else -0.65)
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
		wake.surface_add_vertex(cable_tip + out * 1.18 - along * span * (0.6 if limp else (3.7 if hand > 0.0 else 2.9)))
	wake.surface_end()
	_cast_wake.visible = true


func _swarf(mesh: ImmediateMesh, centre: Vector3, reach: float, age: float, lens: Basis) -> void:
	var brass := EventKinds.role_color("amber")
	var hot := Color(brass.lightened(FlashGuard.whiten(0.84)), FlashGuard.alpha(1.0 - age * age))
	for index in 10:
		var angle := index * 2.4 + 0.32
		var out := lens.x * cos(angle) + lens.y * sin(angle)
		var across := lens.z.cross(out) * reach * 0.024 * (1.0 - 0.6 * age)
		var speed := 1.35 + 0.36 * (index % 4)
		var tip := centre + out * reach * (0.82 + speed * age) + Vector3.DOWN * reach * age * age
		var tail := tip - (out * speed + Vector3.DOWN * 2.0 * age) * reach * 0.32
		# A sliver: it fades out behind, is widest two thirds along and ends in a point.
		var belly := tail.lerp(tip, 0.68)
		for ends: Array in [[tail, belly - across, belly + across], [belly + across, belly - across, tip]]:
			for at: Vector3 in ends:
				mesh.surface_set_color(Color(brass, 0.0) if at == tail else hot if at == tip else Color(brass.lerp(hot, 0.5), hot.a))
				mesh.surface_add_vertex(at)


func _draw_cable(kit, centre: Vector3, smash: bool, delta: float) -> void:
	if cable.material_override == _fuse_material:
		cable.material_override = _cable_material
	# Where the last throw was sent says nothing about the next one.
	if not _sent_new and (kit.empty_age < 0.0 or kit.empty_age < _empty_age_was):
		_sent_s = 0.0
	_sent_new = false
	_empty_age_was = kit.empty_age
	var way := -1.0 if kit.hooked else empty_way()
	var toward: Vector3 = kit.anchor if kit.hooked else centre + kit.empty_way if way >= 0.0 else (_gone_anchor if _broke_age >= 0.0 or _let_go_age >= 0.0 or _slack_age >= 0.0 else centre + _dry_dir)
	_cast_wake.visible = false
	_swage.visible = false
	_knot_at = -1.0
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
	if not kit.hooked or cast_progress < 1.0 or _line_mutation != "hot_wire":
		_hot_wire.let_go()
	if kit.hooked:
		var arrived := _advance_cast(toward, _cast_duration if smash else delta)
		_dry_age = -1.0
		_let_go_age = -1.0
		_broke_age = -1.0
		_slack_age = -1.0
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
			_hot_wire.follow(centre, kit.anchor, delta)
			var swings := _hot_wire.lit()
			color = Parts.GRAPPLE_MUTATIONS.hot_wire.color.lightened(CUTTING_BRIGHT if swings else 0.16 + 0.28 * cable_tension)
			if swings:
				cable_radius *= CUTTING_THICK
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
			cable_solver.step(delta, ball, cable_tip, taut)
		var shimmer := 0.0 if MotionPrefs.reduced_motion else (0.14 * sin(_clock * TAU * FlashGuard.rate(6.0)) * cable_tension)
		_cable_material.albedo_color = color.lightened(clampf(0.18 * cable_tension + shimmer, 0.0, 0.5))
		_cable_material.emission_enabled = true
		_cable_material.emission = color
		_cable_material.emission_energy_multiplier = FlashGuard.spike(0.8, 1.8 * cable_tension) if cable_tension > 0.5 else 0.0
		var pts := _solve_points(ball, cable_tip, _sag, taut)
		if on_socket and not casting:
			GrappleSockets.lead_over_rim(pts, kit.anchor_normal)
		var driver = kit.anchor_body.get("mount_driver") if kit.on_body and is_instance_valid(kit.anchor_body) else null
		if not casting and driver != null and driver.has_method("line_fuse"):
			_draw_fuse(mesh, pts, driver.line_fuse())
		else:
			_knot_at = -1.0
			_ribbon_points(mesh, pts, cable_radius, _cable_ink)
		if casting:
			_bridle_reach = 0.0
		else:
			_draw_bridle(pts, centre, bank, _sag, delta)
			_draw_fittings(pts, gap)
		if (casting or not kit.on_body) and flight_head != null:
			if not casting and (bite or not flight_head.visible):
				flight_head.set_mode("world", bite, MotionPrefs.reduced_motion)
			show_flight_head = true
			flight_tip = cable_tip
			flight_dir = toward - ball
			flight_live = not casting
	elif way >= 0.0:
		_slack_age = -1.0
		var home := maxf(0.0, way - 1.0)
		var throw: Vector3 = _sent_at - ball if _sent_s > 0.0 else kit.empty_way * kit.empty_reach
		var rise := throw.length() * EMPTY_RISE * sin(PI * home)
		var tip := ball + throw * minf(way, 1.0 - home * home) + Vector3.UP * rise
		if not _empty_out or way < _empty_was:
			cable_solver.trigger_launch()
			flight_head.set_mode("launch")
		cable_tension = 0.0
		cable_radius = SLACK_RADIUS
		cable_taut = false
		_cable_material.albedo_color = live.lerp(EventKinds.line_color("dry_fire"), minf(1.0, home * 3.0))
		_cable_material.emission_energy_multiplier = 0.0
		cable_tip = tip
		cable_solver.step(delta, ball, tip, false)
		_ribbon_points(mesh, _solve_points(ball, tip, rise * 0.25, false), cable_radius, _cable_ink)
		_draw_hook_mark(INF, sin(PI * 0.5 * way))
		show_flight_head = true
		flight_tip = tip
		flight_dir = throw
	elif _slack_age >= 0.0:
		_draw_slack(mesh, ball, centre)
		show_flight_head = true
		flight_tip = cable_tip
		flight_dir = Vector3.DOWN + ball.direction_to(cable_tip) * 0.3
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
		var reach := _dry_reach * clampf(_dry_age / _dry_out, 0.0, 1.0)
		var slack := clampf((_dry_age - _dry_out) / (_dry_time - _dry_out), 0.0, 1.0)
		cable_radius = SLACK_RADIUS
		cable_taut = false
		_cable_material.albedo_color = Color(EventKinds.line_color("dry_fire"), 1.0 - slack * 0.6)
		_cable_material.emission_energy_multiplier = 0.0
		var tip := ball + _dry_dir * reach
		cable_tip = tip
		if cable_solver != null:
			cable_solver.step(delta, ball, tip, false)
		var pts := _solve_points(ball, tip, slack * DRY_SAG * _dry_reach / DRY_DART, false)
		_ribbon_points(mesh, pts, cable_radius, _cable_ink)
		show_flight_head = true
		flight_tip = tip
		flight_dir = _dry_dir
	_empty_out = way >= 0.0
	_empty_was = way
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
			size = minf(size, BITE_SPARK_MOST / BITE_SPARK_RAY * _line_lens().global_position.distance_to(bite_spark.global_position))
			var spokes := Basis(Vector3.RIGHT, -atan2(1.0, 0.45))
			bite_spark.global_basis = (_line_lens().global_basis * spokes).scaled(Vector3.ONE * size)
			_bite_spark_mat.albedo_color = Color(spark_col.r, spark_col.g, spark_col.b, FlashGuard.alpha(1.0 - u))
			_bite_spark_mat.emission = spark_col
			_bite_spark_mat.emission_energy_multiplier = FlashGuard.spike(1.0, 3.2 * (1.0 - u * 0.6))
		else:
			bite_spark.visible = false


func _draw_slack(mesh: ImmediateMesh, ball: Vector3, centre: Vector3) -> void:
	var points := slack_points(ball, centre)
	cable_tip = points[-1]
	cable_tension = 0.0
	cable_taut = false
	cable_radius = SLACK_RADIUS
	_cable_material.albedo_color = EventKinds.line_color("dry_fire")
	_cable_material.emission_energy_multiplier = 0.0
	_ribbon_points(mesh, points, cable_radius, _cable_ink)
	_draw_hook_mark(INF, 1.0, true)


# The rope of a hook that came off undone, from the ball to its claw: it hangs through and comes to lie on the floor the
# ball rolls on.
func slack_points(ball: Vector3, centre: Vector3) -> Array[Vector3]:
	var back := smoothstep(SLACK_FALL, SLACK_TIME, _slack_age)
	var low := minf(centre.y - Tuning.RADIUS * 0.9, _gone_anchor.y) if player.state.grounded else -INF
	var fallen := _gone_anchor + Vector3.DOWN * 0.5 * SLACK_DROP * _slack_age * _slack_age
	fallen.y = maxf(fallen.y, low)
	var tip := fallen.lerp(ball, back)
	var sag := minf(ball.distance_to(tip) * SLACK_SAG, SLACK_SAG_MOST) * smoothstep(0.0, 0.25, _slack_age) * (1.0 - back)
	var points: Array[Vector3] = []
	for index in SEGMENTS + 1:
		var part := float(index) / SEGMENTS
		var point := ball.lerp(tip, part) + Vector3.DOWN * sag * 4.0 * part * (1.0 - part)
		point.y = maxf(point.y, minf(low, ball.y))
		points.append(point)
	return points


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
		_fit_to_rope(_swage)
		_swage.scale *= lerpf(1.0, KNOT_COLLAR, _swelling(_collar_at))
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


func _seat_fitting(fitting: MeshInstance3D, points: Array[Vector3], fraction: float) -> void:
	var sample := fraction * (points.size() - 1)
	var index := floori(sample)
	var axis := points[index].direction_to(points[index + 1])
	if axis.is_zero_approx():
		return
	fitting.global_position = points[index].lerp(points[index + 1], sample - index)
	fitting.global_basis = Basis.looking_at(axis, Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT)
	_fit_to_rope(fitting)


func _fit_to_rope(fitting: MeshInstance3D) -> void:
	var share := rope_share(fitting.global_position)
	fitting.visible = share > 0.05
	if fitting.visible:
		fitting.scale = Vector3.ONE * share


# Where the two straps of the bridle meet.
func collar_at() -> Vector3:
	return _swage.global_position


func collar_size() -> float:
	return _swage.scale.x


# Keep the fairlead, cast and sockets on the normal rig. Shape the same
# ribbon the player is already watching, right down to its ink edge.
func _draw_fuse(mesh: ImmediateMesh, points: Array[Vector3], fuse) -> void:
	cable.material_override = _fuse_material
	var side := _line_lens().global_basis.y
	var pulse := 0.0 if MotionPrefs.reduced_motion else _clock * 20.0
	var reach := minf(BRIDLE_REACH, cable_origin.distance_to(cable_tip) * 0.5)
	_collar_at = _share_at(points, reach)
	var parting: float = fuse.parting()
	_calm = minf(parting * 4.0, 1.0)
	for i in range(1, points.size() - 1):
		var t := float(i) / (points.size() - 1)
		if fuse.ready():
			var wave := lerpf(1.0, smoothstep(_collar_at, _collar_at + KNOT_CALM, t), _calm)
			points[i] += side * (0.36 * wave * sin(t * TAU * 4.0 - pulse) * sin(t * PI))
		elif not fuse.taut:
			points[i].y -= 1.7 * sin(t * PI)
	var thickness: float = TAUT_RADIUS if fuse.taut or fuse.ready() else SLACK_RADIUS
	# The waves have moved the line, and the collar stands on the line as it is drawn.
	_collar_at = _share_at(points, reach)
	_collar_step = _share_at(points, reach + KNOT_STEP_M) - _collar_at
	_knot_at = _knot_place(points, parting)
	_ribbon_points(mesh, points if _knot_at < 0.0 else _smooth(points), thickness, _cable_ink, Color.WHITE, fuse.heat, _knot_at)


# Which share of the line's points lies within this many metres from the ball.
static func _share_at(points: Array[Vector3], metres: float) -> float:
	for i in range(1, points.size()):
		var piece := points[i - 1].distance_to(points[i])
		if metres <= piece:
			return (i - 1 + metres / maxf(piece, 0.0001)) / (points.size() - 1)
		metres -= piece
	return 1.0


# The same line through the same points, without corners.
static func _smooth(points: Array[Vector3]) -> Array[Vector3]:
	var fine: Array[Vector3] = []
	var last := points.size() - 1
	for i in last:
		for part in KNOT_FINE:
			fine.append(points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], float(part) / KNOT_FINE))
	fine.append(points[last])
	return fine


# How much of a knot's swelling is at this share of the line.
func _swelling(along: float) -> float:
	return 0.0 if _knot_at < 0.0 else smoothstep(KNOT_LENGTH, 0.0, absf(along - _knot_at))


# Where the knot of a line about to part is, 0 at the ball and 1 at the hook, or -1 without one. It ends in the collar. Where the hook hangs over
# the lens the rope runs out before it, so the knot starts at the far end of the rope that is still wide enough to see it.
func _knot_place(points: Array[Vector3], parting: float) -> float:
	if parting <= 0.0:
		_knot_from = -1.0
		return -1.0
	if _knot_from < 0.0:
		var far := points.size() - 1
		while far > 1 and rope_share(points[far]) < KNOT_SHARE:
			far -= 1
		_knot_from = float(far) / (points.size() - 1)
	return lerpf(_knot_from, minf(_collar_at, _knot_from), parting)


func _ribbon_points(mesh: ImmediateMesh, points: Array[Vector3], radius: float, ink: ImmediateMesh = null, tint := Color.WHITE, heat := -1.0, knot := -1.0) -> void:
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
		var width := radius
		var share := rope_share(point) if mesh == cable.mesh else 1.0
		if heat >= 0.0:
			var along := float(index) / (points.size() - 1)
			var front := heat - (1.0 - along)
			# Winding is the right thing to do, so the line turns yellow.
			var hot := EventKinds.role_color("amber").lightened(0.92 if front <= 0.06 else 0.0)
			mesh.surface_set_color(hot if front >= 0.0 else EventKinds.role_color("live").lightened(TAUT_LIGHTEN))
			if knot >= 0.0:
				# About to part: all of it is red at once, and a thick knot runs down it. The knot reaches the collar as it parts.
				mesh.surface_set_color(EventKinds.role_color("hazard"))
				var beyond := smoothstep(_collar_at - _collar_step, _collar_at + _collar_step, along)
				width *= lerpf(lerpf(1.2, KNOT_CORE, _calm), lerpf(1.2, KNOT, _swelling(along)), beyond)
			elif absf(front) < 0.055:
				width *= 1.8
		if ink != null:
			if index > 0:
				to_tip -= points[index - 1].distance_to(point)
			var scale_px := 0.5 * pixel * width / TAUT_RADIUS
			half = clampf(width, TAUT_MIN_PX * scale_px, TAUT_MAX_PX * scale_px)
			var backing := point - (to_eye / dist) * 0.014
			var edge := side * (half + INK_PX * pixel * minf(radius / SLACK_RADIUS, 1.0)) * share
			ink.surface_add_vertex(backing + edge)
			ink.surface_add_vertex(backing - edge)
			mesh.surface_set_uv(Vector2(0.0, to_tip / SERVING_SPACING))
		half *= share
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
	# The ring already says where a machine or a wall will take the hook; the cage adds only a wall grip's kind.
	var ringed: bool = not casting and (int(kit.aim.get("state", Augments.AIM_NONE)) == Augments.AIM_BODY \
		or Harpoon.marks_surface(kit.aim) and String(kit.aim.get("grip", "")) == "")
	brackets.visible = locked and not ringed
	if not brackets.visible:
		lock_scale = 1.0
		return
	var at: Vector3 = _cast_socket if casting else kit.aim.get("socket", kit.aim.get("point", Vector3.ZERO))
	var closing := LOCK_FROM_SCALE - (LOCK_FROM_SCALE - 1.0) * clampf(_lock_age / LOCK_CLOSE, 0.0, 1.0)
	lock_scale = lerpf(1.0, 0.7, cast_progress) if casting else closing * motion_factor("locked")
	var lens := _line_lens()
	var depth := maxf(lens.global_position.distance_to(at), 0.5)
	var half := (BRACKET_BASE + depth * BRACKET_PER_METRE) * lock_scale
	# What can be used now is cream; what already holds is the teal of the cable.
	_bracket_material.albedo_color = EventKinds.role_color("cream")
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
	elif lock_grip == "reel":
		# Inward pull chevron ticks (colour-independent REEL carrier)
		var che := half * 0.45
		_bar(mesh, at + right * (half + che), at + right * half * 0.72 + up * che * 0.5, up, width)
		_bar(mesh, at + right * (half + che), at + right * half * 0.72 - up * che * 0.5, up, width)
		_bar(mesh, at - right * (half + che), at - right * half * 0.72 + up * che * 0.5, up, width)
		_bar(mesh, at - right * (half + che), at - right * half * 0.72 - up * che * 0.5, up, width)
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
	# Only a hook that holds draws the way ahead: before that the closing ring is the whole answer.
	var show_world_swing := hooked and not on_body
	swing_arc.visible = show_world_swing
	if not show_world_swing:
		return
	var anchor: Vector3 = snap.get("anchor", Vector3.ZERO)
	var rope: float = float(snap.get("rope", ball.distance_to(anchor)))
	var vel: Vector3 = snap.get("velocity", Vector3.ZERO)
	var pts := Harpoon.swing_arc_points(ball, vel, anchor, rope, 10)
	if pts.size() < 2:
		swing_arc.visible = false
		return
	_swing_arc_material.albedo_color = Color(EventKinds.line_color("latched_world"), 0.58)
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
	post_ring.visible = on_world and (not ring_marks or _bite_spark_age >= 0.0)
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
	# A held pull has a ring of its own beside the key (key_glyphs.gd). Never two rings on one thing.
	collar.visible = not (is_instance_valid(kit.anchor_body) and kit.anchor_body.has_method("held_pull")
		and not kit.anchor_body.held_pull().is_empty())
	var mesh: ImmediateMesh = collar.mesh
	mesh.clear_surfaces()
	var collar_ink := collar.get_node_or_null("CollarInk") as MeshInstance3D
	var ink_mesh: ImmediateMesh = collar_ink.mesh as ImmediateMesh if collar_ink != null else null
	if ink_mesh != null:
		ink_mesh.clear_surfaces()
	var eye := _line_lens().global_position
	_circle(mesh, kit.anchor, collar_radius * collar_scale, eye)
	if ink_mesh != null:
		_circle(ink_mesh, kit.anchor, collar_radius * collar_scale, eye, 2.2)
	for i in collar_rings:
		var rr := collar_radius * collar_scale * (1.0 + RING_STEP * float(i + 1))
		_circle(mesh, kit.anchor, rr, eye)
		if ink_mesh != null:
			_circle(ink_mesh, kit.anchor, rr, eye, 2.2)


func _free_barb() -> void:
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
