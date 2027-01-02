extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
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
const CEILING_DROP_LIFT_M := 0.18
const HOP_STARTLE_LIFT_M := 0.14
const WORKS_SURGE_RING_M := 7.5
const PULSE_DEFAULT_S := 1.6
const VIEW_END_M := 140.0
# A body that wears pictures takes its far steps this much nearer than a thing its size would: three of them in one crew,
# half again as large, then cost less than 4,000 triangles together from 15 m.
const FAR_SOONER := 0.65
const ROOF_REACH_M := 14.0
const ROOF_MIN_M := 1.5
const FALLBACK_ROOF_M := 2.5
const WORLD_MASK := 1
const MAX_SLOPE_DEG := 30.0
const SLOPE_STEP_M := 1.0
const COVER_REACH_M := 40.0
const COVER_DY_M := 0.5
const PLAN_AFTER_STEPS := 2
const PLAN_BUDGET_USEC := 1500

# A reaction starts from the step the animal was in: a toad comes down from its hop, it does not drop in one frame.
const START_S := 0.1
# How long somebody who ducked takes to sit or stand up again, and the share of the squeeze that goes each frame.
const STAND_UP_S := 0.45
const STAND_UP_RATE := 0.05

var ctx
var map_id := ""
var pool: AmbientPool
var voices: Array[AudioStreamPlayer3D] = []
var _free := {}
var _worn := {}
var _alive := 0
var _scenes := {}
var _loading_scenes := {}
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
var _last_plan_frame := -1
var _planner: AmbientHomes.Planner
var _last_player_speed := 0.0
var _startle_pulse := {}
var _draw_accum := 0.0
var _hazard_pulses: Array[Dictionary] = []


static func reset_for_tests() -> void:
	_painted.clear()


func setup(context) -> void:
	ctx = context
	name = "AmbientLife"
	ctx.events.stage_entered.connect(_stage_entered)
	ctx.events.stage_content_cleared.connect(_clear_stage)
	ctx.events.warden_engaged.connect(func(_stage: int): _latched = true)
	ctx.events.boss_arena_entered.connect(func(): _latched = true)
	_connect_hazard_events(ctx.events)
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


func _connect_hazard_events(events: Object) -> void:
	if events == null:
		return
	if events.has_signal("slammed"):
		events.connect("slammed", func(at: Vector3, _strength: float, _flatness: float): note_hazard_pulse(at, 1.6, true))
	if events.has_signal("arc_slammed"):
		events.connect("arc_slammed", func(at: Vector3): note_hazard_pulse(at, 1.6, true))
	if events.has_signal("skid_smashed"):
		events.connect("skid_smashed", func(at: Vector3, _hits: int): note_hazard_pulse(at, 1.4, false))
	if events.has_signal("demo_slammed"):
		events.connect("demo_slammed", func(at: Vector3): note_hazard_pulse(at, 1.8, true))
	if events.has_signal("sticky_detonated"):
		events.connect("sticky_detonated", func(at: Vector3, _crit: bool): note_hazard_pulse(at, 1.6, true))
	if events.has_signal("bumped"):
		events.connect("bumped", func(at: Vector3, _normal: Vector3, speed: float):
			if speed >= SPEED_STARTLE_MPS:
				note_hazard_pulse(at, 1.2, false))
	if events.has_signal("enemy_killed"):
		events.connect("enemy_killed", func(_kind: String, at: Vector3, _scrap_value: int): note_hazard_pulse(at, 1.4, false))
	if events.has_signal("vent_charging"):
		events.connect("vent_charging", func(at: Vector3, seconds: float): note_hazard_pulse(at, maxf(1.5, seconds), true))
	if events.has_signal("vent_erupted"):
		events.connect("vent_erupted", func(at: Vector3): note_hazard_pulse(at, 2.0, true))
	if events.has_signal("world_fact"):
		events.connect("world_fact", func(_kind: String, at: Vector3): note_hazard_pulse(at, 1.8, true))
	if events.has_signal("event_announced"):
		events.connect("event_announced", func(_event_id: String, _until: float, at: Vector3): note_hazard_pulse(at, 2.0, true))


func note_hazard_pulse(at: Vector3, duration_s := PULSE_DEFAULT_S, hush_calls := true) -> void:
	if duration_s <= 0.0:
		return
	_hazard_pulses.append({"at": at, "left": duration_s, "telegraph": hush_calls})
	if _hazard_pulses.size() > 24:
		_hazard_pulses.pop_front()


func _stage_entered(stage: int, _retry: bool) -> void:
	_active = true
	_latched = false
	_entries += 1
	_hazard_pulses.clear()
	_cancel_plan()
	if stage == _built_for and pool != null:
		_build_stage(stage)
		return
	_release_all()
	pool = null
	_plan_stage = stage
	_plan_wait = PLAN_AFTER_STEPS
	_last_plan_frame = Engine.get_process_frames() + 2


func _physics_process(_delta: float) -> void:
	if _plan_stage < 0 or not is_inside_tree():
		return
	if _threaded_mode():
		var frame := Engine.get_process_frames()
		if frame <= _last_plan_frame:
			return
		_last_plan_frame = frame
	if _plan_wait > 0:
		_plan_wait -= 1
		if _plan_wait > 0:
			return
		_planner = _begin_plan(_plan_stage)
		if _planner == null:
			_plan_stage = -1
			return
	if _planner != null:
		var budget := PLAN_BUDGET_USEC if _threaded_mode() else -1
		if not _planner.step(budget):
			var homes := _planner.homes
			_planner = null
			_plan_stage = -1
			_finish_plan(homes)


func _threaded_mode() -> bool:
	return ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds()


func _poll_scene_loads() -> void:
	for kind in _loading_scenes.keys():
		var path := String(_loading_scenes[kind])
		var status := BackgroundLoads.status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_scenes[kind] = BackgroundLoads.take(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(path)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_loading_scenes.erase(kind)


func _drop_scene_loads() -> void:
	for kind in _loading_scenes.keys():
		BackgroundLoads.drop(String(_loading_scenes[kind]))
	_loading_scenes.clear()


func _cancel_plan() -> void:
	_plan_stage = -1
	_plan_wait = 0
	_planner = null


func _exit_tree() -> void:
	_cancel_plan()
	_drop_scene_loads()
	StageReaper.flush(self)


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
		var mpath := String(AmbientKinds.row(id)["model"])
		if models.has(id) or ResourceLoader.exists(mpath):
			kinds.append(id)
			if _threaded_mode() and not AppShell.headless() and not models.has(id) and not _scenes.has(id) and not _loading_scenes.has(id):
				BackgroundLoads.request(mpath)
				_loading_scenes[id] = mpath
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
	if not _loading_scenes.is_empty():
		_poll_scene_loads()
	var hiding: bool = _latched or ctx.flow.boss_active
	visible = _active and ctx.flow.in_play() and not (hiding and (pool == null or pool.drawn().is_empty()))
	if pool == null or not visible:
		return
	var tree := get_tree() if is_inside_tree() else null
	var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("crowd_paced", false))
	var tick_step := TICK_S * 2.0 if horde_on else TICK_S
	_since += delta
	if _since >= tick_step:
		var dt := _since
		_since = 0.0
		_tick(dt)
	if horde_on and delta > 0.0:
		_draw_accum += delta
		if _draw_accum < 0.032:
			return
		_draw_accum = 0.0
	else:
		_draw_accum = 0.0
	_draw(clampf(_since / tick_step, 0.0, 1.0))


func _tick(dt: float) -> void:
	_decay_hazard_pulses(dt)
	for m in pool.members:
		_prev[m.id] = [m.pos, m.facing]
	pool.step(dt, _gather())
	for m in pool.members:
		if m.wants_call:
			_voice(m, "call")
		if m.wants_react_sound:
			_voice(m, "react")


