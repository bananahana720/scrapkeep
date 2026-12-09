extends Node3D

const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const AmbientHomes := preload("res://src/presentation/ambient_homes.gd")
const AmbientPool := preload("res://src/presentation/ambient_pool.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const TICK_S := 0.1
const SPEED_STARTLE_MPS := 14.0
const SPEED_STARTLE_LEAD_M := 6.0
const SPEED_STARTLE_MAX_LEAD_M := 14.0
const WARDEN_FLUSH_RING_M := 16.0
const FLIT_SCATTER_LIFT_M := 0.45
const VIEW_END_M := 140.0
const ROOF_REACH_M := 14.0
const ROOF_MIN_M := 1.5
const FALLBACK_ROOF_M := 2.5
const WORLD_MASK := 1
const MAX_SLOPE_DEG := 30.0
const SLOPE_STEP_M := 1.0
const COVER_REACH_M := 40.0
const COVER_DY_M := 0.5
const PLAN_AFTER_STEPS := 2

var ctx
var map_id := ""
var pool: AmbientPool
var voices: Array[AudioStreamPlayer3D] = []
var _free := {}
var _worn := {}
var _alive := 0
var _scenes := {}
var models := {}
var _streams := {}
var _active := true
var _latched := false
var _built_for := -1
var _entries := 0
var _since := 0.0
var _ground: Callable
var _prev := {}
var _loop_now := {}
var _fade_now := {}
var _plan_stage := -1
var _plan_wait := 0
var _planner: AmbientHomes.Planner
var _last_player_speed := 0.0
var _startle_pulse := {}


static func reset_for_tests() -> void:
	_painted.clear()


func setup(context) -> void:
	ctx = context
	name = "AmbientLife"
	ctx.events.stage_entered.connect(_stage_entered)
	ctx.events.stage_content_cleared.connect(_clear_stage)
	ctx.events.warden_engaged.connect(func(_stage: int): _latched = true)
	ctx.events.boss_arena_entered.connect(func(): _latched = true)
	for i in AmbientKinds.MAX_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "Voice%d" % i
		voice.bus = "Ambient" if AudioServer.get_bus_index("Ambient") != -1 else ("SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master")
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.unit_size = 2.0
		voice.max_distance = AmbientKinds.FALLOFF_M
		add_child(voice)
		voices.append(voice)
	if ctx.terrain.is_ready(ctx.terrain.stage):
		_build_stage(ctx.terrain.stage)


func _stage_entered(stage: int, _retry: bool) -> void:
	_active = true
	_latched = false
	_entries += 1
	_cancel_plan()
	if stage == _built_for and pool != null:
		_build_stage(stage)
		return
	_release_all()
	pool = null
	_plan_stage = stage
	_plan_wait = PLAN_AFTER_STEPS


func _physics_process(_delta: float) -> void:
	if _plan_stage < 0 or not is_inside_tree():
		return
	if _plan_wait > 0:
		_plan_wait -= 1
		if _plan_wait > 0:
			return
		_planner = _begin_plan(_plan_stage)
		if _planner == null:
			_plan_stage = -1
			return
	if _planner != null and not _planner.step():
		var homes := _planner.homes
		_planner = null
		_plan_stage = -1
		_finish_plan(homes)


func _cancel_plan() -> void:
	_plan_stage = -1
	_plan_wait = 0
	_planner = null


func _exit_tree() -> void:
	_cancel_plan()


func _clear_stage(_reason: String) -> void:
	_cancel_plan()
	_active = false
	_latched = true
	visible = false


func _build_stage(stage: int) -> void:
	if stage == _built_for and pool != null:
		pool.reset()
		_release_all()
		return
	var planner = _begin_plan(stage)
	if planner == null:
		return
	while planner.step():
		pass
	_finish_plan(planner.homes)


func _begin_plan(stage: int) -> AmbientHomes.Planner:
	_release_all()
	pool = null
	_built_for = stage
	map_id = String(ctx.stages.of(stage).map)
	var map = ctx.terrain.map_for(stage)
	var park = map.get("park") if map != null else null
	if not park is Dictionary or park.is_empty():
		return null
	var kinds := []
	for id in AmbientKinds.for_park(map_id):
		if models.has(id) or ResourceLoader.exists(AmbientKinds.row(id)["model"]):
			kinds.append(id)
	if kinds.is_empty():
		return null
	_ground = ctx.terrain.ground_callable(stage)
	var ground := _ground
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	return AmbientHomes.Planner.new(park, kinds, map_id.hash(), func(at: Vector2, perch: String) -> bool: return unfit(ground, space, at, perch))


func _finish_plan(homes: Array) -> void:
	for home in homes:
		if home["perch"] == "ceiling":
			home["roof"] = _roof_above(home["at"])
	pool = AmbientPool.new()
	pool.setup(homes, map_id.hash())
	_prev.clear()


static func unfit(ground: Callable, space: PhysicsDirectSpaceState3D, at: Vector2, perch: String) -> bool:
	if perch == "ceiling":
		return space == null or not _has_roof(ground, space, at)
	var e := SLOPE_STEP_M
	var dx: float = (ground.call(at.x + e, at.y, 0.0).y - ground.call(at.x - e, at.y, 0.0).y) / (2.0 * e)
	var dz: float = (ground.call(at.x, at.y + e, 0.0).y - ground.call(at.x, at.y - e, 0.0).y) / (2.0 * e)
	if rad_to_deg(atan(Vector2(dx, dz).length())) > MAX_SLOPE_DEG:
		return true
	if space == null:
		return false
	var floor_y: float = ground.call(at.x, at.y, 0.0).y
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, floor_y + COVER_REACH_M, at.y), Vector3(at.x, floor_y - 1.0, at.y), WORLD_MASK)
	var hit := space.intersect_ray(query)
	return not hit.is_empty() and float(hit["position"].y) - floor_y > COVER_DY_M


