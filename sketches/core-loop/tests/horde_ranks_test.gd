extends SceneTree

const T := preload("res://tests/support/t.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

var _t := T.new("horde_ranks_test")


class Flat:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Target:
	func ball_position() -> Vector3:
		return Vector3.UP

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _approach(hz, false)
		await _approach(hz, true)
		_incoming(hz)
		_converging(hz)
	Engine.physics_ticks_per_second = hz_before
	quit(_t.verdict())


func _approach(hz: int, crowded: bool) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(48.0, 1.0, 48.0)
	collider.shape = slab
	ground.add_child(collider)
	ground.position.y = -0.5
	stage.add_child(ground)
	var target := Target.new()
	var pair: Array[Chaser] = []
	for x in [-1.55, 1.55]:
		var actor := Chaser.new()
		actor.setup(target, Flat.new(), stage, func(): return true, 1.0)
		actor.position = Vector3(x, 1.5, -20.0)
		stage.add_child(actor)
		actor.set_lod_horde_context(1, crowded)
		pair.append(actor)
	for tick in roundi(hz * 1.3):
		await physics_frame
	pair.sort_custom(func(a, b): return a.position.z > b.position.z)
	var lead := pair.front() as Chaser
	var rear := pair.back() as Chaser
	var gap := lead.position - rear.position
	if crowded:
		_t.check("Second rank runs behind a shoulder at %d Hz" % hz,
			gap.z > 1.6 and gap.z < 3.0 and absf(gap.x) > 0.5 and absf(gap.x) < 1.6, str(gap))
		var before := rear.position
		lead.free()
		for tick in roundi(hz * 0.4):
			await physics_frame
		var advance := rear.position.z - before.z
		_t.check("Runner fills a broken front at %d Hz" % hz,
			advance > 1.6 and advance < Chaser.SPEED * 0.45, str(advance))
	else:
		_t.near("An ordinary pair stays abreast at %d Hz" % hz, gap.z, 0.0, 0.15)
		_t.check("Both close at normal pace at %d Hz" % hz, rear.position.z > -14.1, str(rear.position))
	stage.free()
	AttackBudget.reset_tree(self)


func _incoming(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var pair: Array[Chaser] = []
	var terrain := Flat.new()
	var live := func(): return true
	for x in [-1.55, 1.55]:
		var actor := Chaser.new()
		actor.setup(target, terrain, stage, live, 1.0)
		actor.position = Vector3(x, 1.5, -26.0)
		stage.add_child(actor)
		actor.set_lod_tier(Enemy.LodTier.FAR)
		actor.set_lod_horde_context(42, true)
		pair.append(actor)
	var tick := Engine.get_physics_frames()
	for i in roundi(hz * 1.3):
		tick += 1
		Enemy.step_lod_batch_fast(pair, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	pair.sort_custom(func(a, b): return a.position.z > b.position.z)
	var gap := pair[0].position - pair[1].position
	_t.check("Incoming proxies form ranks before the clash at %d Hz" % hz,
		gap.z > 1.6 and gap.z < 3.0 and absf(gap.x) > 0.5 and absf(gap.x) < 1.6, str(gap))
	var leader: Chaser = pair.pop_front()
	leader.free()
	var before := pair[0].position
	for i in roundi(hz * 0.5):
		tick += 1
		Enemy.step_lod_batch_fast(pair, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	_t.check("A lone incoming runner resumes pursuit at %d Hz" % hz,
		pair[0].position.z - before.z > 1.9 and pair[0].velocity.z > 4.4, str(pair[0].velocity))
	stage.free()
	AttackBudget.reset_tree(self)


func _converging(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var target := Target.new()
	var terrain := Flat.new()
	var live := func(): return true
	var front: Array[Chaser] = []
	for i in 4:
		var actor := Chaser.new()
		actor.setup(target, terrain, stage, live, 1.0)
		actor.position = Vector3(0.0, 1.5, -26.0)
		stage.add_child(actor)
		if actor.lod_slot_id() % 2 != 0:
			actor.free()
			continue
		actor.set_lod_tier(Enemy.LodTier.FAR)
		actor.set_lod_horde_context(42, true)
		front.append(actor)
	var tick := Engine.get_physics_frames()
	for i in hz:
		tick += 1
		Enemy.step_lod_batch_fast(front, 1.0 / hz, tick, true, target, target.ball_position(), live, true, true, terrain)
	var gap := absf(front[0].position.x - front[1].position.x)
	_t.check("Two converging leads open separate paths at %d Hz" % hz, gap > 2.1 and gap < 3.6, str(gap))
	for actor in front:
		_t.check("Each lead keeps closing at %d Hz" % hz, actor.position.z > -22.5 and actor.position.z <= -21.49,
			str(actor.position))
	stage.free()
	AttackBudget.reset_tree(self)
