extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const Junk := preload("res://src/build/junk.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# What a wreck leaves on the ball (src/build/junk.gd), two rules on trial:
#   a  off, which both are at the start, a wreck leaves nothing and a ram fires nothing
#   b  rattle: only the ball's own wreck at speed clamps a piece on; a gun's does not, nor one that a gun ended
#   c  a slam that strikes pays for all of them at once, more for each the more there are, and mends only a low ball
#   d  a blow that costs something tears them all off, one that glances off does not; a slow ball sheds them one by one
#   e  last two: the ball holds two weapons, the newest two; a ram fires both, the older first, and a slam fires none
#      a ram into the later half of a wind-up fires them and keeps them, an earlier one does not
#   f  the order counts: a pull before a burst catches more than a burst before a pull
#   g  what a weapon wrecks leaves nothing, so nothing goes on by itself
#   h  both at once: the ram spends the weapons and the pieces stay for the slam
#   i  the ball rolls on as it did, whatever goes off

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const FAST_MPS := 24.0

var t := T.new("junk_test")
var _game
var _junk
var _paid := []
var _fired := []
var _torn := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	t.check("a both off at the start", not Junk.rattle and not Junk.last_two)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 40:
		await physics_frame
	SimClock.movie_input = true
	# The ball stays where it is: it must hit nothing that this test did not ask for.
	_game.player.process_mode = Node.PROCESS_MODE_DISABLED
	_junk = _game.build.junk
	_junk.paid.connect(func(count, cogs, mended): _paid.append([count, cogs, mended]))
	_junk.fired.connect(func(weapon, met, order): _fired.append([weapon, met, order]))
	_junk.torn.connect(func(count): _torn.append(count))
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _off(hz)
		await _clamps(hz)
		await _pays(hz)
		await _loses(hz)
		await _two(hz)
		await _reaches(hz)
		await _timed(hz)
		await _order(hz)
		await _joined(hz)
	Engine.physics_ticks_per_second = 90
	Junk.reset_for_tests()
	SimClock.reset_for_tests()
	_game.free()
	quit(t.verdict())


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _fresh(rattle: bool, last_two: bool, speed := FAST_MPS) -> void:
	_junk.clear()
	for enemy in root.get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _wait(0.1)
	Junk.rattle = rattle
	Junk.last_two = last_two
	_roll(speed)
	_paid.clear()
	_fired.clear()
	_torn.clear()


func _roll(speed: float) -> void:
	_game.player.state.velocity = Vector3(0.0, 0.0, -speed)
	_game.player.state.tier = preload("res://src/movement/speed_tier.gd").of(speed, _game.player.tuning.f("cruise"))


func _machine(kind: String, off: Vector3, hp := 500.0) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, _game.player.ball_position() + off + Vector3.UP * 12.0)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.hp = hp
	return enemy


func _wreck(kind: String, by := "ram", place := 0) -> void:
	_game.ctx.spawner.strike(_machine(kind, Vector3(60.0 + place * 30.0, 0.0, 60.0), 1.0), by, FAST_MPS)
	await _wait(0.05)


