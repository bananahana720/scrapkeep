extends SceneTree
# smoke: solo fixed-fps=90

const T := preload("res://tests/support/t.gd")
const Fight := preload("res://src/combat/caisson_fight.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

var t := T.new("caisson_fight_test")
var game
var player
var warden
var fight
var knocks := []
var clock := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var locks := StageLocks.active
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(4):
			break
	warden = game.flow.warden
	fight = warden.mount_driver.caisson
	game.events.caisson_knock.connect(func(at: Vector3, speed: float): knocks.append([clock, at, speed]))
	var rate := Engine.physics_ticks_per_second
	if t.check("the park uses the caisson", fight != null):
		_deck(0, 0)
		t.eq("three strings of twelve light pairs", fight.rig.find_children("RunLamp*", "Node3D", false, false).size(), 72)
		for hz in [60, 90, 120]:
			Engine.physics_ticks_per_second = hz
			await _knock(hz)
		Engine.physics_ticks_per_second = rate
		var roof := Vector3(-43.36, -80.9, 357.64)
		t.check("a missed launch points off the roof", fight.approach(0, roof).distance_to(fight.centre) < fight.mouth(0).distance_to(fight.centre))
		t.eq("from the bowl the marker stays at the entrance", fight.approach(0, fight.centre), fight.mouth(0))
		await _wrong_tube()
		await _fall(false)
		await _fall(true)
		await _still_hit()
		await _relay()
		_roof_limits()
	StageLocks.active = locks
	quit(t.verdict())


func _knock(hz: int) -> void:
	fight.lose(4)
	knocks.clear()
	var centre: Vector3 = fight.centre
	player.reset_to(centre + Vector3(0, 4, -13), Vector3.BACK * 16)
	for tick in 2 * hz:
		clock = float(tick) / hz
		await physics_frame
		if knocks.size() == 3:
			break
	if not t.check("%d Hz: one knock, two answers" % hz, knocks.size() == 3, str(knocks)):
		return
	var mouth: Vector3 = fight.mouth(fight.lit)
	t.check("%d Hz: the echo comes from the lit mouth" % hz,
		knocks[0][1] == centre and knocks[1][1] == mouth and knocks[2][1] == mouth)
	t.near("silence before the answer", knocks[1][0] - knocks[0][0], Fight.ANSWER, 2.0 / hz)
	t.near("one extra knock", knocks[2][0] - knocks[1][0], Fight.ECHO, 2.0 / hz)
	t.check("the dust lasts until the slab lands", not fight.rig.falls.is_empty())
	player.reset_to(centre + Vector3(0, 13, 26), Vector3.FORWARD * 4)
	for tick in hz / 2:
		await physics_frame


func _wrong_tube() -> void:
	var way = fight.ways[(fight.lit + 1) % 3]
	var lip: Transform3D = way.frame(way.total - 3.0)
	player.reset_to(lip.origin + lip.basis.y * way.lift(way.total - 3.0), lip.basis.z * 30.0)
	var seen := false
	for i in 30:
		await physics_frame
		seen = seen or fight.riding >= 0
	t.check("another tube still launches without opening the core", seen and fight.lit >= 0 and fight.flying == -1 and not warden.staggered())


# Plant a stop on the actual hit signal. Sample before the next tick can cover it up.
func _fall(plant: bool) -> void:
	var rig: Rig = fight.rig
	var p: Vector3 = fight.centre + Vector3.UP * 1.2
	var speeds := []
	warden.hit_player.connect(func(_damage: float, _shove: Vector3):
		if plant:
			player.set_velocity_now(Vector3.ZERO)
		speeds.append(player.state.velocity.length()), CONNECT_ONE_SHOT)
	rig.loosen(warden.terrain, p)
	player.reset_to(p, Vector3.RIGHT * 14.0)
	await physics_frame
	rig.drop(Rig.WARN, warden, null)
	if t.check("the falling slab hit once", speeds.size() == 1, str(speeds)):
		t.eq("planted stop detected" if plant else "slab preserves the roll", speeds[0] < 6.0, plant)
	t.check("cruise carries a ball beyond the mark", 14.0 * Rig.WARN > Rig.DANGER + 1.0)


func _still_hit() -> void:
	var rig: Rig = fight.rig
	var pushes := []
	warden.hit_player.connect(func(_amount, shove): pushes.append(shove), CONNECT_ONE_SHOT)
	player.reset_to(fight.centre + Vector3.UP, Vector3.ZERO)
	await physics_frame
	rig.loosen(warden.terrain, fight.centre - Vector3.RIGHT * 2.0)
	rig.drop(Rig.WARN, warden, null)
	t.check("a stopped ball is thrown away from the impact", pushes.size() == 1 and pushes[0].x > 0, str(pushes))


func _deck(plate: int, boards: int) -> void:
	var deck := fight.rig.deck as Node3D
	var models := deck.find_children("KnockPlate", "MeshInstance3D", true, false)
	var wedges := deck.find_children("FloorWedge", "MeshInstance3D", true, false)
	t.check("one plate shows at a time", models.size() == 3 and models[plate].visible
		and models.filter(func(node): return node.visible).size() == 1)
	t.check("sixteen wedges cover the lift", wedges.size() == 32 and wedges[16 * boards].is_visible_in_tree()
		and wedges.filter(func(node): return node.is_visible_in_tree()).size() == 16)
	var peak := 0.0
	for wedge in wedges:
		var bounds: AABB = wedge.global_transform * wedge.mesh.get_aabb()
		peak = maxf(peak, bounds.end.y - deck.global_position.y)
	t.check("even the raised nail heads stay within 10 cm of the lift", peak > 0.0 and peak <= 0.10, str(peak))
	t.eq("the deck adds no collision", deck.find_children("*", "CollisionObject3D", true, false).size(), 0)


func _relay() -> void:
	for left in [3, 2]:
		fight.lose(left)
		_deck(1, 3 - left)
		knocks.clear()
		var i: int = left - 2
		var way = fight.ways[i]
		var speed: Vector3 = way.first.z * 16.0
		var start: Vector3 = fight.centre + Vector3.UP * 2.0
		player.reset_to(start, speed)
		t.eq("no return to the plate", fight.job(), "hear_tube")
		for tick in Engine.physics_ticks_per_second:
			await physics_frame
		t.eq("the light ahead follows the roll", fight.lit, i)
		t.eq("two different choices", fight.targets(warden).size(), 2)
		t.eq("the high way stays lit", fight.alternate, Fight.LONG)
		t.eq("two knocks within a second", knocks.size(), 2)
		var line: Vector3 = fight.mouth(i) - start
		t.check("entry inside four seconds and sixty degrees", line.length() <= 64.0 and line.angle_to(speed) <= PI / 3.0)
	await _last_guards()
	knocks.clear()
	player.reset_to(fight.centre + Vector3.UP * 13.0 + Vector3.BACK * 27.0, Vector3.ZERO)
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
	t.check("no last answer before the ram", knocks.is_empty() and fight.lit == -1)
	player.reset_to(fight.centre + Vector3(0, 4, -13), Vector3.BACK * 16)
	for tick in Engine.physics_ticks_per_second * 2:
		await physics_frame
	t.check("one final answer from below", knocks.size() == 2 and knocks[1][1].y < fight.centre.y and fight.lit == Fight.LONG, str(knocks))


func _last_guards() -> void:
	var outside = warden.fleet.combat.spawn_enemy("chaser", fight.centre + Vector3.RIGHT * 68.0)
	var deaths := []
	var splitter = warden.fleet.combat.spawn_enemy("splitter", fight.centre + Vector3.LEFT * 5.0)
	for i in 5:
		var guard = warden.fleet.combat.spawn_enemy("chaser", fight.centre + Vector3.RIGHT * (i + 1))
		guard.died.connect(func(at, _scrap): deaths.append(at))
	t.check("the last cage waits below the water", not fight.rig.lantern.visible)
	fight.lose(1)
	_deck(2, 1)
	t.check("a splitter cannot bud between checks", splitter.is_dead())
	t.eq("only two guards remain by the last lamp", _guard_count(), 2)
	t.check("the gallery stays manned", not outside.is_dead())
	warden.fleet.combat.spawn_enemy("chaser", fight.centre + Vector3.RIGHT * 3.0)
	var before: Basis = fight.rig.lantern.basis
	await physics_frame
	await physics_frame
	t.eq("late arrivals also withdraw", _guard_count(), 2)
	t.check("calling off the brood gives no kills", deaths.is_empty())
	t.check("the last cage turns", fight.rig.lantern.visible and not before.is_equal_approx(fight.rig.lantern.basis))
	t.eq("one lamp burns", fight.rig.lamps.filter(func(lamp): return lamp.visible).size(), 1)


func _guard_count() -> int:
	var count := 0
	for enemy in get_nodes_in_group("enemy"):
		if enemy != warden and enemy.global_position.distance_to(fight.centre) < 54.0:
			count += 1
	return count


func _roof_limits() -> void:
	var rig: Rig = fight.rig
	var c: Vector3 = fight.centre
	rig.drain(0)
	t.check("first slab gets a ring", rig.loosen(warden.terrain, c))
	t.check("a planted overlap is refused", not rig.loosen(warden.terrain, c + Vector3.LEFT))
	t.check("two separate marks fit", rig.loosen(warden.terrain, c + Vector3.RIGHT * 20.0))
	t.check("a third mark has to wait", not rig.loosen(warden.terrain, c + Vector3.LEFT * 20.0))
