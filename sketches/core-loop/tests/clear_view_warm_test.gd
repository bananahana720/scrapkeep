extends SceneTree
# smoke: fixed-fps=60
# Loading draws every machine once with the paint that lets the ball show through, so nothing is compiled when one
# first opens in a fight. Drawn, it counts the new pipelines; headless there are none, and it compares the looks
# (drawn, the engine gives its text only at the end of the picture, too late for that).
# Plant: -- --plant=cold (the warm-up leaves the open look out).

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const COUNTS := {"mesh": Performance.PIPELINE_COMPILATIONS_MESH, "surface": Performance.PIPELINE_COMPILATIONS_SURFACE,
	"draw": Performance.PIPELINE_COMPILATIONS_DRAW}

var _t := T.new("clear_view_warm_test")


class Ground:
	func height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Node3D.new()
	stage.add_child(target)
	var view := Camera3D.new()
	stage.add_child(view)
	view.position = Vector3(0, 3, 14)
	view.make_current()
	stage.add_child(DirectionalLight3D.new())
	var kinds := []
	for world: int in BakeWarm.WORLD_KITS:
		for kit: Script in BakeWarm.WORLD_KITS[world]:
			kinds.append(BakeWarm.kind_of(kit))
	for row: Dictionary in ParkDefs.DEFS:
		for boss: String in ParkMachines.BOSS_SENDS:
			kinds.append_array(ParkMachines.kinds(row, ParkDefs, boss))
	kinds = kinds.reduce(func(all, kind): return all if kind in all else all + [kind], [])
	var warm := {}
	for kind: String in kinds:
		var holder := BakeWarm.spawn_view(BakeWarm.kit_of(kind), stage, target, Ground.new(), kind)
		await _draw(2)
		BakeWarm.glow_warm(holder)
		if not T.plant_active("--plant=cold"):
			BakeWarm.open_warm(holder)
		await _draw(2)
		for copy: GeometryInstance3D in holder.find_children("*Open", "GeometryInstance3D", true, false):
			for look in _looks(copy):
				warm[look] = true
		holder.free()
	var fresh := []
	var cold := []
	for kind: String in kinds:
		var holder := BakeWarm.spawn_view(BakeWarm.kit_of(kind), stage, target, Ground.new(), kind)
		holder.position = Vector3.ZERO
		var body := holder.get_child(0) as Enemy
		await _draw(12)
		for look: String in _open_looks(body):
			if not warm.has(look):
				fresh.append("%s: %s" % [body.kind, look])
		var before := _counts()
		var cover := Cover.new()
		for i in 6:
			cover.present([body], view.global_position, Vector3(0, 0, -4), 1.05)
			await _draw(1)
		var after := _counts()
		for what: String in COUNTS:
			if after[what] > before[what]:
				cold.append("%s: %d %s" % [body.kind, after[what] - before[what], what])
		cover.clear()
		holder.free()
	if AppShell.headless():
		_t.check("Loading has shown every open look of %d kinds" % kinds.size(), not warm.is_empty() and fresh.is_empty(), "; ".join(fresh.slice(0, 5)))
		print("headless: new pipelines are not counted")
	else:
		print("pipelines so far: %s" % _counts())
		_t.check("No new pipeline when a machine first opens", cold.is_empty(), "; ".join(cold))
	quit(_t.verdict())


func _draw(pictures: int) -> void:
	for i in pictures:
		await process_frame


func _counts() -> Dictionary:
	var out := {}
	for what: String in COUNTS:
		out[what] = int(Performance.get_monitor(COUNTS[what]))
	return out


# What a part would wear if it opened now.
func _open_looks(body: Enemy) -> Array:
	var own := body.find_children("*", "GeometryInstance3D", true, false)
	Cover.stand_open(body.hull_parts())
	var out := []
	for copy: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		if copy not in own:
			out.append_array(_looks(copy))
			copy.free()
	return out


# The mesh's layout and the shaders of each pass over it: what a pipeline is made for.
func _looks(copy: GeometryInstance3D) -> Array:
	var out := []
	var mesh: Mesh = copy.multimesh.mesh if copy is MultiMeshInstance3D else (copy as MeshInstance3D).mesh
	for i in mesh.get_surface_count():
		var paint: Material = copy.material_override if copy.material_override != null else (null if copy is MultiMeshInstance3D else copy.get_surface_override_material(i))
		var shaders := []
		while paint is ShaderMaterial:
			shaders.append(paint.shader.get_instance_id())
			paint = paint.next_pass
		if not shaders.is_empty():
			out.append("%s layout %d shaders %s" % ["many" if copy is MultiMeshInstance3D else "one", (mesh as ArrayMesh).surface_get_format(i) if mesh is ArrayMesh else -1, shaders])
	return out
