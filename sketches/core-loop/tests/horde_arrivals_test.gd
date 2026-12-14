extends SceneTree

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const EventView := preload("res://src/world/event_view.gd")
const Gates := preload("res://src/world/arrival_gates.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _t := T.new("horde_arrivals_test")


class Ground:
	var environment = null
	var samples := 0

	func drop_point(x: float, z: float, lift: float) -> Vector3:
		samples += 1
		return Vector3(x, 4.0 + lift, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var previous := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = false
	var terrain := Ground.new()
	var view := EventView.new()
	root.add_child(view)
	view.setup(terrain)
	var batches := view.get_children().filter(func(node): return node is Gates)
	_t.eq("A whole wave shares one prepared draw", batches.size(), 1)
	if batches.size() == 1:
		var gate := batches[0] as Gates
		_t.check("Reassigned gates never smear across the playfield", not gate.is_physics_interpolated())
		for hz in [60, 90, 120]:
			_wave(view, gate.multimesh, terrain, hz)
		_profiles(view, gate.multimesh)
		view.clear()
		_t.eq("A stage change clears live warnings", gate.multimesh.visible_instance_count, 0)
	view.free()
	MotionPrefs.reduced_motion = previous
	quit(_t.verdict())


func _wave(view: EventView, batch: MultiMesh, ground: Ground, hz: int) -> void:
	var director := Director.new(7)
	director.paused = true
	var count := director.request_arrivals("chaser", 32, Vector2.ZERO, Vector2.UP)
	_t.eq("The wave has a full front at %d Hz" % hz, count, 32)
	var site: Vector2 = director.arrivals[0].at
	var start := ground.samples
	var continuous := true
	var initial := Vector3.ZERO
	var drawn := DisplayServer.get_name() != "headless"
	for tick in hz:
		view.show_arrivals(director.arrivals)
		continuous = continuous and batch.visible_instance_count == count
		if drawn and tick == 0:
			initial = batch.get_instance_transform(0).basis.get_scale()
		if drawn and tick == hz - 1:
			var pose := batch.get_instance_transform(0)
			var size := pose.basis.get_scale()
			_t.check("The gate rises and closes on the warned spot at %d Hz" % hz, initial.y > 0.3
				and size.y > initial.y + 1.6 and size.x < initial.x and pose.origin.y > 4.0
				and Vector2(pose.origin.x, pose.origin.z).is_equal_approx(site))
		if tick < hz - 1:
			continuous = continuous and director.advance(1.0 / hz, 0).is_empty()
	_t.check("The warning precedes every body for one second at %d Hz" % hz, continuous)
	_t.eq("Stable gates sample the terrain once per arrival at %d Hz" % hz, ground.samples - start, count)
	var due := director.advance(1.001 / hz, 0)
	view.show_arrivals(director.arrivals)
	_t.check("The wave steps into its markers at %d Hz" % hz,
		due.size() == count and due[0].at == site and batch.visible_instance_count == 0)


func _profiles(view: EventView, batch: MultiMesh) -> void:
	var director := Director.new(7)
	for kind in ["chaser", "lobber", "swarm_remnant"]:
		director.request_arrivals(kind, 1, Vector2.ZERO, Vector2.UP)
	MotionPrefs.reduced_motion = true
	view.show_arrivals(director.arrivals)
	_t.eq("Every announced family has a marker", batch.visible_instance_count, 3)
	if DisplayServer.get_name() == "headless":
		return
	var first := batch.get_instance_transform(0)
	var tall := batch.get_instance_transform(1)
	var low := batch.get_instance_transform(2)
	_t.check("Tall, upright and low arrivals read without colour",
		tall.basis.y.length() > first.basis.y.length() and first.basis.y.length() > low.basis.y.length()
		and low.basis.x.length() > first.basis.x.length())
	director.arrivals.pop_front()
	director.arrivals[0].left = 0.15
	view.show_arrivals(director.arrivals)
	_t.check("Reduced motion holds the same marker when the queue shifts",
		batch.visible_instance_count == 2 and batch.get_instance_transform(0).is_equal_approx(tall))
