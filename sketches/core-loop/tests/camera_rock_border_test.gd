extends SceneTree

# A ball that trembles at the foot of a sheer wall takes the lens into the rock and out of it many times a second. The
# rock goes once and stays gone until the lens is well before the face, so nothing blinks.
# PLANT --plant-one-border -> [60 Hz: the Sinkhole's back wall: a ball that trembles makes the rock go or come back once at most]
# PLANT --plant-stays-gone -> [60 Hz: the Sinkhole's back wall: the rock is back a metre before the face]
const T := preload("res://tests/support/t.gd")
const Walk := preload("res://tools/support/camera_walk.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const RATES := [60, 90, 120]
const FOOT := Vector3(37.095, -95.858, 405.598)
const INTO := Vector3(24.0, 0.0, 25.9)
const TREMBLE_M := 0.15
const TREMBLES := 2.0
const LASTS_S := 3.0
# Where the ball stands before the wall. Somewhere in between the lens is right at the face.
const OFF_M := Vector2(5.4, 6.9)
const OFF_STEP_M := 0.05
const SOFT_M := 0.3
var t := T.new("camera_rock_border_test")


# A planted fault: the rock is back as soon as the lens is out of it.
class OneBorder extends "res://src/movement/chase_camera.gd":
	func _before_face(_eye: Vector3, _floor_at: Callable) -> bool:
		return false


# A planted fault: the rock never comes back.
class StaysGone extends "res://src/movement/chase_camera.gd":
	func _before_face(_eye: Vector3, _floor_at: Callable) -> bool:
		return true


class Ride extends "res://tools/support/camera_walk.gd":
	var told := false
	var stood := Vector3.ZERO

	func swap(parent: Node3D, other: Chase) -> void:
		rig.free()
		rig = other
		parent.add_child(rig)
		rig.set_process(false)
		rig.setup(_ball, Tuning.new())
		rig.cam.make_current()

	func begin(at: Vector3, look: Vector3) -> void:
		_ball.at = at
		_ball.state.velocity = Vector3.ZERO
		_ball.state.grounded = true
		rig.snap(look, 0.03)
		stood = Vector3.INF

	# One picture. Answers whether the rock is gone, and whether what lies behind it is stone.
	func picture(at: Vector3, hz: int) -> Array[bool]:
		_ball.at = at
		_tick_arm()
		rig._process(1.0 / hz)
		told = false
		rig.frame_pod(floor_at, _hear, stood)
		stood = rig.cam.global_position - at
		return [told, told and rig.stone_behind() > 0.0]

	func over() -> float:
		var eye := rig.cam.global_position
		return eye.y - float(floor_at.call(eye.x, eye.z))

	func _hear(_eye: Vector3, _at: Vector3, depth: float) -> void:
		told = told or depth > -SOFT_M


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := ParkTerrain.draw_regions
	ParkTerrain.draw_regions = false
	var row: Dictionary = ParkDefs.DEFS.filter(func(def: Dictionary) -> bool: return def.map == "park_sinkhole")[0]
	var ground := ParkTerrain.new()
	root.add_child(ground)
	ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
	await physics_frame
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)
	var ride := Ride.new(ground, height)
	if T.plant_active("--plant-one-border"):
		ride.swap(ground, OneBorder.new())
	elif T.plant_active("--plant-stays-gone"):
		ride.swap(ground, StaysGone.new())
	var way := INTO.normalized()
	for hz: int in RATES:
		var most := Vector2i.ZERO
		var worst := ""
		var crossed := 0
		var off := OFF_M.x
		while off <= OFF_M.y:
			var turns := Vector2i.ZERO
			var faces := 0
			var was: Array[bool] = []
			var under := false
			ride.begin(FOOT - way * off, -way)
			for i in range(-hz, int(LASTS_S * hz)):
				var now := ride.picture(FOOT - way * (off + TREMBLE_M * sin(maxf(float(i) / hz, 0.0) * TAU * TREMBLES)), hz)
				var deep := ride.over() < 0.0
				if i > 0:
					turns += Vector2i(int(now[0] != was[0]), int(now[1] != was[1]))
					faces += int(deep != under)
				was = now
				under = deep
			crossed = maxi(crossed, faces)
			if turns.x + turns.y > most.x + most.y:
				worst = "%.2f m before the wall" % off
			most = Vector2i(maxi(most.x, turns.x), maxi(most.y, turns.y))
			off += OFF_STEP_M
		print("BORDER %d Hz: the lens crosses the face %d times, the rock changes %d times, the stone behind it %d times, %s" % [hz, crossed, most.x, most.y, worst])
		var _ok1: bool = t.check("%d Hz: the trembling lens does cross the face" % hz, crossed >= 8, str(crossed))
		var _ok2: bool = t.check("%d Hz: the Sinkhole's back wall: a ball that trembles makes the rock go or come back once at most" % hz, most.x <= 1 and most.y <= 1, "%s %s" % [most, worst])
		# In and out for good.
		ride.begin(FOOT - way * 10.0, -way)
		var before := false
		var within := false
		var far := false
		var changes := 0
		var last := false
		for i in hz * 6:
			var now := ride.picture(FOOT - way * 10.0 * absf(1.0 - float(i) / hz / 3.0), hz)[0]
			if i == int(hz / 4.0):
				before = now
			elif i == hz * 3:
				within = now
			changes += int(i > 0 and now != last)
			last = now
			far = now
		var _ok3: bool = t.check("%d Hz: the Sinkhole's back wall: whole before the lens was in it, gone within" % hz, not before and within, "%s %s" % [before, within])
		var _ok4: bool = t.check("%d Hz: the Sinkhole's back wall: the rock is back a metre before the face" % hz, not far and changes == 2, "%s %d" % [far, changes])
	ground.free()
	ParkTerrain.draw_regions = original
	quit(t.verdict())
