extends SceneTree

const World := preload("res://src/world/world.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const EventView := preload("res://src/world/event_view.gd")
const Gates := preload("res://src/world/arrival_gates.gd")
const HordeMast := preload("res://src/world/horde_mast.gd")
const RosterDig := preload("res://src/combat/roster_dig.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _t := T.new("horde_arrivals_test")
var _told := true


class Ground:
	var environment = null
	var samples := 0
	var stage := 1

	func perch_near(point: Vector3, _salt: int) -> Vector3:
		return point + Vector3(2.0, 13.0, -4.0)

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
		_packs(view, gate)
		_double_shift(view, gate)
		_crests(view, gate)
		_alarm(view)
		view.clear()
		_t.eq("A stage change clears live warnings", gate.multimesh.visible_instance_count, 0)
	view.free()
	MotionPrefs.reduced_motion = previous
	quit(_t.verdict())


# A called horde: its gates rise during the whole sign, and a mast that can be seen over every gate stands till it lands.
func _alarm(view: EventView) -> void:
	var director := Director.new(5)
	director.rhythm = Director.CrowdRhythm.new(5)
	while director.take_horde(Vector2.ZERO) == Vector2.INF:
		var _due := director.advance(1.0 / 60.0, 0)
	for _i in 90:
		var _due := director.advance(1.0 / 60.0, 0)
	_told = _t.near("halfway through a horde's sign its gates are half up", Gates.elapsed_share(director.arrivals[-1]), 0.5, 0.02)
	view.show_horde(true, Vector3(40.0, 6.0, 0.0))
	var masts := view.get_children().filter(func(node: Node) -> bool: return node is HordeMast)
	_told = _t.eq("one mast goes up", masts.size(), 1)
	var mast: HordeMast = masts[0]
	for _i in 30:
		mast.step(1.0 / 60.0)
	_told = _t.check("it is up within half a second, behind the first gate", mast.visible and mast.up == 1.0 and mast.position.is_equal_approx(Vector3(44.0, 4.0, 0.0)), "%s %s" % [mast.up, mast.position])
	_told = _t.eq("nobody can run into it", mast.find_children("*", "CollisionObject3D", true, false).size(), 0)
	view.show_horde(false)
	for _i in 60:
		mast.step(1.0 / 60.0)
	_told = _t.check("it is gone when the horde is there", not mast.visible)
	view.show_horde(true, Vector3(40.0, 6.0, 0.0))
	view.clear()
	_told = _t.check("and gone with its park", not mast.visible)


func _wave(view: EventView, batch: MultiMesh, ground: Ground, hz: int) -> void:
	var director := Director.new(7)
	director.paused = true
	var count := director.request_arrivals("chaser", 32, Vector2.ZERO, Vector2.UP)
	_t.eq("One request sends at most a pack at %d Hz" % hz, count, 6)
	# Keep the 32-marker stress case by sending several simultaneous packs.
	for size in [6, 6, 6, 6, 2]:
		count += director.request_arrivals("chaser", size, Vector2.ZERO, Vector2.UP)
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


func _packs(view: EventView, gate: Gates) -> void:
	var seen := {}
	for stage in range(1, ParkDefs.COUNT + 1):
		var row := ParkDefs.of(stage)
		var stage_waves := Director.new(7)
		stage_waves.author(row, ParkDefs)
		var missed := []
		for pack in stage_waves.authored + [stage_waves.elite]:
			# Make the real interval draw pick this pack. Keep the stage's
			# extra crew, leader and elite rules, with room for the whole wave.
			var wave := Director.new(7)
			wave.world = int(row.get("world", 1))
			wave.dial_stage = stage
			wave.threat = 3.0
			var elite: bool = pack == stage_waves.elite
			wave.author({"packs": [pack], "elite": stage_waves.elite, "elite_arrival": 1 if elite else 0}, ParkDefs)
			wave.advance(Director.FIRST_SPAWN, 0, Vector2.ZERO, Vector2.ZERO, Vector2.UP)
			wave.paused = true
			var expected: Array = pack.kinds
			var names := wave.arrivals.map(func(a): return Director.KIND_NAMES[a.kind])
			for kind in names:
				seen[kind] = true
			view.show_arrivals(wave.arrivals)
			var count := gate.multimesh.visible_instance_count
			var early := wave.advance(0.99, 0)
			var due := wave.advance(0.02, 0)
			var actual := due.map(func(a): return Director.KIND_NAMES[a.kind])
			if not early.is_empty() or count != names.size() or actual != names or names.slice(0, expected.size()) != expected:
				missed.append([pack.id, expected, names, actual])
			view.show_arrivals(wave.arrivals)
		_t.check("Every authored crew and elite has a full lead on stage %d" % stage, missed.is_empty(), str(missed))
	_t.check("The roster and all six packs agree on the available signs", Director.KIND_NAMES.all(
		func(kind): return Gates.PROFILES.has(kind)) and not seen.has("linker") and seen.has_all(["dispatcher", "foreman"]))
	var twins := _twins(RosterDig.DIG_KINDS)
	var _apart := _t.check("No two gates of the second world look the same", twins.is_empty(), str(twins))


# Two machines of one world whose gates share a sign and are about as large look the same on arrival.
func _twins(kinds: Array) -> Array[String]:
	var twins: Array[String] = []
	for i in kinds.size():
		for j in range(i + 1, kinds.size()):
			var a: Dictionary = Gates.PROFILES[kinds[i]]
			var b: Dictionary = Gates.PROFILES[kinds[j]]
			if a.sign == b.sign and absf(a.size.x / b.size.x - 1.0) < 0.15 and absf(a.size.y / b.size.y - 1.0) < 0.15:
				twins.append("%s %s" % [kinds[i], kinds[j]])
	return twins


func _crests(view: EventView, gate: Gates) -> void:
	var director := Director.new(8)
	for id in EliteAffixes.ROWS:
		director.request_arrivals("chaser", 2, Vector2.ZERO, Vector2.UP, id)
	view.show_arrivals(director.arrivals)
	var missing := []
	for id in EliteAffixes.ROWS:
		var crown := gate.get_node_or_null("Incoming_" + id) as MultiMeshInstance3D
		if crown == null or not crown.visible or crown.multimesh.mesh != EliteAffixes.crown_mesh(id) or crown.multimesh.visible_instance_count != 2:
			missing.append(id)
	_t.check("Each affix warns with its own equipped crest in one shared draw", missing.is_empty(), str(missing))
	var at := Vector2(25.0, 44.0)
	var leaders := ["foreman", "dispatcher", "linker"]
	view.show_arrivals(leaders.map(func(id): return {"kind": Director.KIND_NAMES.find(id), "at": at, "left": 0.5}))
	_t.check("Spent crests cannot trail an ordinary pack", gate.get_children().all(
		func(child): return not child.visible and child.multimesh.visible_instance_count == 0))
	if DisplayServer.get_name() != "headless":
		var signs := {}
		for i in leaders.size():
			var sign := gate.multimesh.get_instance_custom_data(i).r
			signs[sign] = true
		_t.eq("The three pack leaders carry different tool silhouettes", signs.size(), 3)
		_t.check("The dispatcher warns on its raised perch", gate.multimesh.get_instance_transform(1).origin.is_equal_approx(Vector3(27, 13, 40)))


func _double_shift(view: EventView, gate: Gates) -> void:
	var director := Director.new(7)
	director.paused = true
	director.request_arrivals("line_cutter", 2, Vector2.ZERO, Vector2.UP, "rail")
	director.request_arrivals("dispatcher", 1, Vector2.ZERO, Vector2.UP)
	var warned := World.arrival_sites(director.arrivals, true)
	view.show_arrivals(warned)
	_t.check("Double shifts warn a single leader, both crew hulls and just one perch", gate.multimesh.visible_instance_count == 4
		and warned[0].rank.lead and not warned[0].has("half") and warned[1].half and warned[2].half
		and is_equal_approx(warned[2].at.distance_to(warned[1].at), 2.6) and warned[2].at.length() >= warned[1].at.length() and warned[2].affix == "rail")
	var due := director.advance(1.01, 0)
	var sites := World.arrival_sites(due, true)
	_t.check("Both partners keep their warned spots and the original wave stays intact", due.size() == 3
		and World.arrival_sites(due, false).size() == 3 and sites.map(func(a): return a.at) == warned.map(func(a): return a.at))