func _decay_hazard_pulses(dt: float) -> void:
	if _hazard_pulses.is_empty():
		return
	var keep: Array[Dictionary] = []
	for p in _hazard_pulses:
		var left: float = float(p["left"]) - dt
		if left > 0.0:
			p["left"] = left
			keep.append(p)
	_hazard_pulses = keep


func _gather() -> Dictionary:
	var threats: Array = []
	var telegraphs: Array = []
	var seen_nodes := {}
	var tree_ref := get_tree()
	for e in tree_ref.get_nodes_in_group("enemy"):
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
	if tree_ref.get_node_count_in_group("enemy_shot") > 0:
		for shot in tree_ref.get_nodes_in_group("enemy_shot"):
			if is_instance_valid(shot) and shot is Node3D:
				threats.append((shot as Node3D).global_position)
	if tree_ref.get_node_count_in_group("neutral_works") > 0:
		for hauler in tree_ref.get_nodes_in_group("neutral_works"):
			if is_instance_valid(hauler) and hauler is Node3D and bool(hauler.get_meta("surge_warning", false)):
				var hpos: Vector3 = (hauler as Node3D).global_position
				telegraphs.append(hpos)
				threats.append(hpos)
				for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
					threats.append(hpos + dir * WORKS_SURGE_RING_M)
	for pulse in _hazard_pulses:
		var pat: Vector3 = pulse["at"]
		threats.append(pat)
		if bool(pulse["telegraph"]):
			telegraphs.append(pat)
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
	_free.clear()
	var dying: Array = []
	for child in get_children():
		if not child is AudioStreamPlayer3D and child.name != StageReaper.HOLDER_NAME:
			dying.append(child)
	if _threaded_mode() and is_inside_tree():
		StageReaper.take(self, dying, 1000)
	else:
		for child in dying:
			child.free()
	_alive = 0
	_loop_now.clear()
	_fade_now.clear()
	_startle_pulse.clear()
	_hazard_pulses.clear()


func _make(kind: String) -> Node3D:
	var path: String = AmbientKinds.row(kind)["model"]
	if not _scenes.has(kind):
		if _loading_scenes.has(kind):
			var status := BackgroundLoads.status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return null
			_loading_scenes.erase(kind)
			_scenes[kind] = BackgroundLoads.take(path) if status == ResourceLoader.THREAD_LOAD_LOADED else null
			if status == ResourceLoader.THREAD_LOAD_FAILED:
				BackgroundLoads.drop(path)
		else:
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
			var steps := AmbientKinds.steps_file(node.scene_file_path.get_file().get_basename())
			if steps != "":
				_wear_steps(view as MeshInstance3D, load(steps) as Mesh)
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


static func _wear_steps(view: MeshInstance3D, steps: Mesh) -> void:
	var skin := view.get_active_material(0)
	view.mesh = steps
	view.set_surface_override_material(0, skin)
	view.lod_bias = FAR_SOONER


static func _vertex_painted(mat: BaseMaterial3D) -> BaseMaterial3D:
	if not _painted.has(mat):
		var copy := mat.duplicate() as BaseMaterial3D
		copy.vertex_color_use_as_albedo = true
		_painted[mat] = copy
	return _painted[mat]


