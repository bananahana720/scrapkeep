extends Node3D

const SimClock := preload("res://src/core/sim_clock.gd")
const Companion := preload("res://src/core/companion.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const OwnFx := preload("res://src/presentation/own_fx.gd")

const MODEL_DIR := "res://assets/models/companion/assembled/"
const PART_DIR := "res://assets/models/companion/"
const BARE := "bare"
const CHASSIS_PATH := "res://assets/models/companion/spil9.glb"
const MARKS_PATH := "res://assets/models/companion/spil9_marks.glb"
const MARK_PARTS := ["Mk1Halo", "Mk2Fins", "Mk3Halo", "Mk4Exhaust", "Mk5CoreCrest"]
const SOCKET_AT := Vector3(-0.29, 0.225, 0.0)
const HALO_LIFT := 0.62
const HALO_RADIUS := 0.36
const HALO_ENERGY := {"empty": 0.15, "full": 3.0}
const HULL_LIFT := 0.51
const SIDE := 2.3
# Past the ball as the player sees it, so it never stands in front of the floor marks.
const BEYOND := 0.9
# Smaller than its mark scale: a companion, not a second ball.
const SHOWN_SIZE := 0.62
const DUCKED_SIZE := 0.6
const SIDE_HOLD_S := 1.0
const FOLLOW_RATE := 8.0
const TURN_RATE := 6.0
const MOVING_SPEED := 1.0
const STOPPED_SPEED := 0.6
const LOOP_BLEND := 0.2
const BEAT_BLEND := 0.12
const LAMP_RADIUS := 0.09
const LAMP_LIFT := 0.48
const LAMP_ENERGY := {"ready": 1.0, "flare": 4.0, "flick": 3.0, "spent": 0.12}
const LAMP_SCALE := {"ready": Vector3.ONE, "flare": Vector3.ONE * 1.8, "flick": Vector3(0.6, 0.6, 3.5), "spent": Vector3.ONE}
const ESCAPE_CUES := {"shove": "flare", "lane": "flick"}
static var _painted_materials := {}
static var _warned_empty_mesh := false

var ctx
var model_dir := MODEL_DIR
var combat

var _key := ""
var _model: Node3D
var _anim: AnimationPlayer
var _heading := Vector3.FORWARD
var _aside := 1.0
var _aside_held := 0.0
var _duck := false
var _snap := true
var _moving := false
var _primed := false
var _primed_ids := {}
var _primed_next := {}
var _staggered := {}
var _staggered_next := {}
var _armed := false
var _warned := false
var _lamp: MeshInstance3D
var _escape_cue := "none"
var _leash := {}
var _state := "idle"
var _mark := 0
var _grown := 1.0
var _kit: Node3D
var _mark_parts := {}
var _halo: MeshInstance3D
var _wired := false
var assists_shown := 0
var _expr_clock := 0.0
var _chirp_lean := 0.0
var _cheer_impulse := 0.0
var _startle_impulse := 0.0
var _bob_offset := 0.0
var _idle_poll_accum := 0.0
var _has_primer := false
var _has_prow := false
var _has_spring := false
var _raw_cached := false
var _raw_has_comp := false
var _raw_n := -1
var _raw_0 := ""
var _raw_1 := ""


static func reset_for_tests() -> void:
	_painted_materials.clear()
	_warned_empty_mesh = false


static func _build_fin_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(-0.5, -0.5, 0.5), Vector3(0.5, -0.5, 0.5), Vector3(0.0, 0.5, 0.25),
		Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.0, 0.5, -0.35),
	]
	var tris := [
		[0, 1, 2], [4, 3, 5],
		[0, 2, 5], [0, 5, 3],
		[1, 4, 5], [1, 5, 2],
		[0, 3, 4], [0, 4, 1],
	]
	for tri in tris:
		var a: Vector3 = pts[tri[0]]
		var b: Vector3 = pts[tri[1]]
		var c: Vector3 = pts[tri[2]]
		var n := (b - a).cross(c - a).normalized()
		for p in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(p)
	return st.commit()


