# smoke: fixed-fps=60 timeout=240s
# guards: src/combat/combat.gd _cross_connect _ground_fault _on_wake_dash splice_rail
# guards: src/combat/ultimate.gd _wire_tech _wire_land
# guards: src/movement/player_ball.gd _on_boosted
extends SceneTree
@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast")

# Patch's moves in the real game, on a flat floor, with the keys a player presses: the dash lays a wire where it goes
# and lifts the ball, the special lays two wires that cross, a slam sends one to each of the three machines nearest,
# and the big one draws rails across the ride and a star of three where it lands. Every wire hurts a machine on it once,
# leaves one beside it alone, and is gone when its time is over.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const T := preload("res://tests/support/t.gd")

const PATCH := "line_splicer"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("patch_kit_test")
var _game: Node
var _player: Node
var _combat: Node
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()  # old map: the moves are played on a flat floor high in the air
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
	var def := ClassDef.by_id(PATCH)
	_game.run.class_def = def
	_player.fit_class(def)
	_deck()
	await _wait(0.4)
	await _dash()
	await _special()
	await _slam()
	await _big_one()
	await _full_yard()
	_game.free()
	quit(_t.verdict())


func _deck() -> void:
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _clean(speed: float) -> void:
	_source.hold = {}
	_player.release_grapple()
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	await _no_wires()
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	_player.abilities.refill()
	await _wait(0.3)
	_player.set_velocity_now(Vector3.FORWARD * speed)
	await physics_frame


# Every wire goes out by itself, the last after four seconds.
func _no_wires() -> void:
	for i in 5 * Engine.physics_ticks_per_second:
		if _combat.strips.is_empty():
			return
		await physics_frame


# A machine that stands still and only counts what hits it.
func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.max_hp = 100000.0
	enemy.hp = 100000.0
	return enemy


func _hurt(enemy: Node3D) -> float:
	return 100000.0 - float(enemy.hp)


func _wires(item: String) -> Array:
	return _combat.strips.filter(func(strip: Dictionary) -> bool: return strip.item == item)


func _along(strip: Dictionary) -> Vector3:
	return strip.shape.to - strip.shape.from


func _dash() -> void:
	await _clean(20.0)
	var at: Vector3 = _player.ball_position()
	var beside := _machine(at + Vector3(9.0, -0.5, -6.0))
	_source.press = {"boost_pressed": true}
	for i in 30:
		await physics_frame
		if not _wires("wire_skip").is_empty():
			break
	var laid := _wires("wire_skip")
	if not _t.eq("the dash lays one wire", laid.size(), 1):
		return
	var along := _along(laid[0])
	_t.check("nine metres long, where the ball is going", absf(along.length() - 9.0) < 0.1 and along.normalized().dot(Vector3.FORWARD) > 0.95, str(along))
	_t.check("and the ball lifts off", _player.state.velocity.y > 2.0, "%.1f m/s up" % _player.state.velocity.y)
	var middle: Vector3 = (laid[0].shape.from + laid[0].shape.to) * 0.5
	var late := _machine(Vector3(middle.x, START.y - 0.5, middle.z))
	await _wait(0.1)
	var once := _hurt(late)
	_t.check("a machine that comes onto it is hurt", once > 0.0)
	await _wait(0.5)
	_t.eq("once", _hurt(late), once)
	_t.eq("one beside it is not", _hurt(beside), 0.0)
	await _wait(1.2)
	_t.eq("and then the wire is gone", _wires("wire_skip").size(), 0)


func _special() -> void:
	await _clean(20.0)
	var at: Vector3 = _player.ball_position()
	var ahead := _machine(at + Vector3(0.0, -0.5, -7.5))
	var aside := _machine(at + Vector3(-5.0, -0.5, -7.3))
	var beside := _machine(at + Vector3(-5.0, -0.5, -2.0))
	_source.press = {"special_pressed": true}
	for i in 30:
		await physics_frame
		if not _wires("cross_connect").is_empty():
			break
	var laid := _wires("cross_connect")
	if not _t.eq("the special lays two wires", laid.size(), 2):
		return
	var one := _along(laid[0])
	var other := _along(laid[1])
	_t.check("fourteen and twelve metres, across each other", absf(one.length() - 14.0) < 0.1 and absf(other.length() - 12.0) < 0.1
		and absf(one.normalized().dot(other.normalized())) < 0.01, "%s %s" % [one, other])
	await _wait(0.1)
	_t.check("a machine on each is hurt", _hurt(ahead) > 0.0 and _hurt(aside) > 0.0, "%.1f %.1f" % [_hurt(ahead), _hurt(aside)])
	_t.eq("one between them is not", _hurt(beside), 0.0)
	_source.press = {"special_pressed": true}
	await _wait(0.5)
	_t.eq("a second press at once lays nothing", _wires("cross_connect").size(), 2)
	# With a line out, the long wire runs to where the line holds.
	await _clean(20.0)
	var hook: Vector3 = _player.ball_position() + Vector3(8.0, 10.0, -16.0)
	_player.grapple_to(hook, Vector3.ZERO, null)
	await physics_frame
	_source.press = {"special_pressed": true}
	await _wait(0.1)
	laid = _wires("cross_connect")
	_t.check("with a line out it runs to the hook", laid.size() == 2 and laid[0].shape.to.distance_to(hook) < 0.1, str(laid.map(_along)))


