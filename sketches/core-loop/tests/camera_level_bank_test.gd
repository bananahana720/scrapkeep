extends SceneTree
# smoke: owns=res://src/movement/chase_camera.gd res://tools/support/camera_walk.gd

# The ball rolls straight across steep banks of the parks and the player looks level. A lens in the ground there has a band of dark
# stone along the lower edge of the picture. So it stays over the ground up to a quarter of the ball under that edge. No band
# may last longer than STONE_S, and in all the ball is cut for no longer than by the camera that never stood in the ground.
# With a steep wall behind the ball that holds as well: the lens goes into the ground only for a ball that is cut.
# PLANT --plant-tenth -> [a ball that stays on the ground: no band of dark stone lasts]
# PLANT --plant-wall -> [before a steep wall: no band of dark stone lasts]

const T := preload("res://tests/support/t.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")
# Where a roll passes, how fast, and which way it goes and the player looks, in degrees from +z towards +x.
const ROLLS := {
	"park_flume": [[147.5, 401.0, 14, -126, -81]],
	"park_pit": [[72.7, -10.1, 8, 36, -9], [-445.8, 119.6, 14, 104, 59], [-14.9, 77.3, 14, 0, 0], [-8.1, -267.6, 14, 0, 0]],
	"park_islands": [[-315.8, 134.5, 14, 41, 86]],
	"park_crown": [[59.3, -431.5, 14, -95, -140], [-55.1, -429.4, 14, 107, 152], [-54.4, 241.5, 14, 107, 152]],
}
# Rolls that come before a steep wall. The ball is whole from over the ground.
const WALLS := {
	"park_flume": [[14.3, -472.6, 20, 140, 185], [79.5, -46.0, 14, -133, -43], [147.5, 401.0, 14, -126, -81]],
	"park_islands": [[-314.6, 117.4, 14, -132, -222]],
}
const WALL_STONE_S := 0.3
const STANDS_S := 0.4
const BEFORE_S := 0.5
const ROLLS_S := 1.8
const FAR_M := 28
const STONE := 0.025
const OUT := 0.1
const STONE_S := 0.6
# Seconds of all these rolls together, measured on the camera that never stood in the ground: a ball glued to it, and one that flies.
const CUT_S := Vector2(6.8, 4.6)
const HALF := 0.5


# As it was: a tenth of the ball under the edge sends the lens into the ground.
class Tenth extends "res://src/movement/chase_camera.gd":
	var _asks := false

	func _low_edge(lens: Vector3) -> float:
		return super(lens) + (2.0 * asin(minf(ROOM_BALL_R / lens.length(), 1.0)) * (DROP_OUT.x - 0.155) if _asks else 0.0)

	func _fits_over(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
		_asks = true
		var fits := super(ball, desired, floor_at)
		_asks = false
		return fits


# As it was: with a steep wall behind the ball the lens goes into the ground, whole ball or not.
class Wall extends "res://src/movement/chase_camera.gd":
	func _fits_over(ball: Vector3, desired: Vector3, floor_at: Callable) -> bool:
		var walled := _walled
		var held := _drop
		_walled = false
		_drop = false
		_land(ball, desired, floor_at)
		var wall := _walled
		_walled = walled
		_drop = held
		return super(ball, desired, floor_at) and not wall


class Roll extends "res://tools/support/camera_walk.gd":
	var _gravity := Tuning.new().f("gravity")

	func plant(parent: Node3D, lens: Node3D) -> void:
		rig.free()
		rig = lens
		parent.add_child(rig)
		rig.set_process(false)
		rig.setup(_ball, Tuning.new())
		rig.cam.make_current()

	# Answers for how long at a time the picture has a band of dark stone, for how long in all more than a tenth of the ball is
	# under the lower edge, and how much of it at most.
	func go(row: Array, flies: bool, hz: int) -> Dictionary:
		var out := {"stone": 0.0, "cut": 0.0, "peak": 0.0}
		var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row[3]))
		var place: Vector3 = Vector3(row[0], 0, row[1]) - way * row[2] * BEFORE_S
		var step := 1.0 / hz
		_ball.at = _on_ground(place, float(floor_at.call(place.x, place.z)) + 1.0)
		_ball.state.grounded = true
		_ball.state.velocity = way * row[2]
		rig.snap(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row[4])), 0.0)
		var falls := 0.0
		var physics := 1.0
		var shown := Vector3.INF
		var stone := 0.0
		for tick in int((STANDS_S + ROLLS_S) * hz):
			var counts := tick >= int(STANDS_S * hz)
			if counts:
				place += way * row[2] * step
				var next := _on_ground(place, float(floor_at.call(place.x, place.z)) + 1.0)
				falls -= _gravity * step
				if flies and _ball.at.y + falls * step > next.y:
					next.y = _ball.at.y + falls * step
				else:
					falls = minf((next.y - _ball.at.y) / step, 0.0)
				_ball.at = next
				_ball.state.velocity = way * row[2] + (Vector3.UP * falls if flies else Vector3.ZERO)
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			var eye := rig.cam.global_position
			shown = eye - _ball.at
			if not counts: continue
			var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
			var dark := _stone(eye, half)
			var gone := _gone(eye, half)
			stone = stone + step if dark > STONE else 0.0
			out.stone = maxf(out.stone, stone)
			out.cut += step if gone > OUT else 0.0
			out.peak = maxf(out.peak, gone)
		return out

	# The share of the ball's face under the lower edge of the picture.
	func _gone(eye: Vector3, half: float) -> float:
		var way := (_ball.at - eye).normalized()
		var side := way.cross(Vector3.UP).normalized()
		var up := side.cross(way)
		var gone := 0
		for k in 100:
			var spot := Vector2.from_angle(TAU * 0.618034 * k) * sqrt((k + 0.5) / 100)
			var local := rig.cam.global_basis.inverse() * (_ball.at + side * spot.x + up * spot.y - eye)
			gone += int(local.y < local.z * half)
		return gone / 100.0

	# The share of the picture whose sight lines never leave the ground: that is painted as dark stone.
	func _stone(eye: Vector3, half: float) -> float:
		if eye.y >= float(floor_at.call(eye.x, eye.z)):
			return 0.0
		var held := 0
		for j in 12:
			for i in 20:
				var way := (rig.cam.global_basis * Vector3(((i + 0.5) / 10.0 - 1.0) * half * ASPECT, (1.0 - (j + 0.5) / 6.0) * half, -1.0)).normalized()
				var inside := true
				for m in range(1, FAR_M + 1):
					if eye.y + way.y * m > float(floor_at.call(eye.x + way.x * m, eye.z + way.z * m)):
						inside = false
						break
				held += int(inside)
		return held / 240.0