static func _build_exhaust_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var tip := Vector3(0.0, 0.30, 0.0)
	var bot := Vector3(0.0, -0.30, 0.0)
	var r := 0.09
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * r, -0.30, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, -0.30, sin(a1) * r)
		var n := (p1 - p0).cross(tip - p0).normalized()
		for p in [p0, p1, tip]:
			st.set_normal(n)
			st.add_vertex(p)
		for p in [bot, p1, p0]:
			st.set_normal(Vector3.DOWN)
			st.add_vertex(p)
	return st.commit()


static func _build_gem_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var rings := [[-r, 0.0], [-r * 0.55, r * 0.86], [0.0, r], [r * 0.55, r * 0.86], [r, 0.0]]
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var mid := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for k in rings.size() - 1:
			var y0: float = rings[k][0]
			var r0: float = rings[k][1]
			var y1: float = rings[k + 1][0]
			var r1: float = rings[k + 1][1]
			var p00 := Vector3(c0 * r0, y0, s0 * r0)
			var p10 := Vector3(c1 * r0, y0, s1 * r0)
			var p11 := Vector3(c1 * r1, y1, s1 * r1)
			var p01 := Vector3(c0 * r1, y1, s0 * r1)
			var n := (mid * (y1 - y0) + Vector3.UP * (r0 - r1)).normalized()
			if r0 > 0.0005:
				for p in [p00, p10, p11]:
					st.set_normal(n)
					st.add_vertex(p)
			if r1 > 0.0005:
				for p in [p00, p11, p01]:
					st.set_normal(n)
					st.add_vertex(p)
	return st.commit()


func expression_lean() -> float:
	return _chirp_lean


func expression_impulse() -> Vector2:
	return Vector2(_cheer_impulse, _startle_impulse)


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "CompanionBody"
	top_level = true
	process_priority = 91
	visible = false
	combat = ctx.get("spawner")


static func model_path(sockets: Array, dir := MODEL_DIR) -> String:
	if sockets.size() != Companion.SOCKETS:
		return ""
	return dir + "%s__%s.glb" % [sockets[0], sockets[1]]


static func dress_model(model: Node) -> void:
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			if not _warned_empty_mesh:
				_warned_empty_mesh = true
				push_warning("companion_body: empty mesh; skipping piece")
			continue
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(surface) as StandardMaterial3D
			if original == null or original.get_meta("companion_dressed", false):
				continue
			var slot := String(original.resource_name)
			if slot != "paint" and slot != "bare_metal" and slot != "rubber":
				continue
			if not _painted_materials.has(original):
				var dressed := original.duplicate() as StandardMaterial3D
				dressed.resource_name = slot
				dressed.set_meta("companion_dressed", true)
				if slot == "paint":
					dressed.vertex_color_use_as_albedo = true
					Palette.apply_look_pbr(dressed, "workshop-enamel-painted", 1.2, 0.45, true)
				elif slot == "bare_metal":
					Palette.apply_look_pbr(dressed, "riveted-gyro-metal", 0.9, 0.52, true)
					dressed.metallic = maxf(dressed.metallic, 0.68)
					dressed.roughness = minf(dressed.roughness, 0.40)
					if dressed.albedo_color.r < 0.65 and dressed.albedo_color.b > 0.50:
						dressed.albedo_color = Color("d1a554")
					if BakeLook.has_bake(mesh.mesh, surface):
						BakeLook.apply(dressed)
				elif slot == "rubber":
					Palette.apply_look_pbr(dressed, "rusted-salvaged-plate", 1.1, 0.48, true)
					dressed.roughness = maxf(dressed.roughness, 0.80)
					if BakeLook.has_bake(mesh.mesh, surface):
						BakeLook.apply(dressed)
				_painted_materials[original] = dressed
			mesh.set_surface_override_material(surface, _painted_materials[original])


static func key_of(sockets: Array, has_companion := true) -> String:
	if not has_companion:
		return ""
	if sockets.is_empty():
		return BARE
	return "__".join(sockets)


func seat_for_capture(a: String, b: String) -> String:
	var model := Companion.new()
	model.acquire(a)
	model.acquire(b)
	var refusal := model.assemble([a, b])
	if refusal == "":
		ctx.run.companion = model.to_dict()
	return refusal


