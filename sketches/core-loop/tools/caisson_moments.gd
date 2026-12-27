extends SceneTree

# Six moments of the Sinkhole Warden's fight, drawn from the player's camera: "knock" is a blow on the
# plate from two sides and the answer, "win" the last break and the way to the gates, "beaten" the last
# break from the far side of the bowl, "lure" the last break while a lamp swarm of the park pulls the ball, "reads" a blow
# on the shut Warden and one on the open one, a roll between two lit tubes and the floor of the last phase, "open" two
# flights out of a lit tube to the open Warden, with a mark just laid before him and a rack about to dive.
# scripts/caisson-moments.mjs starts it.
# Evidence limit: the ball is placed, the forward key held and the view never turned. It shows what
# a moment looks like, not how often a player meets it.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Tuning := preload("res://src/movement/tuning.gd")

var game
var fight
var warden
var hands := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var moment := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--moment="):
			moment = arg.trim_prefix("--moment=")
	if DisplayServer.get_name() == "headless" or moment not in ["knock", "win", "beaten", "lure", "reads", "open"]:
		printerr("caisson_moments: needs a drawn run and --moment=knock, win, beaten, lure, reads or open")
		quit(2)
		return
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = hands
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(4, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(4):
			break
	warden = game.flow.warden
	for i in 900:
		if warden.mount_driver.caisson != null:
			break
		await physics_frame
	fight = warden.mount_driver.caisson
	game.events.caisson_knock.connect(func(at: Vector3, speed: float): _tell("knock at %s, %.0f" % [at.round(), speed]))
	if moment == "knock":
		await _knock("north", Vector3.BACK)
		await _knock("east", Vector3.LEFT)
	elif moment == "win":
		await _win()
	elif moment == "reads":
		await _reads()
	elif moment == "open":
		await _open(3, 0)
		await _open(2, 1)
	else:
		await _beaten(moment == "lure")
	print("caisson_moments: %s done" % moment)
	game.free()
	quit(0)


func _tell(words: String) -> void:
	print("caisson_moments: frame %d %s" % [Engine.get_process_frames(), words])


func _place(from: Vector3, onward: Vector3, speed: float) -> void:
	from.y = game.ctx.terrain.height(from.x, from.z) + Tuning.RADIUS + 0.3
	game.camera.snap(onward)
	game.player.reset_to(from, onward * speed)
	hands.hold = {"move": Vector2(0, 1)}


func _seconds(count: float) -> void:
	for i in int(count * Engine.physics_ticks_per_second):
		game.run.hp = game.run.max_hp
		await physics_frame


func _knock(side: String, onward: Vector3) -> void:
	fight.lose(4)
	_place(fight.centre - onward * 34.0, onward, 14.0)
	await _seconds(0.1)
	_tell("shot %s" % side)
	await _seconds(4.5)


func _win() -> void:
	_place(fight.centre + Vector3(4, 0, 30), Vector3.FORWARD, 0.0)
	hands.hold = {}
	for i in 30:
		if not is_instance_valid(warden) or warden.is_dead():
			break
		if warden.chunks_left() == 1:
			await _seconds(0.5)
			_tell("shot win")
		warden.open_guard(4.0)
		warden.fleet.combat.strike(warden, "ram", 60.0)
		await _seconds(0.3)
	await _seconds(2.0)
	hands.hold = {"move": Vector2(0, 1)}
	await _seconds(4.0)


func _reads() -> void:
	# From the rim, as a player first sees him.
	_place(fight.centre + Vector3(4, 0, 50), Vector3.FORWARD, 14.0)
	await _seconds(0.3)
	_tell("shot from the rim")
	await _seconds(1.5)
	_place(fight.centre + Vector3(4, 0, 26), Vector3.FORWARD, 0.0)
	hands.hold = {}
	await _seconds(1.5)
	_tell("shot shut")
	warden.fleet.combat.strike(warden, "ram", 40.0)
	await _seconds(1.5)
	_tell("shot opens")
	warden.open_guard(3.0)
	await _seconds(1.0)
	_tell("shot counts")
	warden.fleet.combat.strike(warden, "ram", 60.0)
	await _seconds(1.5)
	_tell("shot two tubes")
	_place(fight.centre + Vector3(0, 0, 10), Vector3.BACK, 8.0)
	for turn in 4:
		hands.hold = {"move": Vector2(0.8 if turn % 2 == 0 else -0.8, 0.6)}
		await _seconds(0.7)
	fight.lose(1)
	_tell("shot bottom")
	_place(fight.centre + Vector3(0, 0, 30), Vector3.FORWARD, 10.0)
	await _seconds(4.0)


func _open(left: int, lit: int) -> void:
	# Until he is in play he does not look at the ball.
	_place(fight.centre + Vector3(0, 0, 22), Vector3.FORWARD, 0.0)
	for i in 10 * Engine.physics_ticks_per_second:
		if fight.plate_claim() != "":
			break
		await physics_frame
	fight.lose(left)
	fight.lit = lit
	var way = fight.ways[lit]
	var lip: Transform3D = way.frame(way.total - 14.0)
	var from: Vector3 = lip.origin + lip.basis.y * way.lift(way.total - 14.0)
	var before: Vector3 = fight.centre + (way.frame(way.total).origin - fight.centre).slide(Vector3.UP).limit_length(10.0)
	fight.rig.loosen(warden.terrain, before, true)
	warden.fleet.spawn_guard(before, before + Vector3.RIGHT * 9.0)
	game.camera.snap(lip.basis.z.slide(Vector3.UP).normalized())
	game.player.reset_to(from, lip.basis.z * 30.0)
	hands.hold = {"move": Vector2(0, 1)}
	_tell("shot out of tube %d" % lit)
	for i in 3 * Engine.physics_ticks_per_second:
		if warden.staggered():
			_tell("open")
			break
		await _seconds(0.02)
	await _seconds(2.5)


# The Warden back in the middle, the ball at rest across the bowl, then the last blow.
func _beaten(lured := false) -> void:
	hands.hold = {}
	for i in 30:
		if warden.chunks_left() == 1:
			break
		warden.open_guard(4.0)
		warden.fleet.combat.strike(warden, "ram", 60.0)
		await _seconds(0.3)
	await _seconds(2.0)
	_place(fight.centre + Vector3(4, 0, 32), Vector3.FORWARD, 0.0)
	hands.hold = {}
	if lured:
		var at: Vector3 = game.player.ball_position() + Vector3(-5, 0, -8)
		var lamps: Node3D = game.ctx.spawner.spawn_enemy("lamp_swarm", game.ctx.terrain.drop_point(at.x, at.z, 1.4))
		lamps.next_attack = "bloom"
		for i in 30 * Engine.physics_ticks_per_second:
			if lamps.lured_ticks > 0:
				break
			# The lamps keep their distance, so the ball comes to rest inside the ring once they have marked it.
			if lamps.telegraph() != null and lamps.global_position.distance_to(game.player.ball_position()) > 7.0:
				var off: Vector3 = (game.player.ball_position() - lamps.global_position).slide(Vector3.UP).limit_length(5.0)
				_place(lamps.global_position + off, Vector3.FORWARD, 0.0)
				hands.hold = {}
			await _seconds(0.02)
		_tell("lure runs: %s" % (lamps.lured_ticks > 0))
	await _seconds(0.3)
	_tell("shot beaten")
	await _seconds(0.3)
	warden.open_guard(4.0)
	while is_instance_valid(warden) and not warden.is_dead():
		warden.fleet.combat.strike(warden, "ram", 60.0)
		await physics_frame
	_tell("beaten")
	await _seconds(9.5 if lured else 5.0)
