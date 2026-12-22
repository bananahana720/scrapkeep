extends Node

const DevCommands := preload("res://src/dev/dev_commands.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Relics := preload("res://src/build/relics.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const CraftLookdev := preload("res://src/presentation/craft/craft_lookdev.gd")
const Hud := preload("res://src/ui/hud.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")

const EVENTS_CAP := 256
const ITEMS_CAP := 128
const PERF_RING_CAP := 60
const PERF_DEFAULT_SAMPLES := 30
const HUD_CLIP_EPS := 1.0
const HUD_OVERLAP_EPS := 0.5
const FLASH_GUARD_MAX_EMISSION := 4.5
const UNGUARDED_MAX_EMISSION := 32.0
const PRIMITIVE_MESH_CLASSES := ["BoxMesh", "CylinderMesh", "SphereMesh", "CapsuleMesh", "PrismMesh", "TorusMesh"]
const PERF_BUDGETS := {
	"draw_calls": 500.0,
	"primitives": 500000.0,
	"physics_bodies": 200.0,
	"navigation_agents": 64.0,
}
const TOPICS := ["state", "player", "enemies", "boss", "telegraphs", "build", "look", "lens", "perf", "prims", "ui", "events", "anomalies", "shaders", "hud-bounds", "flash-guard"]
const TOPIC_ALIASES := {"hud_bounds": "hud-bounds", "flash_guard": "flash-guard"}

var game
var console
var recording := false
var _events: Array[Dictionary] = []
var _event_counts := {}
var _connected: Array[Dictionary] = []
var _assertions: Array[Dictionary] = []
var _assert_passed := 0
var _assert_failed := 0
var _perf_ring: Array[Dictionary] = []
var _shader_uniform_cache := {}


func setup(game_ref, console_ref) -> void:
	game = game_ref
	console = console_ref
	name = "DevInspect"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	_disconnect_events()


func _process(_delta: float) -> void:
	if not is_inside_tree():
		return
	_perf_ring.append(_capture_perf_tick())
	if _perf_ring.size() > PERF_RING_CAP:
		_perf_ring.pop_front()


func register(commands) -> void:
	commands.add("inspect", "[topic] [mode|samples]", "return a structured JSON-safe snapshot of game state", _cmd_inspect)
	commands.add("events", "[on|off|tail [n]|clear]", "record or inspect GameEvents signals", _cmd_events)
	commands.add("assert", "<finite|no_anomalies|state|stage|enemies|hp|draws|event|no_event|expr> ...", "assert an invariant and track pass/fail", _cmd_assert)
	commands.add("anomalies", "", "scan positions and run log for non-finite values or anomalies", func(_args: Array[String]): return _cmd_inspect(["anomalies"]))
	commands.add("perf", "[samples]", "show multi-tick engine performance telemetry with spread and limiters", func(args: Array[String]): return _cmd_inspect(["perf"] + args))
	commands.add("prims", "[full|greybox]", "census of visible PrimitiveMesh, flat materials, and Skeleton3D rigs", func(args: Array[String]): return _cmd_inspect(["prims"] + args))


func set_recording(on: bool) -> Dictionary:
	if on == recording:
		return {"recording": recording, "count": _events.size()}
	if on:
		_connect_events()
	else:
		_disconnect_events()
	recording = on
	return {"recording": recording, "count": _events.size()}


func clear_events() -> void:
	_events.clear()
	_event_counts.clear()


func recent_events(n := 32) -> Array[Dictionary]:
	n = clampi(n, 1, EVENTS_CAP)
	var start := maxi(0, _events.size() - n)
	var out: Array[Dictionary] = []
	for i in range(start, _events.size()):
		out.append(_events[i].duplicate(true))
	return out


func event_count(sig_name: String) -> int:
	return int(_event_counts.get(sig_name, 0))


func reset_assertions() -> void:
	_assertions.clear()
	_assert_passed = 0
	_assert_failed = 0


func assertion_summary() -> Dictionary:
	return {"passed": _assert_passed, "failed": _assert_failed, "rows": _assertions.duplicate(true)}


func complete_args(head: String) -> Array:
	if head == "inspect":
		return TOPICS.duplicate()
	if head == "events":
		return ["on", "off", "tail", "clear"]
	if head == "assert":
		return ["finite", "no_anomalies", "state", "stage", "enemies", "hp", "draws", "event", "no_event", "expr"]
	return []


func snapshot(topic := "all", extra: Array[String] = []) -> Dictionary:
	var key := topic.strip_edges().to_lower()
	key = String(TOPIC_ALIASES.get(key, key))
	if key == "" or key == "all":
		var all_data := {}
		for t in TOPICS:
			all_data[t] = _topic_data(t, [])
		return all_data
	if not key in TOPICS:
		return {}
	var val: Variant = _topic_data(key, extra)
	if val is Dictionary:
		return val
	if val is Array:
		return {"count": val.size(), "items": val}
	return {"value": val}


func sample_perf(sample_count := PERF_DEFAULT_SAMPLES) -> Dictionary:
	var n := clampi(sample_count, 1, 240)
	var samples: Array[Dictionary] = []
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for i in n:
		if not is_inside_tree():
			break
		await get_tree().process_frame
		var tick := _capture_perf_tick()
		samples.append(tick)
		_perf_ring.append(tick)
		if _perf_ring.size() > PERF_RING_CAP:
			_perf_ring.pop_front()
	if samples.is_empty():
		samples.append(_capture_perf_tick())
	return _summarize_perf(samples)


func _topic_data(topic: String, extra: Array[String] = []) -> Variant:
	match topic:
		"state":
			return _snap_state()
		"player":
			return _snap_player()
		"enemies":
			return _snap_enemies()
		"boss":
			return _snap_boss()
		"telegraphs":
			return _snap_telegraphs()
		"build":
			return _snap_build()
		"look":
			return _snap_look()
		"lens":
			return _snap_lens()
		"perf":
			var want := DevCommands.whole(extra, 0, 0)
			return _snap_perf(want)
		"prims":
			var mode := DevCommands.word(extra, 0, "default").to_lower()
			return _snap_prims(mode)
		"ui":
			return _snap_ui()
		"events":
			return _snap_events()
		"anomalies":
			return _snap_anomalies()
		"shaders":
			return _snap_shaders()
		"hud-bounds":
			return _snap_hud_bounds(extra)
		"flash-guard":
			return _snap_flash_guard()
	return null


func _current_map_name() -> String:
	if not is_instance_valid(game) or game.flow == null:
		return ""
	var state: String = game.flow.state_name()
	if state == "camp":
		return "camp"
	if state == "boss" and game.run != null:
		match int(game.run.world):
			1:
				return "park_slag_bowl"
			2:
				return "waking_arena"
			3:
				return "mind_arena"
	if game.ctx != null and game.run != null and game.ctx.stages != null:
		var def: Dictionary = game.flow.stage_def()
		return String(def.get("map", ""))
	return ""


func _snap_state() -> Dictionary:
	return {
		"flow": game.flow.state_name() if is_instance_valid(game) and game.flow != null else "",
		"stage": int(game.run.stage) if is_instance_valid(game) and game.run != null else 0,
		"world": int(game.run.world) if is_instance_valid(game) and game.run != null else 0,
		"map": _current_map_name(),
		"paused": get_tree().paused if is_inside_tree() else false,
		"pause_wanted": game.pause_wanted() if is_instance_valid(game) and game.has_method("pause_wanted") else false,
		"time_scale": Engine.time_scale,
		"calm": bool(game.ctx.calm) if is_instance_valid(game) and game.ctx != null else false,
		"god": bool(console.fight.god) if is_instance_valid(console) and console.fight != null else false,
		"ticks": Engine.get_physics_frames(),
		"run_time": _safe_float(float(game.run.run_time)) if is_instance_valid(game) and game.run != null else 0.0,
		"headless": AppShell.headless(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"rendering_driver": "headless-dummy" if AppShell.headless() else RenderingServer.get_current_rendering_driver_name(),
		"quality_preset": GraphicsPreset.current,
		"audio_driver": AudioServer.get_driver_name(),
	}


func _snap_player() -> Dictionary:
	if not is_instance_valid(game) or game.player == null:
		return {}
	var p = game.player
	var ball_pos: Vector3 = p.ball_position()
	var shown_pos: Vector3 = p.shown_position()
	var vel: Vector3 = p.state.velocity if p.state != null else Vector3.ZERO
	var aim_state := ""
	if p.kit != null and p.kit.aim is Dictionary:
		aim_state = str(p.kit.aim.get("state", ""))
	var run = game.run
	return {
		"pos": _vec3(ball_pos),
		"shown_pos": _vec3(shown_pos),
		"vel": _vec3(vel),
		"speed": _safe_float(vel.length()),
		"speed_tier": int(p.speed_tier()) if p.has_method("speed_tier") else 0,
		"hp": _safe_float(float(run.hp)) if run != null else 0.0,
		"max_hp": _safe_float(float(run.max_hp)) if run != null else 0.0,
		"scrap": int(run.scrap) if run != null else 0,
		"cogs": int(run.cogs) if run != null else 0,
		"mass": _safe_float(float(run.mass)) if run != null else 0.0,
		"heft": _safe_float(float(run.heft())) if run != null else 0.0,
		"heft_class": int(run.heft_class()) if run != null else 1,
		"pilot": String(run.class_id()) if run != null else "",
		"kit_aim_state": aim_state,
	}


func _snap_enemies() -> Array:
	var out: Array = []
	if not is_inside_tree() or not is_instance_valid(game):
		return out
	var ball_pos: Vector3 = game.player.ball_position() if game.player != null else Vector3.ZERO
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			continue
		var pos: Vector3 = e.global_position if e is Node3D else Vector3.ZERO
		# The director stamps the ID on the actor. A brute's affix property
		# holds its whole behaviour row, which is not a string.
		var affix := String(e.get_meta("elite_affix", ""))
		if affix.is_empty() and "spec" in e and e.spec is Dictionary:
			affix = String(e.spec.get("affix", ""))
		out.append({
			"kind": String(e.kind) if "kind" in e else String(e.name),
			"pos": _vec3(pos),
			"dist": _safe_float(pos.distance_to(ball_pos)) if pos.is_finite() and ball_pos.is_finite() else null,
			"hp": _safe_float(float(e.hp)) if "hp" in e else 0.0,
			"max_hp": _safe_float(float(e.max_hp)) if "max_hp" in e else 0.0,
			"plating": _safe_float(float(e.plating)) if "plating" in e else 0.0,
			"affix": affix,
		})
	return out


func _snap_boss() -> Dictionary:
	if not is_instance_valid(game) or game.ctx == null:
		return {"active": false, "state": "idle", "phase": 0, "posture": 0.0, "staggered": false, "chunks_left": 0, "hazards": 0, "floor_y": null}
	var b = game.ctx.boss if "boss" in game.ctx else null
	var active: bool = (game.flow != null and bool(game.flow.boss_active)) or (b != null and b.has_method("active") and bool(b.active()))
	var floor_y: Variant = null
	if b != null and b.has_method("floor_y"):
		floor_y = _safe_float(float(b.floor_y()))
	return {
		"active": active,
		"state": String(b.state_name()) if b != null and b.has_method("state_name") else "idle",
		"phase": int(b.phase) if b != null and "phase" in b else 0,
		"posture": _safe_float(float(b.posture())) if b != null and b.has_method("posture") else 0.0,
		"staggered": bool(b.staggered()) if b != null and b.has_method("staggered") else false,
		"chunks_left": int(b.chunks_left()) if b != null and b.has_method("chunks_left") else 0,
		"hazards": b.hazards.size() if b != null and "hazards" in b and b.hazards is Array else 0,
		"floor_y": floor_y,
	}


func _snap_telegraphs() -> Array:
	var out: Array = []
	if not is_inside_tree() or not is_instance_valid(game):
		return out
	var ball_pos: Vector3 = game.player.ball_position() if game.player != null else Vector3.ZERO
	var seen := {}
	var nodes: Array = get_tree().get_nodes_in_group("telegraph")
	if Threat.GROUP != "telegraph":
		nodes = nodes + get_tree().get_nodes_in_group(Threat.GROUP)
	for node in nodes:
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var iid: int = node.get_instance_id()
		if seen.has(iid):
			continue
		seen[iid] = true
		var desc: Dictionary = _jsonify(node.descriptor()) if node.has_method("descriptor") else {}
		desc["name"] = String(node.name)
		if node.has_method("contains") and ball_pos.is_finite():
			desc["contains_ball"] = bool(node.contains(ball_pos))
		out.append(desc)
	return out


func _snap_build() -> Dictionary:
	if not is_instance_valid(game) or game.run == null or game.build == null:
		return {}
	return {
		"parts": Array(game.run.parts.duplicate()),
		"panel_counts": _jsonify(game.run.panel_counts()),
		"relics": _jsonify(Relics.held(game.run.parts)),
		"synergies": _jsonify(game.build.active_synergies()),
		"punch": _safe_float(float(game.build.punch_bonus())),
		"power": _safe_float(float(game.build.power())),
		"shot_bits": int(game.build.shot_bits()),
	}


func _snap_look() -> Dictionary:
	if not is_instance_valid(console) or console.look == null:
		return {}
	var snap: Dictionary = _jsonify(console.look.snapshot())
	snap["passes_live"] = _jsonify(console.look.passes_live())
	return snap


func _snap_lens() -> Dictionary:
	if not is_instance_valid(console) or console.lens == null:
		return {}
	var l = console.lens
	return {
		"mode": String(l.mode),
		"ortho": bool(l.ortho),
		"fov": _safe_float(float(l.fov)),
		"distance": _safe_float(float(l.distance)),
		"pitch": _safe_float(float(l.pitch)),
		"yaw": _safe_float(float(l.yaw)),
		"size": _safe_float(float(l.ortho_size)),
		"lift": _safe_float(float(l.lift)),
		"spin": _safe_float(float(l.spin)),
		"tilt": _safe_float(float(l.tilt_shift)),
		"cut": _safe_float(float(l.cutaway)),
	}


func _capture_perf_tick() -> Dictionary:
	var fps := float(Performance.get_monitor(Performance.TIME_FPS))
	var process_ms := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	var physics_ms := float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var frame_ms := (1000.0 / fps) if fps > 0.001 else process_ms
	var view := get_viewport().get_viewport_rid()
	return {
		"fps": fps,
		"frame_ms": frame_ms,
		"process_ms": process_ms,
		"physics_ms": physics_ms,
		"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(view),
		"render_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(view),
		"draws": float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": float(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives": float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"physics_bodies": float(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		"navigation_agents": float(Performance.get_monitor(Performance.NAVIGATION_3D_AGENT_COUNT)),
		"static_mem_mb": float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0,
	}


func _snap_perf(max_samples := 0) -> Dictionary:
	var samples: Array[Dictionary] = []
	if not _perf_ring.is_empty():
		var count := _perf_ring.size() if max_samples <= 0 else mini(max_samples, _perf_ring.size())
		var start := _perf_ring.size() - count
		for i in range(start, _perf_ring.size()):
			samples.append(_perf_ring[i])
	else:
		samples.append(_capture_perf_tick())
	return _summarize_perf(samples)


func _summarize_perf(samples: Array[Dictionary]) -> Dictionary:
	var spread := {}
	for metric in ["fps", "frame_ms", "process_ms", "physics_ms", "gpu_ms", "render_cpu_ms", "draws", "objects", "primitives", "physics_bodies", "navigation_agents", "static_mem_mb"]:
		var vals: Array[float] = []
		for row in samples:
			var v := float(row.get(metric, 0.0))
			if is_finite(v):
				vals.append(v)
		spread[metric] = _metric_spread(vals)
	var headless := AppShell.headless()
	var counter_keys := {
		"draw_calls": "draws",
		"primitives": "primitives",
		"physics_bodies": "physics_bodies",
		"navigation_agents": "navigation_agents",
	}
	var counters := {}
	var top_counter := "physics_bodies" if headless else "draw_calls"
	var top_util := -1.0
	for cname_raw in counter_keys:
		var cname := String(cname_raw)
		var mkey: String = counter_keys[cname]
		var st: Dictionary = spread[mkey]
		var budget := float(PERF_BUDGETS[cname])
		var med := float(st.get("median", 0.0))
		var p95 := float(st.get("p95", 0.0))
		var util := p95 / budget if budget > 0.0 else 0.0
		counters[cname] = {
			"min": _safe_float(float(st.get("min", 0.0))),
			"median": _safe_float(med),
			"p95": _safe_float(p95),
			"budget": budget,
			"utilization": _safe_float(snappedf(util, 0.001)),
		}
		var eligible: bool = (not headless) or (cname != "draw_calls" and cname != "primitives")
		if eligible and util > top_util:
			top_util = util
			top_counter = cname
	var top_entry: Dictionary = counters[top_counter]
	var limiter := {
		"counter": top_counter,
		"median": top_entry.median,
		"p95": top_entry.p95,
		"budget": top_entry.budget,
		"utilization": top_entry.utilization,
		"render_counters_zero_in_headless": headless,
		"note": "%s (p95=%s / budget=%s, %.1f%%)" % [
			top_counter,
			str(top_entry.p95),
			str(top_entry.budget),
			float(top_entry.utilization) * 100.0,
		],
	}
	return {
		"n": samples.size(),
		"quality_preset": GraphicsPreset.current,
		"rendering_driver": "headless-dummy" if headless else RenderingServer.get_current_rendering_driver_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"headless": headless,
		"fps": spread.fps.median,
		"frame_ms": spread.frame_ms.median,
		"process_ms": spread.process_ms.median,
		"physics_ms": spread.physics_ms.median,
		"gpu_ms": spread.gpu_ms.median,
		"render_cpu_ms": spread.render_cpu_ms.median,
		"draws": int(roundf(float(spread.draws.median))),
		"objects": int(roundf(float(spread.objects.median))),
		"primitives": int(roundf(float(spread.primitives.median))),
		"physics_bodies": int(roundf(float(spread.physics_bodies.median))),
		"navigation_agents": int(roundf(float(spread.navigation_agents.median))),
		"static_mem_mb": spread.static_mem_mb.median,
		"emitting_particles": _count_emitting_particles(),
		"spread": spread,
		"counters": counters,
		"limiter": limiter,
	}


static func _metric_spread(vals: Array[float]) -> Dictionary:
	if vals.is_empty():
		return {"n": 0, "min": 0.0, "median": 0.0, "p95": 0.0, "max": 0.0}
	var sorted: Array[float] = vals.duplicate()
	sorted.sort()
	var n := sorted.size()
	var mid := n / 2
	var med: float = (sorted[mid - 1] + sorted[mid]) * 0.5 if n % 2 == 0 else sorted[mid]
	var p95_idx := clampi(int(ceil(0.95 * float(n))) - 1, 0, n - 1)
	return {
		"n": n,
		"min": _safe_float(snappedf(sorted[0], 0.001)),
		"median": _safe_float(snappedf(med, 0.001)),
		"p95": _safe_float(snappedf(sorted[p95_idx], 0.001)),
		"max": _safe_float(snappedf(sorted[n - 1], 0.001)),
	}


func _count_emitting_particles() -> int:
	if not is_instance_valid(game):
		return 0
	var count := 0
	for node in game.find_children("*", "GPUParticles3D", true, false):
		if node.emitting:
			count += 1
	for node in game.find_children("*", "CPUParticles3D", true, false):
		if node.emitting:
			count += 1
	return count


func _owner_meta(node: Node) -> Dictionary:
	var owner_scene := ""
	var owner_script := ""
	var cur: Node = node
	while is_instance_valid(cur):
		if owner_scene.is_empty():
			if not cur.scene_file_path.is_empty():
				owner_scene = cur.scene_file_path
			elif cur.owner != null and not cur.owner.scene_file_path.is_empty():
				owner_scene = cur.owner.scene_file_path
		if owner_script.is_empty():
			var scr = cur.get_script()
			if scr is Script and not String(scr.resource_path).is_empty():
				owner_script = String(scr.resource_path)
		if cur == game:
			break
		cur = cur.get_parent()
	return {"owner_scene": owner_scene, "owner_script": owner_script}


func _world_aabb_metrics(mi: MeshInstance3D) -> Dictionary:
	var local_aabb := mi.get_aabb()
	var world_aabb := mi.global_transform * local_aabb
	var sz := world_aabb.size
	if not sz.is_finite():
		return {"footprint_m2": 0.0, "volume_m3": 0.0, "aabb_size": [0.0, 0.0, 0.0]}
	var footprint := snappedf(absf(sz.x) * absf(sz.z), 0.001)
	var vol := snappedf(absf(sz.x) * absf(sz.y) * absf(sz.z), 0.001)
	return {
		"footprint_m2": _safe_float(footprint),
		"volume_m3": _safe_float(vol),
		"aabb_size": [
			_safe_float(snappedf(sz.x, 0.001)),
			_safe_float(snappedf(sz.y, 0.001)),
			_safe_float(snappedf(sz.z, 0.001)),
		],
	}


static func _is_flat_unweathered_standard_material(mat: Material) -> bool:
	if not (mat is StandardMaterial3D):
		return false
	var sm := mat as StandardMaterial3D
	return (
		sm.albedo_texture == null
		and not sm.normal_enabled
		and sm.normal_texture == null
		and sm.roughness_texture == null
		and sm.metallic_texture == null
		and not sm.detail_enabled
		and not sm.ao_enabled
	)


func _flat_material_entries(mi: MeshInstance3D, rel_path: String, owner: Dictionary, aabb: Dictionary) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var mesh_class := String(mi.mesh.get_class()) if mi.mesh != null else ""
	if mi.material_override != null:
		if _is_flat_unweathered_standard_material(mi.material_override):
			var sm := mi.material_override as StandardMaterial3D
			hits.append({
				"name": String(mi.name),
				"path": rel_path,
				"mesh_class": mesh_class,
				"surface": -1,
				"albedo_hex": "#" + sm.albedo_color.to_html(false),
				"roughness": _safe_float(snappedf(sm.roughness, 0.001)),
				"metallic": _safe_float(snappedf(sm.metallic, 0.001)),
				"footprint_m2": aabb.footprint_m2,
				"owner_scene": owner.owner_scene,
				"owner_script": owner.owner_script,
			})
		return hits
	if mi.mesh == null:
		return hits
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if _is_flat_unweathered_standard_material(mat):
			var sm := mat as StandardMaterial3D
			hits.append({
				"name": String(mi.name),
				"path": rel_path,
				"mesh_class": mesh_class,
				"surface": s,
				"albedo_hex": "#" + sm.albedo_color.to_html(false),
				"roughness": _safe_float(snappedf(sm.roughness, 0.001)),
				"metallic": _safe_float(snappedf(sm.metallic, 0.001)),
				"footprint_m2": aabb.footprint_m2,
				"owner_scene": owner.owner_scene,
				"owner_script": owner.owner_script,
			})
	return hits


func _snap_skeletons() -> Dictionary:
	var items: Array = []
	var by_status := {"active": 0, "rest_pose": 0, "unskinned": 0, "empty": 0}
	if not is_instance_valid(game):
		return {"count": 0, "by_status": by_status, "items": items}
	for node in game.find_children("*", "Skeleton3D", true, false):
		var skel := node as Skeleton3D
		if skel == null:
			continue
		if is_instance_valid(console) and (skel == console or console.is_ancestor_of(skel)):
			continue
		var bone_count := skel.get_bone_count()
		var non_rest := 0
		for b in bone_count:
			if not skel.get_bone_pose(b).is_equal_approx(skel.get_bone_rest(b)):
				non_rest += 1
		var skinned_meshes := 0
		var search_root: Node = skel.get_parent() if skel.get_parent() != null else skel
		for mnode in search_root.find_children("*", "MeshInstance3D", true, false):
			var smi := mnode as MeshInstance3D
			if smi == null:
				continue
			if smi.skin != null or (not smi.skeleton.is_empty() and smi.get_node_or_null(smi.skeleton) == skel):
				skinned_meshes += 1
		var has_anim := false
		var playing_anim := ""
		for anode in search_root.find_children("*", "AnimationPlayer", true, false):
			var ap := anode as AnimationPlayer
			if ap == null:
				continue
			has_anim = true
			if ap.is_playing():
				playing_anim = String(ap.current_animation)
		var status := "rest_pose"
		if bone_count == 0:
			status = "empty"
		elif skinned_meshes == 0:
			status = "unskinned"
		elif not playing_anim.is_empty() or non_rest > 0:
			status = "active"
		by_status[status] = int(by_status.get(status, 0)) + 1
		var owner := _owner_meta(skel)
		items.append({
			"name": String(skel.name),
			"path": String(game.get_path_to(skel)),
			"visible": skel.is_visible_in_tree(),
			"bone_count": bone_count,
			"skinned_meshes": skinned_meshes,
			"has_animation_player": has_anim,
			"playing_animation": playing_anim,
			"non_rest_bones": non_rest,
			"status": status,
			"owner_scene": owner.owner_scene,
			"owner_script": owner.owner_script,
		})
	return {"count": items.size(), "by_status": by_status, "items": items}


static func _rank_groups(group_map: Dictionary) -> Array:
	var rows: Array = group_map.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca := int(a.get("count", 0))
		var cb := int(b.get("count", 0))
		if ca != cb:
			return ca > cb
		return float(a.get("total_footprint_m2", 0.0)) > float(b.get("total_footprint_m2", 0.0))
	)
	for row in rows:
		row["total_footprint_m2"] = _safe_float(snappedf(float(row.get("total_footprint_m2", 0.0)), 0.001))
		if row.has("total_volume_m3"):
			row["total_volume_m3"] = _safe_float(snappedf(float(row.get("total_volume_m3", 0.0)), 0.001))
	return rows


func _snap_prims(mode := "default") -> Dictionary:
	var uncapped := mode == "full" or mode == "greybox"
	var by_class := {}
	for cls in PRIMITIVE_MESH_CLASSES:
		by_class[cls] = 0
	var items: Array = []
	var prim_groups := {}
	var flat_items: Array = []
	var flat_groups := {}
	var count := 0
	var stage_num: int = int(game.run.stage) if is_instance_valid(game) and game.run != null else 0
	var world_num: int = int(game.run.world) if is_instance_valid(game) and game.run != null else 0
	var flow_name: String = String(game.flow.state_name()) if is_instance_valid(game) and game.flow != null else ""
	var map_name: String = _current_map_name()

	if not is_instance_valid(game):
		return {
			"mode": mode,
			"map": map_name,
			"stage": stage_num,
			"world": world_num,
			"flow": flow_name,
			"count": 0,
			"total": 0,
			"truncated": false,
			"by_class": by_class,
			"items": items,
		}

	for node in game.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		if is_instance_valid(console) and (mi == console or console.is_ancestor_of(mi)):
			continue
		var rel_path := String(game.get_path_to(mi))
		var mesh_class := String(mi.mesh.get_class())
		var is_prim := mi.mesh is PrimitiveMesh
		var owner := _owner_meta(mi) if (uncapped or is_prim) else {}
		var aabb := _world_aabb_metrics(mi) if uncapped else {}
		var flat_hits: Array[Dictionary] = []

		if uncapped:
			flat_hits = _flat_material_entries(mi, rel_path, owner, aabb)
			for hit in flat_hits:
				flat_items.append(hit)
				var fkey := "%s|%s|%s" % [hit.owner_scene, hit.owner_script, hit.albedo_hex]
				if not flat_groups.has(fkey):
					flat_groups[fkey] = {
						"owner_scene": hit.owner_scene,
						"owner_script": hit.owner_script,
						"albedo_hex": hit.albedo_hex,
						"count": 0,
						"total_footprint_m2": 0.0,
						"sample_paths": [],
					}
				var fg: Dictionary = flat_groups[fkey]
				fg.count += 1
				fg.total_footprint_m2 += float(hit.footprint_m2)
				if fg.sample_paths.size() < 4:
					fg.sample_paths.append(rel_path)

		if not is_prim:
			continue
		if mode == "greybox" and not (mesh_class in PRIMITIVE_MESH_CLASSES):
			continue
		count += 1
		by_class[mesh_class] = int(by_class.get(mesh_class, 0)) + 1

		if uncapped:
			var has_flat := not flat_hits.is_empty()
			items.append({
				"name": String(mi.name),
				"path": rel_path,
				"mesh_class": mesh_class,
				"owner_scene": owner.owner_scene,
				"owner_script": owner.owner_script,
				"footprint_m2": aabb.footprint_m2,
				"volume_m3": aabb.volume_m3,
				"aabb_size": aabb.aabb_size,
				"flat_material": has_flat,
			})
			var gkey := "%s|%s|%s" % [owner.owner_scene, owner.owner_script, mesh_class]
			if not prim_groups.has(gkey):
				prim_groups[gkey] = {
					"owner_scene": owner.owner_scene,
					"owner_script": owner.owner_script,
					"mesh_class": mesh_class,
					"count": 0,
					"total_footprint_m2": 0.0,
					"total_volume_m3": 0.0,
					"sample_paths": [],
				}
			var pg: Dictionary = prim_groups[gkey]
			pg.count += 1
			pg.total_footprint_m2 += float(aabb.footprint_m2)
			pg.total_volume_m3 += float(aabb.volume_m3)
			if pg.sample_paths.size() < 4:
				pg.sample_paths.append(rel_path)
		elif items.size() < ITEMS_CAP:
			items.append({
				"name": String(mi.name),
				"path": rel_path,
				"mesh_class": mesh_class,
			})

	var result := {
		"mode": mode,
		"map": map_name,
		"stage": stage_num,
		"world": world_num,
		"flow": flow_name,
		"count": count,
		"total": count,
		"truncated": (not uncapped) and count > ITEMS_CAP,
		"by_class": by_class,
		"items": items,
	}
	if uncapped:
		result["ranked"] = _rank_groups(prim_groups)
		result["flat_materials"] = {
			"count": flat_items.size(),
			"ranked": _rank_groups(flat_groups),
			"items": flat_items,
		}
		result["skeletons"] = _snap_skeletons()
	return result


func _snap_ui() -> Array:
	var items: Array = []
	if not is_instance_valid(game):
		return items
	for node in game.find_children("*", "Control", true, false):
		var ctrl := node as Control
		if ctrl == null or not ctrl.is_visible_in_tree():
			continue
		if is_instance_valid(console) and (ctrl == console or console.is_ancestor_of(ctrl)):
			continue
		var text_val := ""
		if "text" in ctrl:
			text_val = String(ctrl.get("text"))
		var is_interactive := ctrl is Button or ctrl is LineEdit or ctrl is Slider or ctrl is CheckBox
		if text_val.is_empty() and not is_interactive:
			continue
		if items.size() >= ITEMS_CAP:
			break
		var rect := ctrl.get_global_rect()
		var script_res = ctrl.get_script()
		items.append({
			"name": String(ctrl.name),
			"class": String(ctrl.get_class()),
			"script": String(script_res.resource_path) if script_res is Script else "",
			"text": text_val,
			"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
		})
	return items


func _snap_events() -> Dictionary:
	return {
		"recording": recording,
		"count": _events.size(),
		"counts": _event_counts.duplicate(),
		"items": recent_events(32),
	}


func _snap_anomalies() -> Dictionary:
	var items: Array = []
	if is_instance_valid(game) and game.player != null:
		if not game.player.ball_position().is_finite():
			items.append({"kind": "non_finite", "who": "player.ball_position"})
		if not game.player.shown_position().is_finite():
			items.append({"kind": "non_finite", "who": "player.shown_position"})
		if game.player.state != null and not game.player.state.velocity.is_finite():
			items.append({"kind": "non_finite", "who": "player.velocity"})
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if is_instance_valid(cam) and not cam.global_position.is_finite():
			items.append({"kind": "non_finite", "who": "camera.global_position"})
		for e in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(e) and not e.is_queued_for_deletion() and e is Node3D and not e.global_position.is_finite():
				items.append({"kind": "non_finite", "who": "enemy:%s" % String(e.kind if "kind" in e else e.name)})
		var seen := {}
		var teles: Array = get_tree().get_nodes_in_group("telegraph")
		if Threat.GROUP != "telegraph":
			teles = teles + get_tree().get_nodes_in_group(Threat.GROUP)
		for t in teles:
			if not is_instance_valid(t) or t.is_queued_for_deletion() or seen.has(t.get_instance_id()):
				continue
			seen[t.get_instance_id()] = true
			if t is Node3D and not t.global_position.is_finite():
				items.append({"kind": "non_finite", "who": "telegraph:%s" % String(t.name)})
	if is_instance_valid(game) and game.run != null:
		for entry in game.run.anomalies:
			items.append(_jsonify(entry))
	return {"count": items.size(), "items": items}


func _required_instance_uniforms(shader: Shader) -> Array[String]:
	if shader == null:
		return []
	var key := shader.get_instance_id()
	if _shader_uniform_cache.has(key):
		return _shader_uniform_cache[key]
	var required: Array[String] = []
	var rx := RegEx.create_from_string("^\\s*instance\\s+uniform\\s+[A-Za-z0-9_]+\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::[^;=]+)?\\s*;")
	for raw_line in String(shader.code).split("\n"):
		var m := rx.search(raw_line)
		if m != null:
			required.append(m.get_string(1))
	_shader_uniform_cache[key] = required
	return required


func _active_shader_materials(mi: MeshInstance3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mi.material_override != null:
		if mi.material_override is ShaderMaterial:
			out.append({"mat": mi.material_override as ShaderMaterial, "surface": -1, "source": "material_override"})
		return out
	if mi.mesh == null:
		return out
	for s in mi.mesh.get_surface_count():
		var ov := mi.get_surface_override_material(s)
		if ov != null:
			if ov is ShaderMaterial:
				out.append({"mat": ov as ShaderMaterial, "surface": s, "source": "surface_override"})
		else:
			var base_mat := mi.mesh.surface_get_material(s)
			if base_mat is ShaderMaterial:
				out.append({"mat": base_mat as ShaderMaterial, "surface": s, "source": "mesh_surface"})
	return out


func _snap_shaders() -> Dictionary:
	var unregistered: Array[Dictionary] = []
	var invalid_shaders: Array[Dictionary] = []
	var enemies_checked := 0
	var boss_checked := 0
	var shader_meshes := 0
	var registered_count := 0
	var parameterized_count := 0
	if not is_inside_tree() or not is_instance_valid(game):
		return {
			"ok": true,
			"enemies_checked": 0,
			"boss_checked": 0,
			"shader_meshes": 0,
			"registered_count": 0,
			"parameterized_count": 0,
			"unregistered_count": 0,
			"unregistered": unregistered,
			"invalid_shaders": invalid_shaders,
		}
	var actor_entries: Array[Dictionary] = []
	var seen_actors := {}
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or e.is_queued_for_deletion() or not (e is Node):
			continue
		var aid: int = e.get_instance_id()
		if seen_actors.has(aid):
			continue
		seen_actors[aid] = true
		enemies_checked += 1
		var reg := {}
		if e.has_method("shader_instances"):
			for gi in e.shader_instances():
				if is_instance_valid(gi):
					reg[gi.get_instance_id()] = true
		var label := String(e.kind) if "kind" in e else String(e.name)
		actor_entries.append({"node": e, "role": "enemy", "label": label, "registered": reg})
	var boss_ref = game.ctx.boss if game.ctx != null and "boss" in game.ctx else null
	var boss_live: bool = boss_ref != null and ((game.flow != null and bool(game.flow.boss_active)) or (boss_ref.has_method("active") and bool(boss_ref.active())))
	if boss_live:
		var boss_roots: Array[Node] = []
		if boss_ref is Node and is_instance_valid(boss_ref):
			boss_roots.append(boss_ref as Node)
		for prop in ["ship", "scooter"]:
			if prop in boss_ref:
				var sub = boss_ref.get(prop)
				if sub is Node and is_instance_valid(sub) and not sub.is_queued_for_deletion():
					boss_roots.append(sub as Node)
		var boss_reg := {}
		if boss_ref.has_method("shader_instances"):
			for gi in boss_ref.shader_instances():
				if is_instance_valid(gi):
					boss_reg[gi.get_instance_id()] = true
		for broot in boss_roots:
			var bid := broot.get_instance_id()
			if seen_actors.has(bid):
				continue
			seen_actors[bid] = true
			boss_checked += 1
			var sub_reg := boss_reg.duplicate()
			if broot.has_method("shader_instances"):
				for gi in broot.shader_instances():
					if is_instance_valid(gi):
						sub_reg[gi.get_instance_id()] = true
			actor_entries.append({"node": broot, "role": "boss", "label": String(broot.name), "registered": sub_reg})
	var seen_meshes := {}
	for entry in actor_entries:
		var root_node: Node = entry.node
		var reg_map: Dictionary = entry.registered
		var candidates: Array[MeshInstance3D] = []
		if root_node is MeshInstance3D:
			candidates.append(root_node as MeshInstance3D)
		for child in root_node.find_children("*", "MeshInstance3D", true, false):
			if child is MeshInstance3D and is_instance_valid(child):
				candidates.append(child as MeshInstance3D)
		for mi in candidates:
			var mid := mi.get_instance_id()
			if seen_meshes.has(mid):
				continue
			seen_meshes[mid] = true
			var shader_mats := _active_shader_materials(mi)
			if shader_mats.is_empty():
				continue
			var rel_path := String(game.get_path_to(mi)) if game.is_ancestor_of(mi) else String(mi.get_path())
			var is_reg := reg_map.has(mid)
			var has_flash_param := mi.get_instance_shader_parameter(&"inst_flash_albedo") != null
			var has_emit_param := mi.get_instance_shader_parameter(&"inst_emit_energy") != null
			for item in shader_mats:
				shader_meshes += 1
				var mat: ShaderMaterial = item.mat
				var surface_idx: int = item.surface
				var source: String = item.source
				if mat.shader == null:
					invalid_shaders.append({
						"path": rel_path,
						"actor": entry.label,
						"role": entry.role,
						"surface": surface_idx,
						"source": source,
						"reason": "null_shader",
					})
					continue
				var code := String(mat.shader.code)
				var shader_id := String(mat.shader.resource_path)
				if shader_id.is_empty():
					shader_id = "inline:archetype" if EnemyModelKit.uses_sightline(mat.shader) else "inline"
				var needs_flash_cutaway := EnemyModelKit.uses_sightline(mat.shader) or code.contains("inst_flash_albedo")
				if needs_flash_cutaway:
					if is_reg:
						registered_count += 1
					elif has_flash_param:
						parameterized_count += 1
					else:
						unregistered.append({
							"path": rel_path,
							"actor": entry.label,
							"role": entry.role,
							"surface": surface_idx,
							"source": source,
							"shader": shader_id,
							"has_emit_param": has_emit_param,
							"reason": "unregistered_cutaway_hit_flash",
						})
				elif mi.is_visible_in_tree():
					var missing_params: Array[String] = []
					for uname in _required_instance_uniforms(mat.shader):
						if mi.get_instance_shader_parameter(StringName(uname)) == null:
							missing_params.append(uname)
					if not missing_params.is_empty():
						unregistered.append({
							"path": rel_path,
							"actor": entry.label,
							"role": entry.role,
							"surface": surface_idx,
							"source": source,
							"shader": shader_id,
							"missing_params": missing_params,
							"reason": "missing_required_instance_params",
						})
					else:
						parameterized_count += 1
	return {
		"ok": unregistered.is_empty() and invalid_shaders.is_empty(),
		"enemies_checked": enemies_checked,
		"boss_checked": boss_checked,
		"shader_meshes": shader_meshes,
		"registered_count": registered_count,
		"parameterized_count": parameterized_count,
		"unregistered_count": unregistered.size(),
		"unregistered": unregistered,
		"invalid_shaders": invalid_shaders,
	}


static func _rect_arr(r: Rect2) -> Array:
	return [
		_safe_float(snappedf(r.position.x, 0.1)),
		_safe_float(snappedf(r.position.y, 0.1)),
		_safe_float(snappedf(r.size.x, 0.1)),
		_safe_float(snappedf(r.size.y, 0.1)),
	]


static func _parse_size_arg(text: String) -> Vector2:
	var parts := text.to_lower().split("x", false)
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2.ZERO
	var w := parts[0].to_int()
	var h := parts[1].to_int()
	if w < 64 or h < 64 or w > 7680 or h > 4320:
		return Vector2.ZERO
	return Vector2(float(w), float(h))


func _snap_hud_bounds(extra: Array[String] = []) -> Dictionary:
	var vp_size := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
	if not is_instance_valid(game) or game.get("hud") == null:
		return {
			"ok": false,
			"skipped": false,
			"hud_visible": false,
			"in_play": false,
			"viewport": [_safe_float(vp_size.x), _safe_float(vp_size.y)],
			"objective_id": "",
			"checked_count": 0,
			"pieces": [],
			"clipped": [],
			"overlaps": [],
			"sightline_safe_zone": null,
			"sightline_intrusions": [],
			"reason": "no_hud",
		}
	var hud = game.hud
	var in_play: bool = game.flow != null and game.flow.in_play()
	var hud_visible: bool = bool(hud.visible)
	var requested_size := _parse_size_arg(extra[0]) if not extra.is_empty() else Vector2.ZERO
	var check_size := requested_size if requested_size != Vector2.ZERO else vp_size
	if not hud_visible or not in_play:
		return {
			"ok": true,
			"skipped": true,
			"hud_visible": hud_visible,
			"in_play": in_play,
			"viewport": [_safe_float(check_size.x), _safe_float(check_size.y)],
			"objective_id": "",
			"checked_count": 0,
			"pieces": [],
			"clipped": [],
			"overlaps": [],
			"sightline_safe_zone": null,
			"sightline_intrusions": [],
			"reason": "hud_hidden_or_not_in_play",
		}
	if requested_size != Vector2.ZERO and hud.has_method("layout"):
		hud.layout(requested_size)
	var raw_rects: Dictionary = hud.piece_rects() if hud.has_method("piece_rects") else {}
	var pieces: Array[Dictionary] = []
	var top_rects: Array = raw_rects.get("top", [])
	var obj_rect: Rect2 = hud.objective_rect() if hud.has_method("objective_rect") else Rect2()
	var card_showing: bool = hud.launch_card != null and hud.launch_card.has_method("showing") and bool(hud.launch_card.showing())
	if obj_rect.has_area():
		pieces.append({"name": "objective", "band": "top", "rect": obj_rect})
	elif card_showing and hud.launch_card is Control:
		var card_rect: Rect2 = (hud.launch_card as Control).get_global_rect()
		if card_rect.has_area():
			pieces.append({"name": "launch_card", "band": "top", "rect": card_rect})
	elif top_rects.size() >= 1 and top_rects[0] is Rect2 and (top_rects[0] as Rect2).has_area() and card_showing:
		pieces.append({"name": "heading", "band": "top", "rect": top_rects[0] as Rect2})
	if top_rects.size() >= 2 and top_rects[1] is Rect2 and (top_rects[1] as Rect2).has_area():
		pieces.append({"name": "status", "band": "top", "rect": top_rects[1] as Rect2})
	var boss_plate_active := false
	var boss_plate_rect := Rect2()
	if hud.boss_plate != null and is_instance_valid(hud.boss_plate) and hud.boss_plate.is_inside_tree() and hud.boss_plate.is_visible_in_tree():
		boss_plate_rect = hud.boss_plate.get_global_rect()
		if boss_plate_rect.has_area():
			boss_plate_active = true
			pieces.append({"name": "plate", "band": "top", "rect": boss_plate_rect})
	elif top_rects.size() >= 3 and top_rects[2] is Rect2 and (top_rects[2] as Rect2).has_area():
		pieces.append({"name": "plate", "band": "top", "rect": top_rects[2] as Rect2})
	var toast_text := String(hud.toast_on_screen()) if hud.has_method("toast_on_screen") else ""
	var toast_rects: Array = raw_rects.get("toasts", [])
	if not toast_text.is_empty() and toast_rects.size() >= 1 and toast_rects[0] is Rect2 and (toast_rects[0] as Rect2).has_area():
		pieces.append({"name": "toast", "band": "toasts", "rect": toast_rects[0] as Rect2})
	var bottom_rects: Array = raw_rects.get("bottom", [])
	var bottom_names: Array[String] = ["ability_bar", "health", "speed", "cogs", "chain_counter"]
	for i in bottom_rects.size():
		if not (bottom_rects[i] is Rect2):
			continue
		var br: Rect2 = bottom_rects[i] as Rect2
		if not br.has_area():
			continue
		if i == 0 and hud.ability_bar != null and not hud.ability_bar.is_visible_in_tree():
			continue
		if i == 4:
			var chain_showing: bool = hud.chain_counter != null and hud.chain_counter.is_visible_in_tree() and (not hud.chain_counter.has_method("showing") or bool(hud.chain_counter.showing()))
			if not chain_showing:
				continue
		var bname: String = bottom_names[i] if i < bottom_names.size() else "bottom_%d" % i
		pieces.append({"name": bname, "band": "bottom", "rect": br})
	if (requested_size == Vector2.ZERO or requested_size.is_equal_approx(vp_size)) and hud.has_method("corner_rects"):
		for row in hud.corner_rects():
			if row is Dictionary and row.get("rect") is Rect2:
				var cr: Rect2 = row.get("rect") as Rect2
				if cr.has_area():
					pieces.append({"name": "corner:" + String(row.get("id", "chip")), "band": "corner", "rect": cr})
	var clipped: Array[Dictionary] = []
	for p in pieces:
		var r: Rect2 = p.rect
		var overflow: Array[String] = []
		if r.position.x < -HUD_CLIP_EPS:
			overflow.append("left=%.1f" % r.position.x)
		if r.position.y < -HUD_CLIP_EPS:
			overflow.append("top=%.1f" % r.position.y)
		if r.end.x > check_size.x + HUD_CLIP_EPS:
			overflow.append("right=%.1f>%.1f" % [r.end.x, check_size.x])
		if r.end.y > check_size.y + HUD_CLIP_EPS:
			overflow.append("bottom=%.1f>%.1f" % [r.end.y, check_size.y])
		if not overflow.is_empty():
			clipped.append({
				"name": p.name,
				"band": p.band,
				"rect": _rect_arr(r),
				"overflow": overflow,
			})
	var overlaps: Array[Dictionary] = []
	for i in pieces.size():
		for j in range(i + 1, pieces.size()):
			var a: Dictionary = pieces[i]
			var b: Dictionary = pieces[j]
			var inter: Rect2 = (a.rect as Rect2).intersection(b.rect as Rect2)
			if inter.size.x > HUD_OVERLAP_EPS and inter.size.y > HUD_OVERLAP_EPS:
				overlaps.append({
					"a": a.name,
					"b": b.name,
					"a_rect": _rect_arr(a.rect as Rect2),
					"b_rect": _rect_arr(b.rect as Rect2),
					"intersection": _rect_arr(inter),
					"area": _safe_float(snappedf(inter.get_area(), 0.1)),
				})
	var obj_id := String(hud.edge_markers.objective_id) if hud.edge_markers != null else ""
	var has_safe_zone := boss_plate_active and obj_id in Hud.OPEN_ROWS
	var safe_zone := Rect2()
	var sightline_intrusions: Array[Dictionary] = []
	if has_safe_zone:
		var toasts_band := ScreenRegions.rect("toasts", check_size)
		safe_zone = Rect2(
			boss_plate_rect.position.x,
			boss_plate_rect.end.y,
			boss_plate_rect.size.x,
			maxf(1.0, toasts_band.end.y - boss_plate_rect.end.y),
		)
		for p in pieces:
			if p.name == "plate" or p.band != "top":
				continue
			var inter: Rect2 = (p.rect as Rect2).intersection(safe_zone)
			if inter.size.x > HUD_OVERLAP_EPS and inter.size.y > HUD_OVERLAP_EPS:
				sightline_intrusions.append({
					"name": p.name,
					"objective_id": obj_id,
					"rect": _rect_arr(p.rect as Rect2),
					"safe_zone": _rect_arr(safe_zone),
					"intersection": _rect_arr(inter),
				})
	if requested_size != Vector2.ZERO and hud.has_method("layout"):
		hud.layout(vp_size)
	var serialized: Array[Dictionary] = []
	for p in pieces:
		serialized.append({"name": p.name, "band": p.band, "rect": _rect_arr(p.rect as Rect2)})
	return {
		"ok": clipped.is_empty() and overlaps.is_empty() and sightline_intrusions.is_empty(),
		"skipped": false,
		"hud_visible": true,
		"in_play": in_play,
		"viewport": [_safe_float(check_size.x), _safe_float(check_size.y)],
		"objective_id": obj_id,
		"checked_count": pieces.size(),
		"pieces": serialized,
		"clipped": clipped,
		"overlaps": overlaps,
		"sightline_safe_zone": _rect_arr(safe_zone) if has_safe_zone else null,
		"sightline_intrusions": sightline_intrusions,
	}


func _collect_active_materials(gi: GeometryInstance3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if gi.material_override != null:
		out.append({"mat": gi.material_override, "surface": -1})
		return out
	var mesh: Mesh = null
	if gi is MeshInstance3D:
		mesh = (gi as MeshInstance3D).mesh
	elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
		mesh = (gi as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return out
	for s in mesh.get_surface_count():
		var mat: Material = null
		if gi is MeshInstance3D:
			mat = (gi as MeshInstance3D).get_surface_override_material(s)
		if mat == null:
			mat = mesh.surface_get_material(s)
		if mat != null:
			out.append({"mat": mat, "surface": s})
	return out


static func _is_rendered_in_tree(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if node is Node3D and not (node as Node3D).is_visible_in_tree():
		return false
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return false
	var cur: Node = node
	while cur != null:
		if cur is SubViewport:
			var parent := cur.get_parent()
			if parent is CanvasItem and not (parent as CanvasItem).is_visible_in_tree():
				return false
		cur = cur.get_parent()
	return true


func _snap_flash_guard() -> Dictionary:
	var rf := FlashGuard.on
	var rm := MotionPrefs.reduced_motion
	var max_allowed := FLASH_GUARD_MAX_EMISSION if rf else UNGUARDED_MAX_EMISSION
	var guard_checks_ok := true
	if rf:
		guard_checks_ok = (
			FlashGuard.rate(20.0) <= 3.001
			and FlashGuard.spike(0.0, 10.0) <= 10.0 * FlashGuard.SPIKE_SHARE + 0.01
			and FlashGuard.alpha(1.0) <= FlashGuard.ALPHA_SHARE + 0.001
			and FlashGuard.info(1.0) <= FlashGuard.INFO_SHARE + 0.001
			and FlashGuard.whiten(1.0) <= FlashGuard.WHITE_SHARE + 0.001
		)
	var emissive_count := 0
	var peak_emission := 0.0
	var peak_inst_emission := 0.0
	var emitters: Array[Dictionary] = []
	var violations: Array[Dictionary] = []
	var craft_mismatches: Array[Dictionary] = []
	if is_instance_valid(game):
		for node in game.find_children("*", "GeometryInstance3D", true, false):
			var gi := node as GeometryInstance3D
			if gi == null or not _is_rendered_in_tree(gi):
				continue
			if is_instance_valid(console) and (gi == console or console.is_ancestor_of(gi)):
				continue
			var rel_path := String(game.get_path_to(gi))
			var inst_e: Variant = gi.get_instance_shader_parameter(&"inst_emit_energy")
			if inst_e != null and (inst_e is float or inst_e is int):
				var iv := float(inst_e)
				if not is_finite(iv) or iv < 0.0:
					violations.append({"path": rel_path, "surface": -1, "kind": "instance_shader", "energy": _safe_float(iv), "reason": "invalid_instance_emit_energy"})
				else:
					peak_inst_emission = maxf(peak_inst_emission, iv)
					if iv > max_allowed:
						violations.append({"path": rel_path, "surface": -1, "kind": "instance_shader", "energy": _safe_float(snappedf(iv, 0.001)), "max_allowed": max_allowed, "reason": "exceeds_flash_guard_bound"})
			for entry in _collect_active_materials(gi):
				var mat: Material = entry.mat
				var surface_idx: int = entry.surface
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					if not bm.emission_enabled:
						continue
					emissive_count += 1
					var energy := float(bm.emission_energy_multiplier)
					if not is_finite(energy) or energy < 0.0:
						violations.append({"path": rel_path, "surface": surface_idx, "kind": String(bm.get_class()), "energy": _safe_float(energy), "reason": "invalid_emission_energy"})
						continue
					peak_emission = maxf(peak_emission, energy)
					emitters.append({
						"path": rel_path,
						"surface": surface_idx,
						"kind": String(bm.get_class()),
						"energy": _safe_float(snappedf(energy, 0.001)),
					})
					if energy > max_allowed:
						violations.append({
							"path": rel_path,
							"surface": surface_idx,
							"kind": String(bm.get_class()),
							"energy": _safe_float(snappedf(energy, 0.001)),
							"max_allowed": max_allowed,
							"reason": "exceeds_flash_guard_bound",
						})
				elif mat is ShaderMaterial:
					var sm := mat as ShaderMaterial
					if sm.shader != null and sm.shader.resource_path == CraftLookdev.MASTER_SHADER_PATH:
						var shader_rf := bool(sm.get_shader_parameter("reduce_flashes"))
						if shader_rf != rf:
							craft_mismatches.append({
								"path": rel_path,
								"surface": surface_idx,
								"expected": rf,
								"actual": shader_rf,
							})
	emitters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.energy) > float(b.energy))
	return {
		"ok": guard_checks_ok and violations.is_empty() and craft_mismatches.is_empty(),
		"reduce_flashes": rf,
		"reduced_motion": rm,
		"emissive_count": emissive_count,
		"peak_emission_energy": _safe_float(snappedf(peak_emission, 0.001)),
		"peak_instance_emit_energy": _safe_float(snappedf(peak_inst_emission, 0.001)),
		"max_allowed_emission": max_allowed,
		"guard_checks_ok": guard_checks_ok,
		"violations": violations,
		"craft_shader_mismatches": craft_mismatches,
		"top_emitters": emitters.slice(0, 8),
	}


func _cmd_inspect(args: Array[String]):
	var topic := DevCommands.word(args, 0, "all").to_lower()
	topic = String(TOPIC_ALIASES.get(topic, topic))
	if topic != "all" and not topic in TOPICS:
		return {"ok": false, "text": "!unknown inspect topic '%s' (%s)" % [topic, ", ".join(TOPICS)], "data": null}
	var extra: Array[String] = []
	if args.size() > 1:
		extra = args.slice(1)
	if topic == "prims" and not extra.is_empty():
		var pmode := extra[0].to_lower()
		if not pmode in ["default", "full", "greybox"]:
			return {"ok": false, "text": "!unknown prims mode '%s' (default|full|greybox)" % pmode, "data": null}
	var data: Variant = snapshot("all") if topic == "all" else _topic_data(topic, extra)
	var step_ok := true
	if topic in ["shaders", "hud-bounds", "flash-guard"] and data is Dictionary:
		step_ok = bool(data.get("ok", false))
	var summary := _summarize(topic, data)
	if not step_ok and not summary.begins_with("!"):
		summary = "!" + summary
	return {"ok": step_ok, "text": summary, "data": data}


func _cmd_events(args: Array[String]):
	var sub := DevCommands.word(args, 0, "tail").to_lower()
	if sub == "on":
		var info := set_recording(true)
		return {"ok": true, "text": "events recording on (%d buffered)" % info.count, "data": info}
	if sub == "off":
		var info := set_recording(false)
		return {"ok": true, "text": "events recording off (%d buffered)" % info.count, "data": info}
	if sub == "clear":
		clear_events()
		return {"ok": true, "text": "events cleared", "data": {"recording": recording, "count": 0}}
	if sub == "tail":
		var n := DevCommands.whole(args, 1, 16)
		var items := recent_events(n)
		return {"ok": true, "text": "events tail %d/%d (recording=%s)" % [items.size(), _events.size(), str(recording)],
			"data": {"recording": recording, "count": _events.size(), "items": items}}
	return "!events [on|off|tail [n]|clear]"


func _cmd_assert(args: Array[String]):
	return assert_check(args)


func assert_check(args: Array[String]) -> Dictionary:
	if args.is_empty():
		return _record_assert("assert", false, "missing check name")
	var kind := args[0].to_lower()
	var desc := " ".join(args)
	match kind:
		"finite":
			var anoms: Dictionary = _snap_anomalies()
			var bad: Array = anoms.items.filter(func(x): return x is Dictionary and String(x.get("kind", "")) == "non_finite")
			return _record_assert(desc, bad.is_empty(), "" if bad.is_empty() else str(bad))
		"no_anomalies":
			var anoms: Dictionary = _snap_anomalies()
			return _record_assert(desc, int(anoms.count) == 0, "" if int(anoms.count) == 0 else "%d anomalies" % int(anoms.count))
		"state":
			if args.size() < 2:
				return _record_assert(desc, false, "usage: assert state <name>")
			var actual: String = game.flow.state_name() if is_instance_valid(game) and game.flow != null else ""
			var want := args[1].to_lower()
			return _record_assert(desc, actual == want, "actual=%s want=%s" % [actual, want])
		"stage":
			if args.size() < 2 or not args[1].is_valid_int():
				return _record_assert(desc, false, "usage: assert stage <n>")
			var actual := int(game.run.stage) if is_instance_valid(game) and game.run != null else 0
			var want := args[1].to_int()
			return _record_assert(desc, actual == want, "actual=%d want=%d" % [actual, want])
		"enemies":
			var actual := float(_snap_enemies().size())
			return _eval_cmp(desc, actual, args.slice(1), "assert enemies <op|N> [N]")
		"hp":
			var actual := float(game.run.hp) if is_instance_valid(game) and game.run != null else 0.0
			return _eval_cmp(desc, actual, args.slice(1), "assert hp <op> <n>")
		"draws":
			var actual := float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			return _eval_cmp(desc, actual, args.slice(1), "assert draws <op> <n>")
		"event":
			if args.size() < 2:
				return _record_assert(desc, false, "usage: assert event <signal> [min_count]")
			var sig := args[1]
			var min_c := DevCommands.whole(args, 2, 1)
			var got := event_count(sig)
			return _record_assert(desc, got >= min_c, "signal=%s count=%d min=%d" % [sig, got, min_c])
		"no_event":
			if args.size() < 2:
				return _record_assert(desc, false, "usage: assert no_event <signal>")
			var sig := args[1]
			var got := event_count(sig)
			return _record_assert(desc, got == 0, "signal=%s count=%d" % [sig, got])
		"expr":
			if args.size() < 2:
				return _record_assert(desc, false, "usage: assert expr <godot_expr>")
			var src := " ".join(args.slice(1))
			var expr := Expression.new()
			var perr := expr.parse(src)
			if perr != OK:
				return _record_assert(desc, false, "parse error: %s" % expr.get_error_text())
			var val = expr.execute([], game)
			if expr.has_execute_failed():
				return _record_assert(desc, false, "execute error: %s" % expr.get_error_text())
			return _record_assert(desc, bool(val), "result=%s" % str(val))
	return _record_assert(desc, false, "unknown assert kind '%s'" % kind)


func _eval_cmp(desc: String, actual: float, tail: Array[String], usage_hint: String) -> Dictionary:
	if tail.is_empty():
		return _record_assert(desc, false, "usage: %s" % usage_hint)
	var op := "eq"
	var raw_num := ""
	if tail.size() == 1:
		raw_num = tail[0]
	else:
		op = tail[0].to_lower()
		raw_num = tail[1]
	if not raw_num.is_valid_float():
		return _record_assert(desc, false, "expected number, got '%s'" % raw_num)
	var want := raw_num.to_float()
	var ok := compare_number(actual, op, want)
	if not is_valid_op(op):
		return _record_assert(desc, false, "unknown comparator '%s'" % op)
	return _record_assert(desc, ok, "actual=%s %s %s" % [str(actual), op, str(want)])


static func is_valid_op(op: String) -> bool:
	return op in ["eq", "==", "ne", "!=", "gt", ">", "gte", ">=", "lt", "<", "lte", "<="]


static func compare_number(actual: float, op: String, want: float) -> bool:
	match op:
		"eq", "==":
			return is_equal_approx(actual, want)
		"ne", "!=":
			return not is_equal_approx(actual, want)
		"gt", ">":
			return actual > want
		"gte", ">=":
			return actual >= want or is_equal_approx(actual, want)
		"lt", "<":
			return actual < want
		"lte", "<=":
			return actual <= want or is_equal_approx(actual, want)
	return false


func _record_assert(desc: String, ok: bool, detail: String) -> Dictionary:
	var row := {"check": desc, "ok": ok, "detail": detail}
	_assertions.append(row)
	if ok:
		_assert_passed += 1
	else:
		_assert_failed += 1
	var text := ("assert pass: %s" % desc) if ok else ("!assert fail: %s (%s)" % [desc, detail])
	return {"ok": ok, "text": text, "data": row}


func _connect_events() -> void:
	_disconnect_events()
	if not is_instance_valid(game) or game.events == null:
		return
	var ev: Object = game.events
	var allowed := {}
	var script_res = ev.get_script()
	if script_res is Script:
		for info in script_res.get_script_signal_list():
			allowed[String(info["name"])] = true
	if ev.has_signal("consumable_used"):
		allowed["consumable_used"] = true
	for info in ev.get_signal_list():
		var sig_name := String(info["name"])
		if not allowed.has(sig_name):
			continue
		var argc := (info["args"] as Array).size()
		var cb := _listener_for(sig_name, argc)
		if cb.is_valid() and not ev.is_connected(sig_name, cb):
			ev.connect(sig_name, cb)
			_connected.append({"name": sig_name, "cb": cb})


func _disconnect_events() -> void:
	if is_instance_valid(game) and is_instance_valid(game.events):
		for entry in _connected:
			if game.events.is_connected(entry["name"], entry["cb"]):
				game.events.disconnect(entry["name"], entry["cb"])
	_connected.clear()


func _listener_for(sig_name: String, argc: int) -> Callable:
	match argc:
		0:
			return _on_ev_0.bind(sig_name)
		1:
			return _on_ev_1.bind(sig_name)
		2:
			return _on_ev_2.bind(sig_name)
		3:
			return _on_ev_3.bind(sig_name)
		4:
			return _on_ev_4.bind(sig_name)
		5:
			return _on_ev_5.bind(sig_name)
		6:
			return _on_ev_6.bind(sig_name)
	return Callable()


func _on_ev_0(sig_name: String) -> void:
	_push_event(sig_name, [])


func _on_ev_1(a, sig_name: String) -> void:
	_push_event(sig_name, [a])


func _on_ev_2(a, b, sig_name: String) -> void:
	_push_event(sig_name, [a, b])


func _on_ev_3(a, b, c, sig_name: String) -> void:
	_push_event(sig_name, [a, b, c])


func _on_ev_4(a, b, c, d, sig_name: String) -> void:
	_push_event(sig_name, [a, b, c, d])


func _on_ev_5(a, b, c, d, e, sig_name: String) -> void:
	_push_event(sig_name, [a, b, c, d, e])


func _on_ev_6(a, b, c, d, e, f, sig_name: String) -> void:
	_push_event(sig_name, [a, b, c, d, e, f])


func _push_event(sig_name: String, raw_args: Array) -> void:
	_event_counts[sig_name] = int(_event_counts.get(sig_name, 0)) + 1
	_events.append({
		"tick": Engine.get_physics_frames(),
		"signal": sig_name,
		"args": _jsonify(raw_args),
	})
	while _events.size() > EVENTS_CAP:
		_events.pop_front()


static func summarize(topic: String, data: Variant) -> String:
	return _summarize(topic, data)


static func _summarize(topic: String, data: Variant) -> String:
	match topic:
		"state":
			if data is Dictionary:
				return "state %s stage=%s map=%s paused=%s" % [data.get("flow", ""), str(data.get("stage", 0)), data.get("map", ""), str(data.get("paused", false))]
		"player":
			if data is Dictionary and not data.is_empty():
				return "player %s hp=%.0f/%.0f speed=%.1f heft=%.2f" % [data.get("pilot", ""), float(data.get("hp", 0.0)), float(data.get("max_hp", 0.0)), float(data.get("speed", 0.0)), float(data.get("heft", 0.0))]
		"enemies":
			if data is Array:
				return "enemies: %d" % data.size()
		"boss":
			if data is Dictionary:
				return "boss active=%s state=%s phase=%d chunks=%d" % [str(data.get("active", false)), data.get("state", ""), int(data.get("phase", 0)), int(data.get("chunks_left", 0))]
		"telegraphs":
			if data is Array:
				return "telegraphs: %d" % data.size()
		"perf":
			if data is Dictionary:
				var sp: Dictionary = data.get("spread", {})
				var fps_sp: Dictionary = sp.get("fps", {})
				var lim: Dictionary = data.get("limiter", {})
				return "perf n=%d fps=%.1f [min=%.1f p95=%.1f] preset=%s driver=%s limiter=%s" % [
					int(data.get("n", 1)),
					float(data.get("fps", 0.0)),
					float(fps_sp.get("min", 0.0)),
					float(fps_sp.get("p95", 0.0)),
					String(data.get("quality_preset", "")),
					String(data.get("rendering_driver", "")),
					String(lim.get("note", "none")),
				]
		"prims":
			if data is Dictionary:
				if data.has("flat_materials") and data.has("skeletons"):
					return "prims[%s] map=%s prims=%d flat_mats=%d skeletons=%d" % [
						String(data.get("mode", "full")),
						String(data.get("map", "")),
						int(data.get("count", 0)),
						int((data.get("flat_materials", {}) as Dictionary).get("count", 0)),
						int((data.get("skeletons", {}) as Dictionary).get("count", 0)),
					]
				return "prims: %d" % int(data.get("count", 0))
		"anomalies":
			if data is Dictionary:
				return "anomalies: %d" % int(data.get("count", 0))
		"ui":
			if data is Array:
				return "ui controls: %d" % data.size()
		"events":
			if data is Dictionary:
				return "events: %d (recording=%s)" % [int(data.get("count", 0)), str(data.get("recording", false))]
		"shaders":
			if data is Dictionary:
				return "shaders %s: meshes=%d reg=%d unreg=%d invalid=%d" % [
					"ok" if bool(data.get("ok", false)) else "FAIL",
					int(data.get("shader_meshes", 0)),
					int(data.get("registered_count", 0)),
					int(data.get("unregistered_count", 0)),
					(data.get("invalid_shaders", []) as Array).size(),
				]
		"hud-bounds":
			if data is Dictionary:
				if bool(data.get("skipped", false)):
					return "hud-bounds skipped (%s)" % String(data.get("reason", ""))
				return "hud-bounds %s: checked=%d clipped=%d overlaps=%d sightline=%d" % [
					"ok" if bool(data.get("ok", false)) else "FAIL",
					int(data.get("checked_count", 0)),
					(data.get("clipped", []) as Array).size(),
					(data.get("overlaps", []) as Array).size(),
					(data.get("sightline_intrusions", []) as Array).size(),
				]
		"flash-guard":
			if data is Dictionary:
				return "flash-guard %s: rf=%s rm=%s emissive=%d peak=%.2f inst_peak=%.2f violations=%d" % [
					"ok" if bool(data.get("ok", false)) else "FAIL",
					"on" if bool(data.get("reduce_flashes", false)) else "off",
					"on" if bool(data.get("reduced_motion", false)) else "off",
					int(data.get("emissive_count", 0)),
					float(data.get("peak_emission_energy", 0.0)),
					float(data.get("peak_instance_emit_energy", 0.0)),
					(data.get("violations", []) as Array).size(),
				]
	return "inspect %s ok" % topic


static func _safe_float(v: float) -> Variant:
	return v if is_finite(v) else null


static func _vec3(v: Vector3) -> Array:
	return [_safe_float(v.x), _safe_float(v.y), _safe_float(v.z)]


static func _jsonify(value: Variant, depth := 0) -> Variant:
	if depth > 6 or value == null:
		return null
	match typeof(value):
		TYPE_BOOL, TYPE_INT:
			return value
		TYPE_FLOAT:
			return _safe_float(float(value))
		TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH:
			return String(value)
		TYPE_VECTOR2:
			var v2: Vector2 = value
			return [_safe_float(v2.x), _safe_float(v2.y)]
		TYPE_VECTOR3:
			return _vec3(value as Vector3)
		TYPE_COLOR:
			return "#" + (value as Color).to_html(false)
		TYPE_RECT2:
			var r: Rect2 = value
			return [_safe_float(r.position.x), _safe_float(r.position.y), _safe_float(r.size.x), _safe_float(r.size.y)]
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			var arr: Array = []
			for item in value:
				arr.append(_jsonify(item, depth + 1))
			return arr
		TYPE_DICTIONARY:
			var out := {}
			for k in value:
				out[str(k)] = _jsonify(value[k], depth + 1)
			return out
		TYPE_OBJECT:
			if not is_instance_valid(value):
				return null
			if value is Node:
				return String((value as Node).name)
			return String(value.get_class())
	return str(value)
