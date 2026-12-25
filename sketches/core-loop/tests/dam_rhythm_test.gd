# smoke: solo fixed-fps=90 timeout=360s
extends SceneTree

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const Run := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_rhythm_test")
var game


func _initialize() -> void:
	_run.call_deferred()


# Three lamps, one a second, then the water. The same three rides win whatever the ball weighs.
func _run() -> void:
	await _start(Run.HEFT_CLASS_AT[0])
	await _sees()
	await _clock()
	await _three_rides("a small ball")
	game.free()
	await physics_frame
	await _start(Run.HEFT_CLASS_AT[2])
	await _strikes()
	await _called()
	await _dry()
	await _three_rides("a grown ball")
	game.free()
	quit(t.verdict())


func _start(heft: float) -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(99999.0)
	game.run.grant_start_mass((heft - Run.HEFT_CLASS_AT[0]) / Run.HEFT_PER_MASS)
	await physics_frame
	await physics_frame
	game.player.reset_to(game.ctx.terrain.drop_point(0, 520, 1.05))


# The fight begins with a ball in the yard that sees the Warden: no blow, so nobody calls the water.
func _sees() -> void:
	game.camera.snap(Vector3.BACK)
	for tick in 5 * Engine.physics_ticks_per_second:
		if game.flow.engaged():
			break
		await physics_frame
	t.check("the fight is on", game.flow.engaged())


func _strikes() -> void:
	game.ctx.spawner.strike(game.flow.warden, "ram", 1.0)
	await physics_frame
	t.check("the fight is on", game.flow.engaged())


# Whoever goes for the drum is shown the water.
func _called() -> void:
	var d = game.flow.warden.mount_driver
	var hz := Engine.physics_ticks_per_second
	var waits := 0
	while not d.sheet_live() and waits < 5 * hz:
		await physics_frame
		waits += 1
	var runs := 0
	while d.sheet_live() and runs < 20 * hz:
		await physics_frame
		runs += 1
	t.check("a blow on the drum opens the gate after two seconds, for twelve", absf(waits - Count.COUNT / Count.ASKED_PACE * hz) <= 2 and absi(runs - 12 * hz) <= 1, str([waits, runs]))
	var lit: int = d.count.lamps()
	var again := []
	for tick in 12 * hz:
		if d.sheet_live():
			break
		await physics_frame
		if lit in [1, 2] and d.count.lamps() > lit:
			again.append(tick)
		lit = d.count.lamps()
	t.check("and if nobody uses it, the lamps count once until the next water", again.is_empty() and d.sheet_live(), str(again))


# The first water, which stands longer, and a whole turn after it, with a ball that does nothing.
func _clock() -> void:
	var d = game.flow.warden.mount_driver
	var hz := Engine.physics_ticks_per_second
	var lamps := []
	var opened := []
	var shut := []
	var live: bool = d.sheet_live()
	var lit: int = d.count.lamps()
	for tick in int((Count.GIFT_OPEN + 2.2 * (Count.COUNT + Count.OPEN + Count.RESET)) * hz):
		await physics_frame
		if d.count.lamps() < lit and not opened.is_empty():
			lamps.append(tick)
		if d.sheet_live() != live:
			(opened if not live else shut).append(tick)
			# As if it had carried somebody. Until then every water stands as long as the first.
			d.count.carries()
		live = d.sheet_live()
		lit = d.count.lamps()
	t.check("the gate opened twice", opened.size() >= 2, str(opened))
	if opened.size() < 2:
		return
	t.check("the first water stands for eight seconds", absi(shut[0] - opened[0] - 8 * hz) <= 1, str([opened, shut]))
	var close: int = shut.filter(func(at): return at > opened[1])[0]
	var tally: Array = lamps.filter(func(at): return at > opened[0] and at <= opened[1])
	t.check("three lamps go out before the water", tally.size() == 3 and tally[2] == opened[1], str([tally, opened]))
	t.check("one lamp a second", absi(tally[1] - tally[0] - hz) <= 1 and absi(tally[2] - tally[1] - hz) <= 1, str(tally))
	t.check("the next one runs for three seconds", absi(close - opened[1] - 3 * hz) <= 1, str([opened, shut]))
	t.check("and follows after the dark and the count", absi(opened[1] - opened[0] - int((Count.COUNT + Count.GIFT_OPEN + Count.RESET) * hz)) <= 1, str(opened))


# Without the water a ram takes nothing, however fast it comes.
func _dry() -> void:
	var w = game.flow.warden
	var hz := Engine.physics_ticks_per_second
	for tick in hz * 12:
		if not w.mount_driver.sheet_live():
			break
		await physics_frame
	for tick in hz:
		game.player.reset_to(w.family_point_at() + Vector3.FORWARD, Vector3.BACK * 30.0)
		await physics_frame
		if w.mount_driver.sheet_live():
			break
	t.eq("a ram at the dry gate takes nothing", w.chunks_left(), 3)


func _three_rides(label: String) -> void:
	var w = game.flow.warden
	var p = game.player
	var hz := Engine.physics_ticks_per_second
	var rides := 0
	for i in 3:
		p.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))
		var d = w.mount_driver
		for tick in hz * 12:
			if d.sheet_live() and d.count.time >= Count.COUNT + d.TIMBER_TIME and d.count.time < Count.COUNT + 1.5:
				break
			await physics_frame
		var left: int = w.chunks_left()
		var foot: Vector3 = d.foot(w)
		p.reset_to(game.ctx.terrain.drop_point(foot.x, foot.z + 1.0, 1.05), Vector3.BACK * 24.0)
		for tick in hz * 2:
			await physics_frame
			if not is_instance_valid(w) or not game.flow.sealed or w.chunks_left() < left:
				rides += 1
				break
	t.check("three rides win with " + label, rides == 3 and not game.flow.sealed, "%d rides, sealed %s" % [rides, game.flow.sealed])
