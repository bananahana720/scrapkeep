extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const MaterialSlots := preload("res://src/presentation/material_slots.gd")

const WORLD_LAYER := 1
const VIEW_END_M := 900.0
const SWAY_STEP_S := 1.0 / 60.0
const GRAVITY := 9.8
const SWAY_DAMP := 0.6
const SWAY_MAX := 0.25
const REACT_RADIUS_M := 48.0
const MAX_CADENCE_MULT := 1.65
const SPEED_REF_MPS := 24.0
const PETROL_LUMINANCE := 0.114

const CONVEYOR := {
	"model": "res://assets/models/world_one/works_conveyor.glb",
	"scale": 1.6,
	"belt": {"from": Vector3(0.0, 3.0, 13.0), "to": Vector3(0.0, 16.0, -11.0), "spacing_m": 2.0, "ride_m": 0.35, "return_m": 1.35},
	"start": {"run_m": 0.0},
	"steps": [
		[16.0, {"run_m": 32.0}],
		[5.0, {}],
	],
	"solid": [
		{"size": Vector3(3.6, 1.4, 3.0), "at": Vector3(0.0, 0.7, 13.6)},
		{"size": Vector3(4.0, 14.5, 3.6), "at": Vector3(0.0, 7.25, -11.0)},
		# The hopper on the pad, as wide at its foot as `foot_x`.
		{"size": Vector3(4.4, 1.8, 2.6), "at": Vector3(0.0, 2.3, 13.6), "foot_x": 2.2},
		# The spoil heap: this box bounds it; its hit shape is the model's "HeapSolid" hull.
		{"size": Vector3(8.8, 0.9, 8.3), "at": Vector3(0.0, 0.45, -17.75), "heap": true},
	],
}

const KINDS := {
	"derrick": {
		"model": "res://assets/models/world_one/works_derrick.glb",
		"reach_m": 24.3,
		# Its base and its two pads are lower than a ball, so they are let into the ground up to their tops.
		"sunk_m": 1.85,
		"sway": 0.6,
		"steps": [
			[4.0, {"drop_m": 1.0}],
			[11.0, {"slew_deg": 55.0}],
			[4.0, {"drop_m": 7.4}],
			[3.0, {}],
			[4.0, {"drop_m": 1.0}],
			[11.0, {"slew_deg": -55.0}],
			[4.0, {"drop_m": 7.4}],
			[3.0, {}],
		],
		"solid": [
			{"size": Vector3(6.0, 1.0, 6.0), "at": Vector3(0.0, 0.5, 0.0)},
			{"size": Vector3(1.6, 23.0, 1.6), "at": Vector3(0.0, 12.5, 0.0)},
			{"size": Vector3(3.2, 1.6, 3.2), "at": Vector3(-10.61, 0.8, 10.61)},
			{"size": Vector3(3.2, 1.6, 3.2), "at": Vector3(10.61, 0.8, 10.61)},
			{"size": Vector3(5.0, 4.0, 4.0), "at": Vector3(0.0, 2.0, 7.5)},
		],
	},
	"sluice": {
		"model": "res://assets/models/world_one/works_sluice.glb",
		"scale": 1.35,
		"wheel_rad_per_m": 2.4,
		"steps": [
			[6.0, {"lift_m": 4.2}],
			[7.0, {}],
			[8.0, {"lift_m": 0.0}],
			[9.0, {}],
		],
		"solid": [
			{"size": Vector3(1.0, 3.4, 18.0), "at": Vector3(-4.5, 1.7, 0.0)},
			{"size": Vector3(1.0, 3.4, 18.0), "at": Vector3(4.5, 1.7, 0.0)},
			{"size": Vector3(2.2, 10.0, 3.0), "at": Vector3(-4.6, 5.0, 0.0)},
			{"size": Vector3(2.2, 10.0, 3.0), "at": Vector3(4.6, 5.0, 0.0)},
		],
	},
	"conveyor": CONVEYOR,
}

