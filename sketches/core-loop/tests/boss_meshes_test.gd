# smoke: timeout=120s fixed-fps=60
extends SceneTree
# guards: src/presentation/bake_warm.gd src/presentation/first_meshes.gd tools/boss_meshes.gd assets/generated/boss_meshes_waking.tres
# What a boss's arena adds is asked of the driver while the park before it loads, or the entrance waits for all of it.
# A look that is new in the arena: godot --headless --path . --script res://tools/boss_meshes.gd -- --table=park
# Planted: bake_warm.gd without its "boss_meshes" step -> FAIL on "the park before a boss asks for all of it".

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
const Meshes := preload("res://tools/first_meshes.gd")
const T := preload("res://tests/support/t.gd")
const WORLD := 2
const SETTLES := 90
## So much of an arena may be newer than the file before somebody has to write it again.
const MAY_MISS := 0.25

var _t := T.new("boss_meshes_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded")


func _run() -> void:
	seed(1)
	var game := Game.new()
	game.test_mode = true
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
	warm.queue_stage_extras(WORLD, "", kind)
	_t.eq("the park before a boss asks for all of it", _asked(warm), file.surfaces.size())
	warm.queue_stage_extras(WORLD, "", kind)
	_t.eq("and only once", _asked(warm), file.surfaces.size())
	warm.free()
	game.flow.enter_stage(last, Vector3.ZERO, false)
	for i in SETTLES:
		await process_frame
	var known := Meshes.new()
	known.take_views(root)
	for i in file.surfaces.size():
		known.know(file.materials[i], file.surfaces[i].format)
	var arena := Meshes.new()
	arena.skip(known)
	game.flow.enter_boss(Vector3.ZERO)
	for i in SETTLES:
		await process_frame
	arena.take_views(root)
	var missed: int = arena.file.surfaces.size()
	_t.check("the file still knows the arena", missed <= file.surfaces.size() * MAY_MISS, "%d looks are not in it, it has %d. Run tools/boss_meshes.gd" % [missed, file.surfaces.size()])
	quit(_t.verdict())


# Runs the steps of the file and no others, and says how many meshes the driver was asked for.
func _asked(warm: BakeWarm) -> int:
	var mine := func(step: Dictionary) -> bool: return String(step.kind).begins_with("boss_mesh")
	while warm._extra_queue.any(mine):
		var at := warm._extra_queue.find_custom(mine)
		warm._step_extra(warm._extra_queue.pop_at(at))
	return warm._asked_meshes.size()


@warning_ignore_restore("return_value_discarded")