func _off(hz: int) -> void:
	await _fresh(false, false)
	await _wreck("chaser")
	_game.ctx.spawner.strike(_machine("chaser", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.8)
	t.eq("a %d nothing on the ball" % hz, _junk.count(), 0)
	t.eq("a %d nothing goes off" % hz, _fired, [])


func _clamps(hz: int) -> void:
	await _fresh(true, false)
	await _wreck("chaser")
	t.eq("b %d a ram's wreck at speed clamps on" % hz, _junk.count(), 1)
	await _wreck("lobber", "slug", 1)
	t.eq("b %d a gun's wreck does not" % hz, _junk.count(), 1)
	var shared := _machine("lobber", Vector3(90.0, 0.0, 90.0))
	_game.ctx.spawner.strike(shared, "ram", FAST_MPS)
	shared.hp = 1.0
	_game.ctx.spawner.strike(shared, "slug", 30.0)
	await _wait(0.05)
	t.check("b %d the gun ended that one" % hz, not is_instance_valid(shared) or shared.is_dead())
	t.eq("b %d a rammed machine that a gun ends does not" % hz, _junk.count(), 1)
	_game.ctx.spawner.strike(_machine("chaser", Vector3(60.0, 0.0, 90.0), 1.0), "ram", FAST_MPS, "", "special")
	await _wait(0.05)
	t.eq("b %d nor what a special rams" % hz, _junk.count(), 1)
	_roll(8.0)
	await _wreck("chaser", "ram", 2)
	t.eq("b %d a slow ball's wreck does not" % hz, _junk.count(), 1)
	_junk.clear()
	var gone: Node3D = _game.ctx.spawner.spawn_enemy("lobber", _game.player.ball_position() + Vector3(1.0, 0.0, 0.0))
	gone.process_mode = Node.PROCESS_MODE_DISABLED
	gone.hp = 1.0
	_game.ctx.spawner.strike(gone, "slug", 30.0)
	await _wait(0.3)
	t.eq("b %d what a gun wrecked lies there for a slow ball" % hz, _junk.count(), 0)
	_roll(FAST_MPS)
	await _wait(0.1)
	t.eq("b %d and a fast one takes it" % hz, _junk.count(), 1)
	await _wreck("lobber", "slug", 1)
	await _wait(5.2)
	t.eq("b %d nothing lies there for ever" % hz, _junk.lying(), 0)
	for i in 10:
		await _wreck("chaser", "ram", i % 4)
	t.eq("b %d no more than the ball can carry" % hz, _junk.count(), Junk.MAX_LOAD)


func _pays(hz: int) -> void:
	await _fresh(true, false)
	var run = _game.run
	run.hp = run.max_hp
	for i in 4:
		await _wreck("chaser", "ram", i)
	var cogs: int = run.cogs
	_game.ctx.spawner.strike(_machine("chaser", Vector3(60.0, 0.0, -60.0)), "slam", FAST_MPS)
	await _wait(0.05)
	t.eq("c %d a slam pays once for all four" % hz, _paid, [[4, 40, 0.0]])
	t.eq("c %d the cogs are there" % hz, run.cogs - cogs, 40)
	t.eq("c %d and the ball is bare" % hz, _junk.count(), 0)
	run.hp = run.max_hp * 0.3
	for i in 4:
		await _wreck("chaser", "ram", i)
	run.hp = run.max_hp * 0.3
	_paid.clear()
	_game.ctx.spawner.strike(_machine("chaser", Vector3(60.0, 0.0, -60.0)), "slam", FAST_MPS)
	await _wait(0.05)
	t.check("c %d below a third it mends too" % hz, _paid.size() == 1 and is_equal_approx(_paid[0][2], run.max_hp * 0.12), str(_paid))
	run.hp = run.max_hp


func _blow(lost: float) -> void:
	_game.events.player_blow.emit({"amount": 5.0, "lost": lost, "hull": lost, "armoured": 0.0, "source": "shot", "from": Vector3.INF, "attack": "",
		"by": null, "side": Vector3.INF, "marked": false, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()})


func _loses(hz: int) -> void:
	await _fresh(true, false)
	for i in 3:
		await _wreck("chaser", "ram", i)
	_blow(0.0)
	t.eq("d %d a blow that costs nothing takes nothing" % hz, _junk.count(), 3)
	_blow(5.0)
	t.eq("d %d one that costs takes all" % hz, [_junk.count(), _torn], [0, [3]])
	_game.ctx.spawner.strike(_machine("chaser", Vector3(60.0, 0.0, -60.0)), "slam", FAST_MPS)
	await _wait(0.05)
	t.eq("d %d and nothing is paid after it" % hz, _paid, [])
	for i in 3:
		await _wreck("chaser", "ram", i)
	_roll(2.0)
	await _wait(1.3)
	t.eq("d %d a short stop costs nothing" % hz, _junk.count(), 3)
	await _wait(0.4)
	t.eq("d %d a longer one sheds the first" % hz, _junk.count(), 2)
	await _wait(1.2)
	t.eq("d %d and then the rest" % hz, _junk.count(), 0)


func _two(hz: int) -> void:
	await _fresh(false, true)
	for kind: String in ["chaser", "lobber", "mag_trapper"]:
		await _wreck(kind, "slam")
	t.eq("e %d the newest two weapons" % hz, _junk.live(), ["burst", "pull"])
	t.eq("e %d a slam fires none" % hz, _fired, [])
	await _fresh(false, true)
	await _wreck("chaser", "slam")
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.4)
	t.eq("e %d one alone waits for the second" % hz, [_fired, _junk.live()], [[], ["spear"]])
	await _wreck("lobber", "slam")
	await _wreck("mag_trapper", "slam")
	var rolls: Vector3 = _game.player.state.velocity
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.1)
	t.eq("e %d the older goes off first" % hz, _fired.map(func(row): return row[0]), ["burst"])
	await _wait(0.4)
	t.eq("e %d then the other" % hz, _fired.map(func(row): return row[0]), ["burst", "pull"])
	t.eq("e %d and both are spent" % hz, _junk.count(), 0)
	t.eq("i %d the ball rolls as it did" % hz, _game.player.state.velocity, rolls)