const NODES := ["Slew", "Hook", "Fall", "Load", "Gate", "Wheel", "BeltFull", "BeltEmpty"]

const ROWS_PATH := "res://src/presentation/work_machine_rows.json"
static var _rows := {}


const CADENCE_SCAN_S := 0.1
var ctx
var map_id := ""
var machines: Array = []
var _built_for := -1
var _cadence_wait := 0.0
var _pending_rows: Array = []
var _pending_ground := Callable()
var _entry_skip_frame := -1
var _loading: Array[String] = []
static var _scenes := {}


static func reset_for_tests() -> void:
	_rows.clear()
	_scenes.clear()
	_painted.clear()


func settle_loads() -> void:
	for p: String in _loading:
		if BackgroundLoads.status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_scenes[p] = BackgroundLoads.take(p) as PackedScene
	_loading.clear()


static func rows_for(map: String) -> Array:
	if _rows.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string(ROWS_PATH))
		for id in (data.get("maps", {}) if data is Dictionary else {}):
			var list := []
			for row in data.maps[id]:
				var r: Dictionary = row.duplicate()
				r.at = Vector2(float(row.at[0]), float(row.at[1]))
				list.append(r)
			_rows[id] = list
	return _rows.get(map, [])


static func _solid(box: Dictionary) -> Shape3D:
	if not box.has("foot_x"):
		var cube := BoxShape3D.new()
		cube.size = box.size
		return cube
	var points := PackedVector3Array()
	for end in [[-0.5, float(box.foot_x)], [0.5, float(box.size.x)]]:
		for x in [-0.5, 0.5]:
			for z in [-0.5, 0.5]:
				points.append(Vector3(end[1] * x, box.size.y * end[0], box.size.z * z))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull


static func footprint(row: Dictionary) -> PackedVector2Array:
	var kind: Dictionary = KINDS[row.kind]
	var basis := Basis(Vector3.UP, deg_to_rad(float(row.yaw_deg))).scaled(Vector3.ONE * float(kind.get("scale", 1.0)))
	var out := PackedVector2Array([row.at])
	for box in kind.solid:
		if box.has("foot_x"):
			continue
		for cx in [-0.5, 0.5]:
			for cz in [-0.5, 0.5]:
				var c: Vector3 = basis * (box.at + Vector3(box.size.x * cx, 0.0, box.size.z * cz))
				out.append(row.at + Vector2(c.x, c.z))
	return out


static func reach(row: Dictionary) -> PackedVector2Array:
	var kind: Dictionary = KINDS[row.kind]
	var out := PackedVector2Array()
	if not kind.has("reach_m"):
		return out
	var lo := INF
	var hi := -INF
	for step in kind.steps:
		if step[1].has("slew_deg"):
			lo = minf(lo, step[1].slew_deg)
			hi = maxf(hi, step[1].slew_deg)
	for i in 21:
		var yaw := deg_to_rad(float(row.yaw_deg) + lerpf(lo, hi, i / 20.0))
		var tip: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -float(kind.reach_m) * float(kind.get("scale", 1.0)))
		out.append(row.at + Vector2(tip.x, tip.z))
	return out


static func cycle_s(kind: String) -> float:
	var total := 0.0
	for step in KINDS[kind].steps:
		total += float(step[0])
	return total


static func rest(kind: String) -> Dictionary:
	var at := {}
	for step in KINDS[kind].steps:
		at.merge(step[1], true)
	return at


static func pose(kind: String, t: float) -> Dictionary:
	var at := rest(kind)
	at.merge(KINDS[kind].get("start", {}), true)
	var s := fposmod(t, cycle_s(kind))
	for step in KINDS[kind].steps:
		var length: float = step[0]
		var targets: Dictionary = step[1]
		if s >= length:
			at.merge(targets, true)
			s -= length
			continue
		var k := _ease(s / length)
		for channel in targets:
			at[channel] = lerpf(float(at[channel]), float(targets[channel]), k)
		break
	return at


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


