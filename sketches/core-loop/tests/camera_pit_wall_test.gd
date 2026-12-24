extends SceneTree

# The third fight in the Flume has a pit with sheer walls. A ball that rolls at one with the view to the side took the
# lens along into the rock, and the player saw the world from behind. And where the pit's plated wall came between the
# lens and the ball while the player looked up, the plate stayed shut and the ball was lost for half a second.
# PLANT --plant-swallows -> [the wall pushes the lens before it]
# PLANT --plant-shut-plate -> [a plate before the lens opens to a ball higher up]
# PLANT --plant-open-ramp -> [ground the ball climbs stays whole]
# PLANT --plant-open-floor -> [level ground before the ball stays whole]
const T := preload("res://tests/support/t.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CLEARS := "res://assets/shaders/chase_clearance.gdshaderinc"
# Where the ball starts, where it meets the wall, how fast it is, and the views in degrees to the left of its way.
# The pit is the one these runs come from: a level floor, and its walls 14 m high within 2 m. The Flume's has been filled since.
const FLOOR_Y := -14.0
const WALL := Vector2(272.0, 522.0)
const MIDDLE := Vector2(240.0, 490.0)
const WIDE := 65
const RUNS := [
	[Vector3(265.9, -13.0, 513.0), Vector3(269.1, -13.0, 512.2), 21.7, [60.0, 75.0, 90.0]],
	[Vector3(216.3, -13.0, 513.6), Vector3(219.9, -13.0, 519.1), 20.7, [60.0, 75.0, 90.0]],
]
const JUMP_M := 1.5
const SHOWS := 0.95
const OPEN := 0.1
# What chase_coverage() does with a surface near the line from the lens to the ball. The sums below are the same.
const SUMS := [
	"float chase_aperture = mix(3.8, 1.18 * horde_sight_ball.w, chase_fraction);",
	"float chase_deck = -0.95 + 0.6 * max(0.95 - dot(chase_ball, chase_view[1].xyz), 0.0) * (1.0 - chase_fraction);",
	"float chase_wall = (1.0 - smoothstep(0.35, 0.5, dot(chase_face, chase_view[1].xyz)))",
	"* (1.0 - smoothstep(0.4, 0.6, dot(chase_ball - chase_eye, chase_face)));",
	"chase_deck -= chase_under * (1.0 - chase_fraction) * smoothstep(0.7, 0.95, chase_under) * chase_wall;",
	"smoothstep(chase_deck, chase_deck + 0.5, chase_height)",
]


# The camera as it was: a sheer wall never pushes the lens.
class Swallowed extends "res://src/movement/chase_camera.gd":
	func _whole_from(_eye: Vector3, _ball: Vector3) -> bool:
		return false


# The usual walk does not count a lens in the rock of a wall. Here it counts for as long as the ball rolls. For a ball that
# rests at a wall the lens may stand in it, see camera_rock_test.
class Plain extends "res://tools/support/camera_walk.gd":
	var deepest := INF

	func _over(eye: Vector3) -> float:
		if _ball.state.velocity != Vector3.ZERO:
			deepest = minf(deepest, eye.y - float(floor_at.call(eye.x, eye.z)))
		return super(eye)

	func swallow(parent: Node3D) -> void:
		rig.free()
		rig = Swallowed.new()
		parent.add_child(rig)
		rig.set_process(false)
		rig.setup(_ball, Tuning.new())
		rig.cam.make_current()


var t := T.new("camera_pit_wall_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	await _pit()
	_plate()
	quit(t.verdict())


func _pit() -> void:
	var ground := _solid()
	await physics_frame
	await physics_frame
	var height := _height
	var low := INF
	var least := 1.0
	var jump := 0.0
	var where := ""
	var lost := ""
	for run: Array in RUNS:
		var way := ((run[1] as Vector3) - (run[0] as Vector3)).normalized()
		for turn: float in run[3]:
			for up: float in [0.0, 20.0]:
				for hz: int in [60, 90, 120]:
					var walk := Plain.new(world, height)
					if T.plant_active("--plant-swallows"):
						walk.swallow(world)
					var got := walk.roll(run[0], run[1], run[2], way.rotated(Vector3.UP, deg_to_rad(turn)), deg_to_rad(up), hz)
					walk.rig.free()
					var name := "at %s, view %d aside, %d up, %d Hz" % [run[0], turn, up, hz]
					if walk.deepest < low:
						low = walk.deepest
						where = name
					if got.least < least:
						least = got.least
						lost = name
					jump = maxf(jump, got.pace / hz)
	t.check("the wall pushes the lens before it", low > 0.0, "%.2f m over the ground where it is lowest, %s" % [low, where])
	t.check("the whole ball stays in sight on the way to the wall", least >= SHOWS, "%.0f%%, %s" % [least * 100.0, lost])
	t.check("the lens never jumps before the wall", jump <= JUMP_M, "%.2f m from one picture to the next" % jump)
	ground.free()


func _corner(x: float, z: float) -> float:
	return 0.0 if x >= WALL.x or z >= WALL.y else FLOOR_Y


# As a park answers: corners every 2 m and two triangles between them.
func _height(x: float, z: float) -> float:
	var at := Vector2(floorf(x * 0.5), floorf(z * 0.5)) * 2.0
	var part := (Vector2(x, z) - at) * 0.5
	var b := _corner(at.x + 2.0, at.y)
	var c := _corner(at.x, at.y + 2.0)
	if part.x + part.y <= 1.0:
		var a := _corner(at.x, at.y)
		return a + (b - a) * part.x + (c - a) * part.y
	var d := _corner(at.x + 2.0, at.y + 2.0)
	return d + (c - d) * (1.0 - part.x) + (b - d) * (1.0 - part.y)


func _solid() -> StaticBody3D:
	var data := PackedFloat32Array()
	for j in WIDE:
		for i in WIDE:
			data.append(_corner(MIDDLE.x + i * 2.0 - (WIDE - 1), MIDDLE.y + j * 2.0 - (WIDE - 1)))
	var map := HeightMapShape3D.new()
	map.map_width = WIDE
	map.map_depth = WIDE
	map.map_data = data
	var part := CollisionShape3D.new()
	part.shape = map
	part.scale = Vector3(2, 1, 2)
	var body := StaticBody3D.new()
	body.add_child(part)
	body.position = Vector3(MIDDLE.x, 0.0, MIDDLE.y)
	world.add_child(body)
	return body


func _plate() -> void:
	var text := FileAccess.get_file_as_string(CLEARS)
	t.check("the shader still does these sums", SUMS.all(func(sum: String) -> bool: return text.contains(sum)), CLEARS)
	# The lens stands lower than the ball and looks up at it, with an upright plate so far before it.
	var most := 0.0
	var where := ""
	for under: float in [1.0, 1.5, 2.0, 3.0]:
		for far: float in [5.0, 7.0, 9.0]:
			for before: float in [0.3, 1.0, 2.0, 3.0]:
				var ball := Vector3(0.0, under, -far)
				for side: Vector2 in [Vector2.ZERO, Vector2(0.8, 0.0), Vector2(-0.8, 0.0), Vector2(0.0, 0.8)]:
					var spot := (ball + Vector3(side.x, side.y, 0.0)) * (before / far)
					var kept := _kept(spot, ball, Vector3.BACK if not T.plant_active("--plant-shut-plate") else Vector3.UP)
					if kept > most:
						most = kept
						where = "ball %.1f m over the lens, %.0f m off, plate at %.1f m" % [under, far, before]
	t.check("a plate before the lens opens to a ball higher up", most <= OPEN, "%.2f of it left, %s" % [most, where])
	# Level ground 1 m under the ball, and a lens at least as high over it as the camera keeps it.
	var changed := 0.0
	for over: float in [0.35, 0.6, 1.0, 2.0, 4.0]:
		for far: float in [4.0, 7.0, 10.0]:
			var ball := Vector3(0.0, 1.0 - over, -far)
			for part in range(1, 10):
				for side: float in [0.0, 1.0, 2.5]:
					var spot := Vector3(side, -over, -far * part * 0.1)
					var now := _kept(spot, ball, Vector3.UP) - (0.2 if T.plant_active("--plant-open-floor") else 0.0)
					changed = maxf(changed, 1.0 - now)
	t.check("level ground before the ball stays whole", changed < 0.001, "%.3f of it is gone" % changed)
	# Ground that climbs to the ball, even or with a crest so round, and the lens close over it. The steepest is a kicker's end.
	var gone := 0.0
	where = ""
	for steep: float in [10.0, 30.0, 45.0, 60.0]:
		for bulge: float in [0.0, 0.2]:
			for over: float in [0.35, 0.6, 0.9, 1.2]:
				for far: float in [5.0, 8.0]:
					var out := Vector3(0.0, sin(deg_to_rad(steep)), -cos(deg_to_rad(steep)))
					var up := Vector3(0.0, -out.z, out.y)
					var ball := Vector3.DOWN * over + out * far + up * Tuning.RADIUS
					for part in range(1, 10):
						for side: float in [0.0, 1.0, 2.5]:
							var share := part * 0.1
							var spot := Vector3.DOWN * over + out * far * share + up * bulge * 4.0 * share * (1.0 - share) + Vector3.RIGHT * side
							var face := (up - out * bulge * 4.0 * (1.0 - 2.0 * share) / far).normalized()
							var kept := _kept(spot, ball, face if not T.plant_active("--plant-open-ramp") else Vector3.BACK)
							if spot.z < 0.0 and spot.z > ball.z and face.dot(-spot) > 0.0 and 1.0 - kept > gone:
								gone = 1.0 - kept
								where = "%d degrees, crest %.1f m, lens %.2f m over it, ball %.0f m off, at %.1f of the way" % [steep, bulge, over, far, share]
	t.check("ground the ball climbs stays whole", gone < 0.001, "%.2f of it is gone, %s" % [gone, where])


# chase_coverage() for a lens that looks level: how much of a surface at `at` is drawn, seen from the lens. `face` is the
# way out of that surface.
func _kept(at: Vector3, ball: Vector3, face: Vector3) -> float:
	var fraction := at.z / ball.z
	var radius := Vector2(at.x - ball.x * fraction, at.y - ball.y * fraction).length()
	var aperture := lerpf(3.8, 1.18 * Tuning.RADIUS, fraction)
	var edge := smoothstep(aperture, aperture + 1.35, radius)
	var seen := smoothstep(0.85, 2.6, -at.z) * lerpf(edge, 1.0, smoothstep(0.88, 1.0, fraction))
	var deck := -0.95 + 0.6 * maxf(0.95 - ball.y, 0.0) * (1.0 - fraction)
	var wall := (1.0 - smoothstep(0.35, 0.5, face.y)) * (1.0 - smoothstep(0.4, 0.6, (ball - at).dot(face)))
	deck -= ball.y * (1.0 - fraction) * smoothstep(0.7, 0.95, ball.y) * wall
	return lerpf(1.0, seen, smoothstep(deck, deck + 0.5, at.y - ball.y))
