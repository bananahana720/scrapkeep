extends RefCounted

# A wide flat pad and the real ball on it, for the tests of the wedge rescue. light() has the ball alone and steps the
# rescue itself, boot() has the running game round it, with the pad high over its ground. Every place is given from the
# middle of the pad, -z is ahead.

const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RESCUE := "res://src/core/wedge_rescue.gd"
const PAD := Vector3(160.0, 2.0, 160.0)
const PAD_UP := 60.0
const REST := Vector3(0.0, Tuning.RADIUS + 0.02, 0.0)
const AHEAD := Vector2(0.0, 1.0)
const RIGHT := Vector2(1.0, 0.0)
const LEFT := Vector2(-1.0, 0.0)
const BACK := Vector2(0.0, -1.0)
# Further than the ball rolls in a tick here: it was put there.
const PUT_M := 2.0


class Run:
	var hp := 100.0
	var stage := 1


class Flow:
	var in_arena := false

	func ride_carrying() -> bool:
		return false

	func start_pick_open() -> bool:
		return false


# What the park says about a place, for the light rig.
class World:
	extends Node

	var pushes := false
	var harms := false

	func carries_at(_at: Vector3) -> bool:
		return false

	func pushes_at(_at: Vector3) -> bool:
		return pushes

	func harms_at(_at: Vector3) -> bool:
		return harms


class Holder:
	extends Node3D

	var world := World.new()


class Ctx:
	var player
	var run := Run.new()
	var flow := Flow.new()
	var root
	var screen_busy
	var spawner


var game
var player
var ctx
var source := Intent.Scripted.new()
var pad := Vector3.ZERO
# The rescue under test. The running game asks its own.
var rescue:
	set(value):
		rescue = value
		if game != null:
			game.flow.wedged = value
var _tree: SceneTree
var _holder: Node
var _bodies: Array[Node] = []


# The rescue with lines of it changed: [[from, to], ...]. A line that is not there any more is an error.
static func planted(changes: Array) -> Object:
	var text := (load(RESCUE) as GDScript).source_code
	for change: Array in changes:
		if text.count(change[0]) != 1:
			push_error("wedge_rig: %d times in the rescue: %s" % [text.count(change[0]), change[0]])
		text = text.replace(change[0], change[1])
	var script := GDScript.new()
	script.source_code = text
	script.reload()
	return script.new()


func _init(tree: SceneTree) -> void:
	_tree = tree


func light() -> void:
	_holder = Holder.new()
	_tree.root.add_child(_holder)
	_holder.add_child(_holder.world)
	var events := GameEvents.new()
	_holder.add_child(events)
	player = PlayerBall.new()
	_holder.add_child(player)
	player.setup(Tuning.new(), events, REST)
	player.fit_class(ClassDef.all()[0])
	player.source = source
	ctx = Ctx.new()
	ctx.player = player
	ctx.root = _holder
	_box(PAD, Transform3D(Basis.IDENTITY, Vector3.DOWN * PAD.y * 0.5))


func boot(arena := false) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	_holder = game
	_tree.root.add_child(game)
	while game.flow == null:
		await _tree.physics_frame
	ctx = game.ctx
	player = game.player
	player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	ctx.calm = true
	game.run.set_max_hp(99999.0)
	if arena:
		game.flow.enter_boss(Vector3.ZERO)
	await wait(0.5)
	pad = (player.ball_position() if arena else ctx.terrain.spawn_point(1)) + Vector3.UP * PAD_UP
	_box(PAD, Transform3D(Basis.IDENTITY, pad + Vector3.DOWN * PAD.y * 0.5))


func free_all() -> void:
	_holder.free()
	game = null


func box(size: Vector3, lies: Transform3D, body := StaticBody3D.new()) -> StaticBody3D:
	_box(size, Transform3D(lies.basis, pad + lies.origin), body)
	_bodies.append(body)
	return body


