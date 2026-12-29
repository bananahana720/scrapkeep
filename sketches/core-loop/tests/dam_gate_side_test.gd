# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# Only one end of the drum ever opens, and in the fight that end turns to the ball. A blow behind the eye, before it has
# turned, or from above costs the machine nothing. A ball that rolls out from the gates into the turned eye takes a part,
# and the sign shows it the drum's place. Before the fight the way from there leads back to where a run-up begins.
# A ball that only rolls past is let past: the drum does not lean over to it.
# PLANT --plant-both-ends -> [60 Hz: with water the end towards the yard is open and the other one shut]: the far lens opens too
# PLANT --plant-fixed-eye -> [60 Hz: a ball at 26 m/s from the side meets the eye, and is seen from far off]: the eye looks at the yard
const Game := preload("res://src/game.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Shutter := preload("res://src/presentation/dam_shutter.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_gate_side_test")
var game
var w
var d
var view
var hz := 90


func _initialize() -> void:
	_run.call_deferred()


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
	game.run.set_max_hp(99999.0)
	game.run.heal(99999.0)
	for rate in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _fight()
		await _ends()
		await _blows()
		await _from_the_gates()
		await _in_time()
		await _rolls_past()
		await _way_back()
	game.free()
	quit(t.verdict())


func _fight() -> void:
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	w = game.flow.warden
	d = w.mount_driver
	view = w.get_node_or_null("GateWinch")
	if view == null:
		view = Winch.new()
		w.add_child(view)
		d.bind_winch(view)
		view.build(w)
	_ball(Vector3(0.0, 0.0, -90.0))
	game.ctx.spawner.strike(w, "bolt", 1.0)
	await physics_frame


# Measured from the middle of the Warden's place, on the ground.
func _ball(at: Vector3, speed := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(w.home.x + at.x, w.home.z + at.z, 1.05), speed)


# Which ends of the drum show their lens: x the one towards the yard, y the one towards the gates.
func _open_ends() -> Vector2i:
	var front: Node3D = view.find_child("Lens_Front", true, false)
	var back: Node3D = view.find_child("Lens_Back", true, false)
	if T.plant_active("--plant-both-ends"):
		back.visible = front.visible
	return Vector2i(int(front.is_visible_in_tree()), int(back.is_visible_in_tree()))


func _ends() -> void:
	d.count.time = 1.0
	var dry := {}
	var wet := {}
	# The slats take a moment to fold shut behind the water.
	var folds := ceili((Shutter.SECONDS + 0.05) * hz)
	var stopped := folds
	for i in 6 * hz:
		await physics_frame
		var into: float = d.count.time - Count.COUNT
		stopped = 0 if d.sheet_live() else stopped + 1
		if into < -0.1 and stopped > folds:
			dry[_open_ends()] = true
		elif into > 0.3 and into < Count.OPEN - 0.1:
			wet[_open_ends()] = true
	t.eq("%d Hz: without water both ends are shut" % hz, dry.keys(), [Vector2i.ZERO])
	t.eq("%d Hz: with water the end towards the yard is open and the other one shut" % hz, wet.keys(), [Vector2i(1, 0)])


# The same speed at the same open drum, once from the gates and once up the water.
func _blows() -> void:
	d.count = Count.new()
	d.count.time = Count.COUNT + 0.3
	d.count.duration = 8.0
	# Until the slats that lay shut before the water have folded away.
	for i in ceili(Shutter.SECONDS * hz) + 2:
		await physics_frame
	t.eq("%d Hz: before the blow the end towards the yard stands open" % hz, _open_ends(), Vector2i(1, 1 if T.plant_active("--plant-both-ends") else 0))
	game.player.reset_to(d.crest(w) + Vector3(0.0, 3.6, 9.0), Vector3(0.0, -4.0, -30.0))
	var answered := 0.0
	var pushed := 0.0
	var shut_for := 0
	var opened_again := false
	for i in hz:
		await physics_frame
		var off: Vector3 = view.wreck_at() - w.family_point_at()
		if off.length() > answered:
			answered = off.length()
			pushed = off.z
		var shut := _open_ends().x == 0
		shut_for += int(shut)
		opened_again = shut_for > 0 and not shut
	t.check("%d Hz: a blow from the gates breaks nothing while the water stands" % hz, d.sheet_live() and w.chunks_left() == 3, str(w.chunks_left()))
	t.check("%d Hz: and the drum shrugs it off" % hz, answered > 5.0, "%.1f m" % answered)
	t.check("%d Hz: away from whoever struck it" % hz, pushed < -4.0, "%.1f m" % pushed)
	t.check("%d Hz: the slats snap over the open end and are gone again within half a second" % hz, shut_for > 0 and shut_for < hz * 0.5 and opened_again, "%d ticks" % shut_for)
	for i in hz * 2:
		await physics_frame
	d.count.time = Count.COUNT + 0.3
	var foot: Vector3 = d.foot(w)
	# A blow just before a ball sets off: the slats give way as soon as the water has the ball.
	view.recoil(w.home, true, Dam.NO_GATE)
	_ball(foot + Vector3.BACK - w.home, Vector3.BACK * 30.0)
	var closed := 0
	var carried := 0
	for i in hz * 2:
		await physics_frame
		carried = carried + 1 if d.riding else 0
		closed += int(carried > hz * 0.25 and _open_ends().x == 0)
		if w.chunks_left() < 3:
			break
	t.eq("%d Hz: the same blow up the water breaks a piece" % hz, w.chunks_left(), 2)
	t.eq("%d Hz: and the end stands open before a ball the water carries" % hz, closed, 0)


# A gate far open, the drum down and the ball at rest between the water and the gates.
func _opened() -> void:
	await _fight()
	d.count = Count.new()
	d.count.time = Count.COUNT + 0.1
	d.count.duration = 60.0
	_ball(Vector3(0.0, 0.0, 14.0))
	for i in hz:
		await physics_frame


func _roll(at: Vector3, speed: Vector3) -> bool:
	_ball(at, speed)
	for i in hz * 3 / 2:
		_plant_fixed()
		await physics_frame
		if w.chunks_left() < 3:
			return true
	return false


func _plant_fixed() -> void:
	if T.plant_active("--plant-fixed-eye"):
		d.looks = 0.0


func _from_the_gates() -> void:
	await _opened()
	t.check("%d Hz: the eye has turned to a ball at the gates" % hz, d.facing().z > 0.95, str(d.facing()))
	t.check("%d Hz: and a ball that rolls out from there takes a part" % hz, await _roll(Vector3(0.0, 0.0, 14.0), Vector3(0.0, 0.0, -20.0)))
	await _opened()
	game.player.reset_to(w.family_point_at() + Vector3.UP * 14.0, Vector3.DOWN * 25.0)
	for i in hz:
		await physics_frame
	t.eq("%d Hz: from above it takes none" % hz, w.chunks_left(), 3)


# From the edge of the yard at 26 m/s, out of the direction the eye has just turned away from.
func _in_time() -> void:
	# West of the drum the return wall stands in the way of a roll straight across.
	for from: Vector3 in [Vector3(34.0, 0.0, -12.0), Vector3(-20.0, 0.0, 12.0)]:
		await _opened()
		_ball(from, from.direction_to(Vector3(0.0, 0.0, -12.0)) * 26.0)
		var saw := -1.0
		for i in hz * 2:
			_plant_fixed()
			await physics_frame
			var to: Vector3 = game.player.shown_position() - w.family_point_at()
			if saw < 0.0 and Vector2(to.x, to.z).normalized().dot(Vector2(d.facing().x, d.facing().z)) > 0.9:
				saw = to.length()
			if w.chunks_left() < 3:
				break
		t.check("%d Hz: a ball at 26 m/s from the side meets the eye, and is seen from far off" % hz, w.chunks_left() == 2 and saw > 12.0, "parts %d, seen at %.1f m" % [w.chunks_left(), saw])


func _rolls_past() -> void:
	await _opened()
	var at: float = w.family_point_at().x
	var leaned := 0.0
	_ball(Vector3(12.0, 0.0, 14.0), Vector3(0.0, 0.0, -26.0))
	for i in hz * 2:
		await physics_frame
		leaned = maxf(leaned, absf(w.family_point_at().x - at))
	t.check("%d Hz: a ball that rolls past beside it is let past" % hz, leaned < 0.1 and w.chunks_left() == 3, "%.2f m" % leaned)


func _go_marks() -> Array:
	return game.hud.edge_markers.targets().filter(func(mark): return mark.has("go"))


func _marked() -> float:
	var go := _go_marks()
	return go[0].at.z if go.size() == 1 else INF


func _way_back() -> void:
	await _fight()
	d.count.time = -3.0
	var foot: Vector3 = d.foot(w)
	var begins := foot.z - Count.LAMP_RUN
	var gate: Vector3 = d.gate(w)
	_ball(Vector3(20.0, 0.0, -40.0))
	await physics_frame
	t.check("%d Hz: from the yard the gate that opens next is marked" % hz, absf(_marked() - gate.z) < 0.1, str(_marked()))
	_ball(Vector3(20.0, 0.0, -4.0))
	await physics_frame
	t.check("%d Hz: from between the water and the gates the place where the drum comes down" % hz, absf(_marked() - d.crest(w).z) < 0.1, str(_marked()))
	d.count.time = Count.COUNT + 0.1
	t.check("%d Hz: and with the drum down it is open" % hz, d.sheet_live() and w.where_open() == true)
	var jumps := 0
	var last := _marked()
	for i in hz:
		# To and fro over the crest's line, then over the foot's.
		var line := -12.0 if i < int(hz * 0.5) else -46.0
		_ball(Vector3(20.0, 0.0, line + (1.0 if i % 2 == 0 else -1.0)))
		d.count.time = -3.0
		await physics_frame
		jumps += int(absf(_marked() - last) > 0.1)
		last = _marked()
	t.eq("%d Hz: the mark stays there on the whole way" % hz, jumps, 0)
	_ball(Vector3(20.0, 0.0, begins - w.home.z))
	await physics_frame
	t.check("%d Hz: where a run-up begins the gate is marked again" % hz, absf(_marked() - gate.z) < 0.1, str(_marked()))