func _slam() -> void:
	await _clean(0.0)
	var near: Array[Node3D] = []
	for spot: Vector3 in [Vector3(7, 0, 0), Vector3(-7.5, 0, 0), Vector3(0, 0, 8), Vector3(0, 0, -9)]:
		near.append(_machine(_player.ball_position() + spot + Vector3.DOWN * 0.5))
	_game.events.slammed.emit(_player.ball_position(), 1.0, 1.0)
	_t.eq("a slam sends a wire to each of three", _wires("ground_fault").size(), 3)
	_t.eq("the three that are nearest", near.map(func(enemy: Node3D) -> bool: return _hurt(enemy) > 0.0), [true, true, true, false])
	_player.fit_class(ClassDef.by_id("pylon_engineer"))
	await _no_wires()
	_game.events.slammed.emit(_player.ball_position(), 1.0, 1.0)
	_t.eq("and nobody else's slam does", _wires("ground_fault").size(), 0)
	_player.fit_class(ClassDef.by_id(PATCH))


# The goal counts the machines one landing hits. Weak ones that fall at once count as well.
func _full_yard() -> void:
	await _clean(0.0)
	var at: Vector3 = _player.ball_position()
	for i in 6:
		_machine(at + Vector3(4.0, -0.5, 0.0).rotated(Vector3.UP, TAU * i / 6.0)).hp = 5.0
	var landed: Array = _combat.ultimate.row_of("switchyard").landing.call(at, 1.0, 1.0)
	_t.eq("a landing counts all six machines it fells", int(landed[0]), 6)
	_game.events.ultimate_landed.emit("switchyard", at, 5, 1.0)
	_t.check("five at once do not open the second kit", not _game.ctx.profile.earned("ach_patch_full_yard"))
	_game.events.ultimate_landed.emit("switchyard", at, int(landed[0]), float(landed[1]))
	_t.check("six at once do", _game.ctx.profile.earned("ach_patch_full_yard") and _game.ctx.profile.has_cosmetic("paint_patch_copper"))


func _big_one() -> void:
	await _clean(0.0)
	_t.eq("Patch's big move is the rails", _player.abilities.ultimate_id, "switchyard")
	var rows: Dictionary = _combat.ultimate.row_of("switchyard")
	var at: Vector3 = _player.ball_position()
	var on_it := _machine(at + Vector3(4.0, -0.5, 0.0))
	var off_it := _machine(at + Vector3(4.0, -0.5, 6.0))
	var hits: int = rows.tech.call(0, at, Vector3.FORWARD, 1.0)
	var rails := _wires("switchyard")
	_t.check("each beat lays one rail of twelve metres across the ride", rails.size() == 1 and absf(_along(rails[0]).length() - 12.0) < 0.1
		and absf(_along(rails[0]).dot(Vector3.FORWARD)) < 0.01)
	_t.check("it hurts what it crosses, and tells how many", hits == 1 and _hurt(on_it) > 0.0 and _hurt(off_it) == 0.0, "%d, %.1f, %.1f" % [hits, _hurt(on_it), _hurt(off_it)])
	await _no_wires()
	rows.landing.call(at, 1.0, 1.0)
	rails = _wires("switchyard")
	_t.eq("the landing lays a star of three", rails.size(), 3)
	_t.check("eighteen metres each, through where it lands", rails.all(func(strip: Dictionary) -> bool:
		return absf(_along(strip).length() - 18.0) < 0.1 and ((strip.shape.from + strip.shape.to) * 0.5).distance_to(at) < 0.1))