func is_real() -> bool:
	return _model != null


func _has_companion(run = null) -> bool:
	if run == null and ctx != null:
		run = ctx.get("run")
	return run != null and String(run.companion.get("chassis", "")) == Companion.CHASSIS


func _seats() -> Array:
	var run = ctx.get("run") if ctx != null else null
	if run == null:
		return []
	var doc: Dictionary = run.companion
	var found: Array = []
	var sockets_v = doc.get("sockets")
	if typeof(sockets_v) == TYPE_ARRAY:
		for id in sockets_v:
			if typeof(id) == TYPE_STRING and Companion.family_of(id) != "":
				found.append(id)
	return found if found.size() <= Companion.SOCKETS else []


func _process(delta: float) -> void:
	if ctx == null or ctx.player == null:
		return
	if not _wired:
		_wire()
	var run = ctx.get("run")
	var has_comp := _has_companion(run)
	if _key == "" and not has_comp and delta > 0.0:
		_idle_poll_accum -= delta
		if _idle_poll_accum > 0.0:
			return
		_idle_poll_accum = 0.15
	var sockets_v = run.companion.get("sockets") if run != null else null
	var raw_match := _raw_cached and has_comp == _raw_has_comp
	if raw_match:
		if typeof(sockets_v) == TYPE_ARRAY:
			var arr: Array = sockets_v
			var n := arr.size()
			if n > mini(Companion.SOCKETS, 2) or n != _raw_n:
				raw_match = false
			elif n >= 1 and (typeof(arr[0]) != TYPE_STRING or arr[0] != _raw_0):
				raw_match = false
			elif n >= 2 and (typeof(arr[1]) != TYPE_STRING or arr[1] != _raw_1):
				raw_match = false
		else:
			raw_match = _raw_n == -1
	if not raw_match:
		var seats := _seats()
		var key := key_of(seats, has_comp)
		if key != _key:
			_rebuild(seats, key)
		_raw_has_comp = has_comp
		if typeof(sockets_v) == TYPE_ARRAY:
			var arr: Array = sockets_v
			var n := arr.size()
			if n <= mini(Companion.SOCKETS, 2) \
					and (n < 1 or typeof(arr[0]) == TYPE_STRING) \
					and (n < 2 or typeof(arr[1]) == TYPE_STRING):
				_raw_n = n
				_raw_0 = arr[0] if n >= 1 else ""
				_raw_1 = arr[1] if n >= 2 else ""
				_raw_cached = true
			else:
				_raw_cached = false
		else:
			_raw_n = -1
			_raw_0 = ""
			_raw_1 = ""
			_raw_cached = true
	if _key == "":
		return
	_grow()
	var lead := Companion.leash_step(_leash, delta, _leader_alive(), ctx.player.shown_position(), global_position)
	_leash = lead
	if lead["recall"]:
		_snap = true
	if lead["event"] != "":
		cue(lead["event"])
	if lead["state"] == "stalled":
		_hold(delta, lead["safe"])
		global_basis = global_basis.orthonormalized().scaled(Vector3.ONE * _picture_scale(ctx.player.shown_position()))
		return
	_follow(delta)
	_escape_beat()
	_beats()


func _leader_alive() -> bool:
	var run = ctx.get("run")
	return run == null or not run.has_method("alive") or run.alive()


func _hold(delta: float, safe: Vector3) -> void:
	var target := safe + _heading.cross(Vector3.UP).normalized() * SIDE * _grown
	target.y = safe.y - Tuning.RADIUS + HULL_LIFT
	if _snap:
		global_position = target
		_snap = false
	else:
		global_position = global_position.lerp(target, 1.0 - exp(-FOLLOW_RATE * delta))
	_moving = false
	_state = "stalled"
	if _anim != null and not _is_beat():
		_play("idle")


func state() -> String:
	return _state


func cue(event: String) -> void:
	var row: Dictionary = Companion.CUES.get(event, {})
	if row.is_empty():
		return
	_state = event
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	if not calm:
		_chirp_lean = 1.0
		if event in ["escape_acted", "stalled"]:
			_startle_impulse = 1.0
		elif event in ["assist_full", "escape_rearm", "assist_rise", "assist"]:
			_cheer_impulse = 1.0
	_beat(String(row["clip"]))
	var audio = get_parent().get("audio") if get_parent() != null else null
	if audio != null and audio.has_method("chirp"):
		audio.chirp(event)


