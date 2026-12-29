# smoke: solo fixed-fps=90 timeout=240s
extends SceneTree

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# The shortest warning a player can still answer: see it, then brake, turn or jump.
const FAIR := 1.0
# When the timber comes past a ball that waits beside the lane, 5 m before the foot of the wave.
const TIMBER_AT := Count.COUNT + 1.56
var t := T.new("dam_fair_hits_test")
var game
var w
var d
var hz := 0
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


# What the Dam's Warden owes the player, whatever its attacks are: a warning before every hit, a pause after one, and a
# rolling ball that keeps rolling.
func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	hz = Engine.physics_ticks_per_second
	w = game.flow.warden
	d = w.mount_driver
	game.player.reset_to(game.ctx.terrain.drop_point(0, 505, 1.05))
	game.ctx.spawner.strike(w, "ram", 1.0)
	await physics_frame
	game.events.player_hit.connect(func(_amount, _source): hits += 1)
	await _rolls()
	for phase in [2, 3]:
		d.count.lose_chunk()
		await _warned(phase)
		await _slow_way_in(phase)
		await _pause(phase)
		await _rolls()
	game.free()
	quit(t.verdict())


# A ball that never moves out of the way: in the lane the next wave takes, and beside it, where the timber comes down.
# In the lane nothing hurts from the first lamp until the gate shuts, and nowhere does steam come up while the eye is open.
# Each steam blow is seen to come from the drum. Plants: --plant-steam-stays, --plant-no-hose.
func _warned(phase: int) -> void:
	for beside in [false, true]:
		var label := "piece %d, %s the lane: " % [phase, "beside" if beside else "in"]
		var steam := 0.0
		var lamps := 0.0
		var by_steam := 0
		var by_timber := 0
		var in_lane := 0
		var short := []
		var at_open_eye := 0
		var from_nobody := 0
		var view = w.get_node("GateWinch")
		# From the dark on, so that the warning before the first hit is counted whole.
		while d.count.time >= 0.0:
			game.player.reset_to(game.ctx.terrain.drop_point(w.home.x, 505, 1.05))
			await physics_frame
		hits = 0
		var timber: bool = phase == 2 and beside
		for tick in hz * 60:
			if tick > hz * 20 and by_steam > 0 and (by_timber > 0 or not timber):
				break
			var foot: Vector3 = d.foot(w)
			var x: float = w.home.x + (d.drift.across if d.drift.lies else Count.PITCH * d.drift.beside(d.count.lane, 1.0)) if beside else foot.x
			game.player.reset_to(game.ctx.terrain.drop_point(x, foot.z + 5.0, 1.05))
			var marked: bool = d.vent.remaining > 0.0 and game.player.shown_position().distance_to(d.vent.centre) <= d.vent.RADIUS
			steam = steam + 1.0 / hz if marked else 0.0
			if d.vent.remaining > 0.0:
				at_open_eye += int(d.sheet_live() or T.plant_active("--plant-steam-stays"))
				var hose = view.get_node("SteamHose")
				var ends: Array[Vector3] = hose.ends()
				var there: bool = hose.visible and ends[0].distance_to(view.wreck_at()) < d.CORE_RADIUS and ((ends[1] - d.vent.centre) * Vector3(1.0, 0.0, 1.0)).length() < d.vent.RADIUS * 0.5
				from_nobody += int(d.vent.remaining < d.vent.WARNING - 0.4 and (not there or T.plant_active("--plant-no-hose")))
			lamps = lamps + 1.0 / hz if d.count.lamps() < 3 else 0.0
			var before := hits
			await physics_frame
			if hits == before:
				continue
			var from_steam: bool = marked and d.vent.remaining <= 0.0
			by_steam += int(from_steam)
			by_timber += int(not from_steam)
			in_lane += int(not beside and d.count.time > 0.0)
			var warned := steam if from_steam else lamps
			if warned < FAIR:
				short.append("%s %.2f s" % ["steam" if from_steam else "timber", warned])
		t.check(label + ("steam and timber both hit a ball that waits" if timber else "only steam hits a ball that waits"),
			by_steam > 0 and (by_timber > 0) == timber, str([by_steam, by_timber]))
		t.eq(label + "every hit is announced a second ahead", short, [])
		t.eq(label + "no steam is on its way while the eye is open", at_open_eye, 0)
		t.eq(label + "every steam blow is seen to come from the drum", from_nobody, 0)
		t.eq(label + "from the first lamp until the gate shuts the lane is safe", in_lane, 0)


