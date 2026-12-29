# smoke: solo fixed-fps=90 timeout=420s
extends SceneTree

const Game := preload("res://src/game.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_wash_test")
var game
var w
var d
var hz := 0
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


# The wave out of the Dam's gate costs whoever lies in its way ground and time, and never health. The yard is not level, so
# each ball is held against one that lies at the same spot while the gate is shut. PLANTS --plant-dry (no driver, so no
# wash) -> [a ball that lies], --plant-in-the-wave (the two that should be out of its way are not) -> [adds nothing].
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
	w = game.flow.warden
	d = w.mount_driver
	_place(0.0, 40.0)
	game.ctx.spawner.strike(w, "bolt", 1.0)
	await physics_frame
	game.events.player_hit.connect(func(_amount, _source): hits += 1)
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		hz = rate
		var in_wave := T.plant_active("--plant-in-the-wave")
		var spots := [Vector2(0.0, 6.0), Vector2(0.0, 24.0), Vector2(0.0, 42.0), Vector2(0.0, Count.REACH + (-24.0 if in_wave else 4.0)), Vector2(0.0 if in_wave else Count.SPAN + 3.6, 10.0)]
		var alone := []
		for spot in spots:
			alone.append(await _lies(1, spot, false))
		for part in [1, 2]:
			await _part(part, spots, alone)
	game.free()
	quit(t.verdict())


func _part(part: int, spots: Array, alone: Array) -> void:
	var at := "%d Hz, part %d: " % [hz, part]
	for i in 3:
		var far: float = spots[i].y
		var moved := await _lies(part, spots[i], true)
		var washed: Vector2 = moved - alone[i]
		t.check(at + "a ball that lies %.0f m out is washed along, straight away from the gate" % far, washed.y > 1.0 and absf(washed.x) < 0.25 * washed.y, str([moved, alone[i]]))
		t.check(at + "and not out of the yard", far + moved.y < 80.0, str(moved))
	var beyond := await _lies(part, spots[3], true)
	t.check(at + "past its end the wave adds nothing to where a ball rolls", beyond.distance_to(alone[3]) < 0.5, str([beyond, alone[3]]))
	var beside := await _lies(part, spots[4], true)
	t.check(at + "and beside the lane it adds nothing either", beside.distance_to(alone[4]) < 0.5, str([beside, alone[4]]))
	t.eq(at + "no wave takes health", hits, 0)


func _place(aside: float, far: float) -> void:
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x + aside, foot.z - far, 1.05))


# How far a ball without a hand on it comes in the time the gate stands open, or would: aside, and away from the gate.
func _lies(part: int, spot: Vector2, opens: bool) -> Vector2:
	d.count = Count.new()
	d.count.phase = part
	d.count.time = Count.COUNT - 0.6 if opens else -1.0
	# Neither steam nor timber: this is about the water alone.
	d.timber = false
	d.vent.remaining = 0.0
	d.vent.cooldown = 60.0
	w.set_mount_driver(d)
	_place(spot.x, spot.y)
	for i in roundi(0.5 * hz):
		await physics_frame
	if T.plant_active("--plant-dry"):
		w.set_mount_driver(null)
	var from: Vector3 = game.player.shown_position()
	for i in roundi(Count.OPEN * hz):
		await physics_frame
	t.check("%d Hz, part %d: the gate is where this ball wants it" % [hz, part], T.plant_active("--plant-dry") or (d.count.time >= Count.COUNT + Count.OPEN - 0.2) == opens, str(d.count.time))
	var way: Vector3 = game.player.shown_position() - from
	return Vector2(way.x, -way.z)
