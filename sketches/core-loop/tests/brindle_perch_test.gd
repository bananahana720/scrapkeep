extends SceneTree

const Perch := preload("res://src/presentation/brindle_perch.gd")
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


# PLANT --plant-distant-chair -> [90 Hz hoist clears the ball at warning size without changing aim]
# PLANT --plant-boiled-crossing -> [90 Hz raised slag spares the river and gives a full warning]
# PLANT --plant-endless-boil -> [abandoned boiler cools after two bank warnings]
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
		Works.heat_bank(mark, arena)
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
			mark.warn_seconds >= Rules.SLAG_WARN and not mark.contains(Vector3.RIGHT * 43.0) and mark.contains(Vector3.RIGHT * 51.0))
		mark.free()
		seat.free()
	var cycle := Rules.SLAG_WARN + Works.BANK_LIVE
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