func setup(context) -> void:
	ctx = context
	name = "WorkMachines"
	ctx.events.stage_entered.connect(_stage_entered)
	ctx.events.stage_content_cleared.connect(_stage_cleared)
	if ctx.terrain.is_ready(ctx.terrain.stage):
		_build_stage(ctx.terrain.stage)


func _stage_entered(stage: int, _retry: bool) -> void:
	_build_stage(stage)


func _stage_cleared(_reason: String) -> void:
	_clear()


func _clear() -> void:
	_pending_rows.clear()
	_pending_ground = Callable()
	var defer_free: bool = ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and is_inside_tree()
	var dying: Array = []
	for m in machines:
		if is_instance_valid(m.root):
			if defer_free:
				dying.append(m.root)
			else:
				m.root.queue_free()
	machines.clear()
	if defer_free and not dying.is_empty():
		StageReaper.take(self, dying, 1000)
	_built_for = -1


func _exit_tree() -> void:
	for p: String in _loading:
		BackgroundLoads.drop(p)
	_loading.clear()
	StageReaper.flush(self)


func is_built() -> bool:
	return _pending_rows.is_empty()


func finish_build() -> void:
	settle_loads()
	while not _pending_rows.is_empty():
		var built := _build(_pending_rows.pop_front(), _pending_ground)
		if not built.is_empty():
			machines.append(built)
	if not machines.is_empty():
		_tick(0.0)


func _build_stage(stage: int) -> void:
	if stage == _built_for and (not machines.is_empty() or not _pending_rows.is_empty()):
		return
	_clear()
	_built_for = stage
	map_id = String(ctx.stages.of(stage).map)
	var rows := rows_for(map_id)
	if rows.is_empty():
		return
	var ground: Callable = ctx.terrain.ground_callable(stage)
	var defer_build: bool = ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds()
	if defer_build:
		_pending_ground = ground
		_entry_skip_frame = Engine.get_process_frames() + 2
		var spawn_pt: Vector3 = ctx.terrain.spawn_point(stage) if ctx.terrain.has_method("spawn_point") else Vector3.ZERO
		var spawn_xz := Vector2(spawn_pt.x, spawn_pt.z)
		var ordered := rows.duplicate()
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a.at as Vector2).distance_squared_to(spawn_xz) < (b.at as Vector2).distance_squared_to(spawn_xz))
		_pending_rows = ordered
		if not AppShell.headless():
			for row in _pending_rows:
				var p := String(KINDS[row.kind].model)
				if not _scenes.has(p) and not _loading.has(p) and ResourceLoader.exists(p):
					BackgroundLoads.request(p)
					_loading.append(p)
		return
	for row in rows:
		var built := _build(row, ground)
		if not built.is_empty():
			machines.append(built)
	_tick(0.0)


func _build(row: Dictionary, ground: Callable) -> Dictionary:
	var kind: Dictionary = KINDS[row.kind]
	var scene := _scene(kind.model)
	if scene == null:
		return {}
	var root := scene.instantiate() as Node3D
	root.name = String(row.id)
	add_child(root)
	var yaw := deg_to_rad(float(row.yaw_deg))
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * float(kind.get("scale", 1.0)))
	var floor_y := INF
	for p in footprint(row):
		floor_y = minf(floor_y, ground.call(p.x, p.y, 0.0).y)
	root.transform = Transform3D(basis, Vector3(row.at.x, floor_y - float(kind.get("sunk_m", 0.0)), row.at.y))
	var heap := _take_hull(root, "HeapSolid")
	dress(root, String(row.get("paint", "")))
	var body := StaticBody3D.new()
	body.name = "Footings"
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(WORLD_LAYER, true)
	root.add_child(body)
	if heap != null:
		var mound := CollisionShape3D.new()
		mound.name = "Heap"
		mound.shape = heap
		body.add_child(mound)
	for box in kind.solid:
		if box.get("heap", false):
			continue
		var shape := CollisionShape3D.new()
		shape.shape = _solid(box)
		shape.position = box.at
		body.add_child(shape)
	if kind.has("belt"):
		_belt(root, kind.belt)
	var nodes := {}
	for node_name in NODES:
		var node := root.find_child(node_name, true, false)
		if node != null:
			nodes[node_name] = node
	return {
		"row": row, "kind": String(row.kind), "root": root, "nodes": nodes,
		"t": float(row.get("phase_s", 0.0)), "sway": 0.0, "sway_v": 0.0, "last_slew": NAN, "last_rate": NAN,
		"cadence": 1.0,
	}