# A ball that comes at the gates beside the lane, slower than what breaks a timber for pay, while the eye is open.
func _slow_way_in(phase: int) -> void:
	if phase != 2:
		return
	for tick in hz * 20:
		if d.count.time > 0.5 and d.count.time < 1.0:
			break
		game.player.reset_to(game.ctx.terrain.drop_point(0, 505, 1.05))
		await physics_frame
	hits = 0
	var broke := false
	var foot: Vector3 = d.foot(w)
	while d.count.time < TIMBER_AT + 0.6:
		var x: float = w.home.x + d.drift.across
		if d.count.time < TIMBER_AT - 0.5 and d.drift.lies:
			game.player.reset_to(game.ctx.terrain.drop_point(x, foot.z + 1.0, 1.05), Vector3.BACK * 6.0)
		else:
			var v: Vector3 = game.player.body().linear_velocity
			game.player.body().linear_velocity = Vector3(0.0, v.y, 6.0)
		await physics_frame
		broke = broke or not d.drift.lies
	t.check("piece %d: a timber breaks on a slow ball on its way to the open eye and does not hurt it" % phase, broke and hits == 0, "broke %s hits %d" % [broke, hits])


# Steam timed into the timber. The second blow inside the pause is dropped, a later one lands again.
func _pause(phase: int) -> void:
	if phase != 2:
		return
	var gaps := []
	for behind in [DamageRule.BIG_HIT_GAP_S * 0.5, DamageRule.BIG_HIT_GAP_S + 0.2]:
		for tick in hz * 20:
			if d.count.time > 0.5 and d.count.time < 1.0:
				break
			game.player.reset_to(game.ctx.terrain.drop_point(0, 505, 1.05))
			await physics_frame
		hits = 0
		var foot: Vector3 = d.foot(w)
		var at: Vector3 = game.ctx.terrain.drop_point(w.home.x + d.drift.across, foot.z + 5.0, 1.05)
		var armed := false
		while d.count.time < TIMBER_AT + behind + 0.1:
			game.player.reset_to(at)
			if not armed:
				d.vent.remaining = 0.0
				d.vent.cooldown = 1.0
			if not armed and d.count.time >= TIMBER_AT + behind - d.vent.WARNING:
				armed = true
				d.vent.arm(at)
			await physics_frame
		gaps.append(hits)
	t.eq("piece %d: a second blow lands only after the pause" % phase, gaps, [1, 2])


# The same roll with the fight's driver on and off, the water open and steam on its way to the ball.
func _rolls() -> void:
	var piece: int = d.count.phase
	for roll in [["to the gate", Vector3(0, 0, 520), Vector3(0, 0, 28)], ["slowly to the gate", Vector3(0, 0, 505), Vector3(0, 0, 14)],
			["out of the yard", Vector3(13, 0, 584), Vector3(0, 0, -25)], ["across", Vector3(-35, 0, 530), Vector3(24, 0, 0)],
			["aslant", Vector3(-30, 0, 505), Vector3(14, 0, 20)], ["slowly across the wave", Vector3(-8, 0, 534), Vector3(7, 0, 0)]]:
		w.set_mount_driver(null)
		var free := await _roll(roll[1], roll[2], false)
		w.set_mount_driver(d)
		hits = 0
		var fight := await _roll(roll[1], roll[2], true)
		var lost := 0.0
		var turned := 1.0
		for tick in fight.size():
			lost = maxf(lost, free[tick].length() - fight[tick].length())
			turned = minf(turned, free[tick].normalized().dot(fight[tick].normalized()))
		var label := "piece %d, rolling %s: " % [piece, roll[0]]
		t.check(label + "the fight takes no speed", lost <= 1.5, "%.2f m/s lost, %d hits" % [lost, hits])
		if hits == 0:
			t.check(label + "nor its line", turned >= 0.98, "%.3f" % turned)


func _roll(from: Vector3, motion: Vector3, steam: bool) -> Array[Vector3]:
	var p = game.player
	p.reset_to(game.ctx.terrain.drop_point(from.x, from.z, 1.05), motion)
	d.count.lane = 0
	d.count.time = Count.COUNT - 0.3
	var path: Array[Vector3] = []
	if steam and d.count.phase > 1:
		d.vent.arm(d.vent.predict(p.shown_position(), motion))
	for tick in int(1.8 * hz):
		await physics_frame
		path.append(p.planar_velocity())
	return path