func _rebuild(seats: Array, key: String) -> void:
	_key = key
	_has_primer = key.contains("primer_")
	_has_prow = key.contains("ram_prow")
	_has_spring = key.contains("ram_spring")
	_raw_cached = false
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_model = null
	_anim = null
	_staggered.clear()
	_primed = false
	_primed_ids.clear()
	_armed = false
	_lamp = null
	_escape_cue = "none"
	_leash = {}
	_state = "idle"
	_kit = null
	_halo = null
	_mark_parts = {}
	_mark = 0
	visible = key != ""
	_snap = true
	if key == "":
		return
	var path := model_path(seats, model_dir) if seats.size() == Companion.SOCKETS else CHASSIS_PATH
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null and seats.size() == 2 and seats[1] in ["cog_scoop", "cartridge_caddy"]:
		_model = (load(CHASSIS_PATH) as PackedScene).instantiate()
		_seat_part(_model, seats[0])
		_seat_part(_model, seats[1], 2)
	elif packed != null:
		_model = packed.instantiate() as Node3D
	if _model != null and seats.size() == 1:
		_seat_part(_model, String(seats[0]))
	if _model == null:
		if not _warned:
			_warned = true
			push_warning("companion_body: model '%s' unavailable; keeping the plain hull" % path)
		var hull := _fallback()
		add_child(hull)
		_add_lamp(hull, key)
		_add_halo(hull)
		return
	dress_model(_model)
	add_child(_model)
	_add_eye_glow(_model)
	_add_lamp(_model, key)
	_add_halo(_model)
	_anim = _model.find_children("*", "AnimationPlayer", true, false).front() as AnimationPlayer
	_play("idle")


func _add_eye_glow(host: Node3D) -> void:
	var skeletons := host.find_children("*", "Skeleton3D", true, false)
	var skeleton := skeletons.front() as Skeleton3D if not skeletons.is_empty() else null
	if skeleton == null or skeleton.find_bone("EscapeWitness") < 0:
		return
	var mount := BoneAttachment3D.new()
	mount.name = "EyeGlowMount"
	skeleton.add_child(mount)
	mount.bone_name = "EscapeWitness"
	var lens := MeshInstance3D.new()
	lens.name = "OpticalEyeGlow"
	lens.mesh = _build_gem_mesh(0.044)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Palette.ARC
	mat.albedo_texture = Palette.painted_texture(128)
	mat.uv1_triplanar = true
	mat.emission_enabled = true
	mat.emission = Palette.ARC
	mat.emission_energy_multiplier = FlashGuard.emit(1.65)
	lens.material_override = mat
	lens.position = Vector3(0.0, 0.015, 0.0)
	lens.scale = Vector3(1.15, 0.45, 1.15)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mount.add_child(lens)


func _fallback() -> Node3D:
	var hull := MeshInstance3D.new()
	hull.name = "CompanionHullFallback"
	hull.mesh = EnemyBossCraft.brindle_armour_plate(Vector3(1.1, 0.42, 0.72))
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Palette.VERDIGRIS
	Palette.apply_look_pbr(hull_mat, "workshop-enamel-painted", 1.2, 0.45, true)
	hull.material_override = hull_mat
	var mod_mat := StandardMaterial3D.new()
	mod_mat.albedo_color = Color("d1a554")
	mod_mat.metallic = 0.65
	mod_mat.roughness = 0.40
	Palette.apply_look_pbr(mod_mat, "riveted-gyro-metal", 0.9, 0.50, true)
	for x in [-0.29, 0.29]:
		var module := MeshInstance3D.new()
		module.mesh = EnemyBossCraft.brindle_armour_plate(Vector3(0.2, 0.3, 0.2))
		module.material_override = mod_mat
		module.position = Vector3(x, 0.38, 0.0)
		hull.add_child(module)
	return hull