## A convex hull, in the model's own space, from a mesh the model carries only to say
## what a ball hits. The mesh is removed, so it is never drawn. Null when there is none.
static func _take_hull(root: Node3D, node_name: String) -> ConvexPolygonShape3D:
	var view := root.find_child(node_name, true, false) as MeshInstance3D
	if view == null:
		return null
	var to_root := view.transform
	var up := view.get_parent()
	while up != root:
		to_root = (up as Node3D).transform * to_root
		up = up.get_parent()
	var hull := ConvexPolygonShape3D.new()
	hull.points = to_root * (view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	view.get_parent().remove_child(view)
	view.free()
	return hull


static func _belt(root: Node3D, belt: Dictionary) -> void:
	var count := int(Vector3(belt.to - belt.from).length() / float(belt.spacing_m))
	for pair in [["CupFull", "BeltFull"], ["CupEmpty", "BeltEmpty"]]:
		var cup := root.find_child(pair[0], true, false) as MeshInstance3D
		if cup == null:
			continue
		cup.visible = false
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = cup.mesh
		multi.instance_count = count
		var view := MultiMeshInstance3D.new()
		view.name = pair[1]
		view.multimesh = multi
		view.visibility_range_end = VIEW_END_M
		root.add_child(view)


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
		if _scenes[path] == null:
			push_warning("work_machines: %s missing; its machines stay unbuilt" % path)
	return _scenes[path]


static var _painted := {}


## `paint`: a colour in place of the machine's own petrol coat. Its iron, timber and concrete keep theirs.
static func dress(root: Node, paint := "") -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		view.visibility_range_end = VIEW_END_M
		var source := view.mesh
		var key := [source, paint]
		if not _painted.has(key):
			var mesh := (source.duplicate() if paint.is_empty() else _coated(source, Color(paint).srgb_to_linear())) as Mesh
			for s in mesh.get_surface_count():
				var src_mat := mesh.surface_get_material(s)
				var slot_name := String(src_mat.resource_name) if src_mat != null else ""
				var mat: Material = null
				if slot_name == "concrete":
					var conc := StandardMaterial3D.new()
					conc.vertex_color_use_as_albedo = true
					conc.roughness = 0.88
					conc.metallic = 0.0
					conc.uv1_triplanar = true
					conc.uv1_scale = Vector3.ONE * 0.28
					var alb := load("res://assets/textures/pbr/w1_concrete_albedo.png") as Texture2D
					if alb != null:
						conc.albedo_texture = alb
					var nrm := load("res://assets/textures/pbr/w1_concrete_normal.png") as Texture2D
					if nrm != null:
						conc.normal_enabled = true
						conc.normal_texture = nrm
						conc.normal_scale = 0.85
					var rgh := load("res://assets/textures/pbr/w1_concrete_roughness.png") as Texture2D
					if rgh != null:
						conc.roughness_texture = rgh
						conc.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
					mat = conc
				elif slot_name == "gravel":
					mat = load("res://assets/park/spoil_gravel.tres") as Material
				elif slot_name == "steel":
					var slot_row: Dictionary = MaterialSlots.row(slot_name)
					if slot_row.get("kind") == "resource":
						mat = load(String(slot_row["path"])) as Material
				if mat == null:
					var std := StandardMaterial3D.new()
					std.vertex_color_use_as_albedo = true
					std.roughness = 0.78
					std.metallic = 0.15
					mat = std
				mesh.surface_set_material(s, mat)
			_painted[key] = mesh
		view.mesh = _painted[key]


static func _coated(source: Mesh, coat: Color) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var mat := source.surface_get_material(s)
		if mat != null and mat.resource_name == "works_paint":
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i in colors.size():
				if minf(colors[i].g, colors[i].b) > colors[i].r * 1.5:
					colors[i] = coat * clampf(colors[i].get_luminance() / PETROL_LUMINANCE, 0.3, 1.3)
			arrays[Mesh.ARRAY_COLOR] = colors
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mat)
	return out


