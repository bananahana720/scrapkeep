extends SceneTree
# smoke: owns=res://src/movement/chase_camera.gd res://tools/support/camera_walk.gd

# The hoist of the Pit's Warden is a ramp and an ore skip, both hollow skins. A lens wholly inside one touches nothing, and
# its picture is the skin from behind, or the ball riding on nothing. Two rolls of a player end on the skip with a hard
# landing and with a slam. The lens stays over the iron all the way and the view stays the player's.
# PLANT --plant-hollow -> [landing: the lens is never inside the iron]

const T := preload("res://tests/support/t.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const DECK := Vector3(0.0, -103.95, 255.0)
# Its radius and its depth.
const DISH := Vector2(35.0, 4.0)
const WIDE := 121
# Seconds, the ball's place and its speed. Where that is lower than the iron or the ground, the ball lies on top.
const LANDING := [[0.0, Vector3(60.6, -96.5, 243.8), Vector3(-10.6, 3.0, 9.9)], [1.1, Vector3(48.5, -94.2, 255.8), Vector3(-11.1, 13.0, 11.8)], [1.65, Vector3(42.4, -90.3, 262.3), Vector3(-11.3, 0.0, 11.5)],
	[2.41, Vector3(33.5, -97.6, 271.1), Vector3(-11.5, -19.3, 10.6)], [2.47, Vector3(32.9, -98.9, 271.7), Vector3.ZERO], [2.67, Vector3(32.9, -98.9, 271.7), Vector3.ZERO], [3.3, Vector3(25.6, -98.9, 282.6), Vector3(-11.6, 0.0, 17.5)]]
const SLAM := [[0.0, Vector3(16.4, -106.6, 258.3), Vector3(19.0, 6.5, 0.2)], [0.42, Vector3(24.5, -103.9, 258.3), Vector3(1.1, 11.8, -1.2)], [1.0, Vector3(26.8, -97.6, 257.3), Vector3(1.0, -25.0, -1.0)],
	[1.17, Vector3(27.9, -101.8, 256.9), Vector3.ZERO], [1.27, Vector3(27.9, -101.8, 256.9), Vector3.ZERO], [1.53, Vector3(23.4, -104.4, 256.3), Vector3(-19.0, -7.0, -2.0)], [1.9, Vector3(16.6, -106.8, 255.7), Vector3(-20.0, -7.0, -2.0)]]
# The lens may touch the skin's edge by less than its near plane.
const TOUCH_M := 0.02
const SEEN := 0.5
const HIDDEN_S := 0.1
const JUMP_M := 0.8


class Hollow extends "res://src/movement/chase_camera.gd":
	func _ramp_over(_at: Vector3, _floor_at: Callable) -> float:
		return -INF


# The Pit's own bowl round the headframe, as its layout has it, for the hoist reads its dish from there.
class Layout:
	var ok := true
	var park := {"park_rows": [{"element": "bowl", "at": [DECK.x, DECK.z], "size": [DISH.x * 2.0, DISH.y]}]}

	func warden_spec() -> Dictionary:
		return {}


class Dish:
	func map() -> Layout:
		return Layout.new()

	func height(x: float, z: float) -> float:
		var out := Vector2(x - DECK.x, z - DECK.z).length() / DISH.x
		return DECK.y + DISH.y * minf(out * out, 1.0)


class Roll extends "res://tools/support/camera_walk.gd":
	func plant(parent: Node3D) -> void:
		rig.free()
		rig = Hollow.new()
		parent.add_child(rig)
		rig.set_process(false)
		rig.setup(_ball, Tuning.new())
		rig.cam.make_current()

	# Answers how deep in the iron the lens was, for how long less than half of the ball was in sight, the longest step of
	# the picture and how far the view turned.
	func along(path: Array, look: Vector3, hz: int, hoist: Rig) -> Dictionary:
		var out := {"deep": -INF, "hidden": 0.0, "jump": 0.0, "turned": 0.0}
		var step := 1.0 / hz
		var physics := 1.0
		var shown := Vector3.INF
		var before := Vector3.INF
		var hidden := 0.0
		var k := 0
		_ball.at = path[0][1]
		_ball.state.velocity = path[0][2]
		_ball.state.grounded = false
		rig.snap(look, 0.0)
		var yaw := rig.yaw
		for tick in int(path[-1][0] * hz):
			var now := tick * step
			while now > path[k + 1][0]:
				k += 1
			var share: float = (now - path[k][0]) / (path[k + 1][0] - path[k][0])
			_ball.at = (path[k][1] as Vector3).lerp(path[k + 1][1], share)
			_ball.at.y = maxf(_ball.at.y, maxf(hoist.surface(_ball.at.x, _ball.at.z), float(floor_at.call(_ball.at.x, _ball.at.z))) + 1.0)
			_ball.state.velocity = (path[k][2] as Vector3).lerp(path[k + 1][2], share)
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			var eye := rig.cam.global_position
			shown = eye - _ball.at
			var local := rig.cam.global_basis.inverse() * -shown
			if now >= WARM_S:
				out.deep = maxf(out.deep, hoist.surface(eye.x, eye.z) - eye.y)
				hidden = hidden + step if _share(eye, tan(deg_to_rad(rig.cam.fov) * 0.5)) < SEEN else 0.0
				out.hidden = maxf(out.hidden, hidden)
				if before.is_finite():
					out.jump = maxf(out.jump, local.distance_to(before) * hz / 60.0)
			before = local
			out.turned = maxf(out.turned, absf(angle_difference(rig.yaw, yaw)) + absf(rig.pitch))
		return out


var t := T.new("camera_ramp_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	var dish := Dish.new()
	_solid(dish)
	var hoist := Rig.new()
	world.add_child(hoist)
	hoist.build(DECK, [0, 90], dish, Hoist.new(2))
	await physics_frame
	await physics_frame
	var ways := {"landing": [LANDING, [Vector3(-0.72, 0, 0.69)]],
		"slam": [SLAM, [Vector3.LEFT, Vector3(-1, 0, -1).normalized(), Vector3(-1, 0, 1).normalized(), Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]]}
	for name: String in ways:
		var most := {"deep": -INF, "hidden": 0.0, "jump": 0.0, "turned": 0.0}
		var at := {}
		for look: Vector3 in ways[name][1]:
			for hz: int in [60, 90, 120]:
				var walk := Roll.new(world, dish.height)
				if T.plant_active("--plant-hollow"):
					walk.plant(world)
				var got := walk.along(ways[name][0], look, hz, hoist)
				walk.rig.free()
				for key: String in got:
					if got[key] > most[key]:
						most[key] = got[key]
						at[key] = "view %s, %d Hz" % [look.snappedf(0.1), hz]
		t.check("%s: the lens is never inside the iron" % name, most.deep <= TOUCH_M, "%.2f m, %s" % [most.deep, at.get("deep", "")])
		t.check("%s: the ball stays in sight" % name, most.hidden <= HIDDEN_S, "less than half of it for %.2f s, %s" % [most.hidden, at.get("hidden", "")])
		t.check("%s: the lens never jumps" % name, most.jump <= JUMP_M, "%.2f m from one picture to the next, %s" % [most.jump, at.get("jump", "")])
		t.check("%s: the view stays the player's" % name, most.turned == 0.0, "%.4f" % most.turned)
	quit(t.verdict())


# The dish as solid ground, on the parks' grid of 2 m.
func _solid(dish: Dish) -> void:
	var data := PackedFloat32Array()
	for j in WIDE:
		for i in WIDE:
			data.append(dish.height(DECK.x + i * 2.0 - (WIDE - 1), DECK.z + j * 2.0 - (WIDE - 1)))
	var map := HeightMapShape3D.new()
	map.map_width = WIDE
	map.map_depth = WIDE
	map.map_data = data
	var part := CollisionShape3D.new()
	part.shape = map
	part.scale = Vector3(2, 1, 2)
	var body := StaticBody3D.new()
	body.add_child(part)
	body.position = Vector3(DECK.x, 0.0, DECK.z)
	world.add_child(body)