static func _has_roof(ground: Callable, space: PhysicsDirectSpaceState3D, at: Vector2) -> bool:
	var floor_y: float = ground.call(at.x, at.y, 0.0).y
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, floor_y + 0.5, at.y), Vector3(at.x, floor_y + ROOF_REACH_M, at.y), WORLD_MASK)
	var hit := space.intersect_ray(query)
	return not hit.is_empty() and float(hit["position"].y) - floor_y >= ROOF_MIN_M


func _roof_above(at: Vector2) -> float:
	var floor_y: float = _ground.call(at.x, at.y, 0.0).y
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, floor_y + 0.5, at.y), Vector3(at.x, floor_y + ROOF_REACH_M, at.y), WORLD_MASK)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			return maxf(float(hit["position"].y) - floor_y - 0.1, FALLBACK_ROOF_M * 0.5)
	return FALLBACK_ROOF_M


func _process(delta: float) -> void:
	var hiding: bool = _latched or ctx.flow.boss_active
	visible = _active and ctx.flow.in_play() and not (hiding and (pool == null or pool.drawn().is_empty()))
	if pool == null:
		return
	_since += delta
	if _since >= TICK_S:
		var dt := _since
		_since = 0.0
		_tick(dt)
	_draw(clampf(_since / TICK_S, 0.0, 1.0))


func _tick(dt: float) -> void:
	for m in pool.members:
		_prev[m.id] = [m.pos, m.facing]
	pool.step(dt, _gather())
	for m in pool.members:
		if m.wants_call:
			_voice(m, "call")
		if m.wants_react_sound:
			_voice(m, "react")


func _gather() -> Dictionary:
	var threats: Array = []
	var telegraphs: Array = []
	var seen_nodes := {}
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e is Node3D and not (e.has_method("is_dead") and e.is_dead()):
			var epos: Vector3 = e.global_position
			threats.append(epos)
			if String(e.get("kind")) == "warden" or e.is_in_group("warden"):
				for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
					threats.append(epos + dir * WARDEN_FLUSH_RING_M)
	for group_name in ["telegraph", "threat"]:
		for g in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(g) or not (g is Node3D):
				continue
			if group_name == "telegraph" and not g.is_visible_in_tree():
				continue
			var gid := g.get_instance_id()
			if seen_nodes.has(gid):
				continue
			seen_nodes[gid] = true
			var at: Vector3 = g.threat_at() if g.has_method("threat_at") else (g.center if "center" in g else g.global_position)
			telegraphs.append(at)
			threats.append(at)
			_append_hazard_footprint(g, at, telegraphs, threats)
	var player_pos: Vector3 = ctx.player.shown_position()
	var player_vel: Vector3 = ctx.player.planar_velocity() if ctx.player != null and ctx.player.has_method("planar_velocity") else Vector3.ZERO
	_last_player_speed = player_vel.length()
	if _last_player_speed >= SPEED_STARTLE_MPS:
		threats.append(player_pos)
		if player_vel.length_squared() > 0.01:
			var heading := player_vel.normalized()
			var lead := clampf(_last_player_speed * 0.45, SPEED_STARTLE_LEAD_M, SPEED_STARTLE_MAX_LEAD_M)
			threats.append(player_pos + heading * (lead * 0.5))
			threats.append(player_pos + heading * lead)
	var ground := _ground
	return {
		"player": player_pos, "threats": threats, "telegraphs": telegraphs,
		"boss": _latched or ctx.flow.boss_active or not _active,
		"reduced": EnemyMotion.motion_scale == 0.0 or MotionPrefs.reduced_motion,
		"ground": func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y,
	}