func _salvage_head(id: String) -> Node3D:
	var head := Node3D.new()
	var scoop := id == "cog_scoop"
	for i in 4:
		var piece := MeshInstance3D.new()
		var size := Vector3(0.39, 0.08, 0.44) if i == 0 else Vector3(0.075, 0.25, 0.12)
		if scoop and i > 0:
			size = Vector3(0.065, 0.08, 0.36)
			piece.rotation.x = 0.32
		piece.mesh = EnemyBossCraft.brindle_armour_plate(size)
		piece.position = Vector3.ZERO if i == 0 else Vector3((i - 2) * 0.13, 0.09 if scoop else 0.15, -0.18 if scoop else 0.0)
		piece.material_override = Palette.solid(Palette.CHARCOAL if i == 0 else (Palette.BRASS if scoop else Palette.COPPER))
		head.add_child(piece)
	return head


func _seat_part(chassis: Node3D, id: String, index := 1) -> void:
	var path := PART_DIR + id + ".glb"
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null and id not in ["cog_scoop", "cartridge_caddy"]:
		return
	var part := packed.instantiate() as Node3D if packed != null else _salvage_head(id)
	part.name = "SeatedPart"
	var skeletons := chassis.find_children("*", "Skeleton3D", true, false)
	var skeleton := skeletons.front() as Skeleton3D if not skeletons.is_empty() else null
	var bone := -1
	if skeleton != null:
		for name in ["Socket.0%d" % index, "Socket_0%d" % index]:
			bone = skeleton.find_bone(name)
			if bone >= 0:
				break
	if bone >= 0:
		var mount := BoneAttachment3D.new()
		skeleton.add_child(mount)
		mount.bone_name = skeleton.get_bone_name(bone)
		mount.add_child(part)
	else:
		part.position = SOCKET_AT if index == 1 else SOCKET_AT.reflect(Vector3.UP)
		chassis.add_child(part)


func _add_halo(host: Node3D) -> void:
	_mark_parts = _mount_marks(host)
	_kit = Node3D.new()
	_kit.name = "MarkKit"
	host.add_child(_kit)
	if _mark_parts.has("Mk1Halo"):
		_halo = _mark_parts["Mk1Halo"]
		_halo.material_override = _halo_material()
		return
	_halo = MeshInstance3D.new()
	_halo.name = "AssistHalo"
	_halo.mesh = EnemyBossCraft.reward_canister_band(HALO_RADIUS, 0.05)
	_halo.material_override = _halo_material()
	_halo.position = Vector3(0.0, HALO_LIFT, 0.0)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(_halo)


func _halo_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.albedo_color = EventKinds.UI_ROWS["companion_ready"]["color"]
	mat.albedo_texture = Palette.painted_texture(128)
	mat.uv1_triplanar = true
	mat.emission = mat.albedo_color
	return mat


func _mount_marks(host: Node3D) -> Dictionary:
	if not ResourceLoader.exists(MARKS_PATH):
		return {}
	var skeletons := host.find_children("*", "Skeleton3D", true, false)
	var skeleton := skeletons.front() as Skeleton3D if not skeletons.is_empty() else null
	if skeleton == null or skeleton.find_bone("Hull") < 0:
		return {}
	var scene := (load(MARKS_PATH) as PackedScene).instantiate()
	var hull := scene.find_child("Hull", false, false) as Node3D
	if hull == null:
		hull = scene as Node3D if scene.name == "Hull" else null
	if hull == null:
		scene.free()
		return {}
	if hull != scene:
		scene.remove_child(hull)
		scene.free()
	dress_model(hull)
	var mount := BoneAttachment3D.new()
	mount.name = "MarksMount"
	skeleton.add_child(mount)
	mount.bone_name = "Hull"
	mount.add_child(hull)
	var parts := {}
	for name in MARK_PARTS:
		var part := hull.find_child(name, true, false) as Node3D
		if part != null:
			part.visible = false
			parts[name] = part
	return parts