var _wm_accum := 0.0


func prepare_frame() -> void:
	if not _pending_rows.is_empty() and Engine.get_process_frames() > _entry_skip_frame:
		_entry_skip_frame = -1
		for p: String in _loading.duplicate():
			var status := BackgroundLoads.status(p)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				_scenes[p] = BackgroundLoads.take(p) as PackedScene
			elif status == ResourceLoader.THREAD_LOAD_FAILED:
				BackgroundLoads.drop(p)
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_loading.erase(p)
		var next_row: Dictionary = _pending_rows[0]
		var mp := String(KINDS[next_row.kind].model)
		if not _loading.has(mp):
			_pending_rows.pop_front()
			var built := _build(next_row, _pending_ground)
			if not built.is_empty():
				machines.append(built)
				_apply(built, 0.0)


func _process(delta: float) -> void:
	prepare_frame()
	if machines.is_empty():
		return
	var tree := get_tree() if is_inside_tree() else null
	var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))
	if horde_on and delta > 0.0:
		_wm_accum += delta
		if _wm_accum < 0.040:
			return
		delta = _wm_accum
		_wm_accum = 0.0
	else:
		_wm_accum = 0.0
	_tick(minf(delta, 0.1), horde_on)


func _tick(delta: float, horde_on := false) -> void:
	if machines.is_empty():
		return
	var motion_on := EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion
	_cadence_wait -= delta
	var scan_due := _cadence_wait <= 0.0
	if scan_due:
		_cadence_wait = CADENCE_SCAN_S
	var ball_pos := Vector3.INF
	var ball_speed := 0.0
	var foes: Array = []
	if scan_due and motion_on:
		var player = ctx.get("player") if ctx != null else null
		if player != null and is_instance_valid(player):
			if player.has_method("shown_position"):
				ball_pos = player.shown_position()
			if player.has_method("planar_velocity"):
				ball_speed = player.planar_velocity().length()
		if not horde_on:
			foes = get_tree().get_nodes_in_group("enemy") if is_inside_tree() else []
	var react_r2 := REACT_RADIUS_M * REACT_RADIUS_M
	for m in machines:
		var want_cadence := 1.0
		if not motion_on:
			m["want_cadence"] = 1.0
		elif scan_due and is_instance_valid(m.root):
			var pos: Vector3 = (m.root as Node3D).global_position
			var bonus := 0.0
			if ball_pos.is_finite():
				var dx_b := ball_pos.x - pos.x
				var dz_b := ball_pos.z - pos.z
				var d2_ball := dx_b * dx_b + dz_b * dz_b
				if d2_ball <= react_r2:
					var prox := 1.0 - sqrt(d2_ball) / REACT_RADIUS_M
					bonus += clampf(ball_speed / SPEED_REF_MPS, 0.0, 1.0) * 0.45 * prox
			var near_foes := 0
			for foe in foes:
				if is_instance_valid(foe) and foe is Node3D and not (foe.has_method("is_dead") and foe.is_dead()):
					var fpos: Vector3 = (foe as Node3D).global_position
					var dx := fpos.x - pos.x
					var dz := fpos.z - pos.z
					if dx * dx + dz * dz <= react_r2:
						near_foes += 1
						if near_foes >= 3:
							break
			bonus += minf(0.30, float(near_foes) * 0.10)
			want_cadence = clampf(1.0 + bonus, 1.0, MAX_CADENCE_MULT)
			m["want_cadence"] = want_cadence
		else:
			want_cadence = float(m.get("want_cadence", 1.0))
		var cadence := lerpf(float(m.get("cadence", 1.0)), want_cadence, minf(1.0, delta * 4.0) if delta > 0.0 else 1.0)
		m["cadence"] = cadence
		var step_dt := delta * cadence
		m.t += step_dt
		_apply(m, step_dt)


