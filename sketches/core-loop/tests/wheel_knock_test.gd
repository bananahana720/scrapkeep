extends "res://tests/support/stay_company_rig.gd"

const Lean := preload("res://src/core/lean.gd")
const SteamPuff := preload("res://src/world/steam_puff.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")

# A wheel on a post answers every touch (src/core/lean.gd): the storm rod's in the Crown and the drift valve in the
# Sinkhole lean over the way the ball goes, shake and stand straight again, also when the touch raises or opens
# nothing. The ball loses nothing by it.
# smoke: timeout=300s

var _knocks := 0
var _clouds := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("wheel_knock_test")
	_same_at_any_rate()
	_clouds_share()
	t.check("the bank has the knock", SfxBank.TRIM_DB.has(EventKinds.WORLD_ROWS["wheel_knocked"]["sound"]))
	g.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: _knocks += int(kind == "wheel_knocked"))
	await _storm_rod()
	await _drift_valve()
	g.free()
	quit(t.verdict())


func _storm_rod() -> void:
	await _enter(6, true)
	var place := _place()
	var stand := (place.find_child("Axle", true, false) as Node3D).get_parent_node_3d()
	var foot: Vector3 = place.hit_at()
	var slow: Dictionary = await _through(stand, foot, 4.0)
	t.check("storm rod: a slow ball is answered, once", slow["knocks"] == 1 and place.step == 0, str(slow))
	var fast: Dictionary = await _through(stand, foot, 26.0)
	t.check("storm rod: a fast one makes it lean much more", fast["most"] > slow["most"] * 2.0 and fast["most"] > 0.08, "%s after %s" % [fast, slow])
	t.check("storm rod: the way the ball goes", (fast["way"] as Vector3).dot(Vector3.BACK) > 0.0, str(fast))
	t.check("storm rod: the ball keeps its speed", fast["after"] > fast["before"] * 0.95, str(fast))
	t.check("storm rod: afterwards it stands straight", fast["left"] < 0.0001 and slow["left"] < 0.0001)


func _drift_valve() -> void:
	await _enter(4, true)
	var works = g.world.contraptions[4]
	var valve: Dictionary = works.valves.filter(func(v: Dictionary) -> bool: return v["spec"]["id"] == "drift_valve")[0]
	var stand := (valve["wheel"] as Node3D).get_parent_node_3d()
	var foot: Vector3 = stand.global_position
	works.child_entered_tree.connect(func(node: Node) -> void:
		# The lifts of the park breathe as well.
		if node is SteamPuff and node.position.distance_to(works.to_local(foot)) < 5.0:
			_clouds.append(node.position))
	var slow: Dictionary = await _through(stand, foot, 4.0)
	t.check("valve: a slow ball is answered, once, and opens nothing", slow["knocks"] == 1 and not valve["open"], str(slow))
	var fast: Dictionary = await _through(stand, foot, 26.0)
	t.check("valve: a fast one opens it, with that sound alone", valve["open"] and fast["knocks"] == 0, str(fast))
	t.check("valve: and makes it lean much more", fast["most"] > slow["most"] * 2.0 and fast["most"] > 0.12, "%s after %s" % [fast, slow])
	t.check("valve: the ball keeps its speed", fast["after"] > fast["before"] * 0.95, str(fast))
	var again: Dictionary = await _through(stand, foot, 26.0)
	t.check("valve: open it still answers", again["knocks"] == 1 and again["most"] > 0.12, str(again))
	t.check("valve: afterwards it stands straight", again["left"] < 0.0001)
	t.check("valve: opening lets out one soft cloud, the slow touch none", _clouds.size() == 1, str(_clouds))
	t.check("valve: and it is gone by itself", works.find_children("*", "", false, false).all(func(n: Node) -> bool: return not n is SteamPuff or n.position.distance_to(_clouds[0]) > 8.0))
	t.check("valve: its wheel is where it was", (valve["wheel"] as Node3D).global_position.distance_to(valve["at"]) < 0.001)


# Sends the ball over the foot at this speed, held on its line, and says what that did.
func _through(stand: Node3D, foot: Vector3, speed: float) -> Dictionary:
	var out := {"most": 0.0, "way": Vector3.ZERO, "before": 0.0, "after": 0.0}
	var player = g.player
	var run := 5.5
	var from := foot - Vector3.BACK * run
	from.y = g.ctx.terrain.height(from.x, from.z) + 1.05
	player.reset_to(from + Vector3.FORWARD * 12.0)
	await _ticks(6)
	player.reset_to(from, Vector3.BACK * speed)
	player.body().global_position = from
	_knocks = 0
	for i in int((run * 2.0 / speed + 0.4) * Engine.physics_ticks_per_second):
		var here: Vector3 = player.shown_position()
		var gone := here.z - foot.z
		if gone < -3.0:
			out["before"] = player.planar_velocity().length()
		elif gone > 0.0 and out["after"] == 0.0:
			out["after"] = player.planar_velocity().length()
		if speed < 10.0 and out["after"] == 0.0:
			var on := here.z + speed / Engine.physics_ticks_per_second
			player.reset_to(Vector3(foot.x, g.ctx.terrain.height(foot.x, on) + 1.02, on), Vector3.BACK * speed)
		await physics_frame
		var leans := stand.global_basis.y.normalized().angle_to(Vector3.UP)
		if leans > out["most"]:
			out["most"] = leans
			out["way"] = stand.global_basis.y
	out["knocks"] = _knocks
	player.reset_to(from + Vector3.FORWARD * 12.0)
	await _ticks(int(3.5 * Engine.physics_ticks_per_second))
	out["left"] = stand.global_basis.y.normalized().angle_to(Vector3.UP)
	return out


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _clouds_share() -> void:
	var one := SteamPuff.new(5.0)
	var two := SteamPuff.new(2.0)
	t.check("a second cloud makes no mesh and no material", one.mesh == two.mesh and one.material_override == two.material_override)
	for hz: int in [60, 90, 120]:
		var puff := SteamPuff.new()
		var ticks := 1
		while puff.step(1.0 / hz):
			ticks += 1
		t.check("%d Hz: a cloud lasts as long" % hz, absf(float(ticks) / hz - SteamPuff.LIFE_S) < 1.5 / hz, "%.3f s" % (float(ticks) / hz))
		puff.free()
	one.free()
	two.free()


func _same_at_any_rate() -> void:
	var seen := []
	for hz: int in [60, 90, 120]:
		var node := Node3D.new()
		var lean := Lean.new(node, 0.3)
		lean.knock(Vector3.BACK, 1.0)
		for i in hz / 10:
			lean.step(1.0 / hz)
		seen.append(node.basis.y.angle_to(Vector3.UP))
		MotionPrefs.reduced_motion = true
		lean.step(0.0)
		t.check("%d Hz: reduced motion shows less" % hz, node.basis.y.angle_to(Vector3.UP) < seen[-1] * 0.5)
		MotionPrefs.reduced_motion = false
		node.free()
	t.check("it leans the same at 60, 90 and 120 Hz", seen[0] > 0.05 and absf(seen[0] - seen[1]) < 0.0001 and absf(seen[1] - seen[2]) < 0.0001, str(seen))