func _pose(node: Node3D, m: AmbientPool.Member) -> void:
	if _fade_now.get(m.id, -1.0) != m.fade:
		_fade_now[m.id] = m.fade
		var show_views := m.fade > 0.01
		for view: GeometryInstance3D in node.get_meta("views"):
			view.visible = show_views
	var motion_on := EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion
	var startled := m.state == "flee" or m.state == "react"
	var local := String(m.row.get("role", "")) == "local"
	var rising: bool = local and not startled and float(_startle_pulse.get(m.id, 0.0)) > STAND_UP_RATE
	if motion_on and (startled or rising):
		var pulse := minf(1.0, float(_startle_pulse.get(m.id, 0.0)) + (-STAND_UP_RATE if rising else 0.16))
		_startle_pulse[m.id] = pulse
		var mscale := EnemyMotion.motion_scale
		var motion := String(m.row.get("motion", "walk"))
		if local:
			# Civilians hunker/brace cleanly into their baked duck-cover animation without critter hopping.
			var brace := 0.05 * pulse * mscale
			node.scale = Vector3(1.0 + brace * 0.7, 1.0 - brace, 1.0 + brace * 0.7)
			node.rotation.z = 0.0
			node.rotation.x = 0.0
		elif motion == "fly":
			var hop := sin(pool.clock * 14.0 + float(m.id)) * 0.06 * pulse * mscale
			node.scale = Vector3(1.0 - hop * 0.4, 1.0 + hop, 1.0 - hop * 0.4)
			var airborne := m.state == "flee" or m.react_kind == "scatter"
			if airborne:
				if m.perch == "ceiling":
					if m.state == "flee":
						node.position.y -= CEILING_DROP_LIFT_M * pulse * mscale
				elif m.state == "flee":
					node.position.y += FLIT_SCATTER_LIFT_M * pulse * mscale
				node.rotation.z = sin(pool.clock * 11.0 + float(m.id)) * 0.18 * pulse * mscale
				node.rotation.x = -0.14 * pulse * mscale
			else:
				node.rotation.z = 0.0
				node.rotation.x = 0.0
		elif motion == "hop":
			var phase := absf(sin(pool.clock * 11.0 + float(m.id)))
			var stretch := (phase - 0.5) * 0.12 * pulse * mscale
			node.scale = Vector3(1.0 - stretch * 0.5, 1.0 + stretch, 1.0 - stretch * 0.5)
			if m.state == "flee":
				node.position.y += phase * HOP_STARTLE_LIFT_M * pulse * mscale
			node.rotation.z = 0.0
			node.rotation.x = -0.08 * pulse * mscale if m.state == "flee" else 0.0
		else:
			var hop := sin(pool.clock * 14.0 + float(m.id)) * 0.07 * pulse * mscale
			node.scale = Vector3(1.0 - hop * 0.5, 1.0 + hop, 1.0 - hop * 0.5)
			node.rotation.z = 0.0
			node.rotation.x = -0.07 * pulse * mscale if m.state == "flee" else 0.0
	else:
		_startle_pulse.erase(m.id)
		node.scale = Vector3.ONE
		node.rotation.z = 0.0
		node.rotation.x = 0.0
	var fade_scale := clampf(m.fade, 0.001, 1.0)
	if fade_scale < 0.999:
		node.scale *= fade_scale
	var players: Array = node.get_meta("players")
	if players.is_empty():
		return
	var player: AnimationPlayer = players[0]
	var on_foot: bool = m.loop == "move" and m.row["motion"] != "fly"  # its legs already go as fast as the ground
	var speed_boost := (1.0 + clampf(_last_player_speed / 36.0, 0.0, 0.45)) if (motion_on and startled and not on_foot) else 1.0
	player.speed_scale = m.loop_speed * speed_boost
	if _loop_now.get(m.id, "") != m.loop:
		var rises: bool = local and _loop_now.get(m.id, "") == "react"
		_loop_now[m.id] = m.loop
		show_loop(player, m.loop, rises)
	elif m.loop == "react" and not player.is_playing() and player.assigned_animation != "" \
			and player.get_animation(player.assigned_animation).length > AmbientKinds.REACT_HOLD_S:
		player.play(player.assigned_animation)
		player.seek(AmbientKinds.REACT_HOLD_S, true)


static func show_loop(player: AnimationPlayer, loop: String, rises: bool) -> void:
	var clip := _clip(player, String(AmbientKinds.LOOPS[loop]))
	if clip != "":
		player.play(clip, STAND_UP_S if rises else (START_S if loop == "react" else 0.0))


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
