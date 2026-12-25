# smoke: solo fixed-fps=90 timeout=240s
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


# The wave out of the Dam's gate costs whoever lies in its way ground and time, and never health. PLANT --plant-dry (no
# driver, so no wash) -> [a ball that lies].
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
		for part in [1, 2]:
			await _part(part)
	game.free()
	quit(t.verdict())


func _part(part: int) -> void:
	var at := "%d Hz, part %d: " % [hz, part]
	for far in [6.0, 24.0, 42.0]:
		var moved := await _lies(part, 0.0, far)
		t.check(at + "a ball that lies %.0f m out is washed along, straight away from the gate" % far, moved.y > 1.0 and absf(moved.x) < 0.25 * moved.y, str(moved))
		t.check(at + "and not out of the yard", far + moved.y < 80.0, str(moved))
	var beyond := await _lies(part, 0.0, Count.REACH + 4.0)
	t.check(at + "past the end of the wave it stays where it is", beyond.length() < 0.5, str(beyond))
	var beside := await _lies(part, Count.SPAN + 10.0, 10.0)
	t.check(at + "and beside the lane too", beside.length() < 0.5, str(beside))
	t.eq(at + "no wave takes health", hits, 0)


func _place(aside: float, far: float) -> void:
	var foot: Vector3 = d.foot(w)
	game.player.reset_to(game.ctx.terrain.drop_point(foot.x + aside, foot.z - far, 1.05))


# How far a ball without a hand on it has come when the gate shuts: aside, and away from the gate.
func _lies(part: int, aside: float, far: float) -> Vector2:
	hits = 0
	d.count = Count.new()
	d.count.phase = part
	d.count.time = Count.COUNT - 0.6
	# Neither steam nor timber: this is about the water alone.
	d.timber = false
	d.vent.remaining = 0.0
	d.vent.cooldown = 60.0
	w.set_mount_driver(d)
	_place(aside, far)
	while d.count.time < Count.COUNT - 0.1:
		await physics_frame
	if T.plant_active("--plant-dry"):
		w.set_mount_driver(null)
	var from: Vector3 = game.player.shown_position()
	for i in roundi(Count.OPEN * hz):
		await physics_frame
	var way: Vector3 = game.player.shown_position() - from
	return Vector2(way.x, -way.z)
