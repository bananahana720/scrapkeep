# smoke: timeout=120s fixed-fps=60
extends SceneTree
# guards: src/presentation/bake_warm.gd src/presentation/first_meshes.gd tools/boss_meshes.gd assets/generated/boss_meshes_waking.tres
# What a boss's arena adds is asked of the driver while the park before it loads, or the entrance waits for all of it.
# A look that is new in the arena: godot --headless --path . --script res://tools/boss_meshes.gd
# Planted: bake_warm.gd without its "boss_meshes" row -> FAIL on "the park before a boss asks for it once".
# Planted: bake_warm.gd without its "boss_paints" steps -> FAIL on "every paint is read before the first mesh is asked for".

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
const Meshes := preload("res://tools/first_meshes.gd")
const T := preload("res://tests/support/t.gd")
const WORLD := 2
const SETTLES := 90
## Pictures the park's warm may take to reach the last mesh, one step each.
const STEPS := 2000
## So much of an arena may be newer than the file before somebody has to write it again.
const MAY_MISS := 0.25

var _t := T.new("boss_meshes_test")


## Stands in for the file and notes how many paints were read when the first mesh was asked for.
class Noted extends FirstMeshes:
	var read := {}
	var read_before := -1
	var asked := 0

	func read_paint(at: int) -> void:
		read[at] = true

	func ask(at: int) -> RID:
		if asked == 0:
			read_before = read.size()
		asked += 1
		return super.ask(at)


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access")


func _run() -> void:
	seed(1)
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	Harness.boot(game)
	for world: int in game.ctx.stages.worlds():
		var row: Dictionary = game.flow.boss_row(world)
		if row.get("built", false):
			var path := FirstMeshes.of_boss(String(row.kind))
			_t.check("the arena of world %d has its file" % world, ResourceLoader.exists(path))
	var last: int = game.ctx.stages.last_of(WORLD)
	var kind := String(game.flow.boss_row(WORLD).kind)
	var file: FirstMeshes = load(FirstMeshes.of_boss(kind))
	_t.check("each kind of mesh has its material", file.surfaces.size() > 0 and file.surfaces.size() == file.materials.size())
	var warm := BakeWarm.new()
	root.add_child(warm)
	warm.set_process(false)
	warm.queue_stage_extras(WORLD)
	var step := "boss_meshes:" + FirstMeshes.of_boss(kind)
	_t.check("a park without a boss does not ask for it", step not in warm.extra_queue_tags())
	warm.queue_stage_extras(WORLD, "", kind)
	warm.queue_stage_extras(WORLD, "", kind)
	_t.eq("the park before a boss asks for it once", warm.extra_queue_tags().count(step), 1)
	for i in file.surfaces.size():
		var mesh := file.ask(i)
		_t.check("mesh %d of it stands" % i, RenderingServer.mesh_get_surface_count(mesh) == 1)
		RenderingServer.free_rid(mesh)
	var noted := Noted.new()
	noted.materials = file.materials
	noted.surfaces = file.surfaces
	noted.take_over_path(FirstMeshes.of_boss(kind))
	var frames := 0
	while noted.asked < file.surfaces.size() and frames < STEPS:
		await process_frame
		frames += 1
	_t.eq("the park asks for every mesh", noted.asked, file.surfaces.size())
	_t.eq("every paint is read before the first mesh is asked for", noted.read_before, file.surfaces.size())
	warm.free()
	game.flow.enter_stage(last, Vector3.ZERO, false)
	for i in SETTLES:
		await process_frame
	var known := Meshes.new()
	known.take_views(root)
	for i in file.surfaces.size():
		known.know(file.materials[i], file.surfaces[i].format)
	var arena := Meshes.new()
	arena.skip(known.kinds())
	game.flow.enter_boss(Vector3.ZERO)
	for i in SETTLES:
		await process_frame
	arena.take_views(root)
	var missed: int = arena.file.surfaces.size()
	_t.check("the file still knows the arena", missed <= file.surfaces.size() * MAY_MISS, "%d looks are not in it, it has %d. Run tools/boss_meshes.gd" % [missed, file.surfaces.size()])
	quit(_t.verdict())
