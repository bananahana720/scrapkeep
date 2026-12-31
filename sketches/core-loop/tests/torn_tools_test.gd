extends SceneTree
# slow: every rule of the two tools at 60, 90 and 120 Hz, and a tool lies its whole time
# guards: src/build/torn_tools.gd

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const TornTools := preload("res://src/build/torn_tools.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# The ball wears the tools of the machines it wrecked (src/build/torn_tools.gd):
#   a  switched off, a wreck leaves nothing and a ram fires nothing
#   b  what a gun wrecks, or a gun ends, lies there for a while; the ball takes it by rolling through
#   e  the ball holds the newest two; a ram fires both, the older first, a slam fires none, one alone waits
#      they never go off at nothing: a ram that wrecks a lone machine keeps them
#      a ram into the later half of a wind-up fires them and keeps them, an earlier one does not
#   f  the order counts: a pull before a burst catches more than a burst before a pull
#   g  what a weapon wrecks leaves nothing on the ball, so nothing goes on by itself
#   i  the ball rolls on as it did, whatever goes off
#   j  each weapon is drawn as a part of a real machine, and no two are the same

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const FAST_MPS := 24.0

var t := T.new("torn_tools_test")
var _game
var _tools
var _fired := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 40:
		await physics_frame
	SimClock.movie_input = true
	# The ball stays where it is: it must hit nothing that this test did not ask for.
	_game.player.process_mode = Node.PROCESS_MODE_DISABLED
	_tools = _game.build.torn_tools
	_tools.fired.connect(func(weapon, met, order): _fired.append([weapon, met, order]))
	_looks()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _off(hz)
		await _lies(hz)
		await _two(hz)
		await _reaches(hz)
		await _timed(hz)
		await _order(hz)
	Engine.physics_ticks_per_second = 90
	TornTools.reset_for_tests()
	SimClock.reset_for_tests()
	_game.free()
	quit(t.verdict())


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _fresh(on := true) -> void:
	_tools.clear()
	for enemy in root.get_tree().get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _wait(0.1)
	TornTools.on = on
	_roll(FAST_MPS)
	_fired.clear()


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
	await _fresh(false)
	await _wreck("chaser")
	_game.ctx.spawner.strike(_machine("chaser", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.8)
	t.eq("a %d nothing on the ball" % hz, _tools.live(), [])
	t.eq("a %d nothing goes off" % hz, _fired, [])


func _lies(hz: int) -> void:
	await _fresh()
	await _wreck("lobber", "slug")
	t.eq("b %d a gun's wreck leaves its tool lying" % hz, [_tools.live(), _tools.lying()], [[], 1])
	var shared := _machine("lobber", Vector3(90.0, 0.0, 90.0))
	_game.ctx.spawner.strike(shared, "ram", FAST_MPS)
	shared.hp = 1.0
	_game.ctx.spawner.strike(shared, "slug", 30.0)
	await _wait(0.05)
	t.check("b %d the gun ended that one" % hz, not is_instance_valid(shared) or shared.is_dead())
	t.eq("b %d a rammed machine that a gun ends lies too" % hz, [_tools.live(), _tools.lying()], [[], 2])
	_game.ctx.spawner.strike(_machine("chaser", Vector3(60.0, 0.0, 90.0), 1.0), "ram", FAST_MPS, "", "special")
	await _wait(0.05)
	t.eq("b %d and so does what a special rams" % hz, [_tools.live(), _tools.lying()], [[], 3])
	var gone: Node3D = _game.ctx.spawner.spawn_enemy("mag_trapper", _game.player.ball_position() + Vector3(1.0, 0.0, 0.0))
	gone.process_mode = Node.PROCESS_MODE_DISABLED
	gone.hp = 1.0
	_game.ctx.spawner.strike(gone, "slug", 30.0)
	await _wait(0.1)
	t.eq("b %d the ball takes the one it touches" % hz, [_tools.live(), _tools.lying()], [["pull"], 3])
	await _wait(5.2)
	t.eq("b %d nothing lies there for ever" % hz, _tools.lying(), 0)


# What each weapon is drawn as.
func _looks() -> void:
	var seen := {}
	for weapon: String in TornTools.PARTS:
		var row: Dictionary = TornTools.PARTS[weapon]
		var part := MachineBody.part_view(row.kind, row.part)
		t.check("j the %s is a part of a machine" % weapon, part != null and part.mesh != null)
		if part != null:
			seen[part.mesh] = true
			part.free()
	t.eq("j no two look the same", seen.size(), 3)
	for kind: String in TornTools.WEAPONS:
		var weapon := TornTools.weapon_of(kind)
		t.check("j %s leaves something that can be drawn, or nothing" % kind, weapon == "" or TornTools.PARTS.has(weapon))


func _two(hz: int) -> void:
	await _fresh()
	for kind: String in ["chaser", "lobber", "mag_trapper"]:
		await _wreck(kind, "slam")
	t.eq("e %d the newest two weapons" % hz, _tools.live(), ["burst", "pull"])
	t.eq("e %d a slam fires none" % hz, _fired, [])
	await _fresh()
	await _wreck("chaser", "slam")
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.4)
	t.eq("e %d one alone waits for the second" % hz, [_fired, _tools.live()], [[], ["spear"]])
	await _wreck("lobber", "slam")
	await _wreck("chaser")
	await _wait(0.4)
	t.eq("e %d a ram that wrecks a lone machine fires none" % hz, [_fired, _tools.live()], [[], ["burst", "spear"]])
	_machine("chaser", Vector3(0.0, 0.0, -26.0))
	_game.ctx.spawner.strike(_machine("lobber", Vector3(0.0, 0.0, -30.0), 1.0), "ram", FAST_MPS)
	await _wait(0.5)
	t.eq("e %d one that wrecks a machine beside another fires both" % hz, [_fired.map(func(row): return row[0]), _tools.live()], [["burst", "spear"], ["burst"]])
	await _fresh()
	await _wreck("lobber", "slam")
	await _wreck("mag_trapper", "slam")
	var rolls: Vector3 = _game.player.state.velocity
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.1)
	t.eq("e %d the older goes off first" % hz, _fired.map(func(row): return row[0]), ["burst"])
	await _wait(0.4)
	t.eq("e %d then the other" % hz, _fired.map(func(row): return row[0]), ["burst", "pull"])
	t.eq("e %d and both are spent" % hz, _tools.live(), [])
	t.eq("i %d the ball rolls as it did" % hz, _game.player.state.velocity, rolls)


# Six light machines eight metres round the one that is hit: out of the burst's reach, within the pull's.
func _ring_met(first: String, second: String) -> int:
	await _fresh()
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
	await _fresh()
	await _wreck("chaser", "slam")
	await _wreck("lobber", "slam", 1)
	var ahead := _machine("plated_brute", Vector3(0.0, 0.0, -40.0))
	await _wait(0.05)
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.6)
	t.check("e %d the spear hurts the machine ahead" % hz, ahead.hp < 500.0, str(ahead.hp))
	await _fresh()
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
		await _fresh()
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
		t.eq("e %d and stays only for good timing" % hz, _tools.live(), ["burst", "burst"] if late else [])


func _order(hz: int) -> void:
	var gathered: int = await _ring_met("mag_trapper", "lobber")
	var scattered: int = await _ring_met("lobber", "mag_trapper")
	t.check("f %d a pull first brings the burst more (%d against %d)" % [hz, gathered, scattered], gathered >= scattered + 2)
	await _fresh()
	await _wreck("lobber", "slam")
	await _wreck("lobber", "slam", 1)
	for i in 3:
		_machine("chaser", Vector3(0.0, 0.0, -30.0) + Vector3(2.0 + i, 0.0, 0.0), 1.0)
	_game.ctx.spawner.strike(_machine("plated_brute", Vector3(0.0, 0.0, -30.0)), "ram", FAST_MPS)
	await _wait(0.5)
	t.check("g %d the burst wrecks machines" % hz, not _fired.is_empty() and _fired[0][1] >= 3, str(_fired))
	t.eq("g %d and they leave nothing" % hz, _tools.live(), [])
