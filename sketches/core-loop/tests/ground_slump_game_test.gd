# PLANT --plant-low -> [elapsed 2.0 real rays match the entire ramp, and nothing new lies on it]: the slide lies 5 cm too low
extends SceneTree
# guards: src/world/park/park_terrain.gd overlay_material
# guards: src/world/events/event_ground.gd prepare_overlay

const Sample := preload("res://tests/support/park_sample.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Kinds := preload("res://src/core/event_kinds.gd")
const Director := preload("res://src/world/event_director.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("ground_slump_game_test")
var game
var announced := []
var started := []
var announced_s := -1.0
var started_s := -1.0
# Music bar grid the director booked the landing on, read at the announcement (KE8 moved landings onto it).
var landing_grid := {}
var warning_samples := []
var forms := []
var geometry_samples := []
var low_tread := -100.0
var fill_s := 4.0
var collapse_depth := 20.0
var face_x_low := 128.0
var face_x_high := 150.0
var face_z_min := 80.0
var face_z_max := 190.0
var face_z_mid := 135.0
# The ground under the slide as it was before anything moved, by whole metre: the bench is not a perfect block,
# its south end has weathered away.
var ground_before := {}
# What stood on that ground before the slide, by instance id.
var stood_before := {}
var strangers := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.events.event_announced.connect(func(id, _lead, _at):
		announced.append(id)
		if id == "tailings_slump":
			announced_s = game.world.events.stage_time
			landing_grid = game.presentation.audio._park_transport_snapshot.duplicate())
	game.events.event_started.connect(func(id):
		started.append(id)
		if id == "tailings_slump":
			started_s = game.world.events.stage_time
			# Freeze event updates on the landing callback so the physics server can sync the first collider.
			game.world.set_physics_process(false))
	game.events.world_fact.connect(func(kind, _at): forms.append(kind))
	# The shipped row is off; this run's copy is switched on as the sample.
	Sample.switch_on(game.ctx.terrain.map_for(3).park, ["tailings_slump"])
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	t.eq("real Game uses the authored Pit", game.ctx.terrain.map().title, "park_pit")
	t.check("ground_slump exists in WORLD_ROWS", not Kinds.world_row("ground_slump").is_empty())
	t.check("ground_slump has its canonical landing mapping", Director.PARK_LAND_FACTS.has("ground_slump"))
	var states: Array = game.world.events._park_states
	t.check("real Game director accepts authored tailings_slump", states.any(func(state): return state.row.id == "tailings_slump"))
	if not states.any(func(state): return state.row.id == "tailings_slump"):
		game.free()
		quit(t.verdict())
		return
	var authored: Dictionary = states.filter(func(state): return state.row.id == "tailings_slump")[0].row
	fill_s = float(authored.effect.fill_s)
	collapse_depth = float(authored.effect.depth_m)
	var face: Dictionary = authored.effect.face
	face_x_low = float(face.at[0]) - float(face.size[2]) * 0.5
	face_x_high = float(face.at[0]) + float(face.size[2]) * 0.5
	face_z_mid = float(face.at[1])
	face_z_min = face_z_mid - float(face.size[0]) * 0.5
	face_z_max = face_z_mid + float(face.size[0]) * 0.5
	var space := root.world_3d.direct_space_state
	for x in range(int(face_x_low), int(face_x_high) + 1):
		for z in range(int(face_z_min), int(face_z_max) + 1):
			ground_before[Vector2i(x, z)] = _ground_hit(space, x, z, null).position.y
	t.eq("authored lead remains six seconds", authored.telegraph.lead_s, 6.0)
	t.check("authored landing remains on bar", authored.telegraph.on_bar)
	t.eq("authored slump riser is preserved", authored.music_cue.telegraph, "riser_natural")
	t.eq("authored slump drop is preserved", authored.music_cue.land, "drop_collapse")
	game.player.set_frozen(true)
	Engine.time_scale = 10.0
	for frame in 3000:
		await physics_frame
		var live: Dictionary = game.world.event_families.natural.active.get("tailings_slump", {})
		if live.get("phase", "") == "telegraph":
			await process_frame
			if live.phase == "telegraph":
				_warning(live)
		if started.has("tailings_slump"):
			break
	Engine.time_scale = 1.0
	t.check("tailings_slump telegraphs through real Game loop", announced.has("tailings_slump"), str(announced))
	t.check("tailings_slump lands through real Game loop", started.has("tailings_slump"), str(started))
	t.check("slump lead precedes landing", started_s - announced_s >= float(authored.telegraph.lead_s), str(started_s - announced_s))
	# Since KE8 (1f09c265) the director books park landings on the live music bar grid, whose origin is the
	# audio clock's next bar, not stage time zero. The downbeat is judged on the grid as booked at the
	# announcement: at Engine.time_scale 10 the audio clock does not speed up, so the grid read later drifts.
	t.check("landing read the music bar grid", landing_grid.has("bar_s") and landing_grid.has("bar_origin_s"), str(landing_grid))
	var grid_bar := float(landing_grid.get("bar_s", Director.PARK_BAR_S))
	var grid_phase := fposmod(started_s - float(landing_grid.get("bar_origin_s", 0.0)), grid_bar)
	t.near("slump lands on the canonical downbeat", minf(grid_phase, grid_bar - grid_phase), 0.0, 0.2)
	t.check("slump sight and sound facts read canonical forms", forms.has(authored.telegraph.form) and forms.has(Director.PARK_LAND_FACTS[authored.telegraph.form]), str(forms))
	t.check("slump warning has dust and crack meshes", warning_samples.size() > 2)
	if warning_samples.size() > 2:
		t.check("dust curtain lifts during authored warning", warning_samples[-1][0] > warning_samples[0][0] + 0.5, str([warning_samples[0], warning_samples[-1]]))
		t.check("crack crawls during authored warning", warning_samples[-1][1] > warning_samples[0][1] + 10.0, str([warning_samples[0], warning_samples[-1]]))
	var state: Dictionary = game.world.event_families.natural.active.get("tailings_slump", {})
	t.check("tailings slide has a landed terrain effect", state.get("overlay") != null and state.get("phase", "") in ["land", "live"])
	var open := {}
	for row_state in game.world.events._park_states:
		if row_state.phase == Director.LIVE and not row_state.weather:
			for route in row_state.row.route_change.opens:
				open[route] = true
	t.check("authored tailings_slide route opens as a scheduling fact", open.has("tailings_slide"), str(open))
	await _geometry(state)
	game.free()
	quit(t.verdict())


func _warning(state: Dictionary) -> void:
	var dust = state.mark.get_node_or_null("DustCurtain")
	var crack = state.mark.get_node_or_null("CrawlingCrack")
	if dust == null or crack == null:
		return
	var height := -INF
	var low := INF
	var high := -INF
	for vertex in dust.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var point: Vector3 = dust.global_transform * vertex
		height = maxf(height, point.y - game.ctx.terrain.height(point.x, point.z))
	for vertex in crack.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var point: Vector3 = crack.global_transform * vertex
		low = minf(low, point.z)
		high = maxf(high, point.z)
	warning_samples.append([height, high - low])


func _ramp_height(x: float, progress: float) -> float:
	var original := clampf((x - (face_x_high - 2.0)) / 2.0, 0.0, 1.0)
	return low_tread + collapse_depth * lerpf(original, (x - face_x_low) / (face_x_high - face_x_low), progress)


func _sample_geometry(state: Dictionary, label: String, elapsed: float) -> void:
	var points := [
		Vector2(face_x_low, face_z_mid),
		Vector2(face_x_low + 6.0, face_z_mid),
		Vector2(face_x_low + 12.0, face_z_mid),
		Vector2(face_x_low + 18.0, face_z_mid),
		Vector2(face_x_high, face_z_mid),
	]
	var ramp := state.overlay.get_child(0) as MeshInstance3D
	var material := ramp.material_override as ShaderMaterial
	t.check(label + " uses the tailings surface", material != null and material.shader == load("res://assets/park/tailings.gdshader"))
	var vertices: PackedVector3Array = ramp.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var progress := clampf(elapsed / fill_s, 0.0, 1.0)
	for point in points:
		var expected := _ramp_height(point.x, progress)
		t.near(label + " independent height at " + str(point), game.ctx.terrain.height(point.x, point.y), expected)
		var matching := []
		for v in vertices:
			var p: Vector3 = state.overlay.global_transform * v
			if absf(p.x - point.x) < 0.0001 and absf(p.z - point.y) < 0.0001:
				matching.append(p.y)
		t.check(label + " mesh at " + str(point), not matching.is_empty() and matching.all(func(y): return absf(y - expected) < 0.0001), str(matching))
		t.near(label + " collider triangles at " + str(point), _collider_y(state.overlay, point), expected, 0.001)
	t.near(label + " lower tread outside footprint", game.ctx.terrain.height(face_x_low - 2.0, face_z_mid), low_tread)
	t.near(label + " upper tread outside footprint", game.ctx.terrain.height(face_x_high + 2.0, face_z_mid), low_tread + collapse_depth)

func _collider_y(body: Node3D, point: Vector2) -> float:
	var vertices: PackedVector3Array = body.get_child(1).shape.get_faces()
	for k in range(0, vertices.size(), 3):
		var a: Vector3 = body.global_transform * vertices[k]
		var b: Vector3 = body.global_transform * vertices[k + 1]
		var c: Vector3 = body.global_transform * vertices[k + 2]
		var ba := Vector2(b.x - a.x, b.z - a.z)
		var ca := Vector2(c.x - a.x, c.z - a.z)
		var pa := point - Vector2(a.x, a.z)
		if absf(ba.cross(ca)) < 0.0000001: continue
		var u := pa.cross(ca) / ba.cross(ca)
		var v := ba.cross(pa) / ba.cross(ca)
		if u >= -0.00001 and v >= -0.00001 and u + v <= 1.00001:
			return a.y + u * (b.y - a.y) + v * (c.y - a.y)
	return -INF

# Where the slide lies at a corner of the ground's two-metre squares: down from the bench's own top edge at that
# spot, and never below the ground that was there.
func _slide_corner(x: int, z: int, progress: float) -> float:
	var before: float = ground_before[Vector2i(x, z)]
	var top: float = ground_before[Vector2i(int(face_x_high), z)]
	var slide := top - collapse_depth * (face_x_high - x) / (face_x_high - face_x_low)
	return lerpf(before, maxf(before, slide), progress)


# Between corners the ground is straight, and each square is folded along one diagonal.
func _slide_height(x: int, z: int, progress: float) -> float:
	var dx := posmod(x, 2)
	var dz := posmod(z, 2)
	return (_slide_corner(x - dx, z + dz, progress) + _slide_corner(x + dx, z - dz, progress)) * 0.5


# The ground or the slide under a point. Machines stand on this ground: a ray goes on through them,
# and `strangers` keeps what was not there before the slide.
func _ground_hit(space: PhysicsDirectSpaceState3D, x: int, z: int, slide: Node) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, low_tread + collapse_depth + 10, z), Vector3(x, low_tread - 10, z))
	var passed: Array[RID] = []
	while true:
		ray.exclude = passed
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.collider == slide or String(hit.collider.name).begins_with("Tile"):
			return hit
		if slide == null:
			stood_before[hit.collider_id] = true
		elif not stood_before.has(hit.collider_id):
			strangers[str(hit.collider.name)] = hit.position
		passed.append(hit.rid)
	return {}