# Six light machines eight metres round the one that is hit: out of the burst's reach, within the pull's.
func _ring_met(first: String, second: String) -> int:
	await _fresh(false, true)
	await _wreck(first, "slam")
	await _wreck(second, "slam", 1)
	var struck := _machine("plated_brute", Vector3(0.0, 0.0, -30.0))
	for i in 6:
		var enemy := _machine("chaser", Vector3(0.0, 0.0, -30.0) + Vector3(8.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 6.0))
		enemy.process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(0.05)
	_game.ctx.spawner.strike(struck, "ram", FAST_MPS)
	await _wait(0.6)
	var out := 0
	for row in _fired:
		if row[0] == "burst":
			out = row[1]
	return out


# The body the spear throws must meet the machine ahead, and a pulled one is solid for the ball again afterwards.
func _reaches(hz: int) -> void:
	await _fresh(false, true)
	await _wreck("chaser", "slam")
	await _wreck("lobber", "slam", 1)
	var ahead := _machine("plated_brute", Vector3(0.0, 0.0, -40.0))
	await _wait(0.05)
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.6)
	t.check("e %d the spear hurts the machine ahead" % hz, ahead.hp < 500.0, str(ahead.hp))
	await _fresh(false, true)
	await _wreck("mag_trapper", "slam")
	await _wreck("chaser", "slam", 1)
	var pulled := _machine("chaser", Vector3(8.0, 0.0, -30.0))
	await _wait(0.05)
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.1)
	var held = _game.player.exceptions
	t.check("i %d the ball passes a pulled machine" % hz, held.holding(pulled))
	await _wait(0.4)
	held.step(1.0)
	t.check("i %d until it is clear of the ball" % hz, not held.holding(pulled))


func _timed(hz: int) -> void:
	for late: bool in [false, true]:
		await _fresh(false, true)
		await _wreck("lobber", "slam")
		await _wreck("lobber", "slam", 1)
		_game.ctx.calm = false
		var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _game.player.ball_position() + Vector3(0.0, 0.0, -7.0))
		enemy.hp = 500.0
		var share := -1.0
		for i in 12 * hz:
			await physics_frame
			share = enemy.windup_share()
			if share >= (0.7 if late else 0.05) and (late or share < 0.3):
				break
		t.check("e %d it winds up (%.2f)" % [hz, share], share > 0.0)
		_game.ctx.spawner.strike(enemy, "ram", FAST_MPS)
		await _wait(0.5)
		_game.ctx.calm = true
		t.eq("e %d the weapons fire" % hz, _fired.size(), 2)
		t.eq("e %d and stays only for good timing" % hz, _junk.live(), ["burst", "burst"] if late else [])


func _order(hz: int) -> void:
	var gathered: int = await _ring_met("mag_trapper", "lobber")
	var scattered: int = await _ring_met("lobber", "mag_trapper")
	t.check("f %d a pull first brings the burst more (%d against %d)" % [hz, gathered, scattered], gathered >= scattered + 2)
	await _fresh(false, true)
	await _wreck("lobber", "slam")
	await _wreck("lobber", "slam", 1)
	for i in 3:
		_machine("chaser", Vector3(0.0, 0.0, -30.0) + Vector3(2.0 + i, 0.0, 0.0), 1.0)
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.5)
	t.check("g %d the burst wrecks machines" % hz, not _fired.is_empty() and _fired[0][1] >= 3, str(_fired))
	t.eq("g %d and they leave nothing" % hz, _junk.count(), 0)


func _joined(hz: int) -> void:
	await _fresh(true, true)
	for i in 2:
		await _wreck("chaser", "slam", i)
	t.eq("h %d the wreck of the slam that pays counts too" % hz, [_paid.map(func(row): return row[0]), _junk.count()], [[2], 0])
	await _fresh(true, true)
	for i in 4:
		await _wreck("chaser", "stomp", i % 4)
	_paid.clear()
	_fired.clear()
	var had: int = _junk.count()
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.5)
	t.check("h %d the ram fires" % hz, not _fired.is_empty())
	t.eq("h %d and the pieces stay" % hz, [_junk.count(), _junk.live()], [had, []])
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "slam", FAST_MPS)
	await _wait(0.05)
	t.eq("h %d until the slam pays for them" % hz, _paid.map(func(row): return row[0]), [had])