func _apply(m: Dictionary, delta: float) -> void:
	var p := pose(m.kind, m.t)
	var nodes: Dictionary = m.nodes
	if p.has("lift_m"):
		var lift := float(p.lift_m)
		if nodes.has("Gate"):
			nodes.Gate.position.y = lift
		if nodes.has("Wheel"):
			nodes.Wheel.rotation.x = lift * float(KINDS[m.kind].wheel_rad_per_m)
	if p.has("slew_deg"):
		_derrick(m, p, delta)
	if p.has("run_m"):
		_conveyor(m, float(p.run_m))


func _conveyor(m: Dictionary, run: float) -> void:
	if m.get("last_run", NAN) == run:
		return
	m["last_run"] = run
	var placed := buckets(m.kind, run)
	for pair in [["BeltFull", "full"], ["BeltEmpty", "empty"]]:
		if not m.nodes.has(pair[0]):
			continue
		var multi: MultiMesh = m.nodes[pair[0]].multimesh
		var list: Array = placed[pair[1]]
		for i in mini(multi.instance_count, list.size()):
			multi.set_instance_transform(i, list[i])


static func buckets(kind: String, run: float) -> Dictionary:
	var belt: Dictionary = KINDS[kind].belt
	var spacing: float = belt.spacing_m
	var along: Vector3 = belt.to - belt.from
	var length := along.length()
	var dir := along / length
	var up := -dir.cross(Vector3.RIGHT).normalized()
	var facing := Basis.looking_at(dir, up)
	var offset := fposmod(run, spacing)
	var full := []
	var empty := []
	for i in int(length / spacing):
		var d := fposmod(offset + i * spacing, length)
		full.append(Transform3D(facing, belt.from + dir * d + up * float(belt.ride_m)))
		empty.append(Transform3D(facing, belt.to - dir * d - up * float(belt.return_m)))
	return {"full": full, "empty": empty}


func _derrick(m: Dictionary, p: Dictionary, delta: float) -> void:
	var nodes: Dictionary = m.nodes
	var slew := deg_to_rad(float(p.slew_deg))
	if nodes.has("Slew"):
		nodes.Slew.rotation.y = slew
	var rope := 1.0 + float(p.get("drop_m", 0.0))
	if nodes.has("Fall"):
		nodes.Fall.scale = Vector3(1.0, rope, 1.0)
	if nodes.has("Load"):
		nodes.Load.position.y = -rope
	if delta > 0.0 and not is_nan(m.last_slew):
		var rate: float = (slew - m.last_slew) / delta
		var accel: float = 0.0 if is_nan(m.last_rate) else (rate - m.last_rate) / delta
		m.last_rate = rate
		var reach: float = KINDS[m.kind].reach_m * KINDS[m.kind].sway
		var left := delta
		while left > 0.0:
			var dt := minf(left, SWAY_STEP_S)
			var a: float = -GRAVITY / (rope + 3.0) * sin(m.sway) - SWAY_DAMP * m.sway_v - accel * reach / (rope + 3.0)
			m.sway_v += a * dt
			m.sway = clampf(m.sway + m.sway_v * dt, -SWAY_MAX, SWAY_MAX)
			left -= dt
	m.last_slew = slew
	if nodes.has("Hook"):
		nodes.Hook.rotation.z = m.sway