func _real_ray(label: String, progress: float, state: Dictionary) -> void:
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var misses := []
	if OS.get_cmdline_user_args().has("--plant-low"):
		state.overlay.position.y -= 0.05
		await physics_frame
		await physics_frame
	for x in range(int(face_x_low) + 1, int(face_x_high)):
		for z in range(int(face_z_min) + 1, int(face_z_max)):
			var expected := _slide_height(x, z, progress)
			var hit := _ground_hit(space, x, z, state.overlay)
			if hit.is_empty() or absf(hit.position.y - expected) > 0.001:
				misses.append([x, z, hit.get("position"), expected, hit.collider.name if hit else "nothing"])
	t.check(label + " real rays match the entire ramp, and nothing new lies on it", misses.is_empty() and strangers.is_empty(),
		"%d misses, first 3 %s, new %s" % [misses.size(), misses.slice(0, 3), strangers])

func _geometry(state: Dictionary) -> void:
	var dstate: Dictionary = game.world.events._park_states.filter(func(s): return s.row.id == "tailings_slump")[0]
	t.near("first landing probe is at zero elapsed", float(dstate.live_elapsed_s), 0.0)
	_sample_geometry(state, "first landing frame", 0.0)
	await _real_ray("first landing frame", 0.0, state)
	for target in [fill_s * 0.5, fill_s]:
		game.world.set_physics_process(true)
		while float(dstate.live_elapsed_s) < target - 0.000001:
			await physics_frame
		game.world.set_physics_process(false)
		t.near("authored duration probe is at requested elapsed", float(dstate.live_elapsed_s), target)
		_sample_geometry(state, "elapsed %s" % target, target)
		await _real_ray("elapsed %s" % target, target / fill_s, state)