static func _append_hazard_footprint(node: Node3D, at: Vector3, telegraphs: Array, threats: Array) -> void:
	if not node.has_method("descriptor"):
		return
	var d: Dictionary = node.descriptor()
	var centre: Vector3 = d.get("centre", at)
	match String(d.get("form", "")):
		"lane":
			var dir: Vector3 = d.get("dir", Vector3.ZERO)
			var flat := Vector3(dir.x, 0.0, dir.z)
			var span := float(d.get("length", 0.0))
			if flat.length_squared() > 0.01 and span > 1.0:
				flat = flat.normalized()
				for frac: float in [0.45, 0.9]:
					var pt: Vector3 = centre + flat * (span * frac)
					telegraphs.append(pt)
					threats.append(pt)
		"radial":
			var r_out := float(d.get("r_out", 0.0))
			if r_out > 4.0:
				var rim := r_out * 0.75
				for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
					var pt: Vector3 = centre + dir * rim
					telegraphs.append(pt)
					threats.append(pt)


func _draw(alpha: float) -> void:
	var drawn := {}
	for m in pool.drawn():
		var node := _wear(m)
		if node == null:
			continue
		drawn[m.id] = true
		var before: Array = _prev.get(m.id, [m.pos, m.facing])
		node.visible = visible
		node.position = (before[0] as Vector3).lerp(m.pos, alpha)
		node.rotation.y = lerp_angle(float(before[1]), m.facing, alpha) + AmbientKinds.FRONT_YAW
		_pose(node, m)
	for id in _worn.keys():
		if not drawn.has(id):
			_shed(id)


func _wear(m: AmbientPool.Member) -> Node3D:
	if _worn.has(m.id):
		return _worn[m.id]
	var list: Array = _free.get(m.kind, [])
	var node: Node3D
	if not list.is_empty():
		node = list.pop_back()
	else:
		if _alive >= AmbientKinds.CAP:
			if not _evict_other(m.kind):
				return null
		node = _make(m.kind)
		if node == null:
			return null
	_worn[m.id] = node
	node.visible = true
	_loop_now.erase(m.id)
	_fade_now.erase(m.id)
	return node


func _shed(id: int) -> void:
	var node: Node3D = _worn[id]
	_worn.erase(id)
	node.visible = false
	var kind := String(node.get_meta("kind"))
	if not _free.has(kind):
		_free[kind] = []
	_free[kind].append(node)


func _evict_other(kind: String) -> bool:
	for other in _free:
		if other != kind and not (_free[other] as Array).is_empty():
			(_free[other] as Array).pop_back().free()
			_alive -= 1
			return true
	return false


func _release_all() -> void:
	_worn.clear()
	for kind in _free:
		for node: Node3D in _free[kind]:
			node.free()
	_free.clear()
	for child in get_children():
		if not child is AudioStreamPlayer3D:
			child.free()
	_alive = 0
	_loop_now.clear()
	_fade_now.clear()
	_startle_pulse.clear()


func _make(kind: String) -> Node3D:
	var path: String = AmbientKinds.row(kind)["model"]
	if not _scenes.has(kind):
		_scenes[kind] = models.get(kind, load(path) if ResourceLoader.exists(path) else null)
	var scene: PackedScene = _scenes[kind]
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	node.set_meta("kind", kind)
	prepare(node)
	node.set_meta("views", node.find_children("*", "GeometryInstance3D", true, false))
	node.set_meta("players", node.find_children("*", "AnimationPlayer", true, false))
	add_child(node)
	_alive += 1
	return node


