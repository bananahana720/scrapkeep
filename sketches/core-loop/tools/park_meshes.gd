extends "res://tools/crowd_cost.gd"
# Writes res://assets/generated/park_meshes_<map>.tres for every park of a run: one triangle for each kind of mesh and
# material that the park, what is made ready for its fights, and its hordes draw, and that nothing before it drew.
# BakeWarm asks the driver for them while the park before is played. The parks are played in the order of a run.
# godot --headless --fixed-fps 90 --path . --script res://tools/park_meshes.gd -- --seconds=60
# Give it a save folder of its own.

const Meshes := preload("res://tools/first_meshes.gd")
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const ON: Array[int] = [Rhythm.Phase.HORDE, Rhythm.Phase.FADE]
# The nearest machine falls every so many seconds.
const FALL_S := 1.5
const FALL_NEAR_M := 60.0
# Given up after so many times --seconds.
const PATIENCE := 6.0
const SWEEP_PICTURES := 30
const WARM_PICTURES := 6000

var _looks: Meshes
var _hung_up: Array[WeakRef] = []
var _pictures := 0
var _hands := Intent.Scripted.new()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration", "integer_division")
func _run() -> void:
	await _start()
	var before := Meshes.new()
	_know(before, load(Meshes.OUT))
	for row: Dictionary in _game.ctx.stages.DEFS:
		_looks = Meshes.new()
		_looks.skip(before.kinds())
		await _play(int(row.stage), _seconds)
		_looks.save(FirstMeshes.of_park(String(row.map)))
		before.skip(_looks.kinds())
	_looks = null
	_game.free()
	quit()


func _start() -> void:
	seed(1)
	BakeWarm.play_as_drawn()
	node_added.connect(_on_hung_up)
	process_frame.connect(_look)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = _hands


static func _know(to: Meshes, list: FirstMeshes) -> void:
	for i in list.surfaces.size():
		to.know(list.materials[i], list.surfaces[i].format)


# The park is entered, all is made ready for it, and then its hordes come for so many seconds.
func _play(stage: int, seconds: float) -> void:
	_game.ctx.calm = true
	if stage == 1:
		_game.flow.press_start()
		_game.flow.choose_class(0)
	else:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
	_game.run.set_max_hp(999999.0)
	while not _game.ctx.terrain.is_ready(stage):
		await physics_frame
	_game.world.director.paused = true
	var warm = _game.get_node("BakeWarm")
	var waited := 0
	while waited < SETTLE_TICKS or (not warm.is_warmed() and waited < WARM_PICTURES):
		await process_frame
		waited += 1
	if not warm.is_warmed():
		printerr("park_meshes: park %d was not made ready" % stage)
	_game.world.director.paused = false
	_game.ctx.calm = false
	await _hordes(seconds)


func _hordes(seconds: float) -> void:
	var home: Vector3 = _game.player.ball_position()
	var director = _game.world.director
	var hz := Engine.physics_ticks_per_second
	var counted := 0
	var falls := 0.0
	var i := 0
	while counted < seconds * hz and i < seconds * hz * PATIENCE:
		director.rhythm.heat = 0.0
		director.rhythm.spent = false
		if director.rhythm.phase == Rhythm.Phase.BUILD:
			director.call_horde(Vector2(home.x, home.z) + Vector2.UP * FALL_NEAR_M)
		await _one_tick(_hands, home, i)
		i += 1
		falls += 1.0 / hz
		if falls >= FALL_S and _beat_one():
			falls = 0.0
		if director.rhythm.phase in ON:
			counted += 1


func _beat_one() -> bool:
	var ball: Vector3 = _game.player.ball_position()
	var nearest: Node3D = null
	for enemy: Node3D in get_nodes_in_group("enemy"):
		if int(enemy.get_meta("pack_seq", -1)) < 0 or enemy.is_queued_for_deletion() or enemy.is_dead():
			continue
		var gap := enemy.global_position.distance_to(ball)
		if gap < FALL_NEAR_M and (nearest == null or gap < nearest.global_position.distance_to(ball)):
			nearest = enemy
	if nearest == null:
		return false
	nearest.take_damage(1.0e6)
	return true


func _on_hung_up(node: Node) -> void:
	if node is GeometryInstance3D:
		_hung_up.append(weakref(node))


# What was hung up since the last picture, dressed by now. All of it again now and then: some change their paint later.
func _look() -> void:
	if _looks == null or not is_instance_valid(_game):
		_hung_up.clear()
		return
	_pictures += 1
	for ref in _hung_up:
		var view: GeometryInstance3D = ref.get_ref()
		if view != null:
			_looks.take_view(view)
	_hung_up.clear()
	if _pictures % SWEEP_PICTURES == 0:
		if _pictures % (SWEEP_PICTURES * 10) == 0:
			_looks.look_again()
		_looks.take_views(root)
