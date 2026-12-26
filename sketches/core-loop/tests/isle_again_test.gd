# smoke: fixed-fps=60 timeout=900s
extends SceneTree

# The mountain in the last bowl is always what the run says it is. A fight that begins finds it hanging from three whole
# ropes, whatever a fight before it did in the same park. Where the Warden is beaten it stands on the ground beside its road.
#   leaning   title with one rope cut, then Continue
#   falling   title right after the last blow, before the win is written, then Continue
#   won       title when the win is written, with the mountain just down and no road yet, then Continue
#   landed    title when it stands, then Continue
#   reopened  the game is closed when it stands, then Continue
#   next_run  the next run comes to the Islands again
#   bought    title when it stands, then Continue puts the ball down where it bought: where the rock comes up
#   gates     nobody leaves: the ball stands where the rock comes up when it comes down, and rolls back at it
#   twice     title with one rope cut, then Continue, and this time he is beaten: the same as in "gates"
# `-- --case=falling` plays one of them alone.
# PLANT --case=won --plant-held -> [won: 0.4 s after the last blow he is far ahead of the ball], [won: the win is written as the mountain comes down]

const T := preload("res://tests/support/t.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const CASES := ["leaning", "falling", "won", "landed", "reopened", "next_run", "bought", "gates", "twice"]
# So long after the last blow the mountain goes with the ball no more.
const SETTLED_S := 3.2
const BEATEN := ["won", "landed", "reopened"]

var t := T.new("isle_again_test")
var run: Continued
var game
var _case := ""


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var asked := CASES
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--case="):
			asked = [word.trim_prefix("--case=")]
	for name: String in asked:
		_case = name
		await _play()
	quit(t.verdict())


func _play() -> void:
	run = Continued.new(self, "isle_again_" + _case)
	await run.start(5)
	game = run.game
	await _fight_stands()
	_begins_whole("the first time")
	await _cut(0)
	t.check(_named("the first rope is cut"), game.flow.warden.mount_driver.cuts() == 1)
	if not _case in ["leaning", "twice"]:
		await _beats_him()
	if _case == "gates":
		await _waits_at_the_gates()
		run.close()
		game = null
		await _wait(0.1)
		return
	if _case == "won":
		await _flies_off()
		await _goes_into_the_way()
		await _until(func() -> bool: return not game.flow.sealed, 6.0)
		t.check(_named("the win is written as the mountain comes down"), not game.flow.sealed and _tip_up() < 0.0 and _road() == null, "%.1f m up" % _tip_up())
	elif _case in ["landed", "reopened", "next_run", "bought"]:
		if _case == "bought":
			await _until(func() -> bool: return not game.flow.sealed, 6.0)
			game.player.reset_to(_in_the_way())
			await _wait(0.1)
			game.events.world_fact.emit("forge_sold", game.player.shown_position())
		await _until(func() -> bool: return _tip_up() < 0.0, 20.0)
		# A road never comes up under a ball.
		game.player.reset_to(Vector3(-60, _floor(-60, 430) + 1.0, 430))
		await _until(func() -> bool: return _road() != null, 3.0)
		t.check(_named("the mountain came down and there is a road"), _tip_up() < 0.0 and _road() != null, "%.1f m up" % _tip_up())
	await _wait(0.8)
	_tell("before")
	if _case == "reopened":
		t.check(_named("Continue takes the run up"), await run.again())
		game = run.game
		await run.built()
	else:
		game.flow.show_title()
		await _wait(0.5)
		if _case == "next_run":
			game.flow.press_start()
			game.flow.choose_class(1)
			await _wait(0.2)
			game.flow.enter_stage(5, Vector3(0.0, 0.0, 14.0), false)
			await run.built()
		else:
			t.check(_named("Continue takes the run up"), game.flow.resume_run())
	if _case == "bought":
		await _keeps_off_the_ball()
	elif _case in BEATEN:
		await _until(func() -> bool: return _rig() != null and _road() != null, 8.0)
		_tell("again")
		_stands_beaten()
		await _rolls_out()
	else:
		await _fight_stands()
		# As long as a fall that nobody stopped would need.
		await _wait(14.0)
		_tell("again")
		_begins_whole("the second time")
		if _case == "twice":
			await _cut(0)
			await _beats_him()
			await _waits_at_the_gates()
	run.close()
	game = null
	await _wait(0.1)


func _beats_him() -> void:
	await _hit()
	await _cut(1)
	await _hit()
	await _cut(2)
	await _hit()


func _begins_whole(when: String) -> void:
	var w = game.flow.warden
	if not t.check(_named("%s a Warden waits" % when), game.flow.sealed and is_instance_valid(w)):
		return
	t.eq(_named("%s three ropes are whole" % when), w.mount_driver.cuts(), 0)
	t.check(_named("%s the mountain hangs and there is no road" % when), _tip_up() > 20.0 and _road() == null, "tip %.1f m up" % _tip_up())
	t.check(_named("%s the Warden hangs over the ground" % when), w.global_position.y > _floor(0, 520) + 5.0, "%.1f m" % (w.global_position.y - _floor(0, 520)))
	t.eq(_named("%s it throws one shade" % when), _shades(), 1)
	t.check(_named("%s the tether is seen" % when), _rig().tether.visible)
	t.check(_named("%s the hook finds the tip and the ball passes through it" % when), _rig().tip.collision_layer == Augments.WORLD_MASK and _passes())


func _stands_beaten() -> void:
	t.check(_named("no Warden waits"), not game.flow.sealed and not is_instance_valid(game.flow.warden))
	t.eq(_named("the gates are open"), game.flow.state_name(), "gates")
	t.check(_named("the mountain stands on the ground beside its road"), _tip_up() < 0.0 and _road() != null, "tip %.1f m up" % _tip_up())
	t.eq(_named("it throws no shade any more"), _shades(), 0)
	t.check(_named("nobody holds it"), not _rig().tether.visible)
	t.check(_named("its tip is solid"), _rig().tip.collision_layer == Augments.WORLD_MASK and not _passes())


# The road waits until the ball has rolled off its strip.
func _keeps_off_the_ball() -> void:
	await _until(func() -> bool: return _rig() != null and _tip_up() < 0.0, 8.0)
	await _wait(1.0)
	_tell("again")
	var at: Vector3 = game.player.shown_position()
	t.check(_named("the ball is where it bought"), (at - _in_the_way()).slide(Vector3.UP).length() < 5.0, "%.1v" % at)
	t.check(_named("the mountain stands and no road lies over the ball"), _tip_up() < 0.0 and _road() == null, "tip %.1f m up" % _tip_up())
	t.check(_named("its tip is solid"), _rig().tip.collision_layer == Augments.WORLD_MASK and not _passes())
	game.player.reset_to(Vector3(-60, _floor(-60, 430) + 1.0, 430))
	await _until(func() -> bool: return _road() != null, 3.0)
	_stands_beaten()


# Beside the tip, where the rock round it comes up.
func _in_the_way() -> Vector3:
	var at: Vector3 = _rig().grave() + Vector3.BACK * 14.0
	return Vector3(at.x, _floor(at.x, at.z) + 1.0, at.z)


# Until the place it comes down at is fixed, and then into the way of the rock there.
func _goes_into_the_way() -> Vector3:
	await _wait(SETTLED_S)
	var here := _in_the_way()
	game.player.reset_to(here)
	return here


# A player who stands there when the mountain comes down.
func _waits_at_the_gates() -> void:
	var here := await _goes_into_the_way()
	for k in 32:
		game.player.reset_to(here)
		await _wait(0.5)
	_tell("at the gates")
	t.check(_named("the mountain came down and no road came up under the ball"), _tip_up() < 0.0 and _road() == null, "tip %.1f m up" % _tip_up())
	t.check(_named("its tip is solid"), _rig().tip.collision_layer == Augments.WORLD_MASK and not _passes())
	var foot: Vector3 = _rig().tip_point()
	for turn: float in [1.0, -1.0]:
		# Along the side from which no stone leans.
		var way := (foot - here).slide(Vector3.UP).normalized().rotated(Vector3.UP, PI * 0.5 * turn)
		var at := foot - way * 20.0
		at.y = _floor(at.x, at.z) + 1.0
		game.player.reset_to(at, way * 26.0)
		var near := INF
		var touched := ""
		for k in 2 * Engine.physics_ticks_per_second:
			# Only the mountain may stop this ball.
			_send_machines_away()
			await physics_frame
			touched += _machine_at_the_ball()
			near = minf(near, (game.player.shown_position() - foot).slide(Vector3.UP).length())
		t.eq(_named("no machine touches this ball"), touched, "")
		t.check(_named("the standing mountain stops a ball"), near > 1.5 and near < 12.0, "%.1f m from its middle at %.0v, ball at %.0v" % [near, foot, game.player.shown_position()])


func _send_machines_away() -> void:
	if T.plant_active("--plant-machine"):
		return
	for machine in get_nodes_in_group("enemy"):
		machine.queue_free()


func _machine_at_the_ball() -> String:
	var ask := PhysicsShapeQueryParameters3D.new()
	var round_it := SphereShape3D.new()
	round_it.radius = Tuning.RADIUS + 0.4
	ask.shape = round_it
	ask.transform.origin = game.player.shown_position()
	ask.exclude = [game.player.body().get_rid()]
	for found: Dictionary in game.player.body().get_world_3d().direct_space_state.intersect_shape(ask, 16):
		for machine in get_nodes_in_group("enemy"):
			if not machine.is_queued_for_deletion() and (machine == found.collider or machine.is_ancestor_of(found.collider)):
				return "%s " % machine.get("kind")
	return ""


func _rolls_out() -> void:
	game.player.reset_to(Vector3(0, _floor(0, 550) + 1.0, 550), Vector3.BACK * 27.0)
	await _until(func() -> bool:
		return game.player.shown_position().z > 655.0, 12.0)
	var at: Vector3 = game.player.shown_position()
	t.check(_named("a ball rolls over the road to the gates"), at.z > 655.0, "%.1v" % at)


func _rig():
	return get_first_node_in_group("island_rig")


func _road() -> Node:
	return _rig().landmark.get_parent().get_node_or_null("KeelRoad")


func _floor(x: float, z: float) -> float:
	return game.ctx.terrain.height(x, z)


# How far the tip is above the ground of the bowl.
func _tip_up() -> float:
	var tip: Vector3 = _rig().tip_point()
	return tip.y - _floor(tip.x, tip.z)


func _shades() -> int:
	return _rig().landmark.find_children("*", "Decal", true, false).filter(func(d: Decal) -> bool:
		return d.visible and d.size.x > 200.0 and d.modulate.a > 0.01 and not d.is_queued_for_deletion()).size()


func _passes() -> bool:
	return _rig().tip in game.player.body().get_collision_exceptions()


func _named(what: String) -> String:
	return "%s: %s" % [_case, what]


func _tell(when: String) -> void:
	print("%s %s: state %s sealed %s | tip %.1f m up, road %s, solid %d | shades %d" % [_case, when, game.flow.state_name(), game.flow.sealed,
			_tip_up(), _road() != null, _rig().tip.collision_layer, _shades()])


func _wait(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame


func _until(done: Callable, within_s: float) -> void:
	for i in roundi(within_s * Engine.physics_ticks_per_second):
		if done.call():
			return
		await physics_frame


func _fight_stands() -> void:
	await _until(func() -> bool: return _rig() != null and is_instance_valid(game.flow.warden) and _shades() > 0, 20.0)
	await _wait(0.6)


func _cut(i: int) -> void:
	var driver = game.flow.warden.mount_driver
	game.player.reset_to(Islands.slice_at(i, 90.0) - Vector3.BACK * 14.0, Vector3.BACK * 30.0)
	await _until(func() -> bool: return driver.gone[i], 1.5)


# The last blow throws him ahead of the ball. He never hangs in its way, nor in the way of the picture behind it.
func _flies_off() -> void:
	var w = game.flow.warden
	if T.plant_active("--plant-held"):
		w.live = game.ctx.spawner.blows_live
	var way: Vector3 = game.player.state.velocity.slide(Vector3.UP).normalized()
	await _wait(0.4)
	var ahead: float = (w.global_position - game.player.shown_position()).dot(way) if is_instance_valid(w) else INF
	t.check(_named("0.4 s after the last blow he is far ahead of the ball"), ahead > 15.0, "%.1f m" % ahead)


# Once he hangs low he is met head-on, in the middle of what is drawn.
func _hit() -> void:
	var driver = game.flow.warden.mount_driver
	var before: int = driver.hits
	await _wait(4.0)
	for tries in 12:
		game.run.hp = game.run.max_hp
		if driver.hits > before:
			return
		var at: Vector3 = game.flow.warden.global_position
		game.player.reset_to(at + Vector3(0, 0, -16), Vector3.BACK * 30.0)
		await _until(func() -> bool: return driver.hits > before, 1.0)
	t.check(_named("the Warden takes blow %d" % (before + 1)), driver.hits > before)