func _grow() -> void:
	var run = ctx.get("run")
	var heft: int = run.heft_class() if run != null and run.has_method("heft_class") else 1
	var row := Companion.mark_of(heft)
	if int(row["mark"]) != _mark:
		_mark = int(row["mark"])
		_grown = float(row["scale"])
		global_basis = global_basis.orthonormalized() * Basis.from_scale(Vector3.ONE * _grown)
		_build_kit(Companion.adds_of(heft))
	if _halo != null:
		var fill: float = combat.assist_fill() if combat != null and combat.has_method("assist_fill") else 0.0
		var mat := _halo.material_override as StandardMaterial3D
		var blink := not FlashGuard.on and fill >= 1.0 and fmod(SimClock.display_msec() / 1000.0, 0.5) < 0.25
		var base_halo := lerpf(HALO_ENERGY["empty"], HALO_ENERGY["full"], fill)
		mat.emission_energy_multiplier = FlashGuard.spike(base_halo, base_halo * (1.6 if blink else 1.0))


func mark() -> int:
	return _mark


func grown() -> float:
	return _grown


func kit_parts() -> Array:
	var out := []
	for name in _mark_parts:
		if (_mark_parts[name] as Node3D).visible and name != "Mk1Halo":
			out.append(name)
	if _kit != null:
		for c in _kit.get_children():
			out.append(String(c.name))
	return out


func _build_kit(adds: Array) -> void:
	if _kit == null:
		return
	if not _mark_parts.is_empty():
		_show_marks()
		return
	for c in _kit.get_children():
		_kit.remove_child(c)
		c.queue_free()
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Palette.VERDIGRIS.lightened(0.18)
	grey.metallic = 0.42
	grey.roughness = 0.46
	Palette.apply_look_pbr(grey, "riveted-gyro-metal", 0.9, 0.48, true)
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.albedo_color = Color(1.0, 0.62, 0.15)
	glow.albedo_texture = Palette.painted_texture(128)
	glow.uv1_triplanar = true
	glow.emission = glow.albedo_color
	glow.emission_energy_multiplier = FlashGuard.emit(2.0)
	for add in adds:
		match add:
			"fins":
				for x in [-1.0, 1.0]:
					_kit_part("Fin", _build_fin_mesh(), grey, Vector3(x * 0.62, 0.18, -0.05), Vector3(0.1, 0.28, 0.64), Vector3(0.0, 0.0, -x * 0.5))
			"double_halo":
				_kit_part("OuterHalo", EnemyBossCraft.reward_canister_band(HALO_RADIUS + 0.08, 0.05), glow, Vector3(0.0, HALO_LIFT, 0.0), Vector3.ONE, Vector3.ZERO)
			"exhaust":
				for x in [-1.0, 1.0]:
					_kit_part("Exhaust", _build_exhaust_mesh(), glow, Vector3(x * 0.25, 0.05, 0.62), Vector3.ONE, Vector3(PI / 2.0, 0.0, 0.0))
			"core_crest":
				_kit_part("Core", _build_gem_mesh(0.16), glow, Vector3(0.0, 0.3, 0.05), Vector3.ONE, Vector3.ZERO)
				_kit_part("Crest", _build_fin_mesh(), grey, Vector3(0.0, 0.62, -0.05), Vector3(0.06, 0.4, 0.3), Vector3.ZERO)


func _show_marks() -> void:
	for i in MARK_PARTS.size():
		var part = _mark_parts.get(MARK_PARTS[i])
		if part != null:
			part.visible = i == 0 or i < _mark


