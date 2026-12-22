extends Node3D

signal drive_advanced(seconds: float)

const StageCard := preload("res://src/presentation/stage_card.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Kit := preload("res://src/presentation/world_fx/world_fx_kit.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const RUPTURE_SECONDS := 0.45
const BURST_SECONDS := 0.85
const GRIT_REACH := 22.0
const GRIT_INTERVAL := 0.2
const LAMP_SHADER_PATH := "res://assets/materials/dig_mechanical/lamp_motion.gdshader"
static var lamp_shader_path := LAMP_SHADER_PATH


static func reset_for_tests() -> void:
	lamp_shader_path = LAMP_SHADER_PATH

var available := false
var lamp_centres: Array[Vector3] = []
var lamp_views: Array[MultiMeshInstance3D] = []
var faces: Array[Vector3] = []
var cable_pulses: Array = []
var skylight_shafts: Array = []
var ruptures: Array = []
var bursts: Array = []
var grit: Array[GPUParticles3D] = []
var subterranean_motes: MultiMeshInstance3D
var mote_transforms: Array[Transform3D] = []
var _mote_seeds: Array[Dictionary] = []
var warning_count := 0
var active := true
var _stage_root: Node3D
var _map: RefCounted
var _shader: Shader
var _mote_shader: Shader
var _lamp_materials := {}
var _player
var _ctx
var _stage := 0
var _clock := 0.0
var _grit_wait := 0.0
var _ambient := true
var _grit_on := true
var _frozen := false
var _played := {}
var _cold_open_shown := false
var _story: StageCard


func prepare(stage_root: Node3D, map: RefCounted) -> void:
	_stage_root = stage_root
	_map = map
	if ResourceLoader.exists(lamp_shader_path):
		_shader = load(lamp_shader_path) as Shader
	if _shader != null:
		var uniforms := _shader.get_shader_uniform_list().map(func(row): return row["name"])
		available = uniforms.has("lens") and uniforms.has("spent") and _shader.code.contains("instance uniform float fx_time") \
			and _shader.code.contains("instance uniform bool motion_enabled")
	if not available:
		_warn_once("effect shader missing or malformed; breach covers keep the instant swap")


func finish_build(under_rock := true) -> void:
	if available:
		for i in 2:
			var p := FxLibrary.build("dig_grit")
			p.name = "CutFaceGrit%d" % i
			p.set_instance_shader_parameter("tint", FxLibrary.colour("dig_grit", "breach_opened"))
			p.emitting = false
			add_child(p)
			grit.append(p)
	if under_rock:
		_build_subterranean_motes()
	Kit.follow_quality(self)


func _build_subterranean_motes() -> void:
	if is_instance_valid(subterranean_motes):
		return
	var count := 72
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = count
	mm.mesh = _ash_flake_mesh()
	var mat := _make_mote_material()
	var view := MultiMeshInstance3D.new()
	view.name = "DigSubterraneanMotes"
	view.multimesh = mm
	# The shader repeats the same flakes of ash through the whole mine.
	view.custom_aabb = AABB(Vector3(-900, -180, -900), Vector3(1800, 480, 1800))
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xD16F
	_mote_seeds.clear()
	mote_transforms.clear()
	for i in count:
		var origin := Vector3(rng.randf_range(-42.0, 42.0), rng.randf_range(2.0, 24.0), rng.randf_range(-42.0, 42.0))
		# Burnt-out ash, a few flakes paler than the rest; nothing in the air gives light.
		var col := Color(0.46, 0.42, 0.37, 0.9) if i % 4 == 0 else Color(0.22, 0.19, 0.17, 0.9)
		var speed := rng.randf_range(0.28, 0.75)
		var phase := rng.randf_range(0.0, TAU)
		var axis := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var size := rng.randf_range(0.07, 0.17)
		_mote_seeds.append({"origin": origin, "speed": speed, "phase": phase, "axis": axis, "size": size})
		var xf := _flake_at(_mote_seeds[i], origin, phase)
		mote_transforms.append(xf)
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, col)
	add_child(view)
	subterranean_motes = view