var t := T.new("camera_level_bank_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	ParkTerrain.draw_regions = false
	var walls := {"stone": 0.0, "peak": 0.0, "at": ""}
	var most := {false: {"stone": 0.0, "cut": 0.0, "peak": 0.0, "at": ""}, true: {"stone": 0.0, "cut": 0.0, "peak": 0.0, "at": ""}}
	for row: Dictionary in ParkDefs.DEFS:
		if ROLLS.has(row.map):
			await _park(row, most, walls)
	for flies: bool in most:
		var had: Dictionary = most[flies]
		var ball := "a ball that flies" if flies else "a ball that stays on the ground"
		var limit := CUT_S.y if flies else CUT_S.x
		t.check(ball + ": no band of dark stone lasts", had.stone <= STONE_S, "%.2f s, %s" % [had.stone, had.at])
		t.check(ball + ": it is cut for no longer than from over the ground", had.cut <= limit, "%.2f s of %.1f s" % [had.cut, limit])
		t.check(ball + ": never half of it is under the lower edge", had.peak < HALF, "%.0f%%" % (had.peak * 100.0))
	t.check("before a steep wall: no band of dark stone lasts", walls.stone <= WALL_STONE_S, "%.2f s, %s" % [walls.stone, walls.at])
	t.check("before a steep wall: never half of the ball is under the lower edge", walls.peak < HALF, "%.0f%%" % (walls.peak * 100.0))
	quit(t.verdict())


func _park(row: Dictionary, most: Dictionary, walls: Dictionary) -> void:
	var land := ParkTerrain.new()
	root.add_child(land)
	land.start(row.map, Terrain.map_named(row.map, row.stage), false)
	await physics_frame
	await physics_frame
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(land.heights, x, z, land.holes, land.under)
	for roll: Array in ROLLS[row.map]:
		for flies: bool in most:
			var had: Dictionary = most[flies]
			for hz: int in [60, 120]:
				var walk := Roll.new(world, height)
				if T.plant_active("--plant-tenth"):
					walk.plant(world, Tenth.new())
				var got := walk.go(roll, flies, hz)
				walk.rig.free()
				had.peak = maxf(had.peak, got.peak)
				had.cut += got.cut * 0.5
				if got.stone > had.stone:
					had.stone = got.stone
					had.at = "%s %s, %d Hz" % [row.map, roll, hz]
	for roll: Array in WALLS.get(row.map, []):
		for hz: int in [60, 120]:
			var walk := Roll.new(world, height)
			if T.plant_active("--plant-wall"):
				walk.plant(world, Wall.new())
			var got := walk.go(roll, true, hz)
			walk.rig.free()
			walls.peak = maxf(walls.peak, got.peak)
			if got.stone > walls.stone:
				walls.stone = got.stone
				walls.at = "%s %s, %d Hz" % [row.map, roll, hz]
	land.free()