func _kit_part(part_name: String, mesh: Mesh, mat: Material, at: Vector3, size: Vector3, rot: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = mat
	part.position = at
	part.scale = size
	part.rotation = rot
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kit.add_child(part)


func _wire() -> void:
	if _wired or combat == null or not combat.has_signal("companion_assisted"):
		return
	_wired = true
	combat.companion_assisted.connect(_on_assisted)
	combat.companion_assist_full.connect(func(): cue("assist_full"))


func _on_assisted(assist: Dictionary) -> void:
	cue(String(assist.get("cue", "")))
	if _anim != null and _anim.current_animation == "assist_rise":
		for clip in ["assist_drop", "assist_return"]:
			if _anim.has_animation(clip):
				_anim.queue(clip)
	assists_shown += 1


func _add_lamp(host: Node3D, key: String) -> void:
	if not key.contains("escape_"):
		return
	_lamp = MeshInstance3D.new()
	_lamp.name = "EscapeLamp"
	_lamp.mesh = _build_gem_mesh(LAMP_RADIUS)
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.albedo_texture = Palette.painted_texture(128)
	mat.uv1_triplanar = true
	_lamp.material_override = mat
	_lamp.position = Vector3(0.0, LAMP_LIFT, 0.0)
	host.add_child(_lamp)
	_light("ready")


func escape_cue() -> String:
	return _escape_cue


func _light(lamp: String) -> void:
	_escape_cue = lamp
	var row: Dictionary = EventKinds.UI_ROWS["companion_spent" if lamp == "spent" else ("companion_ready" if lamp == "ready" else "escape_acted")]
	var mat := _lamp.material_override as StandardMaterial3D
	mat.albedo_color = row["color"].darkened(0.6) if lamp == "spent" else row["color"]
	mat.emission = row["color"]
	mat.emission_energy_multiplier = FlashGuard.spike(LAMP_ENERGY["ready"], LAMP_ENERGY[lamp]) if lamp != "spent" else LAMP_ENERGY[lamp]
	_lamp.scale = LAMP_SCALE[lamp]


func _escape_beat() -> void:
	if _lamp == null or combat == null or not combat.has_method("escape_phase"):
		return
	var phase: String = combat.escape_phase()
	var lamp := "ready" if phase == "ready" else ("spent" if phase == "spent" else String(ESCAPE_CUES.get(combat.escape_style(), "flare")))
	if lamp == _escape_cue:
		return
	if lamp == "flare" or lamp == "flick":
		cue("escape_acted")
	elif lamp == "ready" and _escape_cue == "spent":
		cue("escape_rearm")
	_light(lamp)


func _follow(delta: float) -> void:
	var player = ctx.player
	var velocity: Vector3 = player.planar_velocity()
	var speed := velocity.length()
	_moving = speed > (STOPPED_SPEED if _moving else MOVING_SPEED)
	if _moving:
		var want := velocity.normalized()
		var blended := _heading.lerp(want, 1.0 - exp(-TURN_RATE * delta))
		if blended.length() > 0.01:
			_heading = blended.normalized()
	var ball: Vector3 = player.shown_position()
	var right := _heading.cross(Vector3.UP).normalized()
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	if calm:
		_bob_offset = 0.0
		_chirp_lean = 0.0
		_cheer_impulse = 0.0
		_startle_impulse = 0.0
	else:
		_expr_clock += delta
		var bob_freq := 5.2 if _moving else 2.6
		var bob_amp := 0.11 if _moving else 0.055
		_bob_offset = sin(_expr_clock * bob_freq) * bob_amp + _cheer_impulse * 0.34 - _startle_impulse * 0.14
		_chirp_lean = maxf(0.0, _chirp_lean - delta * 2.6)
		_cheer_impulse = maxf(0.0, _cheer_impulse - delta * 2.4)
		_startle_impulse = maxf(0.0, _startle_impulse - delta * 3.2)
	var target := _beside(delta, ball, right)
	target.y = ball.y - Tuning.RADIUS + HULL_LIFT + _bob_offset
	if _snap:
		global_position = target
		_snap = false
	else:
		global_position = global_position.lerp(target, 1.0 - exp(-FOLLOW_RATE * delta))
	var pitch := 0.0 if calm else (-0.28 * _chirp_lean - (0.08 if _moving else 0.0) + 0.24 * _startle_impulse)
	var roll := 0.0 if calm else (sin(_expr_clock * 22.0) * 0.22 * _startle_impulse + sin(_expr_clock * 3.1) * 0.05)
	var yaw_cheer := 0.0 if calm else (_cheer_impulse * 0.55)
	var expr_rot := Basis(Vector3.UP, yaw_cheer) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)
	global_basis = Basis.looking_at(_heading, Vector3.UP) * expr_rot * Basis.from_scale(Vector3.ONE * _picture_scale(ball))
	if not _is_beat():
		_state = "follow" if _moving else "idle"
		if _anim != null:
			_play(_state)


