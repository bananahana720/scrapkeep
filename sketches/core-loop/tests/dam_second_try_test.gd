# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# Whoever does not get through the Dam's Warden is helped without a word. An opening tried for in vain counts once, and
# each one makes the later openings longer, lets the drum lean further to a ball that comes at it and, from the second on,
# calls the next gate to the ball. A shot at the drum is answered dully, and whoever goes on shooting is shown the gate.
# A player who misses nothing sees none of it.
# Plants, each must turn this red: --plant-never-counts, --plant-counts-all, --plant-deaf.

const Game := preload("res://src/game.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# Beside the drum by so much a ball still tried for it, and even the drum that leans furthest does not reach it.
const WIDE := 13.8
# Just beside the water, which carries any ball it meets to the drum: only the drum that leans furthest reaches so far.
const NEARLY := 12.3
# Where a player shoots at the drum from.
const SHOOTS_M := 60.0

var t := T.new("dam_second_try_test")
var game
var w
var d
var view
var hz := 90


func _initialize() -> void:
	_run.call_deferred()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _aside() -> void:
	game.player.source.hold = {}
	game.player.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))
	game.camera.snap(Vector3.BACK)


func _fresh() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	view = w.get_node("GateWinch")
	_aside()
	game.ctx.spawner.strike(w, "ram", 1.0)
	await _ticks(3)
	d.count = Count.new()


# One opening of the middle gate and a ball that rolls by the drum this far beside it, at this speed.
func _pass(beside: float, speed: float) -> void:
	# Each pass has an opening of its own.
	d.count.turns += 1
	d.count.lane = 0
	d.count.from_x = 0.0
	d.count.time = Count.COUNT
	_aside()
	await _ticks(hz)
	var at: Vector3 = d.crest(w) + Vector3(beside, 0.0, -13.0)
	game.player.reset_to(game.ctx.terrain.drop_point(at.x, at.z, 1.05), Vector3.BACK * speed)
	for i in int(26.0 / speed * hz):
		var v: Vector3 = game.player.body().linear_velocity
		game.player.body().linear_velocity = Vector3(0.0, v.y, speed)
		await physics_frame
	_aside()
	await _ticks(3)


func _misses() -> int:
	return 0 if T.plant_active("--plant-never-counts") else d.count.misses + int(T.plant_active("--plant-counts-all"))


func _counts() -> void:
	var says := "%d Hz: " % hz
	await _fresh()
	t.eq(says + "nobody starts with a miss", _misses(), 0)
	t.eq(says + "and an opening lasts as ever", d.count.stays(), Count.STAYS)
	_aside()
	d.count.time = Count.COUNT
	await _ticks(int((Count.STAYS + 0.5) * hz))
	t.eq(says + "an opening nobody tries for is no miss", _misses(), 0)
	for i in Count.MISSES + 2:
		await _pass(WIDE, 14.0)
		t.eq(says + "opening %d, passed beside, counts once" % (i + 1), _misses(), mini(i + 1, Count.MISSES))
	t.check(says + "after that an opening lasts longer", d.count.stays() > Count.STAYS + 5.0, "%.1f s" % d.count.stays())
	t.eq(says + "and no part has fallen for it", w.chunks_left(), 3)


# The same ball, too far beside the drum for a player who has missed nothing.
func _leans() -> void:
	var fell := []
	for misses in [0, Count.MISSES]:
		await _fresh()
		for i in misses:
			d.count.missed()
		await _pass(NEARLY, 14.0)
		fell.append(w.chunks_left())
	t.eq("%d Hz: a ball that passes wide gets its part only after misses" % hz, fell, [3, 2])


# In the second piece the gates come in turn. After two misses the next is the one before the ball.
func _calls() -> void:
	var lanes := []
	for misses in [0, Count.MISSES_CALL]:
		var c := Count.new()
		c.lose_chunk()
		for i in misses:
			c.missed()
		var seen := {}
		for i in hz * 38:
			c.advance(1.0 / hz, Count.PITCH)
			if c.live():
				seen[c.lane] = true
		lanes.append(seen.keys().all(func(lane): return lane == 1))
	t.eq("%d Hz: the gate before the ball comes every time only after misses" % hz, lanes, [false, true])


func _shoots() -> void:
	var asked := []
	for shots in [Dam.SHOTS - 2, Dam.SHOTS + 2]:
		await _fresh()
		var from: Vector3 = d.crest(w) + Vector3.FORWARD * SHOOTS_M
		game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.z, 1.05))
		await _ticks(hz)
		d.count.time = -3.0
		d.count.duration = Count.STAYS
		var turns: int = d.count.turns
		var ticks := [0]
		var glance = view.find_children("*", "Node", false, false).filter(func(node): return node.has_signal("ticked"))[0]
		glance.ticked.connect(func(_at): ticks[0] += 1)
		var ball: Vector3 = game.player.shown_position()
		for i in shots:
			if not T.plant_active("--plant-deaf"):
				game.events.shot_fired.emit("rapid_laser", ball, view.wreck_at())
			await _ticks(int(0.2 * hz))
		await _ticks(int(hz * 0.5))
		asked.append([ticks[0] >= shots - 1, d.count.turns > turns or d.count.duration >= Count.ASKED_OPEN])
	t.eq("%d Hz: every shot is answered, and whoever goes on is shown the gate" % hz, asked, [[true, false], [true, true]])


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.launch_from_title(ClassDef.by_id("runner_gunner"))
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	await physics_frame
	for rate: int in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _counts()
		await _leans()
		_calls()
		await _shoots()
	game.free()
	quit(t.verdict())
