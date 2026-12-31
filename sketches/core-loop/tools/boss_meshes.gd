extends SceneTree

# Writes res://assets/generated/boss_meshes_<kind>.tres: one triangle for each kind of mesh and material that a boss's
# arena brings and the park before it does not have. BakeWarm asks the driver for them while that park loads.
# godot --headless --path . --script res://tools/boss_meshes.gd -- --table=park

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Meshes := preload("res://tools/first_meshes.gd")
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
# What an arena adds in its first moments, like its lamps and its machines, belongs to it.
const SETTLES := 90

var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	Harness.boot(_game)
	for world: int in _game.ctx.stages.worlds():
		var row: Dictionary = _game.flow.boss_row(world)
		if not row.get("built", false):
			continue
		_game.flow.enter_stage(_game.ctx.stages.last_of(world), Vector3.ZERO, false)
		for i in SETTLES:
			await process_frame
		var before := Meshes.new()
		before.take_views(root)
		var arena := Meshes.new()
		arena.skip(before)
		_game.flow.enter_boss(Vector3.ZERO)
		for i in SETTLES:
			await process_frame
			if i % 30 == 0:
				arena.take_views(root)
		arena.take_views(root)
		arena.save(FirstMeshes.of_boss(String(row.kind)))
	quit()