func _box(size: Vector3, lies: Transform3D, body := StaticBody3D.new()) -> StaticBody3D:
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	# In its place before it is there: a body that may move would sweep over the pad to it.
	body.transform = lies
	_holder.add_child(body)
	return body


func clear() -> void:
	source.hold = {}
	source.press = {}
	lift()


# Takes away what stands on the pad.
func lift() -> void:
	for body in _bodies:
		if is_instance_valid(body):
			body.free()
	_bodies.clear()


func at() -> Vector3:
	return player.ball_position() - pad


func put(to: Vector3, velocity := Vector3.ZERO) -> void:
	player.reset_to(pad + to, velocity)


func tick() -> void:
	await _tree.physics_frame
	if game == null and rescue != null and not _tree.paused:
		rescue.step(1.0 / Engine.physics_ticks_per_second, ctx)


func wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await tick()


# Holds a way for so long and stops early when the ball is put somewhere else. Returns where it was put, INF if it was not.
# `every` is called on each tick.
func push(way: Vector2, seconds: float, keys := {}, every := Callable()) -> Vector3:
	source.hold = {"move": way}.merged(keys)
	var was := at()
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if every.is_valid():
			every.call()
		await tick()
		var now := at()
		if now.distance_to(was) > PUT_M:
			source.hold = {}
			return now
		was = now
	source.hold = {}
	return Vector3.INF


# A deck that comes down to the pad ahead at 8 degrees: the ball runs under it until floor and deck hold it.
func low_deck() -> void:
	var lies := Basis(Vector3.RIGHT, -deg_to_rad(8.0))
	box(Vector3(12.0, 0.6, 16.0), Transform3D(lies, Vector3(0.0, 0.0, -24.0) + lies * Vector3(0.0, 0.3, 8.0)))


# Two walls that meet ahead at 16 degrees and lean over the ball.
func closing_corner() -> void:
	for side: float in [-1.0, 1.0]:
		var lies := Basis(Vector3.UP, deg_to_rad(8.0) * side) * Basis(Vector3.BACK, deg_to_rad(30.0) * side)
		box(Vector3(0.6, 8.0, 16.0), Transform3D(lies, Vector3(0.0, 0.0, -24.0) + lies * Vector3(side * 0.3, 0.0, 8.0)))


# A gap between two sides that lean apart: the ball hangs between them, off the ground, and can creep a little way ahead
# and back. `ends` puts the wall across each end, a body that stays or one that may move.
const GAP := Vector3(0.0, 3.0, -14.0)
const GAP_ENDS := 2.6

func gap(ends := Callable()) -> void:
	if not ends.is_valid():
		ends = box
	for side: float in [-1.0, 1.0]:
		var lies := Basis(Vector3.BACK, -deg_to_rad(12.0) * side)
		box(Vector3(0.6, 7.0, 8.0), Transform3D(lies, GAP + lies * Vector3(side * (Tuning.RADIUS + 0.3), 0.0, 0.0)))
		ends.call(Vector3(8.0, 9.0, 0.6), Transform3D(Basis.IDENTITY, GAP + Vector3(0.0, 0.0, side * GAP_ENDS)))


# Rolls over the pad and is set down in the gap, in steps no longer than a ball can roll in a tick.
func into_gap() -> void:
	put(REST, Vector3.FORWARD * 8.0)
	await push(AHEAD, 0.4)
	while at().distance_to(GAP) > 0.1:
		put(at().move_toward(GAP, 2.0))
		await tick()
	await wait(0.5)


# Rolls the ball from the middle of the pad into what stands ahead, until it goes no further.
func roll_in(from := REST) -> Vector3:
	if game != null:
		game.camera.snap(Vector3.FORWARD)
	put(from, Vector3.FORWARD * 15.0)
	await push(AHEAD, 1.2)
	return at()


# What a player does who is stuck: ahead, then back. Longer than the rescue waits, all in all.
func struggle(keys := {}, every := Callable()) -> Vector3:
	var to: Vector3 = await push(AHEAD, 2.2, keys, every)
	return to if to.is_finite() else await push(BACK, 2.6, keys, every)
