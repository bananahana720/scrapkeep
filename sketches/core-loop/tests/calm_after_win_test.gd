# smoke: solo timeout=1500s fixed-fps=90
# PLANT --plant-eight-seconds -> [nothing on the ground or in the air says danger]
# PLANT --plant-always-calm -> [before the win the crew warns]
extends SceneTree

# From the win until the next park nothing can hurt the ball, so nothing warns either: no mark on the ground, no shot in
# the air, no machine that winds up. What had begun is called off, for all of the ride out and not only for its first
# seconds. Before the win, and in the next park, the same crew warns. The real parks, the real Warden, a crew round the
# ball before the arches, and one of the big machines that roam.
# `--rate=60|90|120`, `--stage=5` for one park. `--tour` also takes the ball round the whole park, for the machines and
# the ground that warn by themselves.
# Evidence limit: the Warden is made to give out, he is not beaten by rams, and the ball stands before the arches.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const CREW := ["chaser", "lobber", "hooker", "line_cutter", "ballast_heavy"]
const ROAMER := "rogue_crane"
const AT_M := 9.0
const WARNS_S := 30.0
# Longer than the first peace after a Warden's fall (Combat.WARDEN_FELL_S).
const CALM_S := 24.0
const GONE_S := 0.2

var t := T.new("calm_after_win_test")
var game
var hz := 90


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var stages: Array = [1, 2, 3, 4, 5, 6]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--stage="):
			stages = [int(arg.trim_prefix("--stage="))]
	Engine.physics_ticks_per_second = hz
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	for stage: int in stages:
		await _park(stage)
	game.free()
	quit(t.verdict())


func _park(stage: int) -> void:
	var label := "stage %d, %d Hz: " % [stage, hz]
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _pass(1.0)
	game.run.set_max_hp(100000.0)
	var warden = game.flow.warden
	if not t.check(label + "a Warden holds the park", is_instance_valid(warden)):
		return
	var spot := _before_the_arches()
	_crowd(spot)
	if T.plant_active("--plant-always-calm"):
		AttackBudget.make_peace(1000.0)
	t.check(label + "before the win the crew warns", await _warns(spot), "nothing in %d s" % WARNS_S)
	game.player.reset_to(spot, Vector3.ZERO)
	warden.give_out()
	await _pass(GONE_S)
	if not t.check(label + "the win opens the way out", game.flow.calm(), game.flow.state_name()):
		return
	var said := {}
	for i in _ticks(CALM_S):
		if i == _ticks(CALM_S * 0.5) and not T.plant_active("--plant-eight-seconds"):
			# Whoever comes later keeps the peace too.
			_crowd(spot)
		await physics_frame
		if T.plant_active("--plant-eight-seconds") and i == 0:
			AttackBudget.keep_peace_while(Callable())
		for mark: String in _marks():
			if mark not in said:
				said[mark] = snappedf(float(i) / hz, 0.01)
		if i % hz == 0 and game.player.ball_position().distance_to(spot) > 3.0:
			game.player.reset_to(spot, Vector3.ZERO)
	if "--tour" in OS.get_cmdline_user_args():
		await _tour(spot, said)
	t.check(label + "still before the arches", game.flow.calm(), game.flow.state_name())
	t.eq(label + "nothing on the ground or in the air says danger", said, {})


# Round the park in widening circles, never past the arches.
func _tour(spot: Vector3, said: Dictionary) -> void:
	var offers: Array = game.build.gates.offers
	var stops := 0
	for k in 80:
		var at := spot + Vector3.RIGHT.rotated(Vector3.UP, k * 2.4) * (20.0 + k * 7.0)
		if not game.ctx.terrain.contains(at) or offers.any(func(offer: Dictionary) -> bool: return (at - offer.at).dot(offer.facing) > -20.0):
			continue
		stops += 1
		at = game.ctx.terrain.drop_point(at.x, at.z, game.player.tuning.RADIUS + 0.05)
		game.player.reset_to(at, Vector3.ZERO)
		for i in _ticks(3.0):
			await physics_frame
			# It must not roll on into the net or through an arch.
			if game.player.ball_position().distance_to(at) > 8.0:
				game.player.reset_to(at, Vector3.ZERO)
			if not game.flow.calm() or game.flow.state_name() != "gates":
				print("TOUR left the gates at %s: %s" % [at, game.flow.state_name()])
				return
			for mark: String in _marks():
				if mark not in said:
					said[mark] = "at %s" % at.snappedf(1.0)
	print("TOUR %d stops" % stops)


func _before_the_arches() -> Vector3:
	var slots: Array = game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var way := Vector2(slot.facing.x, slot.facing.y) if slot.facing is Vector2 else Vector2(slot.facing.x, slot.facing.z)
	var at: Vector2 = slot.at - way.normalized() * 30.0
	return game.ctx.terrain.drop_point(at.x, at.y, game.player.tuning.RADIUS + 0.05)


func _crowd(spot: Vector3) -> void:
	var kinds := CREW + [ROAMER]
	for i in kinds.size():
		var at := spot + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / kinds.size()) * AT_M
		game.combat.spawn_enemy(kinds[i], game.ctx.terrain.drop_point(at.x, at.z, 1.5))


func _warns(spot: Vector3) -> bool:
	for i in _ticks(WARNS_S):
		if i % hz == 0:
			game.player.reset_to(spot, Vector3.ZERO)
		await physics_frame
		if _marks().any(func(mark: String) -> bool: return mark.ends_with("winds up") and not mark.begins_with("warden")):
			return true
	return false


func _marks() -> Array:
	var out := []
	for node in get_nodes_in_group(Threat.GROUP) + get_nodes_in_group("enemy_shot"):
		if not node.is_queued_for_deletion() and node.is_visible_in_tree():
			out.append("%s under %s" % [node.get_script().resource_path.get_file(), node.get_parent().name])
	for foe in get_nodes_in_group("enemy"):
		if not foe.is_queued_for_deletion() and foe.has_method("winding_up") and foe.winding_up():
			out.append("%s winds up" % foe.kind)
	return out


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame
