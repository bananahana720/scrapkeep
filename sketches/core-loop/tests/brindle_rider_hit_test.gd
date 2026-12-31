# smoke: fixed-fps=15
extends SceneTree
# guards: src/boss/brindle_works.gd settle_seat rider_passes
# guards: src/boss/boss.gd _step_rush
# The player aims at him, not at the small scooter under him. A ball through his chest is the same catch
# as a ball through the scooter: from uphill, downhill, ahead and behind, with a line on him or without.
# One pass is one catch, and the ball rolls on at the speed it came with. A ball coming down on his head
# is a stomp. In the air, on the way from the wreck, nothing touches him, and while he spins off after a
# catch his body does not swing round into the ball. The shape that is hit stays inside the drawing.
# PLANT --plant-no-body -> [90 Hz every pass through his chest is one catch]
# PLANT --plant-stopped -> [90 Hz the ball keeps its speed through him]
# PLANT --plant-swinging-body -> [90 Hz spinning off, he does not bat the ball away]
# PLANT --plant-wide-body -> [the shape stays inside the drawn coat and head]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Augments := preload("res://src/movement/augments.gd")
const CodexEntries := preload("res://src/boss/codex_entries.gd")
const T := preload("res://tests/support/t.gd")
const WAYS := ["uphill", "downhill", "ahead", "behind"]
const CLOSING := 14.0
const PILES := 7

class Told extends Node:
	var found := []

	func mark_discovered(id: String, _at: Vector3) -> void:
		found.append(id)


var _t
var _game
var _boss
var _defeats := 0


func _initialize() -> void:
	_t = T.new("brindle_rider_hit_test")
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	_game.events.boss_defeated.connect(func(): _defeats += 1)
	var original := Engine.physics_ticks_per_second
	var one_rate := ["--plant-no-body", "--plant-stopped", "--plant-swinging-body"].any(func(p): return T.plant_active(p))
	var rates := [90] if one_rate else [60, 90, 120]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			rates = [int(arg.trim_prefix("--hz="))]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		var wrong := []
		var slow := []
		for cases in [2, 0]:
			for hooked in [false, true]:
				for way: String in WAYS:
					var got: Dictionary = await _pass(hz, way, hooked, cases)
					var label := "%s%s, %d cases left" % [way, " on the line" if hooked else "", cases]
					if got.catches != 1:
						wrong.append("%s: %d (nearest %.1f m)" % [label, got.catches, got.nearest])
					elif cases > 0 and got.kept < 0.9:
						slow.append("%s: %.0f%%" % [label, got.kept * 100.0])
		_t.check("%d Hz every pass through his chest is one catch" % hz, wrong.is_empty(), "16 passes, wrong: %s" % [wrong])
		_t.check("%d Hz the ball keeps its speed through him" % hz, slow.is_empty(), "slowed: %s" % [slow])
		_t.check("%d Hz in the air nothing touches him" % hz, await _airborne(hz), "")
		_t.check("%d Hz spinning off, he does not bat the ball away" % hz, await _spin(hz), "")
		_t.check("%d Hz from above it is a stomp" % hz, await _stomp(hz), "")
	Engine.physics_ticks_per_second = original
	await _drawn()
	_game.free()
	quit(_t.verdict())


# Landed, and the seat has come up: 2.6 s after the wheels touch.
func _ride_out(hz: int, cases: int, settle := 2.6) -> void:
	_defeats = 0
	if _game.flow.state_name() != "boss":
		Harness.start_run(_game)
		Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	_game.run.heal(1000.0)
	for i in cases:
		_boss.works.loads[i].stolen = 2
	_away()
	_boss.jump_to_phase(4)
	var landed := 0.0
	for i in 8 * hz:
		_away()
		_boss.advance(1.0 / hz)
		landed += 1.0 / hz if _boss.scooter_landed() else 0.0
		if landed >= settle:
			break
		if i % 8 == 0:
			await physics_frame
	await physics_frame


# Rolling, so that he does not come for a ball that waits.
func _away() -> void:
	Harness.put_ball(_game, _boss.arena.point_at(_boss.arena.angle_of(_boss.scooter.global_position) + PI if is_instance_valid(_boss.scooter) else 0.5, 20.0, 1.05), Vector3.RIGHT * 14.0)


func _body() -> CollisionShape3D:
	return _boss.scooter.get_node_or_null("RiderShape")


# The middle of him as he is drawn, hat left out.
func _chest() -> Vector3:
	var him: Node3D = _boss.scooter.get_node("Admiral")
	return him.global_position + _boss.scooter.global_basis.y * 1.8


# His own scrap on the ground. A case that bursts adds one heap, and the ball rolls some of it up at once.
func _heaps() -> int:
	return _boss.pickups_left().filter(func(p): return p.source == "returned").size()


# How often he was caught in the step since `heaps` and `defeats` were read.
func _caught(heaps: int, defeats: int) -> int:
	return _defeats - defeats if _defeats > defeats else ceili(maxf(_heaps() - heaps, 0.0) / PILES)


func _pass(hz: int, way: String, hooked: bool, cases: int, until_caught := false) -> Dictionary:
	await _ride_out(hz, cases)
	if T.plant_active("--plant-no-body"):
		_body().free()
	var catches := 0
	var out: Vector3 = _boss.arena.dir(_boss.arena.angle_of(_chest()))
	var ahead: Vector3 = (-_boss.scooter.global_basis.z).slide(Vector3.UP).normalized()
	var from: Vector3 = {"uphill": out, "downhill": -out, "ahead": ahead, "behind": -ahead}[way]
	var at := _chest() + from * (3.6 if way == "uphill" else 6.0)
	Harness.put_ball(_game, at, -from * CLOSING)
	if hooked:
		Augments.attach(_game.player.kit, at, _boss.scooter.global_position, Vector3.ZERO, _boss.scooter)
	var nearest := INF
	var line := Vector3.ZERO
	var kept := 1.0
	var since := 0
	for i in roundi(1.3 * hz):
		if not is_instance_valid(_boss.scooter) or _boss.state == _boss.DEFEATED or until_caught and catches > 0:
			break
		if catches == 0:
			# The aim follows his ride, as a player's does. Nothing else steers the ball.
			line = _boss.scooter.global_basis.z * -_boss.scooter_speed() + (_chest() - _game.player.ball_position()).normalized() * CLOSING
			_game.player.body().set_live_velocity(line)
			nearest = minf(nearest, _chest().distance_to(_game.player.ball_position()))
		else:
			since += 1
			if since == 2:
				var now: Vector3 = _game.player.planar_velocity()
				if T.plant_active("--plant-stopped"):
					now *= 0.5
				kept = now.dot(line.slide(Vector3.UP).normalized()) / line.slide(Vector3.UP).length()
			if since == 1 and hooked:
				_game.player.release_grapple()
		var heaps := _heaps()
		var defeats := _defeats
		_boss.advance(1.0 / hz)
		await physics_frame
		catches += _caught(heaps, defeats)
	return {"catches": catches, "nearest": nearest, "kept": kept}


func _airborne(hz: int) -> bool:
	await _ride_out(hz, 2, -1.0)
	var catches := 0
	for i in roundi(2.0 * hz):
		if _boss.scooter_landed():
			break
		Harness.put_ball(_game, _boss.scooter.global_position + Vector3.UP * 1.5, Vector3.ZERO)
		var heaps := _heaps()
		var defeats := _defeats
		_boss.advance(1.0 / hz)
		await physics_frame
		catches += _caught(heaps, defeats)
	return catches == 0


# Caught once, then the ball stays beside his chest, on the side of the axis he turns about, all through the
# spin. The first moment it is away, so that it is solid to him again.
func _spin(hz: int) -> bool:
	if (await _pass(hz, "behind", false, 2, true)).catches != 1:
		return false
	for i in roundi(0.9 * hz):
		var chest := _chest()
		var middle: Vector3 = _boss.scooter.global_position
		middle.y = chest.y
		if i < 0.1 * hz:
			_away()
		else:
			Harness.put_ball(_game, middle.lerp(chest, 0.25), _boss.scooter.global_basis.z * -_boss.scooter_speed())
		_boss.advance(1.0 / hz)
		if T.plant_active("--plant-swinging-body"):
			_body().disabled = false
		await physics_frame
		if _game.player.touches(_boss.scooter):
			return false
	return true


func _stomp(hz: int) -> bool:
	await _ride_out(hz, 0)
	var codex = _game.ctx.codex
	var told := Told.new()
	_game.ctx.codex = told
	Harness.put_ball(_game, _chest() + Vector3.UP * 5.0, Vector3.DOWN * CLOSING)
	for i in hz:
		if _boss.state == _boss.DEFEATED:
			break
		var ride: Vector3 = _boss.scooter.global_basis.z * -_boss.scooter_speed()
		_game.player.body().set_live_velocity(ride + (_chest() + Vector3.UP * 2.0 - _game.player.ball_position()).normalized() * CLOSING)
		_boss.advance(1.0 / hz)
		await physics_frame
	_game.ctx.codex = codex
	var found := told.found
	told.free()
	return _defeats == 1 and found == [CodexEntries.SCOOTER_STOMP]


# Measured on the model in the bind pose: coat, head, arms and tails, without the hat and its feather.
func _drawn() -> void:
	await _ride_out(90, 0)
	var him: Node3D = _boss.scooter.get_node("Admiral")
	var drawn := AABB()
	for part: MeshInstance3D in him.find_children("*", "MeshInstance3D", true, false):
		var up: Node = part
		while up != him and up.name != &"Hat":
			up = up.get_parent()
		if up != him:
			continue
		var to := Transform3D.IDENTITY
		up = part
		while up != him:
			to = (up as Node3D).transform * to
			up = up.get_parent()
		var box := to * part.get_aabb()
		drawn = box if drawn.size == Vector3.ZERO else drawn.merge(box)
	var size: float = him.global_basis.get_scale().x
	var body: CapsuleShape3D = _body().shape
	var radius := body.radius * (1.6 if T.plant_active("--plant-wide-body") else 1.0)
	var middle: float = _boss.scooter.to_local(_body().global_position).y - him.position.y
	var side := minf(minf(-drawn.position.x, drawn.end.x), minf(-drawn.position.z, drawn.end.z)) * size
	_t.check("the shape stays inside the drawn coat and head", radius < side and middle + body.height * 0.5 < drawn.end.y * size
		and middle - body.height * 0.5 > drawn.position.y * size and radius > side * 0.6,
		"radius %.2f of %.2f m, from %.2f to %.2f of %.2f to %.2f m, drawn at %.2f" % [radius, side, middle - body.height * 0.5, middle + body.height * 0.5, drawn.position.y * size, drawn.end.y * size, size])
