extends SceneTree
# guards: src/combat/tally_kit.gd _taggable
# guards: src/movement/player_ball.gd _on_leapt_machine
# guards: src/combat/combat.gd _hit

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# Tally's first turn, both sides, on a flat floor in the real game.
# - "tag one": the beacon sits on a machine and goes where it goes, the others gather on it, it jumps on
#   when the machine breaks, and bare ground takes no tag;
# - "own circuit": beacons stay and throw the ball on along its own way, never slower and never past the
#   launch ceiling, once per pass, four at most, and pull no machine; at 60, 90 and 120 Hz.
# PLANT --plant-no-turn -> [the others gather on it], [one push per beacon at 60 Hz]: both sides are played without the turn

const TALLY := "tally"
const TAG := "turn_l_tag"
const CIRCUIT := "turn_l_circuit"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_tally_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(TALLY)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(TALLY)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Tally is owed a turn in world 2", CraftTurns.due(TALLY, 2), 1)
	await _tag()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _circuit(hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [turn])
	_source.hold = {}
	_combat.tally.reset()
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()


func _machine(at: Vector3, kind := "chaser") -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy(kind, at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


# An aim that slips past the machine still tags the one the hook marks, but none out of reach.
func _by_the_hook_mark() -> void:
	var past := {"point": START + Vector3(0.0, 0.0, -200.0), "valid": false}
	for row in [[-20.0, true], [-60.0, false]]:
		var target := _machine(START + Vector3(0.0, -0.5, row[0]))
		await _wait(0.05)
		_player.kit.aim = {"body": target}
		_t.eq("a slipped aim at a marked machine %.0f m off" % -row[0], _combat.tally.tap_gather(past), row[1])
		_t.eq("tags it or not", _combat.tally.tagged() == target, row[1])
		target.remove_from_group("enemy")
		target.queue_free()
		await _wait(0.2)


func _hero_fx():
	var vfx = _game.presentation.get("vfx") if _game.presentation != null else null
	return vfx.get("hero_fx") if vfx != null else null


func _tag() -> void:
	await _take(TAG)
	await _roll(0.0)
	var far := START + Vector3(60.0, -0.5, -60.0)
	_t.check("bare ground takes no tag", not _combat.tally.run_gather(far, true))
	var carrier := _machine(far)
	var others: Array = [_machine(far + Vector3(7.0, 0.0, 0.0)), _machine(far + Vector3(-7.0, 0.0, 0.0)), _machine(far + Vector3(0.0, 0.0, 7.0))]
	await _wait(0.1)
	_t.check("a machine takes the tag", _combat.tally.run_gather(far + Vector3(1.0, 0.0, 0.0), true))
	_t.eq("on the machine", _combat.tally.tagged(), carrier)
	var hero_fx = _hero_fx()
	await _wait(0.1)
	_t.check("the machine wears the sign", hero_fx != null and hero_fx.tag_sign_shown())
	await _wait(5.0)
	_t.eq("and it stays on", _combat.tally.tagged(), carrier)
	var gaps: Array = others.map(func(o): return o.global_position.distance_to(carrier.global_position))
	_t.check("the others gather on it", gaps.all(func(g): return g < 5.0), "%s" % [gaps])
	carrier.global_position += Vector3(20.0, 0.0, 0.0)
	await _wait(0.1)
	_t.check("the tag goes where the machine goes", _combat.tally.plate.get("at", Vector3.ZERO).distance_to(carrier.global_position) < 1.0)
	carrier.global_position -= Vector3(20.0, 0.0, 0.0)
	await _wait(0.1)
	carrier.queue_free()
	await _wait(0.1)
	_t.check("broken, the tag jumps on to one of the others", _combat.tally.tagged() in others)
	for other in others:
		other.remove_from_group("enemy")
		other.queue_free()
	await _wait(0.2)
	_t.check("with nobody left it is gone", _combat.tally.plate.is_empty())
	await _by_the_hook_mark()
	_t.check("and so is the sign", hero_fx != null and not hero_fx.tag_sign_shown())
	for kind in ["drill_crew", "prop_crew"]:
		var crew := _machine(far, kind)
		# A drill crew stands fixed and carries the tag, so the one that has to come is always a prop crew.
		var other := _machine(far + Vector3(8.0, 0.0, 0.0), "prop_crew")
		await _wait(0.1)
		_t.check("a %s takes it too" % kind, _combat.tally.run_gather(far, true) and _combat.tally.tagged() == crew)
		var gap: float = other.global_position.distance_to(crew.global_position)
		await _wait(3.0)
		var now: float = other.global_position.distance_to(crew.global_position)
		_t.check("and a prop crew comes to the %s" % kind, now < gap - 1.5, "%.1f from %.1f" % [now, gap])
		_combat.tally.reset()
		for body in [crew, other]:
			body.remove_from_group("enemy")
			body.queue_free()


func _circuit(hz: int) -> void:
	await _take(CIRCUIT)
	await _roll(20.0)
	var by := _machine(START + Vector3(3.5, -0.5, -20.0))
	for i in Weapons.TRACK_LIVE + 1:
		_combat.tally.run_gather(START + Vector3(0.0, -1.0, 40.0 if i == 0 else -20.0 * i), true)
	_t.eq("four stay, the oldest goes at %d Hz" % hz, _combat.tally.track().size(), Weapons.TRACK_LIVE)
	var from := by.global_position
	var came: float = 20.0
	var most := 0.0
	var worst := 0.0
	var pushes := 0
	var last: float = _player.planar_velocity().length()
	for i in roundi(4.0 * hz):
		await physics_frame
		var now: float = _player.planar_velocity().length()
		pushes += 1 if now > last + 1.5 else 0
		worst = minf(worst, now - last)
		most = maxf(most, now)
		last = now
		if _player.ball_position().z < START.z - 90.0:
			break
	_t.check("faster out than in at %d Hz" % hz, last > came + 8.0, "came with %.1f, left with %.1f" % [came, last])
	_t.check("one push per beacon at %d Hz" % hz, pushes >= 2 and pushes <= Weapons.TRACK_LIVE, "%d" % pushes)
	_t.check("no beacon takes speed at %d Hz" % hz, worst > -1.0, "%.2f in one step" % worst)
	_t.check("not past the launch ceiling at %d Hz" % hz, most <= Augments.LAUNCH_CEILING + 0.5, "%.1f" % most)
	_t.check("no machine is pulled at %d Hz" % hz, by.global_position.distance_to(from) < 1.5, "%.2f" % by.global_position.distance_to(from))
	var x: float = absf(_player.ball_position().x)
	_t.check("not steered at %d Hz" % hz, x < 1.0, "%.2f" % x)
