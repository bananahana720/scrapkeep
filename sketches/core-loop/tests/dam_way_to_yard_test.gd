extends SceneTree

# Whoever follows the goal's arrow from behind the powerhouse gets to the Warden's yard. In the real Dam a ball stands at
# points of the pocket between the powerhouse, the haul road and the dam's foot, its camera turned once to the goal, and
# rolls with the forward key alone. Every one is past the narrows (x 60) in the time a ball takes over that distance on
# open ground: START_S to get going, then PACE_MPS. Two start further east, where the abutment meets the dam.
# From the top of the abutment, in the corner under the canyon wall, the ramp carries a ball north and past the
# powerhouse, so forward alone does not lead to the Warden from there. Asked is only that nothing holds the ball: it
# comes down to the floor by itself and never stands still for more than STILL_S.
# Told, not checked: the same from the slope above the powerhouse and from its roof.
# Planted: a ball that is aimed at the powerhouse's back wall does not get there. With a slot open in the corner again,
# the ball at the top of the abutment stays in it.
# smoke: solo timeout=300s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const FROM := [[102, 560], [102, 608], [116, 560], [116, 608], [130, 560], [130, 608], [144, 560], [144, 608],
	[116, 584], [144, 584], [150, 625], [170, 617]]
const ALSO_FROM := [[120, 400], [120, 530]]
const TOP := Vector2(199, 612)
const TOP_S := 10.0
const TOP_FAR_M := 60.0
const FLOOR_M := 4.0
const STILL_S := 1.0
# The slot in the corner: three points of the ground's grid wide, from the canyon wall to the ramp. It stays above the
# depth at which the game lifts a fallen ball out (RESCUE_DEPTH, flow.gd).
const SLOT := Rect2i(196, 598, 4, 16)
const SLOT_M := 12.0
const PAST_X := 60.0
const START_S := 0.6
const PACE_MPS := 12.0

var t := T.new("dam_way_to_yard_test")
var _game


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
	var beacon: Array = _game.ctx.terrain.map().park.landmark.beacon
	var goal := Vector2(beacon[0], beacon[1])
	for from: Array in FROM:
		var went: Dictionary = await _roll(Vector2(from[0], from[1]), goal, _time(from, goal))
		t.check("from (%d, %d) forward alone leads past the narrows" % from, went.passed, str(went))
	var lost: Dictionary = await _roll(Vector2(116, 560), Vector2(120, 500), _time(FROM[2], goal))
	t.check("planted: aimed at the powerhouse's back wall it does not", not lost.passed, str(lost))
	var freed := await _come_down(goal)
	t.check("from the top of the abutment nothing holds the ball", _is_free(freed), str(freed))
	var ground := _ground(root)
	var whole := _dig(ground, SLOT, SLOT_M)
	var held := await _come_down(goal)
	t.check("planted: with the slot in the corner open again it stays there", not _is_free(held), str(held))
	(ground.shape as HeightMapShape3D).map_data = whole
	for from: Array in ALSO_FROM:
		print("told: from (%d, %d) %s" % [from[0], from[1], await _roll(Vector2(from[0], from[1]), goal, 14.0)])
	StageLocks.active = true
	_game.free()
	quit(t.verdict())


func _time(from: Array, goal: Vector2) -> float:
	var way := goal - Vector2(from[0], from[1])
	return START_S + way.length() * (from[0] - PAST_X) / absf(way.x) / PACE_MPS


func _roll(from: Vector2, goal: Vector2, seconds: float) -> Dictionary:
	var player = _game.player
	player.source.hold = {}
	player.reset_to(Vector3(from.x, _game.ctx.terrain.height(from.x, from.y) + 1.1, from.y), Vector3.ZERO)
	_game.camera.snap(Vector3(goal.x - from.x, 0.0, goal.y - from.y).normalized())
	for i in 5:
		await physics_frame
	var hz := Engine.physics_ticks_per_second
	var still := 0.0
	var path := []
	for i in int(seconds * hz):
		player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		var at: Vector3 = player.shown_position()
		if player.state.velocity.length() < 1.5 and i > hz / 2:
			still += 1.0 / hz
		if i % hz == 0:
			path.append("(%.0f %.0f %.0f)" % [at.x, at.y, at.z])
		if at.x < PAST_X:
			return {"passed": true, "s": snappedf(float(i) / hz, 0.1), "still_s": snappedf(still, 0.1), "path": " ".join(path)}
	var end: Vector3 = player.shown_position()
	return {"passed": false, "end": end.round(), "still_s": snappedf(still, 0.1), "path": " ".join(path)}


# Forward alone from the top of the abutment: where the ball is after TOP_S and its longest stand on the way.
func _come_down(goal: Vector2) -> Dictionary:
	var player = _game.player
	player.source.hold = {}
	player.reset_to(Vector3(TOP.x, _game.ctx.terrain.height(TOP.x, TOP.y) + 1.1, TOP.y), Vector3.ZERO)
	_game.camera.snap(Vector3(goal.x - TOP.x, 0.0, goal.y - TOP.y).normalized())
	var hz := Engine.physics_ticks_per_second
	var still := 0.0
	var longest := 0.0
	for i in int(TOP_S * hz):
		player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		still = still + 1.0 / hz if player.state.velocity.length() < 1.5 else 0.0
		longest = maxf(longest, still)
	var end: Vector3 = player.shown_position()
	return {"end": end.round(), "far_m": snappedf(Vector2(end.x, end.z).distance_to(TOP), 0.1), "still_s": snappedf(longest, 0.1)}


static func _is_free(went: Dictionary) -> bool:
	return went.far_m >= TOP_FAR_M and went.end.y <= FLOOR_M and went.still_s <= STILL_S


# The solid piece of the park's ground under the top of the abutment.
func _ground(from: Node) -> CollisionShape3D:
	for shape: CollisionShape3D in from.find_children("*", "CollisionShape3D", true, false):
		if shape.shape is HeightMapShape3D and shape.is_inside_tree():
			var half: float = (shape.shape.map_width - 1) * 0.5 * shape.global_transform.basis.get_scale().x
			var off := Vector2(shape.global_position.x, shape.global_position.z) - TOP
			if absf(off.x) <= half and absf(off.y) <= half:
				return shape
	return null


# Takes the ground inside `where` down by `depth` and hands back the heights it had.
static func _dig(ground: CollisionShape3D, where: Rect2i, depth: float) -> PackedFloat32Array:
	var map: HeightMapShape3D = ground.shape
	var whole := map.map_data
	var data := whole.duplicate()
	for j in map.map_depth:
		for i in map.map_width:
			var at := ground.global_transform * Vector3(i - (map.map_width - 1) * 0.5, 0.0, j - (map.map_depth - 1) * 0.5)
			if Rect2(where).grow(0.5).has_point(Vector2(at.x, at.z)):
				data[j * map.map_width + i] -= depth
	map.map_data = data
	return whole