static func prepare(node: Node) -> void:
	for body in node.find_children("*", "CollisionObject3D", true, false):
		push_warning("ambient_life: %s carries a %s; removed (ambient life has no body)" % [node.get_meta("kind", node.name), body.get_class()])
		body.get_parent().remove_child(body)
		body.free()
	for view in node.find_children("*", "GeometryInstance3D", true, false):
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = VIEW_END_M
		# Godot glTF import leaves vertex_color_use_as_albedo off.
		if view is MeshInstance3D and view.mesh != null:
			for i in view.mesh.get_surface_count():
				var mat := view.get_active_material(i) as BaseMaterial3D
				if mat != null and not mat.vertex_color_use_as_albedo:
					view.set_surface_override_material(i, _vertex_painted(mat))
	for player in node.find_children("*", "AnimationPlayer", true, false):
		for library in player.get_animation_library_list():
			var lib: AnimationLibrary = player.get_animation_library(library)
			for clip in lib.get_animation_list():
				lib.get_animation(clip).loop_mode = Animation.LOOP_NONE if String(clip).ends_with("react") else Animation.LOOP_LINEAR


# Shared session-wide: freeing a posed skinned creature with per-instance copies logs null-material errors in Godot.
static var _painted := {}


static func _vertex_painted(mat: BaseMaterial3D) -> BaseMaterial3D:
	if not _painted.has(mat):
		var copy := mat.duplicate() as BaseMaterial3D
		copy.vertex_color_use_as_albedo = true
		_painted[mat] = copy
	return _painted[mat]


func _pose(node: Node3D, m: AmbientPool.Member) -> void:
	if _fade_now.get(m.id, -1.0) != m.fade:
		_fade_now[m.id] = m.fade
		for view: GeometryInstance3D in node.get_meta("views"):
			view.transparency = 1.0 - m.fade
	var motion_on := EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion
	var startled := m.state == "flee" or m.state == "react"
	if motion_on and startled:
		var pulse := minf(1.0, float(_startle_pulse.get(m.id, 0.0)) + 0.16)
		_startle_pulse[m.id] = pulse
		var hop := sin(pool.clock * 14.0 + float(m.id)) * 0.08 * pulse * EnemyMotion.motion_scale
		node.scale = Vector3(1.0 - hop * 0.5, 1.0 + hop, 1.0 - hop * 0.5)
		var is_flier := String(m.row.get("move", "")) == "flit" or String(m.row.get("perch", "")) == "air"
		if is_flier and m.state == "flee":
			node.position.y += FLIT_SCATTER_LIFT_M * pulse * EnemyMotion.motion_scale
			node.rotation.z = sin(pool.clock * 11.0 + float(m.id)) * 0.18 * pulse * EnemyMotion.motion_scale
			node.rotation.x = -0.14 * pulse * EnemyMotion.motion_scale
		else:
			node.rotation.z = 0.0
			node.rotation.x = -0.07 * pulse * EnemyMotion.motion_scale if m.state == "flee" else 0.0
	else:
		_startle_pulse.erase(m.id)
		node.scale = Vector3.ONE
		node.rotation.z = 0.0
		node.rotation.x = 0.0
	var players: Array = node.get_meta("players")
	if players.is_empty():
		return
	var player: AnimationPlayer = players[0]
	var speed_boost := (1.0 + clampf(_last_player_speed / 36.0, 0.0, 0.45)) if (motion_on and startled) else 1.0
	player.speed_scale = m.loop_speed * speed_boost
	if _loop_now.get(m.id, "") != m.loop:
		_loop_now[m.id] = m.loop
		var clip := _clip(player, String(AmbientKinds.LOOPS[m.loop]))
		if clip != "":
			player.play(clip)
	elif m.loop == "react" and not player.is_playing() and player.assigned_animation != "" \
			and player.get_animation(player.assigned_animation).length > AmbientKinds.REACT_HOLD_S:
		player.play(player.assigned_animation)
		player.seek(AmbientKinds.REACT_HOLD_S, true)


static func _clip(player: AnimationPlayer, want: String) -> String:
	for name_ in player.get_animation_list():
		if name_ == want or String(name_).ends_with("/" + want) or String(name_).ends_with("_" + want):
			return String(name_)
	return ""


func _voice(m: AmbientPool.Member, which: String) -> void:
	var path: String = m.row["sound"][which]
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	var stream: AudioStream = _streams[path]
	if stream == null:
		return
	for voice in voices:
		if not voice.playing:
			voice.stream = stream
			voice.volume_db = float(m.row["volume_db"]) - (3.0 if which == "react" else 0.0)
			voice.position = m.pos
			voice.play()
			return
