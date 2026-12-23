extends SceneTree

# Rule: the park before the Flume draws a short sample of the Flume's own trough, domino run and pump, so
# that entering it builds no new shader for them. Every mesh layout and material the whole pieces draw is in
# a sample; a sample has no body; the samples go once their park is entered. Fixture: the warm node on a bare
# event bus with the Flume's own park rows.

const T := preload("res://tests/support/t.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const DominoRun := preload("res://src/world/domino_run.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Context := preload("res://src/core/context.gd")

const PARK := "res://src/world/park/park_flume.json"
const PUMP_SHADERS := ["flume_danger", "flume_spill", "flume_pool", "flume_bore"]


class Ground:
	extends RefCounted

	var park: Dictionary

	func map_for(_stage: int) -> Dictionary:
		return {"park": park}


class Dresser:
	extends RefCounted

	const Scenery := preload("res://src/presentation/spillway_scenery.gd")
	const Surface := preload("res://src/presentation/world_surface.gd")

	var ui_hidden := false

	func w1_material(kind: String) -> Material:
		return Scenery.w1_pbr_material(kind)

	func w1_riding(kind: String) -> Material:
		return Scenery.w1_riding_material(kind)

	func dress_world_rock(node: Node) -> void:
		Surface.dress(node)


class Stage:
	extends Node3D

	var presentation: Dresser


class Shelf:
	extends Node3D

	func add_piece(piece: Dictionary) -> void:
		add_child(piece["visual"])
		add_child(piece["remains"])


var t := T.new("set_piece_samples_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var holder := Stage.new()
	holder.presentation = Dresser.new()
	root.add_child(holder)
	var ground := Ground.new()
	ground.park = park
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := Context.new()
	ctx.events = events
	ctx.root = holder
	ctx.terrain = ground
	BakeWarm.hook(ctx)
	var warm: Node = holder.get_node("BakeWarm")

	warm.queue_set_pieces(2)
	var frames := 0
	while warm.samples_for(2).size() < 3 and frames < 600:
		await process_frame
		frames += 1
	var samples: Array = warm.samples_for(2)
	var names := samples.map(func(node: Node) -> String: return String(node.name))
	t.check("the park before draws a sample of the trough, the domino run and the pump",
		names == ["FlumeChuteSample", "DominoRunSample", "FlumePumpSample"], str(names))
	if samples.size() < 3:
		quit(t.verdict())
		return

	var bodies := 0
	for node: Node in samples:
		bodies += node.find_children("*", "CollisionObject3D", true, false).size()
	t.check("no sample has a body the ball could meet", bodies == 0, str(bodies))

	var flat := func(_x: float, _z: float) -> float: return 0.0
	var dress := Callable(holder.presentation, "w1_material")
	var chute := FlumeChute.new()
	var shelf := Shelf.new()
	holder.add_child(shelf)
	holder.add_child(chute)
	chute.setup(park.chute_rows[0], flat, shelf, dress)
	_covers("trough", [chute, shelf], samples[0])
	var run := DominoRun.new()
	holder.add_child(run)
	run.setup(null, park.domino_rows[0], flat, Callable(holder.presentation, "w1_riding"))
	holder.presentation.dress_world_rock(run)
	_covers("domino run", [run], samples[1])

	var shaders := {}
	for look: String in _looks(samples[2]):
		for shader: String in PUMP_SHADERS:
			if look.contains(shader):
				shaders[shader] = true
	t.check("the pump's sample draws each of the pump's own shaders", shaders.size() == PUMP_SHADERS.size(), str(shaders.keys()))

	events.stage_entered.emit(2, false)
	await process_frame
	await process_frame
	t.check("the samples go once their park is entered",
		warm.samples_for(2).is_empty() and samples.all(func(node) -> bool: return not is_instance_valid(node)))
	quit(t.verdict())


func _covers(what: String, whole: Array, sample: Node) -> void:
	var wanted := {}
	for node: Node in whole:
		wanted.merge(_looks(node))
	var had := _looks(sample)
	var missing := wanted.keys().filter(func(look: String) -> bool: return not had.has(look))
	t.check("the %s sample draws every mesh layout and material the whole %s does" % [what, what],
		not wanted.is_empty() and missing.is_empty(), "%d of %d missing: %s" % [missing.size(), wanted.size(), str(missing.slice(0, 4))])


# What a renderer builds a pipeline for: each surface's layout with the material drawn on it.
func _looks(under: Node) -> Dictionary:
	var out := {}
	for node: Node in under.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D:
			mesh = node.multimesh.mesh
		elif node is CPUParticles3D:
			mesh = node.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var material: Material = node.material_override
			if material == null and node is MeshInstance3D:
				material = node.get_active_material(i)
			if material == null:
				material = mesh.surface_get_material(i)
			var layout := str(mesh.surface_get_format(i)) if mesh is ArrayMesh else mesh.get_class()
			out["%s %s %s %s" % [node.get_class(), layout, _material_key(material), node.cast_shadow]] = true
	return out


func _material_key(material: Material) -> String:
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		return shader.resource_path if not shader.resource_path.is_empty() else str(shader.get_instance_id())
	if material is BaseMaterial3D:
		var m := material as BaseMaterial3D
		return "standard %s" % str([m.shading_mode, m.transparency, m.cull_mode, m.vertex_color_use_as_albedo, m.emission_enabled,
			m.albedo_texture != null, m.normal_enabled, m.roughness_texture != null, m.metallic_texture != null, m.uv1_triplanar])
	return "none"
