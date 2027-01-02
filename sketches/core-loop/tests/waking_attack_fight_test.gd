extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")

# A big hit is two fifths of the 160 health a player usually has by this fight. An ordinary one costs a share of it, and the
# first blows are ordinary.
const BIG_HIT := 64.0

var t := T.new("waking_attack_fight_test")
var hits := []
var tells := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var boss = Harness.module(game, 2)
	var player = game.ctx.player
	var top: Vector3 = Vector3.UP * 27 + boss.arena_center()
	t.check("bank on all four levels", boss.floor_bodies().values().all(func(b): return b.has_node("RimBank")) and boss.pad.has_node("RimBank"))
	player.reset_to(top + Vector3(33.8, 2.6, 0), Vector3.FORWARD * 28.0)
	var carved := 0
	for i in 70:
		await physics_frame
		if player.state.carving:
			carved += 1
	t.check("real ball carves the rim", carved > 0)
	game.events.player_hit.connect(func(amount: float, source: String): hits.append([source, amount, boss.clock]))
	game.events.boss_attack_telegraphed.connect(func(id: String, seconds: float): tells.append([id, seconds, boss.clock]))
	game.run.armor_mode = false
	player.reset_to(top + Vector3(0, 1, -18), Vector3.ZERO)
	for tick in Engine.physics_ticks_per_second * 7:
		await physics_frame
	t.eq("no timed drop", boss.phase, 1)
	boss.jump_to_phase(2)
	player.reset_to(top + Vector3(0, -8, -18), Vector3.ZERO)
	for tick in Engine.physics_ticks_per_second * 2:
		await physics_frame
	for i in [0, 2]:
		for hit in 2:
			boss.floors.strike(boss.floors.target(i), true, 0)
	# Three blows are its whole health, and a fight stands still once the ball is dead.
	for tick in Engine.physics_ticks_per_second * 14:
		game.run.hp = game.run.max_hp
		await physics_frame
	for kind in ["waking_bite", "waking_fall"]:
		var struck := hits.filter(func(h): return h[0] == kind)
		if not t.check("a parked ball takes a %s" % kind, not struck.is_empty(), str(hits)):
			continue
		var told := tells.filter(func(tell): return tell[0] == kind and tell[2] < struck[0][2])
		t.near("the mark of a %s stands for its full time" % kind, struck[0][2] - told[-1][2], Floors.TEETH_WARN if kind == "waking_bite" else Floors.SLAB_WARN, 0.02)
		t.near("an ordinary %s costs its share of two fifths of the usual full health" % kind, struck[0][1], BIG_HIT * BigBlow.cost("waking", false), 0.01)
	var close := INF
	for i in range(1, hits.size()):
		close = minf(close, hits[i][2] - hits[i - 1][2])
	t.check("two blows never land on top of each other", close >= 0.79, "%.2f s apart" % close)
	hits.clear()
	game.run.armor_mode = true
	game.run.mass = 800.0
	boss.jump_to_phase(3)
	game.run.hp = game.run.max_hp
	player.reset_to(boss.arena_center() + Vector3.UP * 10 + Vector3.RIGHT * 18, Vector3.ZERO)
	var before: float = game.run.metrics["hull_damage"]
	for tick in Engine.physics_ticks_per_second * 7:
		await physics_frame
		if hits.size() >= 1:
			break
	t.check("broom catches an idle ball on its first pass", hits.size() >= 1 and hits[0][0] == "waking_broom", str(hits))
	if hits.size() >= 1:
		t.near("armour halves the marked hit", game.run.metrics["hull_damage"] - before, BIG_HIT * BigBlow.cost("waking", false) * 0.5, 0.01)
	game.free()
	quit(t.verdict())
