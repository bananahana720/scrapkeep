# smoke: solo timeout=300s fixed-fps=10
extends SceneTree

# A ball that leaves the Dam's crest at either end rolls on over the cliff. Forty rides off each end, at 10 to 40 m/s and up to
# 20 degrees askew, half of them back from the cliff onto the crest, at 60, 90 and 120 Hz in turn, without a key: from NEAR_M
# before the end to NEAR_M behind it the ball keeps KEEP of what the same ride keeps on the flat cliff behind the east end, and never
# leaves its height by more than LEVEL_M. Slow balls that coast to the end, one that rolls along the joint and one set down on it
# stay on top as well.
# Planted: with the ground beside the dam's end gone, as it was, slow balls sink into the gap.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const RIDES := 40
const CREST_Y := 100.0
const END_X := 200.0
const NEAR_M := 6.0
const PLAIN_X := 215.0
const KEEP := 0.95
const LEVEL_M := 0.2
# [how far inside (-) or outside (+) the end, z, along x, along z, speed]
const SLOW := [[-3.0, 622.0, 1.0, 0.0, 1.5], [-3.0, 622.0, 1.0, 0.0, 3.0], [-3.0, 622.0, 1.0, 0.0, 5.0],
	[1.0, 621.4, 1.0, 0.0, 0.0], [1.0, 621.5, 0.0, 1.0, 10.0]]
const SLOW_S := 1.5
const SUNK_M := 0.5
# The column of the ground's grid at the dam's end, from its face to where the cliff takes over.
const GAP_Z := [619.0, 639.0]
const GAP_M := 45.0
const IDLE := ["Presentation", "PresentationFx", "MachineEffects", "Hud", "Combat", "PlayerFxRoot"]

var t := T.new("dam_crest_ends_test")
var _game
var _plain := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.calm = true
	for i in 150:
		await physics_frame
	# Only the ball and the ground matter here.
	for node in _game.get_children():
		if String(node.name) in IDLE:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	for side: float in [1.0, -1.0]:
		var name := "east" if side > 0.0 else "west"
		for i in RIDES:
			await _fast(side, i, name)
		for hz: int in RATES:
			for ride: Array in SLOW:
				var low := await _slow(side, ride, hz)
				t.check("%s, %d Hz: a slow ball %s stays on top" % [name, hz, ride], low > -SUNK_M, "%.2f m" % low)
		var ground := _ground(side)
		var whole := _dig(ground, side)
		var sunk := await _slow(side, SLOW[1], 90)
		t.check("planted: %s, with the gap open again a slow ball sinks in" % name, sunk <= -SUNK_M, "%.2f m" % sunk)
		(ground.shape as HeightMapShape3D).map_data = whole
	Engine.physics_ticks_per_second = 90
	StageLocks.active = true
	_game.free()
	quit(t.verdict())


func _start(at: Vector3, speed: Vector3, hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	_game.player.source.hold = {}
	_game.player.reset_to(at, speed)
	_game.camera.snap(speed.normalized() if speed.length() > 0.1 else Vector3.RIGHT)


func _fast(side: float, i: int, name: String) -> void:
	var hz: int = RATES[i % RATES.size()]
	var speed := 10.0 + 30.0 * i / (RIDES - 1)
	var askew := deg_to_rad(-20.0 + 40.0 * float(i * 7 % RIDES) / (RIDES - 1))
	var way := Vector3(side * cos(askew), 0.0, sin(askew)) * (1.0 if i % 2 == 0 else -1.0)
	var z := 625.0 + 6.0 * float(i * 11 % RIDES) / (RIDES - 1)
	if not _plain.has(i):
		_plain[i] = await _cross(Vector3(PLAIN_X, CREST_Y + Tuning.RADIUS, z), way, speed, hz)
	var plain: Vector2 = _plain[i]
	var over := await _cross(Vector3(side * END_X, CREST_Y + Tuning.RADIUS, z), way, speed, hz)
	t.check("%s, %d Hz: %.0f m/s, %.0f degrees askew, %s keeps its speed" % [name, hz, speed, rad_to_deg(askew), "off the crest" if i % 2 == 0 else "onto it"],
		over.x > 0.0 and over.x >= plain.x * KEEP and over.y <= LEVEL_M, "%.1f m/s left, %.1f on the flat cliff, %.2f m off level" % [over.x, plain.x, over.y])


# x: the speed left NEAR_M behind the middle, 0 if it never gets there. y: how far the ball leaves its height on the way.
func _cross(middle: Vector3, way: Vector3, speed: float, hz: int) -> Vector2:
	_start(middle - way * NEAR_M * 1.5, way * speed, hz)
	var off := 0.0
	for i in int(NEAR_M * 5.0 / speed * hz):
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		var gone := (at - middle).dot(way)
		if gone > -NEAR_M:
			off = maxf(off, absf(at.y - middle.y))
		if gone > NEAR_M:
			return Vector2(Vector2(_game.player.state.velocity.x, _game.player.state.velocity.z).length(), off)
	return Vector2(0.0, off)


# How far under its place on the crest a slow ball gets.
func _slow(side: float, ride: Array, hz: int) -> float:
	_start(Vector3(side * (END_X + ride[0]), CREST_Y + Tuning.RADIUS, ride[1]), Vector3(side * ride[2], 0.0, ride[3]) * float(ride[4]), hz)
	var low := 0.0
	for i in int(SLOW_S * hz):
		await physics_frame
		low = minf(low, _game.player.ball_position().y - CREST_Y - Tuning.RADIUS)
	return low


func _ground(side: float) -> CollisionShape3D:
	for shape: CollisionShape3D in root.find_children("*", "CollisionShape3D", true, false):
		if shape.shape is HeightMapShape3D and shape.is_inside_tree():
			var half: float = (shape.shape.map_width - 1) * 0.5 * shape.global_transform.basis.get_scale().x
			if absf(shape.global_position.x - side * END_X) <= half and absf(shape.global_position.z - 630.0) <= half:
				return shape
	return null


static func _dig(ground: CollisionShape3D, side: float) -> PackedFloat32Array:
	var map: HeightMapShape3D = ground.shape
	var whole := map.map_data
	var data := whole.duplicate()
	for j in map.map_depth:
		for i in map.map_width:
			var at := ground.global_transform * Vector3(i - (map.map_width - 1) * 0.5, 0.0, j - (map.map_depth - 1) * 0.5)
			if absf(at.x - side * END_X) < 0.5 and at.z > GAP_Z[0] and at.z < GAP_Z[1]:
				data[j * map.map_width + i] -= GAP_M
	map.map_data = data
	return whole
