@warning_ignore_start("return_value_discarded")
extends SceneTree
# guards: src/world/events/natural.gd _planned prewarm _forget_gone_parks
# The plan of a park's ground events goes with its park.
# - Going back and forth between two parks keeps no plan of a park that was gone at the change before.
# - The park that is played keeps its plan, and gets the same one again.
# - A plan made ahead for the next park outlives the forgetting and is the one that park gets.

const Natural := preload("res://src/world/events/natural.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")

const ROUNDS := 2
const FRAMES_MAX := 120


class Table:
	const DEFS := [{"map": "park_dam", "stage": 1, "world": 1}, {"map": "park_flume", "stage": 2, "world": 1}]


class Context:
	extends RefCounted
	var root: Node


class World:
	extends Node3D
	var terrain: Terrain
	var ctx := Context.new()
	var events: RefCounted = null
	var presentation: Node = null


var _t := T.new("event_plans_let_go_test")
var _w: World
var _handler: Natural
var _gone_before: Array[int] = []
# The game's own table, not a copy.
var _plans: Dictionary = Natural._plans


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Parks are built and freed in the call, so that no frame count decides the result.
	var ticks_before := SimClock.ticks
	SimClock.ticks = true
	_w = World.new()
	root.add_child(_w)
	_w.ctx.root = _w
	var camera := Camera3D.new()
	_w.add_child(camera)
	camera.current = true
	_w.terrain = Terrain.new(Table)
	@warning_ignore("missing_await")
	_w.terrain.build(_w)
	await _enter(1)
	_w.terrain.prepare(2)
	var next_key := _w.terrain.geometry_root(2).get_instance_id()
	var ahead: Dictionary = Natural.prewarm(_w.terrain, 2)
	_t.eq("a plan is made ahead for the next park", ahead, {"key": next_key, "status": "worker_started"})
	Natural.settle_plans()
	var made_ahead: Dictionary = _plans[next_key].plan
	for turn in ROUNDS:
		await _enter(2)
		_t.check("round %d: park 2 uses the plan made ahead" % turn, is_same(_plan_of(next_key), made_ahead))
		await _enter(1)
		_t.check("round %d: the plan made ahead outlives the forgetting" % turn, is_same(_plan_of(next_key), made_ahead))
	_leave()
	Natural.release_plans()
	_w.free()
	Terrain.reset_for_tests()
	ParkTerrain.reset_for_tests()
	SimClock.ticks = ticks_before
	quit(_t.verdict())


func _plan_of(key: int) -> Dictionary:
	var entry: Dictionary = _plans.get(key, {})
	return entry.get("plan", {})


func _enter(stage: int) -> void:
	_leave()
	var left_key := _w.terrain.geometry_root(_w.terrain.stage).get_instance_id()
	_w.terrain.use(stage)
	_start_events()
	var key := _w.terrain.geometry_root(stage).get_instance_id()
	var planned := _plan_of(key)
	_leave()
	_start_events()
	_t.check("park %d keeps its plan while it is played" % stage, not planned.is_empty() and is_same(_plan_of(key), planned))
	# Park 2 stays built as the next park while park 1 is played, so only park 1 goes.
	if stage == 2:
		for frame in FRAMES_MAX:
			if not is_instance_id_valid(left_key):
				break
			await process_frame
		_t.check("the park that was left is gone", not is_instance_id_valid(left_key))
	var gone: Array[int] = []
	for old: int in _plans:
		if not is_instance_id_valid(old):
			gone.append(old)
	var stale := gone.filter(func(old: int) -> bool: return old in _gone_before)
	_t.check("park %d: no plan of a park that was gone at the change before" % stage, stale.is_empty(),
		"%d of %d plans" % [stale.size(), _plans.size()])
	_gone_before = gone


func _start_events() -> void:
	_handler = Natural.new()
	_w.add_child(_handler)
	_handler.setup(_w)


func _leave() -> void:
	if _handler == null:
		return
	_handler.release()
	_handler.free()
	_handler = null