# Where the player is looking: at the ball's side and a little past it. A warning under it
# sends it to the other side, or, with both sides taken, makes it small until there is room.
func _beside(delta: float, ball: Vector3, right: Vector3) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var across := right
	var away := _heading
	if cam != null:
		across = Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized()
		away = Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized()
	var spot := func(side: float) -> Vector3: return ball + across * side * SIDE + away * BEYOND
	_aside_held = maxf(0.0, _aside_held - delta)
	_duck = false
	if cam != null and OwnFx.under_warning(_screen_patch(cam, spot.call(_aside))):
		if OwnFx.under_warning(_screen_patch(cam, spot.call(-_aside))):
			_duck = true
		elif _aside_held <= 0.0:
			_aside = -_aside
			_aside_held = SIDE_HOLD_S
	return spot.call(_aside)


func _screen_patch(cam: Camera3D, at: Vector3) -> Rect2:
	if cam.is_position_behind(at):
		return Rect2()
	var middle := cam.unproject_position(at)
	return Rect2(middle, Vector2.ZERO).grow(middle.distance_to(cam.unproject_position(at + cam.global_basis.x * HALO_RADIUS * _grown)))


# Only scale the drawing. Keep the leash, mark growth and assist origin.
func _picture_scale(ball: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return _grown
	var eye := cam.to_local(global_position)
	var pod := cam.to_local(ball)
	if pod.length_squared() < 0.001:
		return 0.001
	var across := (eye - eye.project(pod)).length()
	var size := minf(_grown * SHOWN_SIZE, 0.08 * maxf(0.0, -eye.z)) * (DUCKED_SIZE if _duck else 1.0)
	var clear := maxf(smoothstep(1.0, 2.0, across), smoothstep(0.0, 1.0, pod.z - eye.z))
	return maxf(0.001, size * clear * smoothstep(2.5, 5.0, -eye.z))


func _is_beat() -> bool:
	if _anim == null:
		return false
	var current := String(_anim.current_animation)
	return _anim.is_playing() and current != "idle" and current != "follow"


func _play(clip: String) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if _anim.current_animation == clip and _anim.is_playing():
		return
	_anim.play(clip, LOOP_BLEND)


func _beat(clip: String) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	_anim.play(clip, BEAT_BLEND)


func _beats() -> void:
	var c = combat
	if c == null or _anim == null:
		return
	if _has_primer or _has_prow:
		var any := false
		var fresh := false
		var p_live := _primed_next
		var s_live := _staggered_next
		if _has_primer:
			p_live.clear()
		if _has_prow:
			s_live.clear()
		var tree := get_tree()
		var enemy_count := tree.get_node_count_in_group("enemy") if tree != null else 0
		if enemy_count > 0:
			var sh = c.get("spatial_hash")
			var enemies: Array = sh.all() if (sh != null and sh.size() == enemy_count) else tree.get_nodes_in_group("enemy")
			if _has_primer and _has_prow:
				for enemy in enemies:
					if c.primed(enemy):
						any = true
						p_live[enemy.get_instance_id()] = true
					if c.prow_staggered(enemy):
						var id: int = enemy.get_instance_id()
						s_live[id] = true
						if not _staggered.has(id):
							fresh = true
			elif _has_primer:
				for enemy in enemies:
					if c.primed(enemy):
						any = true
						p_live[enemy.get_instance_id()] = true
			else:
				for enemy in enemies:
					if c.prow_staggered(enemy):
						var id: int = enemy.get_instance_id()
						s_live[id] = true
						if not _staggered.has(id):
							fresh = true
		if _has_primer:
			if any and not _primed:
				cue("primer_set")
			elif _primed and not any:
				var expired := true
				for id in _primed_ids:
					if not c.primer_expired(id):
						expired = false
						break
				cue("primer_expire" if expired else "primer_consume")
			_primed = any
			_primed_next = _primed_ids
			_primed_ids = p_live
		if _has_prow:
			_staggered_next = _staggered
			_staggered = s_live
			if fresh:
				cue("prow_response")
	if _has_spring:
		var armed: bool = c.spring_armed()
		if armed and not _armed:
			cue("spring_arm")
		elif _armed and not armed:
			cue("spring_spend")
		_armed = armed