func _make_mote_material() -> ShaderMaterial:
	if _mote_shader == null:
		_mote_shader = Shader.new()
		_mote_shader.code = """shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;

void vertex() {
	// Wrap only when a flake has shrunk away. Nearby flakes stay in world space as the rider passes.
	vec3 cell = vec3(84.0, 34.0, 84.0);
	vec3 offset = (MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD - vec3(0, 6, 0)) / cell;
	vec3 repeat_offset = floor(offset + .5);
	vec3 edge = abs(offset - repeat_offset);
	VERTEX *= 1.0 - smoothstep(.34, .50, max(edge.x, max(edge.y, edge.z)));
	MODELVIEW_MATRIX[3].xyz -= mat3(VIEW_MATRIX) * (repeat_offset * cell);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = COLOR.a;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _mote_shader
	return mat


# A torn, slightly folded flake one metre across: seven uneven corners, so it never reads as a
# diamond or a square.
static func _ash_flake_mesh() -> ArrayMesh:
	var reach: Array[float] = [0.55, 0.28, 0.47, 0.2, 0.5, 0.36, 0.26]
	var rim: Array[Vector3] = []
	for i in reach.size():
		var turn := TAU * float(i) / float(reach.size())
		rim.append(Vector3(cos(turn), sin(turn), 0.0) * reach[i] + Vector3(0.0, 0.0, 0.07 if i % 3 == 0 else -0.04))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rim.size():
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % rim.size()]
		var face := a.cross(b).normalized()
		for corner in [Vector3.ZERO, b, a]:
			st.set_normal(face)
			st.add_vertex(corner)
	return st.commit()


static func _flake_at(row: Dictionary, at: Vector3, turn: float) -> Transform3D:
	return Transform3D(Basis(row["axis"] as Vector3, turn).scaled(Vector3.ONE * float(row["size"])), at)


func bind_context(ctx, stage: int) -> void:
	if _ctx == null:
		_ctx = ctx
		_stage = stage
		_player = ctx.player
		ctx.events.world_fact.connect(_on_world_fact)
		ctx.events.stage_entered.connect(_on_stage_entered)
		ctx.events.stage_content_cleared.connect(_on_content_cleared)
		if ctx.events.has_signal("boss_arena_entered"):
			ctx.events.boss_arena_entered.connect(_dismiss_cards)
		if ctx.events.has_signal("flow_changed"):
			ctx.events.flow_changed.connect(_on_flow_changed)
		if ctx.events.has_signal("rescue_completed"):
			ctx.events.rescue_completed.connect(_on_rescue_completed)
		ctx.terrain.stage_freed.connect(_on_stage_freed)
	_on_stage_entered(stage, false)


func _on_flow_changed(flow_state: String) -> void:
	if flow_state not in ["stage", "beacon", "gates"]:
		_dismiss_cards()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_dismiss_cards()


func _exit_tree() -> void:
	_dismiss_cards()


func _on_stage_freed(stage: int) -> void:
	if stage != _stage:
		return
	for row in [[_ctx.events.world_fact, _on_world_fact], [_ctx.events.stage_entered, _on_stage_entered],
			[_ctx.events.stage_content_cleared, _on_content_cleared], [_ctx.terrain.stage_freed, _on_stage_freed]]:
		if row[0].is_connected(row[1]):
			row[0].disconnect(row[1])
	if _ctx.events.has_signal("boss_arena_entered") and _ctx.events.boss_arena_entered.is_connected(_dismiss_cards):
		_ctx.events.boss_arena_entered.disconnect(_dismiss_cards)
	if _ctx.events.has_signal("flow_changed") and _ctx.events.flow_changed.is_connected(_on_flow_changed):
		_ctx.events.flow_changed.disconnect(_on_flow_changed)
	if _ctx.events.has_signal("rescue_completed") and _ctx.events.rescue_completed.is_connected(_on_rescue_completed):
		_ctx.events.rescue_completed.disconnect(_on_rescue_completed)
	_dismiss_cards()
	active = false
	set_process(false)


func _on_content_cleared(_reason: String) -> void:
	_deactivate()


func _on_stage_entered(stage: int, _retry: bool) -> void:
	clear()
	active = stage == _stage
	_sync_dressing()
	if active and not _cold_open_shown and _map != null and "park" in _map:
		var landmark_kind := String(_map.park.get("landmark", {}).get("kind", ""))
		var card := LoreRows.world_two_cold_open(landmark_kind)
		if not card.is_empty():
			_cold_open_shown = true
			_enqueue(card)


func _on_rescue_completed(quest_id: String) -> void:
	if not active or _map == null or not ("park" in _map):
		return
	var matched := false
	for row in _map.park.get("rescue_rows", []):
		if String(row.get("quest", "")) == quest_id:
			matched = true
			break
	if not matched:
		return
	for beat in LoreRows.kest_rescue_banter():
		_enqueue(beat)


func _deactivate() -> void:
	clear()
	active = false
	_sync_dressing()


func _sync_dressing() -> void:
	var low := Kit.low_preset()
	_ambient = available and active and Kit.dressing_share("dig_lamp_motion", low) > 0.0
	_grit_on = available and active and Kit.dressing_share("dig_cut_grit", low) > 0.0
	lamp_views = lamp_views.filter(is_instance_valid)
	grit = grit.filter(is_instance_valid)
	for view in lamp_views:
		view.set_instance_shader_parameter("motion_enabled", _ambient)
	for p in grit:
		p.emitting = false
		p.visible = _grit_on
	for burst in bursts:
		for p: GPUParticles3D in burst["node"].get_children():
			p.amount_ratio = _burst_count(String(p.get_meta("kind"))) / float(p.amount)
	set_process(available and active)


func lamp_material(slot: String, fallback: Material) -> Material:
	if not available or slot not in ["steel", "glass"]:
		return fallback
	if not _lamp_materials.has(slot):
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.set_shader_parameter("lens", slot == "glass")
		_lamp_materials[slot] = material
	return _lamp_materials[slot]


func _on_world_fact(kind: String, at: Vector3) -> void:
	if kind == "piece_shattered" and active and available:
		_spawn_strut_dust(at)
		return
	if kind != "breach_opened" or not active or not available or not "breach_plates" in _map:
		return
	for plate in _map.breach_plates:
		var rect: Rect2 = plate["rect"]
		if at.x >= rect.position.x and at.x <= rect.end.x and at.z >= rect.position.y and at.z <= rect.end.y:
			var id: String = plate["id"]
			var cover := _stage_root.get_node_or_null("BreachPlate_" + id) as Node3D
			if cover != null and not cover.visible and not _played.has(id):
				_rupture(id, cover, at)


func _rupture(id: String, cover: Node3D, at: Vector3) -> void:
	var skin := cover.get_node_or_null("BreachSkin") as Node3D
	if skin == null:
		return
	var wedges := skin.get_children().filter(func(n): return n is MeshInstance3D and n.get_meta("wedge", false))
	if wedges.size() != 3 or wedges.any(func(n): return n.mesh == null or n.material_override == null):
		_warn_once("breach skin missing or malformed; breach covers keep the instant swap")
		return
	_played[id] = true
	var ghost := skin.duplicate(0) as Node3D
	ghost.name = "DigRupture_" + id
	add_child(ghost)
	ghost.global_transform = _stage_root.global_transform * Transform3D(cover.basis, cover.get_meta("home")) * skin.transform
	var moving := []
	for view: MeshInstance3D in ghost.get_children():
		view.set_instance_shader_parameter("state_tint", Kit.dressing_colour("dig_spent"))
		if not view.get_meta("wedge", false):
			view.material_override = _spent_material()
			view.set_instance_shader_parameter("motion_enabled", false)
		if String(view.name).begins_with("tab_"):
			view.visible = false
		if view.get_meta("wedge", false):
			var outward := Vector3(view.position.x, 0, view.position.z).normalized()
			moving.append({"node": view, "rest": view.transform, "outward": outward})
	ruptures.append({"node": ghost, "wedges": moving, "age": 0.0})
	var burst := Node3D.new()
	burst.name = "DigBurst_" + id
	add_child(burst)
	burst.global_position = Vector3(at.x, ghost.global_position.y, at.z)
	for kind: String in ["debris", "dust"]:
		var fx_id: String = "dig_" + kind
		var p := FxLibrary.build(fx_id)
		p.name = kind.capitalize()
		p.set_meta("kind", kind)
		burst.add_child(p)
		FxLibrary.fire(p, fx_id, "breach_opened", _burst_count(kind), burst.global_position + p.position)
		p.amount_ratio = _burst_count(kind) / float(p.amount)
	bursts.append({"node": burst, "age": 0.0})


func _spent_material() -> ShaderMaterial:
	if not _lamp_materials.has("spent"):
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.set_shader_parameter("spent", true)
		material.set_shader_parameter("spent_tint", Kit.dressing_colour("dig_spent"))
		_lamp_materials["spent"] = material
	return _lamp_materials["spent"]


static func _burst_count(kind: String) -> int:
	return int(FxLibrary.effects("breach_opened", "low" if Kit.low_preset() else "")["dig_" + kind])


func _process(delta: float) -> void:
	if _frozen or not active:
		return
	_clock += delta
	if _story != null:
		_story.step(delta)
	_tick_wayfinding_fx()
	if not available:
		return
	if _ambient:
		for view in lamp_views:
			view.set_instance_shader_parameter("fx_time", _clock)
	if _grit_on:
		_grit_wait -= delta
		if _grit_wait <= 0:
			_grit_wait = GRIT_INTERVAL
			_nearby_grit()
	for rupture in ruptures.duplicate():
		rupture["age"] += delta
		_pose(rupture, rupture["age"])
		if rupture["age"] >= RUPTURE_SECONDS:
			rupture["node"].queue_free()
			ruptures.erase(rupture)
	for burst in bursts.duplicate():
		burst["age"] += delta
		if burst["age"] >= BURST_SECONDS:
			burst["node"].queue_free()
			bursts.erase(burst)


func _tick_wayfinding_fx() -> void:
	var calm := MotionPrefs.reduced_motion or FlashGuard.on
	if _ambient and not calm:
		drive_advanced.emit(_clock)
	for row in cable_pulses:
		var node: MeshInstance3D = row["node"]
		if not is_instance_valid(node):
			continue
		var s := float(row["base_scale"])
		if not calm:
			var wave := 0.5 + 0.5 * sin(_clock * 3.8 - float(row["phase"]))
			s *= (0.86 + 0.28 * wave)
		node.scale = Vector3(s, s, s)
	for row in skylight_shafts:
		var node: MeshInstance3D = row["node"]
		if not is_instance_valid(node):
			continue
		var shimmer := 1.0 if calm else (0.85 + 0.15 * sin(_clock * 1.4 + float(row["phase"])))
		if node.material_override is ShaderMaterial:
			(node.material_override as ShaderMaterial).set_shader_parameter("alpha_scale", float(row["base_alpha"]) * shimmer)
		elif node.material_override is StandardMaterial3D:
			(node.material_override as StandardMaterial3D).albedo_color.a = float(row["base_alpha"]) * shimmer
	if is_instance_valid(subterranean_motes) and subterranean_motes.multimesh != null:
		var mm := subterranean_motes.multimesh
		for i in _mote_seeds.size():
			var seed_row: Dictionary = _mote_seeds[i]
			var origin: Vector3 = seed_row["origin"]
			if calm:
				var rest_xf := _flake_at(seed_row, origin, float(seed_row["phase"]))
				mote_transforms[i] = rest_xf
				mm.set_instance_transform(i, rest_xf)
				continue
			var phase: float = float(seed_row["phase"])
			var speed: float = float(seed_row["speed"])
			var rise := fposmod(_clock * speed + phase, 14.0)
			var sway_x := sin(_clock * 0.9 + phase) * 0.9
			var sway_z := cos(_clock * 0.75 + phase) * 0.9
			var next_xf := _flake_at(seed_row, origin + Vector3(sway_x, rise, sway_z), phase + _clock * speed * 2.4)
			mote_transforms[i] = next_xf
			mm.set_instance_transform(i, next_xf)


func _spawn_strut_dust(at: Vector3) -> void:
	var burst := Node3D.new()
	burst.name = "DigStrutDust_%d" % bursts.size()
	add_child(burst)
	burst.global_position = at
	var p := FxLibrary.build("dig_dust")
	p.name = "Dust"
	p.set_meta("kind", "dust")
	burst.add_child(p)
	FxLibrary.fire(p, "dig_dust", "breach_opened", _burst_count("dust"), burst.global_position + p.position)
	p.amount_ratio = _burst_count("dust") / float(p.amount)
	bursts.append({"node": burst, "age": 0.0})


func _enqueue(beat: Dictionary) -> void:
	if _story == null:
		_story = StageCard.new()
		_story.name = "DigStoryCard"
		add_child(_story)
	_story.enqueue(beat)


func _dismiss_cards() -> void:
	if _story != null:
		_story.free()
		_story = null


static func _pose(rupture: Dictionary, seconds: float) -> void:
	var t := clampf(seconds / RUPTURE_SECONDS, 0, 1)
	var early := seconds <= 0.18
	var k := clampf(seconds / 0.18 if early else (seconds - 0.18) / 0.27, 0, 1)
	var drop := lerpf(0, 1.8, k) if early else lerpf(1.8, 7, k)
	var pitch := deg_to_rad(lerpf(0, 55, k) if early else lerpf(55, 105, k))
	for wedge in rupture["wedges"]:
		var rest: Transform3D = wedge["rest"]
		var outward: Vector3 = wedge["outward"]
		var axis := Vector3(-outward.z, 0, outward.x)
		wedge["node"].transform = Transform3D(Basis(axis, pitch) * rest.basis,
			rest.origin + outward * 0.8 * t + Vector3.DOWN * drop)


func _nearby_grit() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var ball: Vector3 = _player.shown_position()
	var local_ball := to_local(ball)
	var nearest: Array[Vector3] = []
	for face in faces:
		if face.distance_squared_to(local_ball) <= GRIT_REACH * GRIT_REACH:
			nearest.append(face)
	nearest.sort_custom(func(a, b): return a.distance_squared_to(local_ball) < b.distance_squared_to(local_ball))
	for i in grit.size():
		var p := grit[i]
		var emit := i < nearest.size()
		if emit and (not p.emitting or p.position != nearest[i]):
			p.position = nearest[i]
			p.restart()
		p.emitting = emit


func freeze_rupture(seconds: float = 0.18) -> void:
	_frozen = true
	for rupture in ruptures:
		rupture["age"] = seconds
		_pose(rupture, seconds)
	for burst in bursts:
		burst["age"] = seconds
		for p: GPUParticles3D in burst["node"].get_children():
			p.speed_scale = 0.0
	for p in grit:
		p.speed_scale = 0.0


func clear() -> void:
	_dismiss_cards()
	for row in ruptures + bursts:
		if is_instance_valid(row["node"]):
			row["node"].free()
	ruptures.clear()
	bursts.clear()
	_played.clear()
	_frozen = false
	grit = grit.filter(is_instance_valid)
	for p in grit:
		p.emitting = false
		p.speed_scale = 1.0


func _warn_once(message: String) -> void:
	if warning_count == 0:
		warning_count += 1
		push_warning("dig_fx: " + message)
