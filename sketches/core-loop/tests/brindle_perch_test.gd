extends SceneTree
# guards: src/presentation/arena_bowl_lighting.gd step mount
# guards: src/presentation/brindle_perch.gd travel

const Perch := preload("res://src/presentation/brindle_perch.gd")
const River := preload("res://src/presentation/brindle_river.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Arena := preload("res://src/boss/arena.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const T := preload("res://tests/support/t.gd")


class Floor:
	extends Node3D
	const FLOOR_R := Arena.FLOOR_R
	const BANK_R := Arena.BANK_R

	func ground(_at: Vector3) -> float:
		return global_position.y


# PLANT --plant-high-seat -> [90 Hz chair back clears the bridge on a high jump and dismount]
# PLANT --plant-distant-chair -> [90 Hz hoist clears the ball at warning size without changing aim]
# PLANT --plant-boiled-crossing -> [90 Hz raised slag spares the river and gives a full warning]
# PLANT --plant-endless-boil -> [abandoned boiler cools after two bank warnings]
# PLANT --plant-snap-hoist -> [90 Hz a quick turn cannot drag the bridge]
# PLANT --plant-cut-lines -> [90 Hz the empty chair swings on two connected lines]
# PLANT --plant-short-jib -> [a distant sweep carries the old width out to the stopped ball]
var _t := T.new("brindle_perch_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bowl := Node3D.new()
	root.add_child(bowl)
	var camera := Camera3D.new()
	bowl.add_child(camera)
	var arena := Floor.new()
	bowl.add_child(arena)
	var ball := Vector3.UP
	var ship := Node3D.new()
	bowl.add_child(ship)
	var steel := StandardMaterial3D.new()
	for hz: int in [60, 90, 120]:
		var mark := Hazard.new()
		Works.heat_bank(mark, arena, Vector3.RIGHT * 51.0, Vector3.ZERO)
		if hz == 90 and T.plant_active("--plant-boiled-crossing"):
			mark.r_in = 35.0
		var seat := Perch.new()
		bowl.add_child(seat)
		seat.build(arena, ship, steel)
		seat.warn(mark.warn_seconds)
		var rider := seat.get_node("Signalman") as Node3D
		var good := true
		var tick := 1.0 / hz
		var missed := 0
		var lowest := 1.0
		for i in 2 * hz:
			var arc := float(i) / hz
			camera.global_position = ball + Vector3(0, 4, 11).rotated(Vector3.UP, arc)
			camera.look_at(ball + Vector3.UP * 1.7)
			var pose := camera.global_transform
			seat.travel(ball, camera, tick)
			if hz == 90 and T.plant_active("--plant-distant-chair"):
				rider.scale = Vector3.ONE * 0.25
			var top := camera.unproject_position(rider.to_global(Vector3.UP * 3.0))
			var base := camera.unproject_position(rider.global_position)
			var height := absf(base.y - top.y)
			var size := root.get_visible_rect().size
			var share := height / size.y
			lowest = minf(lowest, share)
			var edge := camera.unproject_position(ball + camera.global_basis.x * 1.15)
			var centre := camera.unproject_position(ball)
			var gap := ((base + top) * 0.5 - centre).abs() - Vector2(0.4, 0.5) * height
			if share < 0.12 or not root.get_visible_rect().has_point(top) or not root.get_visible_rect().has_point(base) or gap.max(Vector2.ZERO).length() < edge.distance_to(centre):
				missed += 1
			good = good and pose == camera.global_transform
		_t.check("%d Hz hoist clears the ball at warning size without changing aim" % hz,
			good and missed <= 0.15 * 2 * hz, "%d misses, %.3f minimum" % [missed, lowest])
		_t.check("%d Hz raised slag spares the river and gives a full warning" % hz,
			mark.warn_seconds >= Rules.SLAG_WARN and River.WATER_EDGE >= 41.5
			and not mark.contains(Vector3.RIGHT * River.WATER_EDGE)
			and mark.contains(Vector3.RIGHT * 43.0) and mark.contains(Vector3.RIGHT * 51.0)
			and not mark.contains(Vector3.LEFT * 43.0),
			"water %.2f, marked runoff %.2f" % [River.WATER_EDGE, mark.r_in])
		_rig(seat, camera, ball, hz)
		_clearance(arena, ship, camera, steel, hz)
		mark.free()
		seat.free()
	var cycle := Rules.SLAG_WARN + Works.BANK_LIVE + Works.BANK_GAP
	var third := Rules.EJECT_FLIGHT + 2.0 * cycle
	var abandoned := 3 if T.plant_active("--plant-endless-boil") else 4
	_t.check("abandoned boiler cools after two bank warnings",
		Works.bank_ready(4, Rules.EJECT_FLIGHT) and Works.bank_ready(4, third - cycle)
			and not Works.bank_ready(abandoned, third) and Works.bank_ready(3, third))
	var far := Rules.CRANE_BAND if T.plant_active("--plant-short-jib") else Works.sweep_band(30.0)
	_t.check("a distant sweep carries the old width out to the stopped ball",
		far.x < 30.0 and far.y > 30.0 and far.y - far.x == Rules.CRANE_BAND.y - Rules.CRANE_BAND.x)
	bowl.free()
	quit(_t.verdict())


func _rig(seat: Perch, camera: Camera3D, ball: Vector3, hz: int) -> void:
	var dt := 1.0 / hz
	var bridge := seat.get_node("PolarCrane/Bridge") as Node3D
	var truck := bridge.get_node("Trolley") as Node3D
	var start := bridge.global_basis.x
	var old_x := truck.position.x
	camera.rotate_y(PI * 0.45)
	seat.travel(ball, camera, dt)
	if hz == 90 and T.plant_active("--plant-snap-hoist"):
		bridge.rotate_y(PI * 0.45)
	_t.check("%d Hz a quick turn cannot drag the bridge" % hz,
		start.angle_to(bridge.global_basis.x) <= Perch.Polar.TURN * dt + 0.0001
		and absf(truck.position.x - old_x) <= Perch.Polar.RUN * dt + 0.0001)
	seat.occupied(false)
	for i in hz / 2:
		seat.travel(ball, camera, dt)
	var lines := 0
	for node in bridge.get_parent().get_children():
		if node is MeshInstance3D:
			var half: Vector3 = node.global_basis.y * 0.5
			if hz == 90 and T.plant_active("--plant-cut-lines"):
				half *= 0.5
			if (node.global_position - half).distance_to(seat.global_position) < 2.5 \
					and (node.global_position + half).distance_to(truck.global_position) < 1.9:
				lines += 1
	_t.check("%d Hz the empty chair swings on two connected lines" % hz,
		lines == 2 and seat.visible and not seat.get_node("Signalman").visible
		and (seat.global_position - truck.global_position).slide(Vector3.UP).length() > 1.0)


func _clearance(arena: Floor, ship: Node3D, camera: Camera3D, steel: Material, hz: int) -> void:
	var seat := Perch.new()
	arena.add_child(seat)
	seat.build(arena, ship, steel)
	var back := seat.find_child("Frame", true, false) as MeshInstance3D
	var bridge := seat.get_node("PolarCrane/Bridge") as Node3D
	var overhead := bridge.find_children("*", "VisualInstance3D", true, false)
	var gap := INF
	for i in hz * 2:
		if i == hz:
			seat.occupied(false)
		camera.rotate_y(3.0 / hz)
		seat.travel(Vector3(33, 21, 0), camera, 1.0 / hz)
		if hz == 90 and i == 0 and T.plant_active("--plant-high-seat"):
			seat.position.y = Perch.Polar.HEIGHT
		var top := (back.global_transform * back.get_aabb()).end.y
		for node: VisualInstance3D in overhead:
			var bounds := node.global_transform * node.get_aabb()
			gap = minf(gap, bounds.position.y - top)
	_t.check("%d Hz chair back clears the bridge on a high jump and dismount" % hz,
		gap > 0.5 and gap < INF, "%.2f m minimum vertical gap" % gap)
	seat.free()
